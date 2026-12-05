import { Injectable, OnModuleInit, OnModuleDestroy, Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { Pool, PoolClient, QueryResult, QueryResultRow } from 'pg';
import * as fs from 'fs';
import * as path from 'path';

const RETRYABLE_PG_CODES = new Set(['40P01', '40001']);

@Injectable()
export class DatabaseService implements OnModuleInit, OnModuleDestroy {
  private readonly pool: Pool;
  private readonly logger = new Logger(DatabaseService.name);

  constructor(private readonly config: ConfigService) {
    const connectionString = this.config.get<string>('DATABASE_URL') || '';
    const useSsl =
      connectionString.includes('.render.com') ||
      connectionString.includes('sslmode=require') ||
      this.config.get<string>('DATABASE_SSL') === 'true';

    this.pool = new Pool({
      connectionString,
      ssl: useSsl ? { rejectUnauthorized: false } : undefined,
      max: 15,
      idleTimeoutMillis: 30000,
      connectionTimeoutMillis: 10000,
    });
  }

  async onModuleInit() {
    try {
      const sqlDir = path.join(process.cwd(), 'sql');
      const schemaFile = path.join(sqlDir, 'schema.sql');
      if (fs.existsSync(schemaFile)) {
        await this.pool.query(fs.readFileSync(schemaFile, 'utf8'));
        this.logger.log('Database schema initialized.');
      }
      const seedFile = path.join(sqlDir, 'seed_demo.sql');
      if (fs.existsSync(seedFile)) {
        await this.pool.query(fs.readFileSync(seedFile, 'utf8'));
        this.logger.log('Demo seed verified.');
      }
    } catch (err) {
      this.logger.error('Database auto-init failed', err as any);
    }
  }

  async query<T extends QueryResultRow = any>(text: string, params?: any[]): Promise<QueryResult<T>> {
    return this.pool.query<T>(text, params);
  }

  async checkHealth(): Promise<boolean> {
    const res = await this.pool.query('SELECT 1 AS ok');
    return res.rows[0]?.ok === 1;
  }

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
          await new Promise((resolve) => setTimeout(resolve, backoffMs));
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
