import { Injectable, Logger, OnModuleInit, OnModuleDestroy } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { DatabaseService } from './database.service';

@Injectable()
export class NotificationService implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(NotificationService.name);
  private backupTimer: NodeJS.Timeout | null = null;

  constructor(
    private readonly db: DatabaseService,
    private readonly config: ConfigService,
  ) {}

  onModuleInit() {
    // Check every 15 minutes if Bangladesh daily auto-backup should be dispatched to Telegram
    this.backupTimer = setInterval(() => {
      this.checkAndRunDailyAutoBackup().catch(() => undefined);
    }, 15 * 60 * 1000);
  }

  onModuleDestroy() {
    if (this.backupTimer) clearInterval(this.backupTimer);
  }

  private async getTelegramCreds(): Promise<{ enabled: boolean; token: string; chatId: string }> {
    const res = await this.db.query(`SELECT value_json FROM app_settings WHERE setting_key = 'notifications' LIMIT 1`);
    const cfg = res.rows[0]?.value_json || {};
    const token = String(cfg.telegramBotToken || this.config.get<string>('TELEGRAM_BOT_TOKEN') || '').trim();
    const chatId = String(cfg.telegramChatId || this.config.get<string>('TELEGRAM_CHAT_ID') || '').trim();
    const enabled = cfg.telegramEnabled === true || Boolean(this.config.get<string>('TELEGRAM_BOT_TOKEN'));
    return { enabled: enabled && Boolean(token) && Boolean(chatId), token, chatId };
  }

  async notifyUser(userId: string, title: string, body: string, category = 'ORDER'): Promise<void> {
    try {
      await this.db.query(
        `INSERT INTO user_notifications (user_id, title, body, category, is_read) VALUES ($1,$2,$3,$4,FALSE)`,
        [userId, title, body, category],
      );
      await this.sendFcmPushToUser(userId, title, body, { category });
    } catch (err) {
      this.logger.warn(`notifyUser error: ${(err as any)?.message}`);
    }
  }

  async sendSecurityAlert(title: string, details: string): Promise<void> {
    try {
      const secRes = await this.db.query(`SELECT value_json FROM app_settings WHERE setting_key = 'security_controls' LIMIT 1`);
      if (secRes.rows[0]?.value_json?.securityAlertsTelegram === false) return;
      const tg = await this.getTelegramCreds();
      if (!tg.enabled) return;

      const text = [
        `🛡️ *AB TELECOM SECURITY ALERT*`,
        `⚠️ *${title}*`,
        details,
        `⏰ ${new Date().toLocaleString('en-GB', { timeZone: 'Asia/Dhaka' })} (BD Time)`,
      ].join('\n');

      await fetch(`https://api.telegram.org/bot${tg.token}/sendMessage`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ chat_id: tg.chatId, text, parse_mode: 'Markdown' }),
      });
    } catch (err) {
      this.logger.warn(`Security alert error: ${(err as any)?.message}`);
    }
  }

  async sendTelegramBackupDocument(fileName: string, jsonContent: string, caption: string): Promise<{ ok: boolean; error?: string }> {
    try {
      const tg = await this.getTelegramCreds();
      if (!tg.enabled) return { ok: false, error: 'Telegram Bot Token ও Chat ID আগে সেট ও চালু করুন' };

      const form = new FormData();
      form.append('chat_id', tg.chatId);
      form.append('caption', caption);
      form.append('document', new Blob([jsonContent], { type: 'application/json' }), fileName);

      const resp = await fetch(`https://api.telegram.org/bot${tg.token}/sendDocument`, {
        method: 'POST',
        body: form,
      });
      const json: any = await resp.json();
      return { ok: Boolean(json?.ok), error: json?.description };
    } catch (e: any) {
      return { ok: false, error: e?.message || 'Telegram backup upload failed' };
    }
  }

  private async checkAndRunDailyAutoBackup(): Promise<void> {
    const secRes = await this.db.query(`SELECT value_json FROM app_settings WHERE setting_key = 'security_controls' LIMIT 1`);
    if (secRes.rows[0]?.value_json?.autoDailyTelegramBackup === false) return;
    const tg = await this.getTelegramCreds();
    if (!tg.enabled) return;

    const dhakaDate = new Date().toLocaleDateString('en-CA', { timeZone: 'Asia/Dhaka' }); // YYYY-MM-DD
    const lastRes = await this.db.query(`SELECT value_json->>'date' AS d FROM app_settings WHERE setting_key = 'last_auto_backup_date' LIMIT 1`);
    if (lastRes.rows[0]?.d === dhakaDate) return;

    // Build compact full backup snapshot
    const [settings, memberships, operators, offers, products, notices, users, orders] = await Promise.all([
      this.db.query(`SELECT setting_key, value_json FROM app_settings WHERE setting_key <> 'jwt_runtime_secrets'`),
      this.db.query(`SELECT * FROM membership_plans`),
      this.db.query(`SELECT * FROM operators`),
      this.db.query(`SELECT * FROM offers`),
      this.db.query(`SELECT * FROM shop_products`),
      this.db.query(`SELECT * FROM notices`),
      this.db.query(`SELECT u.id, u.full_name, u.phone, u.email, u.password_hash, u.pin_hash, u.role, u.membership_level, u.coin_balance, u.allow_minus_balance, u.minus_limit_minor, u.is_active, COALESCE(a.balance_minor,0) AS balance_minor FROM users u LEFT JOIN accounts a ON a.user_id = u.id AND a.account_type='WALLET'`),
      this.db.query(`SELECT id, order_no, user_id, order_type, provider, target_phone, amount_minor, discount_minor, member_discount_minor, commission_minor, cost_minor, coin_reward, status, trnx_note, meta_json, created_at FROM service_orders ORDER BY created_at DESC LIMIT 300`),
    ]);

    const snapshot = {
      exportedAt: new Date().toISOString(),
      version: '7.0.0',
      settings: settings.rows,
      memberships: memberships.rows,
      operators: operators.rows,
      offers: offers.rows,
      products: products.rows,
      notices: notices.rows,
      users: users.rows,
      orders: orders.rows,
    };

    const caption = `💾 AB Telecom Daily Auto-Backup (${dhakaDate})\n👥 Users: ${users.rows.filter((u) => u.role === 'USER').length} | 🏷️ Offers: ${offers.rows.length} | 🛍️ Shop: ${products.rows.length} | 🧾 Orders: ${orders.rows.length}`;
    const res = await this.sendTelegramBackupDocument(`ab_telecom_auto_backup_${dhakaDate}.json`, JSON.stringify(snapshot), caption);
    if (res.ok) {
      await this.db.query(
        `INSERT INTO app_settings (setting_key, value_json, updated_at) VALUES ('last_auto_backup_date', $1::jsonb, NOW())
         ON CONFLICT (setting_key) DO UPDATE SET value_json = $1::jsonb, updated_at = NOW()`,
        [JSON.stringify({ date: dhakaDate })],
      );
      this.logger.log(`Auto daily Telegram backup sent for ${dhakaDate}`);
    }
  }

  async notifyAdminsNewRequest(payload: {
    type: string;
    title: string;
    provider: string;
    targetPhone: string;
    amountMinor: number;
    userPhone?: string;
    note?: string;
  }): Promise<void> {
    const bdt = (payload.amountMinor / 100).toFixed(2);
    const bodyText = `${payload.provider} | নম্বর: ${payload.targetPhone} | পরিমাণ: ৳${bdt}${payload.note ? ` | ${payload.note}` : ''}`;

    await Promise.allSettled([
      this.sendTelegramAlert(payload.title, bodyText, payload.userPhone),
      this.sendFcmPushToAdmins(payload.title, bodyText, payload),
    ]);
  }

  async testTelegramAlert(botToken: string, chatId: string): Promise<{ ok: boolean; error?: string }> {
    try {
      const resp = await fetch(`https://api.telegram.org/bot${botToken}/sendMessage`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          chat_id: chatId,
          text: '✅ AB Telecom v7 Security & Zero-Miss Alert সফলভাবে যুক্ত হয়েছে! প্রতিটি রিকোয়েস্ট, সিকিউরিটি সতর্কতা ও দৈনিক অটো-ব্যাকআপ এখানে আসবে।',
        }),
      });
      const json: any = await resp.json();
      return { ok: Boolean(json?.ok), error: json?.description };
    } catch (e: any) {
      return { ok: false, error: e?.message || 'Telegram request failed' };
    }
  }

  private async sendTelegramAlert(title: string, bodyText: string, userPhone?: string): Promise<void> {
    try {
      const tg = await this.getTelegramCreds();
      if (!tg.enabled) return;

      const text = [
        `🔔 *AB TELECOM — ${title}*`,
        bodyText,
        userPhone ? `👤 ইউজার: ${userPhone}` : '',
        `⏰ ${new Date().toLocaleString('en-GB', { timeZone: 'Asia/Dhaka' })}`,
      ].filter(Boolean).join('\n');

      await fetch(`https://api.telegram.org/bot${tg.token}/sendMessage`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ chat_id: tg.chatId, text, parse_mode: 'Markdown' }),
      });
    } catch (err) {
      this.logger.warn(`Telegram alert error: ${(err as any)?.message}`);
    }
  }

  private async sendFcmPushToUser(userId: string, title: string, body: string, data: Record<string, any>): Promise<void> {
    try {
      const serverKey = this.config.get<string>('FCM_SERVER_KEY') || '';
      if (!serverKey) return;
      const tokensRes = await this.db.query(`SELECT DISTINCT fcm_token FROM user_devices WHERE user_id = $1 AND fcm_token <> ''`, [userId]);
      const tokens = tokensRes.rows.map((r) => r.fcm_token).filter(Boolean);
      if (tokens.length === 0) return;

      await fetch('https://fcm.googleapis.com/fcm/send', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Authorization: `key=${serverKey}` },
        body: JSON.stringify({ registration_ids: tokens, priority: 'high', notification: { title, body, sound: 'default', android_channel_id: 'ab_telecom_alerts_v4' }, data }),
      });
    } catch (err) {
      this.logger.warn(`User FCM error: ${(err as any)?.message}`);
    }
  }

  private async sendFcmPushToAdmins(title: string, body: string, data: Record<string, any>): Promise<void> {
    try {
      const serverKey = this.config.get<string>('FCM_SERVER_KEY') || '';
      if (!serverKey) return;
      const tokensRes = await this.db.query(`SELECT DISTINCT d.fcm_token FROM user_devices d JOIN users u ON u.id = d.user_id WHERE u.role = 'ADMIN' AND d.fcm_token <> ''`);
      const tokens = tokensRes.rows.map((r) => r.fcm_token).filter(Boolean);
      if (tokens.length === 0) return;

      await fetch('https://fcm.googleapis.com/fcm/send', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Authorization: `key=${serverKey}` },
        body: JSON.stringify({
          registration_ids: tokens,
          priority: 'high',
          notification: { title: `AB Telecom: ${title}`, body, sound: 'default', android_channel_id: 'ab_telecom_alerts_v4' },
          data: { type: data.type, provider: data.provider, targetPhone: data.targetPhone, amountMinor: String(data.amountMinor) },
        }),
      });
    } catch (err) {
      this.logger.warn(`Admin FCM error: ${(err as any)?.message}`);
    }
  }
}
