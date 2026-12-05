import { Injectable, Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import * as admin from 'firebase-admin';
import { DatabaseService } from '../common/database.service';
import { EventsGateway } from './events.gateway';

@Injectable()
export class NotificationsService {
  private readonly logger = new Logger(NotificationsService.name);
  private firebaseReady = false;

  constructor(
    private readonly config: ConfigService,
    private readonly db: DatabaseService,
    private readonly eventsGateway: EventsGateway,
  ) {
    const rawJson = this.config.get<string>('FIREBASE_SERVICE_ACCOUNT_JSON');
    if (rawJson && rawJson.trim().startsWith('{')) {
      try {
        if (!admin.apps.length) {
          admin.initializeApp({
            credential: admin.credential.cert(JSON.parse(rawJson)),
          });
        }
        this.firebaseReady = true;
      } catch (e) {
        this.logger.warn('Firebase Admin SDK initialization skipped (invalid credentials).');
      }
    }
  }

  async notifyAdminsNewRequest(tx: Record<string, any>) {
    this.eventsGateway.emitNewPendingRequest(tx);

    const admins = await this.db.query(
      `SELECT fcm_token FROM users WHERE role IN ('APPROVER', 'SUPER_ADMIN') AND fcm_token IS NOT NULL`,
    );
    const tokens = admins.rows.map((r) => r.fcm_token).filter(Boolean);
    await this.sendPushToTokens(
      tokens,
      'নতুন লেনদেন রিকোয়েস্ট',
      `৳ ${(Number(tx.amount_minor) / 100).toFixed(2)} অনুমোদনের জন্য অপেক্ষমাণ।`,
      { transactionId: tx.id, status: 'PENDING' },
    );
  }

  async notifyUserTxResult(
    userId: string,
    status: 'SUCCESS' | 'REJECTED',
    amountMinor: number,
    txId: string,
    rejectionReason?: string,
  ) {
    const amountFormatted = (amountMinor / 100).toFixed(2);
    this.eventsGateway.emitUserTransactionUpdate(userId, {
      transactionId: txId,
      status,
      amountMinor,
      rejectionReason,
    });

    const userRes = await this.db.query(`SELECT fcm_token FROM users WHERE id = $1`, [userId]);
    const token = userRes.rows[0]?.fcm_token;
    if (!token) return;

    const title =
      status === 'SUCCESS'
        ? 'রিকোয়েস্ট অনুমোদিত হয়েছে'
        : 'আপনার রিকোয়েস্ট বাতিল করা হয়েছে';
    const body =
      status === 'SUCCESS'
        ? `আপনার ৳ ${amountFormatted} লেনদেন সফলভাবে সম্পন্ন হয়েছে।`
        : rejectionReason || `আপনার ৳ ${amountFormatted} রিকোয়েস্ট বাতিল করা হয়েছে এবং হোল্ড করা টাকা ফেরত দেওয়া হয়েছে।`;

    await this.sendPushToTokens([token], title, body, { transactionId: txId, status });
  }

  private async sendPushToTokens(
    tokens: string[],
    title: string,
    body: string,
    data: Record<string, string>,
  ) {
    if (!this.firebaseReady || tokens.length === 0) return;
    try {
      await admin.messaging().sendEachForMulticast({
        tokens,
        notification: { title, body },
        data,
      });
    } catch (err) {
      this.logger.error('Failed to send FCM push notification', err as any);
    }
  }
}
