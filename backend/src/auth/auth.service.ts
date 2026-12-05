import {
  Injectable,
  UnauthorizedException,
  ConflictException,
  ForbiddenException,
} from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { ConfigService } from '@nestjs/config';
import * as bcrypt from 'bcryptjs';
import * as crypto from 'crypto';
import { DatabaseService } from '../common/database.service';

const MAX_FAILED_ATTEMPTS = 5;
const LOCK_DURATION_MINUTES = 15;

@Injectable()
export class AuthService {
  constructor(
    private readonly db: DatabaseService,
    private readonly jwtService: JwtService,
    private readonly config: ConfigService,
  ) {}

  async register(dto: {
    fullName: string;
    phone: string;
    email: string;
    password: string;
    role?: 'USER' | 'APPROVER' | 'SUPER_ADMIN';
  }) {
    const existing = await this.db.query(
      `SELECT id FROM users WHERE email = $1 OR phone = $2`,
      [dto.email.toLowerCase(), dto.phone],
    );
    if (existing.rowCount && existing.rowCount > 0) {
      throw new ConflictException('এই ইমেইল বা ফোন নম্বর ইতিমধ্যে নিবন্ধিত আছে');
    }

    const passwordHash = await bcrypt.hash(dto.password, 12);
    const role = dto.role === 'APPROVER' || dto.role === 'SUPER_ADMIN' ? dto.role : 'USER';

    const created = await this.db.withTransaction(async (client) => {
      const userRes = await client.query(
        `INSERT INTO users (full_name, phone, email, password_hash, role)
         VALUES ($1, $2, $3, $4, $5)
         RETURNING id, full_name, phone, email, role`,
        [dto.fullName, dto.phone, dto.email.toLowerCase(), passwordHash, role],
      );
      const user = userRes.rows[0];

      // Create dedicated wallet account for user
      await client.query(
        `INSERT INTO accounts (user_id, code, account_type, currency)
         VALUES ($1, $2, 'USER_WALLET', 'BDT')`,
        [user.id, `WALLET_${user.id.slice(0, 8).toUpperCase()}`],
      );

      return user;
    });

    const tokens = await this.issueTokens(created.id, created.email, created.role);
    return { user: created, ...tokens };
  }

  async login(
    dto: { email: string; password: string },
    ipAddress?: string,
    correlationId?: string,
  ) {
    const res = await this.db.query(
      `SELECT id, full_name, phone, email, password_hash, role, failed_login_attempts, locked_until, is_active
       FROM users WHERE email = $1`,
      [dto.email.toLowerCase()],
    );
    const user = res.rows[0];
    if (!user || !user.is_active) {
      throw new UnauthorizedException('ভুল ইমেইল বা পাসওয়ার্ড');
    }

    // Step 8: Check 15-minute lockout
    if (user.locked_until && new Date(user.locked_until) > new Date()) {
      const remainingMin = Math.ceil(
        (new Date(user.locked_until).getTime() - Date.now()) / 60000,
      );
      throw new ForbiddenException(
        `অতিরিক্ত ভুল প্রচেষ্টার কারণে অ্যাকাউন্ট লক রয়েছে। অনুগ্রহ করে ${remainingMin} মিনিট পর চেষ্টা করুন।`,
      );
    }

    const valid = await bcrypt.compare(dto.password, user.password_hash);
    if (!valid) {
      const attempts = Number(user.failed_login_attempts) + 1;
      const shouldLock = attempts >= MAX_FAILED_ATTEMPTS;
      const lockedUntil = shouldLock
        ? new Date(Date.now() + LOCK_DURATION_MINUTES * 60 * 1000)
        : null;

      await this.db.query(
        `UPDATE users SET failed_login_attempts = $1, locked_until = $2, updated_at = NOW() WHERE id = $3`,
        [shouldLock ? 0 : attempts, lockedUntil, user.id],
      );

      if (shouldLock) {
        await this.db.query(
          `INSERT INTO audit_logs (actor_id, actor_role, action, entity_type, entity_id, details, ip_address, correlation_id)
           VALUES ($1, $2, 'ACCOUNT_LOCKED', 'USER', $1::text, $3::jsonb, $4, $5)`,
          [
            user.id,
            user.role,
            JSON.stringify({ reason: '5_failed_login_attempts', lockMinutes: LOCK_DURATION_MINUTES }),
            ipAddress || null,
            correlationId || null,
          ],
        );
        throw new ForbiddenException(
          '৫ বার ভুল পাসওয়ার্ড দেওয়ার কারণে আপনার অ্যাকাউন্ট ১৫ মিনিটের জন্য লক করা হয়েছে।',
        );
      }
      throw new UnauthorizedException(
        `ভুল ইমেইল বা পাসওয়ার্ড (বাকি চেষ্টা: ${MAX_FAILED_ATTEMPTS - attempts})`,
      );
    }

    // Reset failed login counter
    await this.db.query(
      `UPDATE users SET failed_login_attempts = 0, locked_until = NULL, updated_at = NOW() WHERE id = $1`,
      [user.id],
    );

    const tokens = await this.issueTokens(user.id, user.email, user.role);
    return {
      user: {
        id: user.id,
        fullName: user.full_name,
        phone: user.phone,
        email: user.email,
        role: user.role,
      },
      ...tokens,
    };
  }

