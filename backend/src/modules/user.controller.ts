import { Body, Controller, Get, Post, Query, Req, UseGuards, BadRequestException, ForbiddenException, ServiceUnavailableException } from '@nestjs/common';
import * as bcrypt from 'bcryptjs';
import { DatabaseService } from '../common/database.service';
import { LedgerService } from '../common/ledger.service';
import { NotificationService } from '../common/notification.service';
import { JwtAuthGuard } from '../common/auth.guard';

@Controller()
export class UserController {
  constructor(
    private readonly db: DatabaseService,
    private readonly ledger: LedgerService,
    private readonly notifier: NotificationService,
  ) {}

  private assertElevenDigitPhone(phone: string, label = 'মোবাইল নম্বর') {
    if (!/^\d{11}$/.test(phone)) {
      throw new BadRequestException(`${label} অবশ্যই ১১ ডিজিটের হতে হবে (যেমন: 017XXXXXXXX)`);
    }
  }

  private async getSecurityControls(): Promise<any> {
    const res = await this.db.query(`SELECT value_json FROM app_settings WHERE setting_key = 'security_controls' LIMIT 1`);
    return {
      maintenanceMode: false,
      maintenanceMessage: 'সার্ভার রক্ষণাবেক্ষণের কাজ চলছে। কিছুক্ষণ পর আবার চেষ্টা করুন।',
      maxRechargeMinor: 500000,
      maxMbankingMinor: 2500000,
      maxTransferMinor: 5000000,
      dailyUserLimitMinor: 10000000,
      ...(res.rows[0]?.value_json || {}),
    };
  }

  private async assertNotInMaintenance(): Promise<any> {
    const sec = await this.getSecurityControls();
    if (sec.maintenanceMode === true) {
      throw new ServiceUnavailableException(sec.maintenanceMessage || 'সার্ভার মেইনটেন্যান্স মোডে আছে। কিছুক্ষণ পর চেষ্টা করুন।');
    }
    return sec;
  }

  private async assertWithinLimits(userId: string, amountMinor: number, perOrderMaxMinor: number, label: string, dailyLimitMinor: number) {
    if (perOrderMaxMinor > 0 && amountMinor > perOrderMaxMinor) {
      throw new BadRequestException(`${label}-এ প্রতি লেনদেনে সর্বোচ্চ ৳${(perOrderMaxMinor / 100).toFixed(0)} পাঠানো যাবে`);
    }
    if (dailyLimitMinor > 0) {
      const spentRes = await this.db.query(
        `SELECT COALESCE(SUM(amount_minor), 0) AS total FROM service_orders
         WHERE user_id = $1 AND status IN ('PENDING','PROCESSING','COMPLETE')
           AND order_type IN ('RECHARGE','MBANKING','OFFER','SHOP','TRANSFER_OUT')
           AND (created_at AT TIME ZONE 'Asia/Dhaka')::date = (NOW() AT TIME ZONE 'Asia/Dhaka')::date`,
        [userId],
      );
      const todaySpent = Number(spentRes.rows[0]?.total || 0);
      if (todaySpent + amountMinor > dailyLimitMinor) {
        throw new BadRequestException(`আজকের দৈনিক লেনদেন লিমিট (৳${(dailyLimitMinor / 100).toFixed(0)}) অতিক্রম করেছে`);
      }
    }
  }

  private async checkIdempotency(req: any, userId: string): Promise<{ key: string; cached: any | null }> {
    const rawKey = String(req.headers['x-idempotency-key'] || '').trim().slice(0, 120);
    if (!rawKey) return { key: '', cached: null };
    const found = await this.db.query(`SELECT response_json FROM idempotency_keys WHERE key = $1 AND user_id = $2 LIMIT 1`, [rawKey, userId]);
    if (found.rowCount > 0) return { key: rawKey, cached: found.rows[0].response_json };
    return { key: rawKey, cached: null };
  }

  private async saveIdempotency(key: string, userId: string, endpoint: string, response: any) {
    if (!key) return;
    await this.db.query(
      `INSERT INTO idempotency_keys (key, user_id, endpoint, response_json) VALUES ($1,$2,$3,$4::jsonb) ON CONFLICT (key) DO NOTHING`,
      [key, userId, endpoint, JSON.stringify(response)],
    ).catch(() => undefined);
  }

  private async verifyPin(userId: string, pin: string) {
    const res = await this.db.query(`SELECT id, full_name, phone, pin_hash, pin_failed_attempts, pin_locked_until FROM users WHERE id = $1`, [userId]);
    if (res.rowCount === 0) throw new BadRequestException('User not found');
    const u = res.rows[0];
    if (u.pin_locked_until && new Date(u.pin_locked_until) > new Date()) {
      const mins = Math.max(1, Math.ceil((new Date(u.pin_locked_until).getTime() - Date.now()) / 60000));
      throw new ForbiddenException(`৫ বার ভুল PIN দেওয়ায় আপনার লেনদেন ${mins} মিনিটের জন্য লক আছে।`);
    }
    const ok = await bcrypt.compare(String(pin || '').trim(), u.pin_hash);
    if (!ok) {
      const tries = Number(u.pin_failed_attempts || 0) + 1;
      const lockClause = tries >= 5 ? `, pin_locked_until = NOW() + INTERVAL '30 minutes'` : '';
      await this.db.query(`UPDATE users SET pin_failed_attempts = $1 ${lockClause} WHERE id = $2`, [tries, u.id]);
      if (tries >= 5) {
        await this.notifier.sendSecurityAlert(
          'ইউজারের PIN লক হয়েছে (৫ বার ভুল চেষ্টা)',
          `ইউজার: ${u.full_name} (${u.phone})`,
        );
      }
      throw new BadRequestException(
        tries >= 5 ? '৫ বার ভুল PIN! নিরাপত্তার জন্য ৩০ মিনিট লেনদেন লক করা হয়েছে।' : `ভুল PIN কোড! (${tries}/৫ বার চেষ্টা)`,
      );
    }
    if (Number(u.pin_failed_attempts || 0) > 0 || u.pin_locked_until) {
      await this.db.query(`UPDATE users SET pin_failed_attempts = 0, pin_locked_until = NULL WHERE id = $1`, [u.id]);
    }
  }

