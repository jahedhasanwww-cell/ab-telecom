import {
  Injectable,
  BadRequestException,
  NotFoundException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { PoolClient } from 'pg';
import { DatabaseService } from '../common/database.service';
import { NotificationsService } from '../notifications/notifications.service';
import { CreateTransferRequestDto, SandboxTopupDto } from './dto/create-request.dto';

@Injectable()
export class LedgerService {
  constructor(
    private readonly db: DatabaseService,
    private readonly config: ConfigService,
    private readonly notifications: NotificationsService,
  ) {}

  /**
   * Step 4: Computes ledger balance strictly from SUM(CREDIT) - SUM(DEBIT).
   */
  async computeAccountBalance(client: PoolClient, accountId: string) {
    const res = await client.query(
      `SELECT
         a.id,
         a.code,
         a.currency,
         a.pending_hold_minor,
         COALESCE(SUM(CASE WHEN e.direction = 'CREDIT' THEN e.amount_minor WHEN e.direction = 'DEBIT' THEN -e.amount_minor ELSE 0 END), 0)::bigint AS ledger_balance_minor
       FROM accounts a
       LEFT JOIN entries e ON e.account_id = a.id
       WHERE a.id = $1
       GROUP BY a.id`,
      [accountId],
    );
    if (!res.rowCount) {
      throw new NotFoundException('অ্যাকাউন্ট পাওয়া যায়নি');
    }
    const row = res.rows[0];
    const ledgerBalanceMinor = BigInt(row.ledger_balance_minor);
    const pendingHoldMinor = BigInt(row.pending_hold_minor);
    const availableBalanceMinor = ledgerBalanceMinor - pendingHoldMinor;
    return {
      accountId: row.id,
      code: row.code,
      currency: row.currency,
      ledgerBalanceMinor: Number(ledgerBalanceMinor),
      pendingHoldMinor: Number(pendingHoldMinor),
      availableBalanceMinor: Number(availableBalanceMinor),
    };
  }

  async getUserWalletBalance(userId: string) {
    return this.db.withTransaction(async (client) => {
      const acc = await client.query(`SELECT id FROM accounts WHERE user_id = $1`, [userId]);
      if (!acc.rowCount) throw new NotFoundException('ইউজার ওয়ালেট পাওয়া যায়নি');
      return this.computeAccountBalance(client, acc.rows[0].id);
    });
  }

  /**
   * Step 4, 7, 10: Creates a PENDING transfer request with idempotency, sorted-ID locking,
   * available balance validation, and pending_hold_minor lock.
   */
  async createTransferRequest(
    userId: string,
    dto: CreateTransferRequestDto,
    ipAddress?: string,
    correlationId?: string,
  ) {
    const feeMinor = Number(this.config.get<string>('TRANSFER_FEE_MINOR', '500'));
    const totalHoldMinor = dto.amountMinor + feeMinor;

    const tx = await this.db.withTransaction(async (client) => {
      // Idempotency check
      const existing = await client.query(
        `SELECT * FROM transactions WHERE idempotency_key = $1`,
        [dto.idempotencyKey],
      );
      if (existing.rowCount && existing.rowCount > 0) {
        return { transaction: existing.rows[0], idempotentReplay: true };
      }

      const sourceRes = await client.query(
        `SELECT id FROM accounts WHERE user_id = $1`,
        [userId],
      );
      if (!sourceRes.rowCount) throw new NotFoundException('ওয়ালেট পাওয়া যায়নি');
      const sourceAccountId = sourceRes.rows[0].id;

      // Optional internal recipient lookup by phone; otherwise settles to EXTERNAL_SETTLEMENT
      const recipientAccRes = await client.query(
        `SELECT a.id FROM accounts a JOIN users u ON u.id = a.user_id WHERE u.phone = $1`,
        [dto.recipientPhone],
      );
      let destinationAccountId: string;
      if (recipientAccRes.rowCount && recipientAccRes.rowCount > 0) {
        destinationAccountId = recipientAccRes.rows[0].id;
      } else {
        const extRes = await client.query(
          `SELECT id FROM accounts WHERE code = 'EXTERNAL_SETTLEMENT'`,
        );
        destinationAccountId = extRes.rows[0].id;
      }

      if (destinationAccountId === sourceAccountId) {
        throw new BadRequestException('নিজের অ্যাকাউন্টে টাকা পাঠানো যাবে না');
      }

      // Lock accounts in deterministic sorted UUID order to prevent deadlocks
      await this.db.lockAccountsInOrder(client, [sourceAccountId, destinationAccountId]);

      // Verify available balance
      const bal = await this.computeAccountBalance(client, sourceAccountId);
      if (bal.availableBalanceMinor < totalHoldMinor) {
        const currentTk = (bal.availableBalanceMinor / 100).toFixed(2);
        throw new BadRequestException(
          `আপনার অ্যাকাউন্টে পর্যাপ্ত ব্যালেন্স নেই। আপনার বর্তমান ব্যালেন্স ৳ ${currentTk}`,
        );
      }

      // Hold funds in pending_hold_minor
      await client.query(
        `UPDATE accounts SET pending_hold_minor = pending_hold_minor + $1 WHERE id = $2`,
        [totalHoldMinor, sourceAccountId],
      );

      // Insert PENDING transaction
      const inserted = await client.query(
        `INSERT INTO transactions (
           idempotency_key, tx_type, status, source_account_id, destination_account_id,
           recipient_name, recipient_phone, amount_minor, fee_minor, note
         )
         VALUES ($1, 'TRANSFER_REQUEST', 'PENDING', $2, $3, $4, $5, $6, $7, $8)
         RETURNING *`,
        [
          dto.idempotencyKey,
          sourceAccountId,
          destinationAccountId,
          dto.recipientName,
          dto.recipientPhone,
          dto.amountMinor,
          feeMinor,
          dto.note || null,
        ],
      );

      // Append-only audit log
      await client.query(
        `INSERT INTO audit_logs (actor_id, actor_role, action, entity_type, entity_id, details, ip_address, correlation_id)
         VALUES ($1, 'USER', 'CREATE_TRANSFER_REQUEST', 'TRANSACTION', $2, $3::jsonb, $4, $5)`,
        [
          userId,
          inserted.rows[0].id,
          JSON.stringify({ amountMinor: dto.amountMinor, feeMinor, recipientPhone: dto.recipientPhone }),
          ipAddress || null,
          correlationId || null,
        ],
      );

      return { transaction: inserted.rows[0], idempotentReplay: false };
    });

    if (!tx.idempotentReplay) {
      await this.notifications.notifyAdminsNewRequest(tx.transaction);
    }
    return tx.transaction;
  }

  /**
   * Step 11: Stripe Sandbox Top-Up using Test Card (e.g., 4242424242424242)
   * Credits user's wallet via Double-Entry Ledger (DEBIT SYSTEM_TREASURY, CREDIT USER_WALLET).
   */
  async topupSandbox(
    userId: string,
    dto: SandboxTopupDto,
    ipAddress?: string,
    correlationId?: string,
  ) {
    const cleanedCard = dto.cardNumber.replace(/\s+/g, '');
    if (!cleanedCard.endsWith('4242')) {
      throw new BadRequestException(
        'স্যান্ডবক্স মোডে শুধুমাত্র Stripe টেস্ট কার্ড (শেষ ৪ ডিজিট 4242) গ্রহণযোগ্য।',
      );
    }

    return this.db.withTransaction(async (client) => {
      const existing = await client.query(
        `SELECT * FROM transactions WHERE idempotency_key = $1`,
        [dto.idempotencyKey],
      );
      if (existing.rowCount && existing.rowCount > 0) {
        return existing.rows[0];
      }

      const userAccRes = await client.query(`SELECT id FROM accounts WHERE user_id = $1`, [userId]);
      const treasuryRes = await client.query(`SELECT id FROM accounts WHERE code = 'SYSTEM_TREASURY'`);
      if (!userAccRes.rowCount || !treasuryRes.rowCount) {
        throw new NotFoundException('সিস্টেম বা ইউজার অ্যাকাউন্ট পাওয়া যায়নি');
      }

      const userAccountId = userAccRes.rows[0].id;
      const treasuryAccountId = treasuryRes.rows[0].id;

      await this.db.lockAccountsInOrder(client, [userAccountId, treasuryAccountId]);

      const txRes = await client.query(
        `INSERT INTO transactions (
           idempotency_key, tx_type, status, source_account_id, destination_account_id,
           recipient_name, amount_minor, fee_minor, note, approved_at
         )
         VALUES ($1, 'TOPUP_SANDBOX', 'SUCCESS', $2, $3, 'Sandbox Top-Up (4242)', $4, 0, 'Stripe 4242 test card', NOW())
         RETURNING *`,
        [dto.idempotencyKey, treasuryAccountId, userAccountId, dto.amountMinor],
      );
      const tx = txRes.rows[0];

      // Double-Entry Ledger entries: SUM(DEBIT) == SUM(CREDIT)
      await client.query(
        `INSERT INTO entries (transaction_id, account_id, direction, amount_minor)
         VALUES ($1, $2, 'DEBIT', $4), ($1, $3, 'CREDIT', $4)`,
        [tx.id, treasuryAccountId, userAccountId, dto.amountMinor],
      );

      await client.query(
        `INSERT INTO audit_logs (actor_id, actor_role, action, entity_type, entity_id, details, ip_address, correlation_id)
         VALUES ($1, 'USER', 'SANDBOX_TOPUP', 'TRANSACTION', $2, $3::jsonb, $4, $5)`,
        [
          userId,
          tx.id,
          JSON.stringify({ amountMinor: dto.amountMinor, testCardLast4: '4242' }),
          ipAddress || null,
          correlationId || null,
        ],
      );

      return tx;
    });
  }

  async getUserHistory(userId: string) {
    const res = await this.db.query(
      `SELECT t.*
       FROM transactions t
       JOIN accounts a ON (t.source_account_id = a.id OR t.destination_account_id = a.id)
       WHERE a.user_id = $1
       ORDER BY t.created_at DESC
       LIMIT 100`,
      [userId],
    );
    return res.rows;
  }
}
