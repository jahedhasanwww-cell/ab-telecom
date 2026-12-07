import { Injectable, OnModuleInit, OnModuleDestroy, Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { Pool, PoolClient, QueryResult, QueryResultRow, types } from 'pg';
import * as fs from 'fs';
import * as path from 'path';
import * as crypto from 'crypto';
import * as bcrypt from 'bcryptjs';

types.setTypeParser(20, (val: string) => parseInt(val, 10));
types.setTypeParser(1700, (val: string) => parseFloat(val));

const RETRYABLE_PG_CODES = new Set(['40P01', '40001']);

@Injectable()
export class DatabaseService implements OnModuleInit, OnModuleDestroy {
  private readonly pool: Pool;
  private readonly logger = new Logger(DatabaseService.name);
  private runtimeAccessSecret = '';
  private runtimeRefreshSecret = '';
  private usingEnvSecret = false;

  constructor(private readonly config: ConfigService) {
    const connectionString = this.config.get<string>('DATABASE_URL') || '';
    const useSsl =
      connectionString.includes('.render.com') ||
      connectionString.includes('.neon.tech') ||
      connectionString.includes('.supabase.co') ||
      connectionString.includes('sslmode=require') ||
      this.config.get<string>('DATABASE_SSL') === 'true';

    this.pool = new Pool({
      connectionString,
      ssl: useSsl ? { rejectUnauthorized: false } : undefined,
      max: 15,
      idleTimeoutMillis: 30000,
      connectionTimeoutMillis: 15000,
    });
  }

  async onModuleInit() {
    try {
      const schemaFile = path.join(process.cwd(), 'sql', 'schema.sql');
      if (fs.existsSync(schemaFile)) {
        await this.pool.query(fs.readFileSync(schemaFile, 'utf8'));
        this.logger.log('Database v7 non-destructive schema applied.');
      }
      await this.initJwtSecrets();
      await this.seedInitialData();
      await this.pool.query(
        `INSERT INTO app_settings (setting_key, value_json, updated_at)
         VALUES ('schema_version', '{"version":"7.0.0"}'::jsonb, NOW())
         ON CONFLICT (setting_key) DO UPDATE SET value_json = '{"version":"7.0.0"}'::jsonb, updated_at = NOW()`,
      );
      await this.pool.query(`DELETE FROM idempotency_keys WHERE created_at < NOW() - INTERVAL '7 days'`).catch(() => undefined);
      this.logger.log('AB Telecom v7 Security-Hardened database ready.');
    } catch (err) {
      this.logger.error('Database auto-init failed', err as any);
    }
  }

  private async initJwtSecrets() {
    const envAccess = (this.config.get<string>('JWT_ACCESS_SECRET') || '').trim();
    const envRefresh = (this.config.get<string>('JWT_REFRESH_SECRET') || '').trim();
    if (envAccess.length >= 16 && envRefresh.length >= 16) {
      this.runtimeAccessSecret = envAccess;
      this.runtimeRefreshSecret = envRefresh;
      this.usingEnvSecret = true;
      return;
    }
    this.usingEnvSecret = false;
    const existing = await this.pool.query(`SELECT value_json FROM app_settings WHERE setting_key = 'jwt_runtime_secrets' LIMIT 1`);
    if (existing.rowCount > 0 && existing.rows[0].value_json?.access && existing.rows[0].value_json?.refresh) {
      this.runtimeAccessSecret = envAccess.length >= 16 ? envAccess : String(existing.rows[0].value_json.access);
      this.runtimeRefreshSecret = envRefresh.length >= 16 ? envRefresh : String(existing.rows[0].value_json.refresh);
      return;
    }
    const genAccess = envAccess.length >= 16 ? envAccess : crypto.randomBytes(48).toString('hex');
    const genRefresh = envRefresh.length >= 16 ? envRefresh : crypto.randomBytes(48).toString('hex');
    await this.pool.query(
      `INSERT INTO app_settings (setting_key, value_json, updated_at) VALUES ('jwt_runtime_secrets', $1::jsonb, NOW())
       ON CONFLICT (setting_key) DO NOTHING`,
      [JSON.stringify({ access: genAccess, refresh: genRefresh })],
    );
    const saved = await this.pool.query(`SELECT value_json FROM app_settings WHERE setting_key = 'jwt_runtime_secrets' LIMIT 1`);
    this.runtimeAccessSecret = String(saved.rows[0]?.value_json?.access || genAccess);
    this.runtimeRefreshSecret = String(saved.rows[0]?.value_json?.refresh || genRefresh);
  }

  getJwtSecrets(): { accessSecret: string; refreshSecret: string; usingEnvSecret: boolean } {
    return {
      accessSecret: this.runtimeAccessSecret || crypto.randomBytes(32).toString('hex'),
      refreshSecret: this.runtimeRefreshSecret || crypto.randomBytes(32).toString('hex'),
      usingEnvSecret: this.usingEnvSecret,
    };
  }

  private async seedInitialData() {
    const sysAccounts = [
      ['SYS_CASH_CLEARING', 'SYSTEM'],
      ['SYS_ESCROW', 'SYSTEM'],
      ['SYS_REVENUE', 'SYSTEM'],
    ];
    for (const [code, type] of sysAccounts) {
      await this.pool.query(
        `INSERT INTO accounts (account_code, account_type, balance_minor)
         VALUES ($1, $2, 0) ON CONFLICT (account_code) DO NOTHING`,
        [code, type],
      );
    }

    const services = [
      ['recharge', 'Mobile Recharge', 'recharge', 1, true, false, { quickAmounts: [20, 50, 100, 150] }],
      ['mbanking', 'bKash / Nagad', 'mbanking', 2, true, false, {
        quickAmounts: [1000, 2040, 3060, 5100, 10200],
        channels: {
          bKash: { active: true, commissionPct: 0, chargePct: 0 },
          Nagad: { active: true, commissionPct: 0, chargePct: 0 },
        },
      }],
      ['offer', 'Offer', 'offer', 3, true, false, {}],
      ['my_shop', 'My Shop', 'shop', 4, true, false, {}],
      ['custom_slot', 'Coming Soon', 'custom', 5, false, true, { description: 'Reserved future service slot' }],
    ];
    for (const [code, title, icon, sort, active, custom, cfg] of services) {
      await this.pool.query(
        `INSERT INTO app_services (code, title, icon_key, sort_order, is_active, is_custom_slot, config_json)
         VALUES ($1,$2,$3,$4,$5,$6,$7::jsonb) ON CONFLICT (code) DO NOTHING`,
        [code, title, icon, sort, active, custom, JSON.stringify(cfg)],
      );
    }

    await this.pool.query(
      `INSERT INTO membership_plans (code, title, price_minor, recharge_commission_pct, mbanking_charge_pct, mbanking_commission_pct, offer_commission_pct, shop_commission_pct, offer_extra_discount_minor, icon_key, benefits_json)
       VALUES
       ('PREMIUM', 'Premium', 0, 2.50, 0.00, 0.00, 0.00, 0.00, 0, 'crown', '["২.৫% রিচার্জ কমিশন","দ্রুত বিকাশ ও নগদ লেনদেন","এক্সক্লুসিভ অফার ও মাই শপ"]'::jsonb),
       ('PRO', 'Pro', 50000, 3.50, 0.00, 0.50, 1.00, 2.00, 500, 'diamond', '["৩.৫% সর্বোচ্চ রিচার্জ কমিশন","প্রতি অফারে অতিরিক্ত ৳৫ ফ্ল্যাট ছাড়","অগ্রাধিকার সাপোর্ট ও দ্রুত অ্যাপ্রুভাল"]'::jsonb)
       ON CONFLICT (code) DO NOTHING`,
    );

    await this.pool.query(
      `INSERT INTO app_settings (setting_key, value_json) VALUES
       ('helpline', '{"whatsapp":"https://wa.me/8801700000000","telegram":"https://t.me/abtelecom","facebook":"https://facebook.com/abtelecom","phone":"+8801700000000"}'::jsonb),
       ('gateways', '{"bKash":"01700000000 (Personal)","Nagad":"01800000000 (Personal)","note":"টাকা Send Money করে TrxID সাবমিট করুন।"}'::jsonb),
       ('notifications', '{"telegramEnabled":false,"telegramBotToken":"","telegramChatId":"","fcmEnabled":true}'::jsonb),
       ('coin_settings', '{"coinRateBdt":1.0,"minWithdrawCoins":50}'::jsonb),
       ('branding', '{"appName":"AB Telecom","logoUrl":""}'::jsonb),
       ('app_update', '{"latestVersion":"7.0.0","userApkUrl":"","adminApkUrl":"","releaseNotes":"AB Telecom v7 Security Edition"}'::jsonb),
       ('security_controls', '{"maintenanceMode":false,"maintenanceMessage":"সার্ভার রক্ষণাবেক্ষণের কাজ চলছে। কিছুক্ষণ পর আবার চেষ্টা করুন।","maxRechargeMinor":500000,"maxMbankingMinor":2500000,"maxTransferMinor":5000000,"dailyUserLimitMinor":10000000,"autoDailyTelegramBackup":true,"securityAlertsTelegram":true}'::jsonb)
       ON CONFLICT (setting_key) DO NOTHING`,
    );

    const ops = [
      ['GP', 'GP', '#0078D7', 1],
      ['ROBI', 'Robi', '#E31837', 2],
      ['AIRTEL', 'Airtel', '#D9001B', 3],
      ['BL', 'Banglalink', '#F47920', 4],
      ['TT', 'Teletalk', '#1B9E4B', 5],
      ['SKITTO', 'Skitto', '#7B2CBF', 6],
    ];
    for (const [code, name, color, sort] of ops) {
      await this.pool.query(
        `INSERT INTO operators (code, name, brand_color, sort_order)
         VALUES ($1,$2,$3,$4) ON CONFLICT (code) DO NOTHING`,
        [code, name, color, sort],
      );
    }

    const noticeCount = await this.pool.query('SELECT COUNT(*)::int AS c FROM notices');
    if (noticeCount.rows[0].c === 0) {
      await this.pool.query(
        `INSERT INTO notices (title, body, is_active, sort_order) VALUES ($1, $2, TRUE, 1)`,
        [
          'Welcome to AB Telecom 🎉',
          'সম্মানিত গ্রাহক, AB Telecom-এ আপনাকে স্বাগতম! আমাদের অ্যাপ থেকে এখন আরও দ্রুত মোবাইল রিচার্জ, বিকাশ/নগদ, আকর্ষণীয় অফার এবং My Shop থেকে পছন্দের পণ্য কিনতে পারবেন।\n\nযেকোনো প্রয়োজনে আমাদের Helpline-এ যোগাযোগ করুন। ধন্যবাদ! ❤️',
        ],
      );
    }

    const adminHash = await bcrypt.hash('Admin@123456', 10);
    const userHash = await bcrypt.hash('User@123456', 10);
    const pinHash = await bcrypt.hash('1234', 10);

    const adminRes = await this.pool.query(`SELECT id FROM users WHERE role = 'ADMIN' LIMIT 1`);
    if (adminRes.rowCount === 0) {
      await this.pool.query(
        `INSERT INTO users (full_name, email, phone, password_hash, pin_hash, role, membership_level)
         VALUES ('AB Telecom Admin', 'admin@abtelecom.app', '01800000000', $1, $2, 'ADMIN', 'PRO')`,
        [adminHash, pinHash],
      );
    }
    await this.pool.query(`UPDATE users SET is_active = TRUE, failed_attempts = 0, locked_until = NULL WHERE role = 'ADMIN'`);

    const anyUserRes = await this.pool.query(`SELECT id FROM users WHERE role = 'USER' LIMIT 1`);
    if (anyUserRes.rowCount === 0) {
      const ins = await this.pool.query(
        `INSERT INTO users (full_name, email, phone, password_hash, pin_hash, role, membership_level, coin_balance)
         VALUES ('Jahidul Islam', 'user@abtelecom.app', '01700000000', $1, $2, 'USER', 'PREMIUM', 800)
         RETURNING id`,
        [userHash, pinHash],
      );
      const userId = ins.rows[0].id;
      const newAcc = await this.pool.query(
        `INSERT INTO accounts (user_id, account_code, account_type, balance_minor)
         VALUES ($1, $2, 'WALLET', 500000) RETURNING id`,
        [userId, `WALLET_${userId}`],
      );
      const sysClearing = await this.pool.query(`SELECT id FROM accounts WHERE account_code = 'SYS_CASH_CLEARING' LIMIT 1`);
      if (sysClearing.rowCount > 0) {
        const tx = await this.pool.query(
          `INSERT INTO ledger_transactions (reference_code, tx_type, description)
           VALUES ($1, 'OPENING_BALANCE', 'Demo User Opening Balance') ON CONFLICT DO NOTHING RETURNING id`,
          [`OPEN_${userId.slice(0, 8)}`],
        );
        if (tx.rowCount > 0) {
          await this.pool.query(
            `INSERT INTO ledger_entries (transaction_id, account_id, direction, amount_minor)
             VALUES ($1, $2, 'DEBIT', 500000), ($1, $3, 'CREDIT', 500000)`,
            [tx.rows[0].id, sysClearing.rows[0].id, newAcc.rows[0].id],
          );
          await this.pool.query(`UPDATE accounts SET balance_minor = balance_minor - 500000 WHERE id = $1`, [sysClearing.rows[0].id]);
        }
      }
    }
  }

  async query<T extends QueryResultRow = any>(text: string, params?: any[]): Promise<QueryResult<T>> {
    return this.pool.query<T>(text, params);
  }

  getDbProviderInfo(): { provider: string; isPermanent: boolean } {
    const cs = (this.config.get<string>('DATABASE_URL') || '').toLowerCase();
    if (cs.includes('neon.tech')) return { provider: 'Neon.tech (Permanent)', isPermanent: true };
    if (cs.includes('supabase.co') || cs.includes('supabase.com')) return { provider: 'Supabase (Permanent)', isPermanent: true };
    if (cs.includes('render.com')) return { provider: 'Render Temp DB (30-Day)', isPermanent: false };
    if (cs.includes('localhost') || cs.includes('127.0.0.1')) return { provider: 'Local PostgreSQL', isPermanent: true };
    return { provider: 'External PostgreSQL', isPermanent: true };
  }

  async checkHealth(): Promise<boolean> {
    const res = await this.pool.query('SELECT 1 AS ok');
    return res.rows[0]?.ok === 1;
  }

  async withTransaction<T>(callback: (client: PoolClient) => Promise<T>, maxRetries = 5): Promise<T> {
    let attempt = 0;
    while (true) {
      attempt += 1;
      const client = await this.pool.connect();
      try {
        await client.query('BEGIN ISOLATION LEVEL READ COMMITTED');
        const result = await callback(client);
        await client.query('COMMIT');
        return result;
      } catch (err: any) {
        await client.query('ROLLBACK').catch(() => undefined);
        if (RETRYABLE_PG_CODES.has(err?.code) && attempt < maxRetries) {
          const backoffMs = 40 * Math.pow(2, attempt - 1) + Math.floor(Math.random() * 30);
          await new Promise((r) => setTimeout(r, backoffMs));
          continue;
        }
        throw err;
      } finally {
        client.release();
      }
    }
  }

  async lockAccountsInOrder(client: PoolClient, accountIds: string[]): Promise<void> {
    const uniqueSorted = Array.from(new Set(accountIds.filter(Boolean))).sort();
    if (uniqueSorted.length === 0) return;
    await client.query(
      `SELECT id FROM accounts WHERE id = ANY($1::uuid[]) ORDER BY id ASC FOR UPDATE`,
      [uniqueSorted],
    );
  }

  async onModuleDestroy() {
    await this.pool.end();
  }
}