  private async getUserMinusLimit(client: any, userId: string): Promise<number> {
    const r = await client.query(`SELECT allow_minus_balance, minus_limit_minor FROM users WHERE id = $1`, [userId]);
    if (r.rowCount === 0 || r.rows[0].allow_minus_balance !== true) return 0;
    const lim = Number(r.rows[0].minus_limit_minor || 0);
    return lim > 0 ? lim : 1000000000;
  }

  private async checkMinusBalanceAlert(userId: string, userPhone: string) {
    try {
      const r = await this.db.query(`SELECT balance_minor FROM accounts WHERE user_id = $1 AND account_type = 'WALLET' LIMIT 1`, [userId]);
      const bal = Number(r.rows[0]?.balance_minor || 0);
      if (bal < 0) {
        await this.notifier.sendSecurityAlert(
          'ইউজার মাইনাস ব্যালেন্স ব্যবহার করেছে',
          `ইউজার: ${userPhone}\nবর্তমান ব্যালেন্স: -৳${(Math.abs(bal) / 100).toFixed(0)}`,
        );
      }
    } catch {}
  }

  private async assertNoDuplicateOrder(userId: string, orderType: string, targetPhone: string, amountMinor: number) {
    const dup = await this.db.query(
      `SELECT id FROM service_orders
       WHERE user_id = $1 AND order_type = $2 AND target_phone = $3 AND amount_minor = $4
         AND created_at > NOW() - INTERVAL '60 seconds'
       LIMIT 1`,
      [userId, orderType, targetPhone, amountMinor],
    );
    if (dup.rowCount > 0) {
      throw new BadRequestException('একই নম্বরে একই রিকোয়েস্ট ১ মিনিটের (৬০ সেকেন্ড) মধ্যে দুবার পাঠানো যাবে না। অনুগ্রহ করে ১ মিনিট পর চেষ্টা করুন।');
    }
  }

  @Get('config/public')
  async publicConfig() {
    const [settingsRes, servicesRes, plansRes] = await Promise.all([
      this.db.query(`SELECT setting_key, value_json FROM app_settings WHERE setting_key IN ('helpline','gateways','coin_settings','branding','app_update','security_controls')`),
      this.db.query(`SELECT code, title, icon_key, sort_order, is_active, is_custom_slot, config_json FROM app_services ORDER BY sort_order ASC`),
      this.db.query(`SELECT * FROM membership_plans ORDER BY price_minor ASC`),
    ]);
    const settings: Record<string, any> = {};
    for (const row of settingsRes.rows) settings[row.setting_key] = row.value_json;
    const sec = settings.security_controls || {};
    return {
      helpline: settings.helpline || {},
      gateways: settings.gateways || {},
      coinSettings: settings.coin_settings || { coinRateBdt: 1.0, minWithdrawCoins: 50 },
      branding: settings.branding || { appName: 'AB Telecom', logoUrl: '' },
      appUpdate: settings.app_update || { latestVersion: '7.0.0', userApkUrl: '', adminApkUrl: '', releaseNotes: '' },
      maintenanceMode: sec.maintenanceMode === true,
      maintenanceMessage: sec.maintenanceMessage || 'সার্ভার রক্ষণাবেক্ষণের কাজ চলছে।',
      services: servicesRes.rows,
      memberships: plansRes.rows,
    };
  }

  @Get('notices')
  async getNotices() {
    const res = await this.db.query(`SELECT id, title, body, created_at FROM notices WHERE is_active = TRUE ORDER BY sort_order ASC, created_at DESC`);
    return { notices: res.rows };
  }

  @UseGuards(JwtAuthGuard)
  @Post('notifications/device-token')
  async registerUserFcm(@Req() req: any, @Body() body: any) {
    const deviceId = String(body.deviceId || 'user-device').trim();
    const fcmToken = String(body.fcmToken || '').trim();
    await this.db.query(
      `INSERT INTO user_devices (user_id, device_id, device_name, fcm_token, last_seen_at)
       VALUES ($1, $2, 'AB Telecom User', $3, NOW())
       ON CONFLICT (user_id, device_id) DO UPDATE SET fcm_token = $3, last_seen_at = NOW()`,
      [req.user.sub, deviceId, fcmToken],
    );
    return { success: true };
  }

  @UseGuards(JwtAuthGuard)
  @Get('notifications/poll')
  async pollUserNotifications(@Req() req: any) {
    const res = await this.db.query(
      `SELECT id, title, body, category, created_at FROM user_notifications
       WHERE user_id = $1 AND is_read = FALSE ORDER BY created_at DESC LIMIT 10`,
      [req.user.sub],
    );
    if (res.rowCount > 0) {
      const ids = res.rows.map((r) => r.id);
      await this.db.query(`UPDATE user_notifications SET is_read = TRUE WHERE id = ANY($1::uuid[])`, [ids]);
    }
    return { alerts: res.rows };
  }

  @UseGuards(JwtAuthGuard)
  @Get('notifications/my')
  async myNotifications(@Req() req: any) {
    const [alerts, notices] = await Promise.all([
      this.db.query(`SELECT id, title, body, category, created_at FROM user_notifications WHERE user_id = $1 ORDER BY created_at DESC LIMIT 60`, [req.user.sub]),
      this.db.query(`SELECT id, title, body, created_at FROM notices WHERE is_active = TRUE ORDER BY sort_order ASC, created_at DESC`),
    ]);
    return { alerts: alerts.rows, notices: notices.rows };
  }

