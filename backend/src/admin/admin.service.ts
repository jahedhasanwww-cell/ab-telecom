import {
  Injectable,
  NotFoundException,
  BadRequestException,
} from '@nestjs/common';
import { DatabaseService } from '../common/database.service';
import { NotificationsService } from '../notifications/notifications.service';

@Injectable()
export class AdminService {
  constructor(
    private readonly db: DatabaseService,
    private readonly notifications: NotificationsService,
  ) {}

  async getDashboardStats() {
    const [usersRes, todayRes, pendingRes, ledgerInvariantRes] = await Promise.all([
      this.db.query(`SELECT COUNT(*)::int AS total_users FROM users WHERE role = 'USER'`),
      this.db.query(
        `SELECT COUNT(*)::int AS today_requests FROM transactions WHERE created_at >= CURRENT_DATE`,
      ),
      this.db.query(
        `SELECT COUNT(*)::int AS pending_requests FROM transactions WHERE status = 'PENDING'`,
      ),
      this.db.query(
        `SELECT
           COALESCE(SUM(CASE WHEN direction = 'DEBIT' THEN amount_minor ELSE 0 END), 0)::bigint AS total_debits,
           COALESCE(SUM(CASE WHEN direction = 'CREDIT' THEN amount_minor ELSE 0 END), 0)::bigint AS total_credits
         FROM entries`,
      ),
    ]);

    const inv = ledgerInvariantRes.rows[0];
    return {
      totalUsers: usersRes.rows[0].total_users,
      todayRequests: todayRes.rows[0].today_requests,
      pendingRequests: pendingRes.rows[0].pending_requests,
      ledgerBalanced: inv.total_debits === inv.total_credits,
      totalDebitsMinor: Number(inv.total_debits),
      totalCreditsMinor: Number(inv.total_credits),
    };
  }

  async getUsers() {
    const res = await this.db.query(
      `SELECT
         u.id,
         u.full_name,
         u.phone,
         u.email,
         u.role,
         u.is_active,
         u.failed_login_attempts,
         u.locked_until,
         u.created_at,
         COALESCE(a.pending_hold_minor, 0)::bigint AS pending_hold_minor,
         COALESCE(SUM(CASE WHEN e.direction = 'CREDIT' THEN e.amount_minor WHEN e.direction = 'DEBIT' THEN -e.amount_minor ELSE 0 END), 0)::bigint AS ledger_balance_minor
       FROM users u
       LEFT JOIN accounts a ON a.user_id = u.id
       LEFT JOIN entries e ON e.account_id = a.id
       WHERE u.role = 'USER'
       GROUP BY u.id, a.pending_hold_minor
       ORDER BY u.created_at DESC
       LIMIT 200`,
    );
    return res.rows;
  }

  async toggleUserActive(
    targetUserId: string,
    adminUser: { userId: string; role: string },
    ipAddress?: string,
    correlationId?: string,
  ) {
    return this.db.withTransaction(async (client) => {
      const userRes = await client.query(
        `SELECT id, is_active FROM users WHERE id = $1 AND role = 'USER' FOR UPDATE`,
        [targetUserId],
      );
      if (!userRes.rowCount) throw new NotFoundException('ইউজার পাওয়া যায়নি');

      const nextActive = !userRes.rows[0].is_active;
      const updated = await client.query(
        `UPDATE users SET is_active = $1, updated_at = NOW() WHERE id = $2 RETURNING id, full_name, is_active`,
        [nextActive, targetUserId],
      );

      await client.query(
        `INSERT INTO audit_logs (actor_id, actor_role, action, entity_type, entity_id, details, ip_address, correlation_id)
         VALUES ($1, $2, $3, 'USER', $4, $5::jsonb, $6, $7)`,
        [
          adminUser.userId,
          adminUser.role,
          nextActive ? 'ACTIVATE_USER' : 'SUSPEND_USER',
          targetUserId,
          JSON.stringify({ isActive: nextActive }),
          ipAddress || null,
          correlationId || null,
        ],
      );
      return updated.rows[0];
    });
  }

  async unlockUser(
    targetUserId: string,
    adminUser: { userId: string; role: string },
    ipAddress?: string,
    correlationId?: string,
  ) {
    return this.db.withTransaction(async (client) => {
      const updated = await client.query(
        `UPDATE users
         SET failed_login_attempts = 0, locked_until = NULL, updated_at = NOW()
         WHERE id = $1
         RETURNING id, full_name, email`,
        [targetUserId],
      );
      if (!updated.rowCount) throw new NotFoundException('ইউজার পাওয়া যায়নি');

      await client.query(
        `INSERT INTO audit_logs (actor_id, actor_role, action, entity_type, entity_id, details, ip_address, correlation_id)
         VALUES ($1, $2, 'UNLOCK_USER', 'USER', $3, '{}'::jsonb, $4, $5)`,
        [adminUser.userId, adminUser.role, targetUserId, ipAddress || null, correlationId || null],
      );
      return updated.rows[0];
    });
  }

  async getRequests(status?: string) {
    const whereClause = status ? `WHERE t.status = $1` : '';
    const params = status ? [status] : [];
    const res = await this.db.query(
      `SELECT
         t.*,
         u.full_name AS sender_name,
         u.phone AS sender_phone,
         u.email AS sender_email
       FROM transactions t
       JOIN accounts a ON a.id = t.source_account_id
       LEFT JOIN users u ON u.id = a.user_id
       ${whereClause}
       ORDER BY t.created_at DESC
       LIMIT 200`,
      params,
    );
    return res.rows;
  }