  async refreshTokens(refreshToken: string) {
    try {
      const payload = await this.jwtService.verifyAsync(refreshToken, {
        secret: this.config.get<string>('JWT_REFRESH_SECRET', 'dev_refresh_secret'),
      });
      const tokenHash = crypto.createHash('sha256').update(refreshToken).digest('hex');

      const stored = await this.db.query(
        `SELECT id, user_id FROM refresh_tokens
         WHERE user_id = $1 AND token_hash = $2 AND revoked_at IS NULL AND expires_at > NOW()`,
        [payload.sub, tokenHash],
      );
      if (!stored.rowCount) {
        throw new UnauthorizedException('সেশন মেয়াদোত্তীর্ণ হয়েছে, আবার লগইন করুন');
      }

      // Rotate refresh token
      await this.db.query(`UPDATE refresh_tokens SET revoked_at = NOW() WHERE id = $1`, [
        stored.rows[0].id,
      ]);

      const userRes = await this.db.query(`SELECT id, email, role FROM users WHERE id = $1`, [
        payload.sub,
      ]);
      const user = userRes.rows[0];
      return this.issueTokens(user.id, user.email, user.role);
    } catch {
      throw new UnauthorizedException('অবৈধ বা মেয়াদোত্তীর্ণ রিফ্রেশ টোকেন');
    }
  }

  async updateFcmToken(userId: string, fcmToken: string) {
    await this.db.query(`UPDATE users SET fcm_token = $1, updated_at = NOW() WHERE id = $2`, [
      fcmToken,
      userId,
    ]);
    return { updated: true };
  }

  private async issueTokens(userId: string, email: string, role: string) {
    const payload = { sub: userId, email, role };
    const isAdmin = role === 'SUPER_ADMIN' || role === 'APPROVER';
    // Step 5 & 8: 15m Access Token for Users, up to 2h short session cap for Admin, 7d Refresh Token
    const accessTtl = isAdmin
      ? this.config.get<string>('JWT_ADMIN_ACCESS_TTL', '2h')
      : this.config.get<string>('JWT_ACCESS_TTL', '15m');
    const refreshTtl = this.config.get<string>('JWT_REFRESH_TTL', '7d');

    const accessToken = await this.jwtService.signAsync(payload, {
      secret: this.config.get<string>('JWT_ACCESS_SECRET', 'dev_access_secret'),
      expiresIn: accessTtl as any,
    });
    const refreshToken = await this.jwtService.signAsync(payload, {
      secret: this.config.get<string>('JWT_REFRESH_SECRET', 'dev_refresh_secret'),
      expiresIn: refreshTtl as any,
    });

    const tokenHash = crypto.createHash('sha256').update(refreshToken).digest('hex');
    const expiresAt = new Date(Date.now() + 7 * 24 * 60 * 60 * 1000);
    await this.db.query(
      `INSERT INTO refresh_tokens (user_id, token_hash, expires_at) VALUES ($1, $2, $3)`,
      [userId, tokenHash, expiresAt],
    );

    return { accessToken, refreshToken, expiresIn: accessTtl };
  }
}