  @UseGuards(JwtAuthGuard)
  @Get('wallet/summary')
  async walletSummary(@Req() req: any) {
    const userRes = await this.db.query(
      `SELECT u.id, u.full_name, u.phone, u.membership_level, u.coin_balance,
              u.allow_minus_balance, u.minus_limit_minor, u.device_lock, u.two_step,
              COALESCE(a.balance_minor, 0) AS balance_minor,
              COALESCE(mp.recharge_commission_pct, 2.5) AS recharge_commission_pct,
              COALESCE(mp.mbanking_commission_pct, 0) AS mbanking_commission_pct,
              COALESCE(mp.offer_commission_pct, 0) AS offer_commission_pct,
              COALESCE(mp.shop_commission_pct, 0) AS shop_commission_pct,
              COALESCE(mp.offer_extra_discount_minor, 0) AS offer_extra_discount_minor
       FROM users u
       LEFT JOIN accounts a ON a.user_id = u.id AND a.account_type = 'WALLET'
       LEFT JOIN membership_plans mp ON mp.code = u.membership_level
       WHERE u.id = $1`,
      [req.user.sub],
    );
    const u = userRes.rows[0];
    const recentOrders = await this.db.query(
      `SELECT id, order_no, order_type, provider, target_phone, amount_minor, discount_minor, member_discount_minor,
              commission_minor, cost_minor, coin_reward, status, trnx_note, receipt_image, meta_json, created_at
       FROM service_orders WHERE user_id = $1 ORDER BY created_at DESC LIMIT 15`,
      [req.user.sub],
    );
    const recentAdds = await this.db.query(
      `SELECT id, 0 AS order_no, 'ADD_BALANCE' AS order_type, gateway AS provider, sender_number AS target_phone,
              amount_minor, 0 AS discount_minor, 0 AS member_discount_minor, 0 AS commission_minor,
              amount_minor AS cost_minor, 0 AS coin_reward, status,
              COALESCE(NULLIF(admin_note,''), 'TrxID: ' || trx_id) AS trnx_note, '' AS receipt_image,
              jsonb_build_object('trxId', trx_id) AS meta_json, created_at
       FROM add_balance_requests WHERE user_id = $1 ORDER BY created_at DESC LIMIT 10`,
      [req.user.sub],
    );

    const combined = [...recentOrders.rows, ...recentAdds.rows]
      .sort((a, b) => new Date(b.created_at).getTime() - new Date(a.created_at).getTime())
      .slice(0, 15);

    return {
      user: {
        id: u.id,
        fullName: u.full_name,
        phone: u.phone,
        membershipLevel: u.membership_level,
        coinBalance: Number(u.coin_balance || 0),
        balanceMinor: Number(u.balance_minor || 0),
        allowMinusBalance: u.allow_minus_balance === true,
        minusLimitMinor: Number(u.minus_limit_minor || 0),
        deviceLock: u.device_lock,
        twoStep: u.two_step,
        rechargeCommissionPct: Number(u.recharge_commission_pct || 2.5),
        mbankingCommissionPct: Number(u.mbanking_commission_pct || 0),
        offerCommissionPct: Number(u.offer_commission_pct || 0),
        shopCommissionPct: Number(u.shop_commission_pct || 0),
        offerExtraDiscountMinor: Number(u.offer_extra_discount_minor || 0),
      },
      recentHistory: combined,
    };
  }

  @UseGuards(JwtAuthGuard)
  @Post('wallet/add-balance')
  async requestAddBalance(@Req() req: any, @Body() body: any) {
    await this.assertNotInMaintenance();
    const idem = await this.checkIdempotency(req, req.user.sub);
    if (idem.cached) return idem.cached;

    const gateway = String(body.gateway || 'bKash').trim();
    const senderNumber = String(body.senderNumber || '').trim();
    const trxId = String(body.trxId || '').trim();
    const amountMinor = Math.round(Number(body.amountMinor || 0));
    this.assertElevenDigitPhone(senderNumber, 'সেন্ডার মোবাইল নম্বর');
    if (!trxId || amountMinor < 1000) throw new BadRequestException('সঠিক TrxID এবং ন্যূনতম ৳১০ দিন');

    const dupTrx = await this.db.query(`SELECT id FROM add_balance_requests WHERE LOWER(trx_id) = LOWER($1) AND status IN ('PENDING','COMPLETE') LIMIT 1`, [trxId]);
    if (dupTrx.rowCount > 0) throw new BadRequestException('এই TrxID দিয়ে আগেই ব্যালেন্স রিকোয়েস্ট করা হয়েছে! সঠিক নতুন TrxID দিন।');

    const dupAdd = await this.db.query(`SELECT id FROM add_balance_requests WHERE user_id = $1 AND sender_number = $2 AND amount_minor = $3 AND created_at > NOW() - INTERVAL '60 seconds' LIMIT 1`, [req.user.sub, senderNumber, amountMinor]);
    if (dupAdd.rowCount > 0) throw new BadRequestException('একই ব্যালেন্স রিকোয়েস্ট ১ মিনিটের মধ্যে দুবার পাঠানো যাবে না। অনুগ্রহ করে অপেক্ষা করুন।');

    const ins = await this.db.query(
      `INSERT INTO add_balance_requests (user_id, gateway, sender_number, amount_minor, trx_id) VALUES ($1,$2,$3,$4,$5) RETURNING *`,
      [req.user.sub, gateway, senderNumber, amountMinor, trxId],
    );
    await this.notifier.notifyAdminsNewRequest({ type: 'ADD_BALANCE', title: 'নতুন Add Balance রিকোয়েস্ট', provider: gateway, targetPhone: senderNumber, amountMinor, userPhone: req.user.phone, note: `TrxID: ${trxId}` });
    const response = { request: ins.rows[0], message: 'ব্যালেন্স যোগের রিকোয়েস্ট পাঠানো হয়েছে! অ্যাডমিন যাচাই করে যুক্ত করবেন।' };
    await this.saveIdempotency(idem.key, req.user.sub, 'wallet/add-balance', response);
    return response;
  }

