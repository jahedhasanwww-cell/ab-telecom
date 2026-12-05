import { Injectable, OnModuleDestroy, Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { Pool, PoolClient, QueryResult, QueryResultRow } from 'pg';

const RETRYABLE_PG_CODES = new Set(['40P01', '40001']); // deadlock_detected, serialization_failure

@Injectable()
export class DatabaseService implements OnModuleDestroy {
  private readonly pool: Pool;
  private readonly logger = new Logger(DatabaseService.name);

  constructor(private readonly config: ConfigService) {
    this.pool = new Pool({
      connectionString: this.config.get<string>('DATABASE_URL'),
      max: 20,
      idleTimeoutMillis: 30000,
      connectionTimeoutMillis: 5000,
    });
  }

  async query<T extends QueryResultRow = any>(text: string, params?: any[]): Promise<QueryResult<T>> {
    return this.pool.query<T>(text, params);
  }

  async checkHealth(): Promise<boolean> {
    const res = await this.pool.query('SELECT 1 AS ok');
    return res.rows[0]?.ok === 1;
  }

  /**
   * Step 10: Runs a transactional callback with SERIALIZABLE / READ COMMITTED safety
   * and automatic retry (up to 5 attempts) on deadlock (40P01) or serialization failure (40001).
   */
  async withTransaction<T>(
    callback: (client: PoolClient) => Promise<T>,
    maxRetries = 5,
  ): Promise<T> {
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
          this.logger.warn(
            `Retryable PostgreSQL error (${err.code}). Retrying attempt ${attempt + 1}/${maxRetries} after ${backoffMs}ms`,
          );
          await new Promise((resolve) => setTimeout(resolve, backoffMs));
          continue;
        }
        throw err;
      } finally {
        client.release();
      }
    }
  }

  /**
   * Step 10: Deadlock prevention — always lock accounts in deterministic sorted UUID order.
   */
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
