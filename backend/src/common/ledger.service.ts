import { Injectable, BadRequestException } from '@nestjs/common';
import { PoolClient } from 'pg';
import * as crypto from 'crypto';
import { DatabaseService } from './database.service';

@Injectable()
export class LedgerService {
  constructor(private readonly db: DatabaseService) {}

  async getOrCreateUserWallet(client: PoolClient, userId: string): Promise<{ id: string; balance_minor: number }> {
    let res = await client.query(
      `SELECT id, balance_minor FROM accounts WHERE user_id = $1 AND account_type = 'WALLET' LIMIT 1`,
      [userId],
    );
    if (res.rowCount === 0) {
      res = await client.query(
        `INSERT INTO accounts (user_id, account_code, account_type, balance_minor)
         VALUES ($1, $2, 'WALLET', 0) RETURNING id, balance_minor`,
        [userId, `WALLET_${userId}`],
      );
    }
    return { id: res.rows[0].id, balance_minor: Number(res.rows[0].balance_minor) };
  }

  async getSystemAccountId(client: PoolClient, code: string): Promise<string> {
    let res = await client.query(`SELECT id FROM accounts WHERE account_code = $1 LIMIT 1`, [code]);
    if (res.rowCount === 0) {
      res = await client.query(
        `INSERT INTO accounts (account_code, account_type, balance_minor) VALUES ($1, 'SYSTEM', 0) RETURNING id`,
        [code],
      );
    }
    return res.rows[0].id;
  }

  async postDoubleEntry(
    client: PoolClient,
    params: {
      debitAccountId: string;
      creditAccountId: string;
      amountMinor: number;
      txType: string;
      description: string;
      metadata?: Record<string, any>;
      requireSufficientDebitBalance?: boolean;
      allowNegativeLimitMinor?: number;
    },
  ): Promise<string> {
    const amount = Math.round(params.amountMinor);
    if (amount <= 0) throw new BadRequestException('Amount must be positive');
    if (params.debitAccountId === params.creditAccountId) {
      throw new BadRequestException('Cannot transfer to same account');
    }

    await this.db.lockAccountsInOrder(client, [params.debitAccountId, params.creditAccountId]);

    if (params.requireSufficientDebitBalance) {
      const balRes = await client.query(`SELECT balance_minor FROM accounts WHERE id = $1`, [params.debitAccountId]);
      const currentBal = Number(balRes.rows[0]?.balance_minor || 0);
      const limitMinor = Math.max(0, Math.round(params.allowNegativeLimitMinor || 0));
      if (currentBal - amount < -limitMinor) {
        if (limitMinor > 0) {
          throw new BadRequestException(`আপনার সর্বোচ্চ মাইনাস লিমিট (-৳${(limitMinor / 100).toFixed(0)}) অতিক্রম করেছে`);
        }
        throw new BadRequestException('পর্যাপ্ত ব্যালেন্স নেই (Insufficient balance)');
      }
    }

    const refCode = `AB${Date.now().toString(36).toUpperCase()}${crypto.randomBytes(3).toString('hex').toUpperCase()}`;
    const txRes = await client.query(
      `INSERT INTO ledger_transactions (reference_code, tx_type, description, metadata_json)
       VALUES ($1, $2, $3, $4::jsonb) RETURNING id`,
      [refCode, params.txType, params.description, JSON.stringify(params.metadata || {})],
    );
    const txId = txRes.rows[0].id;

    await client.query(
      `INSERT INTO ledger_entries (transaction_id, account_id, direction, amount_minor)
       VALUES ($1, $2, 'DEBIT', $4), ($1, $3, 'CREDIT', $4)`,
      [txId, params.debitAccountId, params.creditAccountId, amount],
    );

    await client.query(`UPDATE accounts SET balance_minor = balance_minor - $1 WHERE id = $2`, [amount, params.debitAccountId]);
    await client.query(`UPDATE accounts SET balance_minor = balance_minor + $1 WHERE id = $2`, [amount, params.creditAccountId]);

    return txId;
  }
}