  @UseGuards(JwtAuthGuard)
  @Post('wallet/transfer')
  async transferBalance(@Req() req: any, @Body() body: any) {
    const sec = await this.assertNotInMaintenance();
    const idem = await this.checkIdempotency(req, req.user.sub);
    if (idem.cached) return idem.cached;

    const recipientPhone = String(body.recipientPhone || '').trim();
    const amountMinor = Math.round(Number(body.amountMinor || 0));
    this.assertElevenDigitPhone(recipientPhone, 'প্রাপকের মোবাইল নম্বর');
    await this.verifyPin(req.user.sub, body.pin);
    if (amountMinor < 1000) throw new BadRequestException('কমপক্ষে ৳১০ দিন');
    await this.assertWithinLimits(req.user.sub, amountMinor, Number(sec.maxTransferMinor || 0), 'ট্রান্সফার', Number(sec.dailyUserLimitMinor || 0));
    await this.assertNoDuplicateOrder(req.user.sub, 'TRANSFER_OUT', recipientPhone, amountMinor);

    const recRes = await this.db.query(`SELECT id, full_name, phone FROM users WHERE phone = $1 LIMIT 1`, [recipientPhone]);
    if (recRes.rowCount === 0) throw new BadRequestException('এই মোবাইল নম্বরে কোনো অ্যাকাউন্ট পাওয়া যায়নি');
    const recipient = recRes.rows[0];
    if (recipient.id === req.user.sub) throw new BadRequestException('নিজের অ্যাকাউন্টে ট্রান্সফার করা যাবে না');

    const result = await this.db.withTransaction(async (client) => {
      const minusLimit = await this.getUserMinusLimit(client, req.user.sub);
      const senderWallet = await this.ledger.getOrCreateUserWallet(client, req.user.sub);
      const receiverWallet = await this.ledger.getOrCreateUserWallet(client, recipient.id);
      const txId = await this.ledger.postDoubleEntry(client, {
        debitAccountId: senderWallet.id,
        creditAccountId: receiverWallet.id,
        amountMinor,
        txType: 'P2P_TRANSFER',
        description: `Transfer to ${recipient.phone}`,
        requireSufficientDebitBalance: true,
        allowNegativeLimitMinor: minusLimit,
      });

      const order = await client.query(
        `INSERT INTO service_orders (user_id, order_type, provider, target_phone, amount_minor, cost_minor, status, trnx_note, ledger_tx_id)
         VALUES ($1, 'TRANSFER_OUT', 'AB Transfer', $2, $3, $3, 'COMPLETE', $4, $5) RETURNING *`,
        [req.user.sub, recipient.phone, amountMinor, `Sent to ${recipient.full_name}`, txId],
      );
      await client.query(
        `INSERT INTO service_orders (user_id, order_type, provider, target_phone, amount_minor, cost_minor, status, trnx_note, ledger_tx_id)
         VALUES ($1, 'TRANSFER_IN', 'AB Transfer', $2, $3, $3, 'COMPLETE', $4, $5)`,
        [recipient.id, req.user.phone || '', amountMinor, `Received from ${req.user.phone}`, txId],
      );
      return order.rows[0];
    });
    await this.notifier.notifyUser(recipient.id, 'ব্যালেন্স রিসিভ হয়েছে 💰', `${req.user.phone} থেকে ৳${(amountMinor / 100).toFixed(0)} ব্যালেন্স আপনার অ্যাকাউন্টে যোগ হয়েছে।`, 'BALANCE');
    await this.checkMinusBalanceAlert(req.user.sub, req.user.phone);
    const response = { order: result, message: 'ব্যালেন্স সফলভাবে ট্রান্সফার হয়েছে!' };
    await this.saveIdempotency(idem.key, req.user.sub, 'wallet/transfer', response);
    return response;
  }

  @UseGuards(JwtAuthGuard)
  @Post('wallet/withdraw-commission')
  async withdrawCommission(@Req() req: any, @Body() body: any) {
    await this.assertNotInMaintenance();
    const idem = await this.checkIdempotency(req, req.user.sub);
    if (idem.cached) return idem.cached;

    const coins = Math.round(Number(body.coins || 0));
    const method = String(body.method || 'Main Balance');
    const accountNumber = String(body.accountNumber || req.user.phone || '').trim();
    this.assertElevenDigitPhone(accountNumber, 'অ্যাকাউন্ট নম্বর');
    await this.verifyPin(req.user.sub, body.pin);

    const cfgRes = await this.db.query(`SELECT value_json FROM app_settings WHERE setting_key = 'coin_settings' LIMIT 1`);
    const coinCfg = cfgRes.rows[0]?.value_json || { coinRateBdt: 1.0, minWithdrawCoins: 50 };
    const rateBdt = Number(coinCfg.coinRateBdt || 1.0);
    const minCoins = Number(coinCfg.minWithdrawCoins || 50);

    if (coins < minCoins) throw new BadRequestException(`সর্বনিম্ন ${minCoins} কয়েন উইথড্র করা যাবে`);

    const amountMinor = Math.round(coins * rateBdt * 100);
    await this.assertNoDuplicateOrder(req.user.sub, 'WITHDRAWAL', accountNumber, amountMinor);
    const order = await this.db.withTransaction(async (client) => {
      const u = await client.query(`SELECT coin_balance FROM users WHERE id = $1 FOR UPDATE`, [req.user.sub]);
      if (Number(u.rows[0].coin_balance) < coins) throw new BadRequestException('পর্যাপ্ত কয়েন নেই');
      await client.query(`UPDATE users SET coin_balance = coin_balance - $1 WHERE id = $2`, [coins, req.user.sub]);
      const ins = await client.query(
        `INSERT INTO service_orders (user_id, order_type, provider, target_phone, amount_minor, cost_minor, status, trnx_note, meta_json)
         VALUES ($1, 'WITHDRAWAL', $2, $3, $4, 0, 'PENDING', $5, $6::jsonb) RETURNING *`,
        [req.user.sub, method, accountNumber, amountMinor, `Coins: ${coins} (Rate: ৳${rateBdt}/coin)`, JSON.stringify({ coins, rateBdt })],
      );
      return ins.rows[0];
    });
    await this.notifier.notifyAdminsNewRequest({ type: 'WITHDRAWAL', title: 'নতুন Withdrawal রিকোয়েস্ট', provider: method, targetPhone: accountNumber, amountMinor, userPhone: req.user.phone, note: `${coins} Coins` });
    const response = { order, message: 'উইথড্র রিকোয়েস্ট পাঠানো হয়েছে!' };
    await this.saveIdempotency(idem.key, req.user.sub, 'wallet/withdraw', response);
    return response;
  }

