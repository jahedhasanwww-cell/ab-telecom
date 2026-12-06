import { Injectable, Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { DatabaseService } from './database.service';

@Injectable()
export class NotificationService {
  private readonly logger = new Logger(NotificationService.name);

  constructor(
    private readonly db: DatabaseService,
    private readonly config: ConfigService,
  ) {}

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
          text: '✅ AB Telecom v4 Zero-Miss Alert সফলভাবে যুক্ত হয়েছে! প্রতিটি নতুন রিকোয়েস্টের নোটিফিকেশন সাথে সাথে এখানে আসবে।',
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
      const res = await this.db.query(`SELECT value_json FROM app_settings WHERE setting_key = 'notifications' LIMIT 1`);
      const cfg = res.rows[0]?.value_json || {};
      const token = String(cfg.telegramBotToken || this.config.get<string>('TELEGRAM_BOT_TOKEN') || '').trim();
      const chatId = String(cfg.telegramChatId || this.config.get<string>('TELEGRAM_CHAT_ID') || '').trim();
      const enabled = cfg.telegramEnabled === true || Boolean(this.config.get<string>('TELEGRAM_BOT_TOKEN'));
      if (!enabled || !token || !chatId) return;

      const text = [
        `🔔 *AB TELECOM — ${title}*`,
        bodyText,
        userPhone ? `👤 ইউজার: ${userPhone}` : '',
        `⏰ ${new Date().toLocaleString('en-GB', { timeZone: 'Asia/Dhaka' })}`,
      ].filter(Boolean).join('\n');

      await fetch(`https://api.telegram.org/bot${token}/sendMessage`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ chat_id: chatId, text, parse_mode: 'Markdown' }),
      });
    } catch (err) {
      this.logger.warn(`Telegram alert error: ${(err as any)?.message}`);
    }
  }

  private async sendFcmPushToUser(userId: string, title: string, body: string, data: Record<string, any>): Promise<void> {
    try {
      const serverKey = this.config.get<string>('FCM_SERVER_KEY') || '';
      if (!serverKey) return;
      const tokensRes = await this.db.query(
        `SELECT DISTINCT fcm_token FROM user_devices WHERE user_id = $1 AND fcm_token <> ''`,
        [userId],
      );
      const tokens = tokensRes.rows.map((r) => r.fcm_token).filter(Boolean);
      if (tokens.length === 0) return;

      await fetch('https://fcm.googleapis.com/fcm/send', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Authorization: `key=${serverKey}` },
        body: JSON.stringify({
          registration_ids: tokens,
          priority: 'high',
          notification: { title, body, sound: 'default', android_channel_id: 'ab_telecom_alerts_v4' },
          data,
        }),
      });
    } catch (err) {
      this.logger.warn(`User FCM error: ${(err as any)?.message}`);
    }
  }

  private async sendFcmPushToAdmins(title: string, body: string, data: Record<string, any>): Promise<void> {
    try {
      const serverKey = this.config.get<string>('FCM_SERVER_KEY') || '';
      if (!serverKey) return;
      const tokensRes = await this.db.query(
        `SELECT DISTINCT d.fcm_token FROM user_devices d JOIN users u ON u.id = d.user_id WHERE u.role = 'ADMIN' AND d.fcm_token <> ''`,
      );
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