  async approveRequest(
    txId: string,
    adminUser: { userId: string; role: string },
    ipAddress?: string,
    correlationId?: string,
  ) {
    const result = await this.db.withTransaction(async (client) => {
      const txRes = await client.query(
        `SELECT t.*, a.user_id AS sender_user_id
         FROM transactions t
         JOIN accounts a ON a.id = t.source_account_id
         WHERE t.id = $1 FOR UPDATE`,
        [txId],
      );
      if (!txRes.rowCount) throw new NotFoundException('রিকোয়েস্ট পাওয়া যায়নি');
      const tx = txRes.rows[0];

      if (tx.status !== 'PENDING') {
        throw new BadRequestException(`এই রিকোয়েস্টটি ইতিমধ্যে ${tx.status} অবস্থায় আছে`);
      }

      const feeAccRes = await client.query(`SELECT id FROM accounts WHERE code = 'SYSTEM_FEE'`);
      const feeAccountId = feeAccRes.rows[0].id;

      await this.db.lockAccountsInOrder(client, [
        tx.source_account_id,
        tx.destination_account_id,
        feeAccountId,
      ]);

      const amountMinor = Number(tx.amount_minor);
      const feeMinor = Number(tx.fee_minor);
      const totalDebitMinor = amountMinor + feeMinor;

      await client.query(
        `UPDATE accounts
         SET pending_hold_minor = pending_hold_minor - $1
         WHERE id = $2`,
        [totalDebitMinor, tx.source_account_id],
      );

      await client.query(
        `INSERT INTO entries (transaction_id, account_id, direction, amount_minor)
         VALUES ($1, $2, 'DEBIT', $3), ($1, $4, 'CREDIT', $5)`,
        [tx.id, tx.source_account_id, totalDebitMinor, tx.destination_account_id, amountMinor],
      );

      if (feeMinor > 0) {
        await client.query(
          `INSERT INTO entries (transaction_id, account_id, direction, amount_minor)
           VALUES ($1, $2, 'CREDIT', $3)`,
          [tx.id, feeAccountId, feeMinor],
        );
      }

      const updatedRes = await client.query(
        `UPDATE transactions
         SET status = 'SUCCESS', approved_by = $1, approved_at = NOW(), updated_at = NOW()
         WHERE id = $2
         RETURNING *`,
        [adminUser.userId, tx.id],
      );

      await client.query(
        `INSERT INTO audit_logs (actor_id, actor_role, action, entity_type, entity_id, details, ip_address, correlation_id)
         VALUES ($1, $2, 'APPROVE_TRANSACTION', 'TRANSACTION', $3, $4::jsonb, $5, $6)`,
        [
          adminUser.userId,
          adminUser.role,
          tx.id,
          JSON.stringify({ amountMinor, feeMinor, totalDebitMinor }),
          ipAddress || null,
          correlationId || null,
        ],
      );

      return { updated: updatedRes.rows[0], senderUserId: tx.sender_user_id };
    });

    if (result.senderUserId) {
      await this.notifications.notifyUserTxResult(
        result.senderUserId,
        'SUCCESS',
        Number(result.updated.amount_minor),
        result.updated.id,
      );
    }

    return result.updated;
  }

  async rejectRequest(
    txId: string,
    reason: string,
    adminUser: { userId: string; role: string },
    ipAddress?: string,
    correlationId?: string,
  ) {
    const result = await this.db.withTransaction(async (client) => {
      const txRes = await client.query(
        `SELECT t.*, a.user_id AS sender_user_id
         FROM transactions t
         JOIN accounts a ON a.id = t.source_account_id
         WHERE t.id = $1 FOR UPDATE`,
        [txId],
      );
      if (!txRes.rowCount) throw new NotFoundException('রিকোয়েস্ট পাওয়া যায়নি');
      const tx = txRes.rows[0];

      if (tx.status !== 'PENDING') {
        throw new BadRequestException(`এই রিকোয়েস্টটি ইতিমধ্যে ${tx.status} অবস্থায় আছে`);
      }

      await this.db.lockAccountsInOrder(client, [tx.source_account_id]);
      const totalHoldMinor = Number(tx.amount_minor) + Number(tx.fee_minor);

      await client.query(
        `UPDATE accounts SET pending_hold_minor = pending_hold_minor - $1 WHERE id = $2`,
        [totalHoldMinor, tx.source_account_id],
      );

      const updatedRes = await client.query(
        `UPDATE transactions
         SET status = 'REJECTED', rejection_reason = $1, approved_by = $2, approved_at = NOW(), updated_at = NOW()
         WHERE id = $3
         RETURNING *`,
        [reason || 'অ্যাডমিন কর্তৃক বাতিল করা হয়েছে', adminUser.userId, tx.id],
      );

      await client.query(
        `INSERT INTO audit_logs (actor_id, actor_role, action, entity_type, entity_id, details, ip_address, correlation_id)
         VALUES ($1, $2, 'REJECT_TRANSACTION', 'TRANSACTION', $3, $4::jsonb, $5, $6)`,
        [
          adminUser.userId,
          adminUser.role,
          tx.id,
          JSON.stringify({ reason: reason || 'Rejected by admin', releasedHoldMinor: totalHoldMinor }),
          ipAddress || null,
          correlationId || null,
        ],
      );

      return { updated: updatedRes.rows[0], senderUserId: tx.sender_user_id };
    });

    if (result.senderUserId) {
      await this.notifications.notifyUserTxResult(
        result.senderUserId,
        'REJECTED',
        Number(result.updated.amount_minor),
        result.updated.id,
        result.updated.rejection_reason,
      );
    }

    return result.updated;
  }

  async getAuditLogs() {
    const res = await this.db.query(
      `SELECT l.*, u.full_name AS actor_name, u.email AS actor_email
       FROM audit_logs l
       LEFT JOIN users u ON u.id = l.actor_id
       ORDER BY l.created_at DESC
       LIMIT 200`,
    );
    return res.rows;
  }
}