  @UseGuards(JwtAuthGuard)
  @Post('orders/recharge')
  async submitRecharge(@Req() req: any, @Body() body: any) {
    const sec = await this.assertNotInMaintenance();
    const idem = await this.checkIdempotency(req, req.user.sub);
    if (idem.cached) return idem.cached;

    const operator = String(body.operator || 'Robi').trim();
    const targetPhone = String(body.targetPhone || '').trim();
    const amountMinor = Math.round(Number(body.amountMinor || 0));
    this.assertElevenDigitPhone(targetPhone);
    await this.verifyPin(req.user.sub, body.pin);
    if (amountMinor < 1000) throw new BadRequestException('কমপক্ষে ৳১০ দিন');
    await this.assertWithinLimits(req.user.sub, amountMinor, Number(sec.maxRechargeMinor || 0), 'রিচার্জ', Number(sec.dailyUserLimitMinor || 0));
    await this.assertNoDuplicateOrder(req.user.sub, 'RECHARGE', targetPhone, amountMinor);

    const order = await this.db.withTransaction(async (client) => {
      const minusLimit = await this.getUserMinusLimit(client, req.user.sub);
      const planRes = await client.query(`SELECT COALESCE(mp.recharge_commission_pct, 2.5) AS pct FROM users u LEFT JOIN membership_plans mp ON mp.code = u.membership_level WHERE u.id = $1`, [req.user.sub]);
      const pct = Number(planRes.rows[0]?.pct || 2.5);
      const commissionMinor = Math.round((amountMinor * pct) / 100);
      const costMinor = Math.max(100, amountMinor - commissionMinor);

      const wallet = await this.ledger.getOrCreateUserWallet(client, req.user.sub);
      const escrowId = await this.ledger.getSystemAccountId(client, 'SYS_ESCROW');
      const txId = await this.ledger.postDoubleEntry(client, {
        debitAccountId: wallet.id,
        creditAccountId: escrowId,
        amountMinor: costMinor,
        txType: 'MOBILE_RECHARGE',
        description: `Recharge ${operator} ${targetPhone}`,
        requireSufficientDebitBalance: true,
        allowNegativeLimitMinor: minusLimit,
      });

      const ins = await client.query(
        `INSERT INTO service_orders (user_id, order_type, provider, target_phone, amount_minor, discount_minor, member_discount_minor, commission_minor, cost_minor, coin_reward, status, trnx_note, ledger_tx_id)
         VALUES ($1, 'RECHARGE', $2, $3, $4, 0, $5, $5, $6, 0, 'PENDING', 'Waiting for approval', $7) RETURNING *`,
        [req.user.sub, operator, targetPhone, amountMinor, commissionMinor, costMinor, txId],
      );
      return ins.rows[0];
    });
    await this.notifier.notifyAdminsNewRequest({ type: 'RECHARGE', title: `নতুন রিচার্জ #AB-${order.order_no}`, provider: operator, targetPhone, amountMinor, userPhone: req.user.phone });
    await this.checkMinusBalanceAlert(req.user.sub, req.user.phone);
    const response = { order };
    await this.saveIdempotency(idem.key, req.user.sub, 'orders/recharge', response);
    return response;
  }

  @UseGuards(JwtAuthGuard)
  @Post('orders/mbanking')
  async submitMbanking(@Req() req: any, @Body() body: any) {
    const sec = await this.assertNotInMaintenance();
    const idem = await this.checkIdempotency(req, req.user.sub);
    if (idem.cached) return idem.cached;

    const provider = String(body.provider || 'bKash').trim();
    if (!['bKash', 'Nagad'].includes(provider)) throw new BadRequestException('শুধুমাত্র bKash বা Nagad সিলেক্ট করুন');
    const targetPhone = String(body.targetPhone || '').trim();
    const amountMinor = Math.round(Number(body.amountMinor || 0));
    const transferMode = String(body.transferMode || 'Send Money').trim();
    this.assertElevenDigitPhone(targetPhone, `${provider} নম্বর`);
    await this.verifyPin(req.user.sub, body.pin);
    if (amountMinor < 5000) throw new BadRequestException('কমপক্ষে ৳৫০ দিন');
    await this.assertWithinLimits(req.user.sub, amountMinor, Number(sec.maxMbankingMinor || 0), provider, Number(sec.dailyUserLimitMinor || 0));
    await this.assertNoDuplicateOrder(req.user.sub, 'MBANKING', targetPhone, amountMinor);

    const order = await this.db.withTransaction(async (client) => {
      const minusLimit = await this.getUserMinusLimit(client, req.user.sub);
      const [srvRes, planRes] = await Promise.all([
        client.query(`SELECT config_json FROM app_services WHERE code = 'mbanking' LIMIT 1`),
        client.query(`SELECT COALESCE(mp.mbanking_commission_pct, 0) AS pct FROM users u LEFT JOIN membership_plans mp ON mp.code = u.membership_level WHERE u.id = $1`, [req.user.sub]),
      ]);
      const chCfg = srvRes.rows[0]?.config_json?.channels?.[provider] || { active: true, commissionPct: 0, chargePct: 0 };
      if (chCfg.active === false) throw new BadRequestException(`${provider} সার্ভিসটি বর্তমানে বন্ধ আছে`);

      const chargePct = Number(chCfg.chargePct || 0);
      const memberCommPct = Number(planRes.rows[0]?.pct || 0);
      const commissionMinor = Math.round((amountMinor * memberCommPct) / 100);
      const chargeMinor = Math.round((amountMinor * chargePct) / 100);
      const costMinor = Math.max(100, amountMinor + chargeMinor - commissionMinor);

      const wallet = await this.ledger.getOrCreateUserWallet(client, req.user.sub);
      const escrowId = await this.ledger.getSystemAccountId(client, 'SYS_ESCROW');
      const txId = await this.ledger.postDoubleEntry(client, {
        debitAccountId: wallet.id,
        creditAccountId: escrowId,
        amountMinor: costMinor,
        txType: 'MBANKING_TRANSFER',
        description: `${provider} (${transferMode}) to ${targetPhone}`,
        requireSufficientDebitBalance: true,
        allowNegativeLimitMinor: minusLimit,
      });

      const ins = await client.query(
        `INSERT INTO service_orders (user_id, order_type, provider, target_phone, amount_minor, discount_minor, member_discount_minor, commission_minor, cost_minor, status, trnx_note, meta_json, ledger_tx_id)
         VALUES ($1, 'MBANKING', $2, $3, $4, 0, $5, $5, $6, 'PENDING', $7, $8::jsonb, $9) RETURNING *`,
        [req.user.sub, provider, targetPhone, amountMinor, commissionMinor, costMinor, `${provider} • ${transferMode}`, JSON.stringify({ transferMode, chargeMinor }), txId],
      );
      return ins.rows[0];
    });
    await this.notifier.notifyAdminsNewRequest({ type: 'MBANKING', title: `নতুন ${provider} #AB-${order.order_no}`, provider: `${provider} (${transferMode})`, targetPhone, amountMinor, userPhone: req.user.phone });
    await this.checkMinusBalanceAlert(req.user.sub, req.user.phone);
    const response = { order };
    await this.saveIdempotency(idem.key, req.user.sub, 'orders/mbanking', response);
    return response;
  }

  @Get('offers/operators')
  async listOperators() {
    const res = await this.db.query(
      `SELECT o.*, (SELECT COUNT(*)::int FROM offers f WHERE f.operator_id = o.id AND f.is_active = TRUE) AS offer_count
       FROM operators o WHERE o.is_active = TRUE ORDER BY o.sort_order ASC, o.name ASC`,
    );
    return { operators: res.rows };
  }

  @Get('offers')
  async listOffers(@Query('operatorId') operatorId?: string, @Query('type') type?: string, @Query('search') search?: string) {
    const conds = ['f.is_active = TRUE', 'o.is_active = TRUE'];
    const params: any[] = [];
    if (operatorId) { params.push(operatorId); conds.push(`f.operator_id = $${params.length}`); }
    if (type && type !== 'All') { params.push(type); conds.push(`LOWER(f.offer_type) = LOWER($${params.length})`); }
    if (search) { params.push(`%${search.trim()}%`); conds.push(`LOWER(f.name) LIKE LOWER($${params.length})`); }
    const res = await this.db.query(
      `SELECT f.*, o.name AS operator_name, o.code AS operator_code, o.logo_url AS operator_logo, o.brand_color AS operator_color
       FROM offers f JOIN operators o ON o.id = f.operator_id
       WHERE ${conds.join(' AND ')}
       ORDER BY f.is_top DESC, f.created_at DESC`,
      params,
    );
    return { offers: res.rows };
  }

  @UseGuards(JwtAuthGuard)
  @Post('orders/offer')
  async buyOffer(@Req() req: any, @Body() body: any) {
    const sec = await this.assertNotInMaintenance();
    const idem = await this.checkIdempotency(req, req.user.sub);
    if (idem.cached) return idem.cached;

    const offerId = String(body.offerId || '').trim();
    const targetPhone = String(body.targetPhone || '').trim();
    this.assertElevenDigitPhone(targetPhone);
    await this.verifyPin(req.user.sub, body.pin);
    if (!offerId) throw new BadRequestException('সঠিক অফার সিলেক্ট করুন');

    const order = await this.db.withTransaction(async (client) => {
      const minusLimit = await this.getUserMinusLimit(client, req.user.sub);
      const fRes = await client.query(`SELECT f.*, o.name AS operator_name FROM offers f JOIN operators o ON o.id = f.operator_id WHERE f.id = $1 AND f.is_active = TRUE`, [offerId]);
      if (fRes.rowCount === 0) throw new BadRequestException('অফারটি আর উপলব্ধ নেই');
      const offer = fRes.rows[0];
      await this.assertWithinLimits(req.user.sub, Number(offer.price_minor), 0, 'অফার', Number(sec.dailyUserLimitMinor || 0));
      await this.assertNoDuplicateOrder(req.user.sub, 'OFFER', targetPhone, Number(offer.price_minor));

      const uRes = await client.query(`SELECT u.membership_level, COALESCE(mp.offer_commission_pct, 0) AS offer_pct, COALESCE(mp.offer_extra_discount_minor, 0) AS extra_minor FROM users u LEFT JOIN membership_plans mp ON mp.code = u.membership_level WHERE u.id = $1`, [req.user.sub]);
      const level = uRes.rows[0].membership_level || 'PREMIUM';
      const offerPct = Number(uRes.rows[0].offer_pct || 0);
      const extraFromPlan = Number(uRes.rows[0].extra_minor || 0);
      const extraFromOffer = Number(offer.extra_commission_json?.[level] || 0);
      const pctComm = Math.round((Number(offer.sell_price_minor) * offerPct) / 100);
      const memberDiscountMinor = extraFromOffer + extraFromPlan + pctComm;
      const offerDiscountMinor = Number(offer.discount_minor || 0);
      const costMinor = Math.max(100, Number(offer.sell_price_minor) - memberDiscountMinor);

      const wallet = await this.ledger.getOrCreateUserWallet(client, req.user.sub);
      const escrowId = await this.ledger.getSystemAccountId(client, 'SYS_ESCROW');
      const txId = await this.ledger.postDoubleEntry(client, {
        debitAccountId: wallet.id,
        creditAccountId: escrowId,
        amountMinor: costMinor,
        txType: 'OFFER_PURCHASE',
        description: `Offer: ${offer.name} -> ${targetPhone}`,
        requireSufficientDebitBalance: true,
        allowNegativeLimitMinor: minusLimit,
      });

      const ins = await client.query(
        `INSERT INTO service_orders (user_id, order_type, provider, target_phone, amount_minor, discount_minor, member_discount_minor, commission_minor, cost_minor, coin_reward, status, trnx_note, meta_json, ledger_tx_id)
         VALUES ($1, 'OFFER', $2, $3, $4, $5, $6, $7, $8, $9, 'PENDING', $10, $11::jsonb, $12) RETURNING *`,
        [req.user.sub, offer.operator_name, targetPhone, Number(offer.price_minor), offerDiscountMinor, memberDiscountMinor, offerDiscountMinor + memberDiscountMinor, costMinor, Number(offer.coin_reward || 0), offer.name, JSON.stringify({ offerId: offer.id, offerName: offer.name, offerType: offer.offer_type, membershipLevel: level }), txId],
      );
      return ins.rows[0];
    });
    await this.notifier.notifyAdminsNewRequest({ type: 'OFFER', title: `নতুন Offer #AB-${order.order_no}`, provider: order.provider, targetPhone, amountMinor: Number(order.cost_minor), userPhone: req.user.phone, note: order.trnx_note });
    await this.checkMinusBalanceAlert(req.user.sub, req.user.phone);
    const response = { order };
    await this.saveIdempotency(idem.key, req.user.sub, 'orders/offer', response);
    return response;
  }

  @Get('shop/products')
  async listShopProducts() {
    const res = await this.db.query(`SELECT * FROM shop_products WHERE is_active = TRUE ORDER BY created_at DESC`);
    return { products: res.rows };
  }

  @UseGuards(JwtAuthGuard)
  @Post('shop/orders')
  async buyShopProduct(@Req() req: any, @Body() body: any) {
    const sec = await this.assertNotInMaintenance();
    const idem = await this.checkIdempotency(req, req.user.sub);
    if (idem.cached) return idem.cached;

    const productId = String(body.productId || '').trim();
    const quantity = Math.max(1, Math.round(Number(body.quantity || 1)));
    const deliveryPhone = String(body.deliveryPhone || '').trim();
    const deliveryAddress = String(body.deliveryAddress || '').trim();
    this.assertElevenDigitPhone(deliveryPhone, 'যোগাযোগের নম্বর');
    await this.verifyPin(req.user.sub, body.pin);
    if (!productId) throw new BadRequestException('সঠিক প্রোডাক্ট সিলেক্ট করুন');

    const order = await this.db.withTransaction(async (client) => {
      const minusLimit = await this.getUserMinusLimit(client, req.user.sub);
      const pRes = await client.query(`SELECT * FROM shop_products WHERE id = $1 AND is_active = TRUE FOR UPDATE`, [productId]);
      if (pRes.rowCount === 0) throw new BadRequestException('প্রোডাক্টটি পাওয়া যায়নি');
      const prod = pRes.rows[0];
      if (Number(prod.stock) < quantity) throw new BadRequestException('স্টক পর্যাপ্ত নয়');

      const grossMinor = Number(prod.price_minor) * quantity;
      await this.assertWithinLimits(req.user.sub, grossMinor, 0, 'মাই শপ', Number(sec.dailyUserLimitMinor || 0));
      await this.assertNoDuplicateOrder(req.user.sub, 'SHOP', deliveryPhone, grossMinor);

      const planRes = await client.query(`SELECT u.membership_level, COALESCE(mp.shop_commission_pct, 0) AS pct FROM users u LEFT JOIN membership_plans mp ON mp.code = u.membership_level WHERE u.id = $1`, [req.user.sub]);
      const level = planRes.rows[0]?.membership_level || 'PREMIUM';
      const shopPct = Number(planRes.rows[0]?.pct || 0);
      const prodDiscMinor = Number(prod.discount_minor || 0) * quantity;
      const sellBaseMinor = Math.max(100, grossMinor - prodDiscMinor);
      const memberDiscMinor = Math.round((sellBaseMinor * shopPct) / 100);
      const totalMinor = Math.max(100, sellBaseMinor - memberDiscMinor);
      const coinReward = Number(prod.coin_reward || 0) * quantity;

      const wallet = await this.ledger.getOrCreateUserWallet(client, req.user.sub);
      const escrowId = await this.ledger.getSystemAccountId(client, 'SYS_ESCROW');
      const txId = await this.ledger.postDoubleEntry(client, {
        debitAccountId: wallet.id,
        creditAccountId: escrowId,
        amountMinor: totalMinor,
        txType: 'SHOP_ORDER',
        description: `My Shop: ${prod.name} x${quantity}`,
        requireSufficientDebitBalance: true,
        allowNegativeLimitMinor: minusLimit,
      });

      await client.query(`UPDATE shop_products SET stock = stock - $1 WHERE id = $2`, [quantity, prod.id]);

      const ins = await client.query(
        `INSERT INTO service_orders (user_id, order_type, provider, target_phone, amount_minor, discount_minor, member_discount_minor, commission_minor, cost_minor, coin_reward, status, trnx_note, meta_json, ledger_tx_id)
         VALUES ($1, 'SHOP', 'My Shop', $2, $3, $4, $5, $6, $7, $8, 'PENDING', $9, $10::jsonb, $11) RETURNING *`,
        [req.user.sub, deliveryPhone, grossMinor, prodDiscMinor, memberDiscMinor, prodDiscMinor + memberDiscMinor, totalMinor, coinReward, `${prod.name} (x${quantity})`, JSON.stringify({ productId: prod.id, productName: prod.name, quantity, deliveryAddress, membershipLevel: level }), txId],
      );
      return ins.rows[0];
    });
    await this.notifier.notifyAdminsNewRequest({ type: 'SHOP', title: `নতুন My Shop #AB-${order.order_no}`, provider: 'My Shop', targetPhone: deliveryPhone, amountMinor: Number(order.cost_minor), userPhone: req.user.phone, note: order.trnx_note });
    await this.checkMinusBalanceAlert(req.user.sub, req.user.phone);
    const response = { order };
    await this.saveIdempotency(idem.key, req.user.sub, 'shop/orders', response);
    return response;
  }

  @UseGuards(JwtAuthGuard)
  @Get('shop/orders')
  async myShopHistory(@Req() req: any, @Query('from') from?: string, @Query('to') to?: string) {
    const conds = ['user_id = $1', `order_type = 'SHOP'`];
    const params: any[] = [req.user.sub];
    if (from) { params.push(from); conds.push(`(created_at AT TIME ZONE 'Asia/Dhaka')::date >= $${params.length}::date`); }
    if (to) { params.push(to); conds.push(`(created_at AT TIME ZONE 'Asia/Dhaka')::date <= $${params.length}::date`); }
    const res = await this.db.query(`SELECT * FROM service_orders WHERE ${conds.join(' AND ')} ORDER BY created_at DESC LIMIT 150`, params);
    return { orders: res.rows };
  }

  @UseGuards(JwtAuthGuard)
  @Get('orders/history')
  async fullHistory(@Req() req: any, @Query('type') type?: string, @Query('from') from?: string, @Query('to') to?: string) {
    const oConds = ['user_id = $1'];
    const aConds = ['user_id = $1'];
    const oParams: any[] = [req.user.sub];
    const aParams: any[] = [req.user.sub];
    if (from) { oParams.push(from); oConds.push(`(created_at AT TIME ZONE 'Asia/Dhaka')::date >= $${oParams.length}::date`); aParams.push(from); aConds.push(`(created_at AT TIME ZONE 'Asia/Dhaka')::date >= $${aParams.length}::date`); }
    if (to) { oParams.push(to); oConds.push(`(created_at AT TIME ZONE 'Asia/Dhaka')::date <= $${oParams.length}::date`); aParams.push(to); aConds.push(`(created_at AT TIME ZONE 'Asia/Dhaka')::date <= $${aParams.length}::date`); }

    const [ordersRes, addsRes] = await Promise.all([
      this.db.query(`SELECT id, order_no, order_type, provider, target_phone, amount_minor, discount_minor, member_discount_minor, commission_minor, cost_minor, coin_reward, status, trnx_note, receipt_image, meta_json, created_at FROM service_orders WHERE ${oConds.join(' AND ')} ORDER BY created_at DESC LIMIT 150`, oParams),
      this.db.query(`SELECT id, 0 AS order_no, 'ADD_BALANCE' AS order_type, gateway AS provider, sender_number AS target_phone, amount_minor, 0 AS discount_minor, 0 AS member_discount_minor, 0 AS commission_minor, amount_minor AS cost_minor, 0 AS coin_reward, status, COALESCE(NULLIF(admin_note,''), 'TrxID: ' || trx_id) AS trnx_note, '' AS receipt_image, jsonb_build_object('trxId', trx_id) AS meta_json, created_at FROM add_balance_requests WHERE ${aConds.join(' AND ')} ORDER BY created_at DESC LIMIT 100`, aParams),
    ]);
    let combined = [...ordersRes.rows, ...addsRes.rows].sort((a, b) => new Date(b.created_at).getTime() - new Date(a.created_at).getTime());
    if (type && type !== 'ALL') {
      combined = type === 'ADD_BALANCE'
        ? combined.filter((x) => x.order_type === 'ADD_BALANCE' || x.order_type === 'ADMIN_RECEIVE')
        : combined.filter((x) => x.order_type === type);
    }
    return { history: combined };
  }

  @UseGuards(JwtAuthGuard)
  @Post('membership/upgrade')
  async upgradeMembership(@Req() req: any, @Body() body: any) {
    await this.assertNotInMaintenance();
    const idem = await this.checkIdempotency(req, req.user.sub);
    if (idem.cached) return idem.cached;

    const level = String(body.level || '').toUpperCase();
    if (!['PREMIUM', 'PRO'].includes(level)) throw new BadRequestException('শুধুমাত্র Premium অথবা Pro সিলেক্ট করুন');
    await this.verifyPin(req.user.sub, body.pin);

    const curRes = await this.db.query(`SELECT membership_level, phone, full_name FROM users WHERE id = $1`, [req.user.sub]);
    if (curRes.rows[0]?.membership_level?.toUpperCase() === level) {
      throw new BadRequestException(`আপনি ইতিমধ্যেই ${level} মেম্বারশিপে আছেন`);
    }
    const userPhone = curRes.rows[0]?.phone || req.user.phone || '';

    const dupMem = await this.db.query(`SELECT id FROM service_orders WHERE user_id = $1 AND order_type = 'MEMBERSHIP' AND created_at > NOW() - INTERVAL '60 seconds' LIMIT 1`, [req.user.sub]);
    if (dupMem.rowCount > 0) throw new BadRequestException('একই মেম্বারশিপ রিকোয়েস্ট ১ মিনিটের মধ্যে দুবার করা যাবে না।');

    const order = await this.db.withTransaction(async (client) => {
      const minusLimit = await this.getUserMinusLimit(client, req.user.sub);
      const planRes = await client.query(`SELECT * FROM membership_plans WHERE code = $1`, [level]);
      const plan = planRes.rows[0];
      const fee = Number(plan.price_minor || 0);
      let txId: string | null = null;
      if (fee > 0) {
        const wallet = await this.ledger.getOrCreateUserWallet(client, req.user.sub);
        const revId = await this.ledger.getSystemAccountId(client, 'SYS_REVENUE');
        txId = await this.ledger.postDoubleEntry(client, {
          debitAccountId: wallet.id,
          creditAccountId: revId,
          amountMinor: fee,
          txType: 'MEMBERSHIP_UPGRADE',
          description: `Upgrade to ${plan.title}`,
          requireSufficientDebitBalance: true,
          allowNegativeLimitMinor: minusLimit,
        });
      }
      await client.query(`UPDATE users SET membership_level = $1 WHERE id = $2`, [level, req.user.sub]);

      const ins = await client.query(
        `INSERT INTO service_orders (user_id, order_type, provider, target_phone, amount_minor, discount_minor, member_discount_minor, commission_minor, cost_minor, coin_reward, status, trnx_note, meta_json, ledger_tx_id)
         VALUES ($1, 'MEMBERSHIP', $2, $3, $4, 0, 0, 0, $4, 0, 'COMPLETE', $5, $6::jsonb, $7) RETURNING *`,
        [req.user.sub, `${plan.title} Membership`, userPhone, fee, `Membership upgraded to ${plan.title}`, JSON.stringify({ membershipLevel: level, planTitle: plan.title }), txId],
      );
      return ins.rows[0];
    });

    await this.notifier.notifyUser(req.user.sub, `মেম্বারশিপ আপগ্রেড সফল 🎉`, `অভিনন্দন! আপনার মেম্বারশিপ এখন ${level} (ফি: ৳${(Number(order.amount_minor) / 100).toFixed(0)})।`, 'ORDER');
    await this.notifier.notifyAdminsNewRequest({ type: 'MEMBERSHIP', title: `নতুন মেম্বারশিপ আপগ্রেড #AB-${order.order_no}`, provider: order.provider, targetPhone: userPhone, amountMinor: Number(order.amount_minor), userPhone, note: `Upgraded to ${level}` });
    await this.checkMinusBalanceAlert(req.user.sub, userPhone);
    const response = { success: true, order, membershipLevel: level, message: `অভিনন্দন! আপনার মেম্বারশিপ এখন ${level}` };
    await this.saveIdempotency(idem.key, req.user.sub, 'membership/upgrade', response);
    return response;
  }
}
