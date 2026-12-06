import { Body, Controller, Get, Patch, Post, Req, UseGuards, BadRequestException, UnauthorizedException, ForbiddenException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import * as bcrypt from 'bcryptjs';
import * as jwt from 'jsonwebtoken';
import { DatabaseService } from '../common/database.service';
import { LedgerService } from '../common/ledger.service';
import { JwtAuthGuard } from '../common/auth.guard';

@Controller('auth')
export class AuthController {
  constructor(
    private readonly db: DatabaseService,
    private readonly ledger: LedgerService,
    private readonly config: ConfigService,
  ) {}

  private signTokens(user: any) {
    const accessSecret = this.config.get<string>('JWT_ACCESS_SECRET') || 'ab_telecom_default_access_secret';
    const refreshSecret = this.config.get<string>('JWT_REFRESH_SECRET') || 'ab_telecom_default_refresh_secret';
    const payload = { sub: user.id, role: user.role, phone: user.phone || '', email: user.email || '' };
    return {
      accessToken: jwt.sign(payload, accessSecret, { expiresIn: '30d' }),
      refreshToken: jwt.sign(payload, refreshSecret, { expiresIn: '60d' }),
    };
  }

  @Post('login')
  async login(@Body() body: any, @Req() req: any) {
    const identifier = String(body.phone || body.email || body.identifier || '').trim();
    const password = String(body.password || '');
    const deviceId = String(body.deviceId || 'default-device').trim();
    const deviceName = String(body.deviceName || 'Mobile App').trim();
    const fcmToken = String(body.fcmToken || '').trim();
    const requireAdmin = body.requireAdmin === true;

    if (!identifier || !password) {
      throw new BadRequestException('মোবাইল নম্বর এবং পাসওয়ার্ড দিন');
    }

    const res = await this.db.query(
      `SELECT * FROM users WHERE LOWER(COALESCE(email,'')) = LOWER($1) OR phone = $1 LIMIT 1`,
      [identifier],
    );
    if (res.rowCount === 0) throw new UnauthorizedException('ভুল মোবাইল নম্বর বা পাসওয়ার্ড');
    const user = res.rows[0];

    if (requireAdmin && user.role !== 'ADMIN') {
      throw new ForbiddenException('শুধুমাত্র অ্যাডমিন অ্যাকাউন্ট দিয়ে এখানে লগইন করা যাবে।');
    }
    if (!user.is_active) throw new ForbiddenException('আপনার অ্যাকাউন্টটি সাময়িকভাবে বন্ধ আছে। হেল্পলাইনে যোগাযোগ করুন।');
    if (user.locked_until && new Date(user.locked_until) > new Date()) {
      throw new ForbiddenException('৫ বার ভুল পাসওয়ার্ডের কারণে অ্যাকাউন্টটি লক হয়েছে।');
    }

    const ok = await bcrypt.compare(password, user.password_hash);
    if (!ok) {
      const attempts = Number(user.failed_attempts || 0) + 1;
      const lockClause = attempts >= 5 ? `, locked_until = NOW() + INTERVAL '24 hours'` : '';
      await this.db.query(`UPDATE users SET failed_attempts = $1 ${lockClause} WHERE id = $2`, [attempts, user.id]);
      throw new UnauthorizedException(
        attempts >= 5 ? '৫ বার ভুল পাসওয়ার্ড! অ্যাকাউন্ট ২৪ ঘণ্টার জন্য লক করা হয়েছে।' : `ভুল পাসওয়ার্ড (${attempts}/৫ বার চেষ্টা)`,
      );
    }

    if (user.device_lock && user.bound_device_id && user.bound_device_id !== deviceId) {
      throw new ForbiddenException('Device Lock চালু থাকায় অন্য ডিভাইস থেকে লগইন করা যাবে না।');
    }

    await this.db.query(
      `UPDATE users SET failed_attempts = 0, locked_until = NULL, bound_device_id = COALESCE(bound_device_id, $1) WHERE id = $2`,
      [deviceId, user.id],
    );

    const ip = String(req.headers['x-forwarded-for'] || req.ip || '').slice(0, 60);
    await this.db.query(
      `INSERT INTO user_devices (user_id, device_id, device_name, last_ip, fcm_token, last_seen_at)
       VALUES ($1, $2, $3, $4, $5, NOW())
       ON CONFLICT (user_id, device_id) DO UPDATE SET device_name = $3, last_ip = $4,
         fcm_token = CASE WHEN $5 <> '' THEN $5 ELSE user_devices.fcm_token END, last_seen_at = NOW()`,
      [user.id, deviceId, deviceName, ip, fcmToken],
    );

    const tokens = this.signTokens(user);
    return {
      ...tokens,
      user: {
        id: user.id,
        fullName: user.full_name,
        phone: user.phone,
        email: user.email,
        role: user.role,
        membershipLevel: user.membership_level,
        coinBalance: Number(user.coin_balance || 0),
        allowMinusBalance: user.allow_minus_balance === true,
        minusLimitMinor: Number(user.minus_limit_minor || 0),
        deviceLock: user.device_lock,
        twoStep: user.two_step,
      },
    };
  }

  @Post('register')
  async register(@Body() body: any) {
    const fullName = String(body.fullName || '').trim();
    const phone = String(body.phone || '').trim();
    const password = String(body.password || '');
    const pin = String(body.pin || '1234').trim();
    const email = body.email ? String(body.email).trim().toLowerCase() : `${phone}@abtelecom.app`;

    if (!/^\d{11}$/.test(phone)) throw new BadRequestException('সঠিক ১১ ডিজিটের মোবাইল নম্বর দিন (যেমন: 017XXXXXXXX)');
    if (!fullName || password.length < 6 || pin.length < 4) {
      throw new BadRequestException('সঠিক নাম, কমপক্ষে ৬ অক্ষরের পাসওয়ার্ড এবং ৪ ডিজিটের PIN দিন');
    }

    const exists = await this.db.query(`SELECT id FROM users WHERE phone = $1 OR LOWER(email) = LOWER($2) LIMIT 1`, [phone, email]);
    if (exists.rowCount > 0) throw new BadRequestException('এই মোবাইল নম্বর বা ইমেইল দিয়ে আগেই অ্যাকাউন্ট আছে');

    const passwordHash = await bcrypt.hash(password, 10);
    const pinHash = await bcrypt.hash(pin, 10);

    const user = await this.db.withTransaction(async (client) => {
      const ins = await client.query(
        `INSERT INTO users (full_name, email, phone, password_hash, pin_hash, role, membership_level)
         VALUES ($1, $2, $3, $4, $5, 'USER', 'PREMIUM') RETURNING *`,
        [fullName, email, phone, passwordHash, pinHash],
      );
      await this.ledger.getOrCreateUserWallet(client, ins.rows[0].id);
      return ins.rows[0];
    });

    const tokens = this.signTokens(user);
    return {
      ...tokens,
      user: {
        id: user.id,
        fullName: user.full_name,
        phone: user.phone,
        email: user.email,
        role: user.role,
        membershipLevel: user.membership_level,
        coinBalance: 0,
        allowMinusBalance: false,
        minusLimitMinor: 0,
        deviceLock: false,
        twoStep: false,
      },
    };
  }

  @Post('forgot-pin')
  async forgotPin(@Body() body: any) {
    const phone = String(body.phone || '').trim();
    if (!/^\d{11}$/.test(phone)) throw new BadRequestException('সঠিক ১১ ডিজিটের মোবাইল নম্বর দিন');
    await this.db.query(
      `INSERT INTO audit_logs (action, target_type, target_id, details_json)
       VALUES ('FORGOT_PIN_REQUEST', 'USER_PHONE', $1, '{"note":"User requested password/pin recovery"}'::jsonb)`,
      [phone],
    );
    return { message: 'রিসেট রিকোয়েস্ট গৃহীত হয়েছে। দ্রুত সমাধানের জন্য Helpline-এ যোগাযোগ করুন।' };
  }

  @UseGuards(JwtAuthGuard)
  @Post('verify-pin')
  async verifyPin(@Req() req: any, @Body() body: any) {
    const pin = String(body.pin || '').trim();
    if (pin.length < 4) throw new BadRequestException('সঠিক PIN কোড দিন');
    const res = await this.db.query(`SELECT pin_hash FROM users WHERE id = $1`, [req.user.sub]);
    if (res.rowCount === 0) throw new UnauthorizedException();
    const ok = await bcrypt.compare(pin, res.rows[0].pin_hash);
    if (!ok) throw new UnauthorizedException('ভুল অ্যাডমিন PIN! আবার চেষ্টা করুন।');
    return { valid: true };
  }

  @UseGuards(JwtAuthGuard)
  @Get('me')
  async me(@Req() req: any) {
    const res = await this.db.query(
      `SELECT u.id, u.full_name, u.phone, u.email, u.role, u.membership_level, u.coin_balance,
              u.allow_minus_balance, u.minus_limit_minor, u.device_lock, u.two_step,
              COALESCE(a.balance_minor, 0) AS balance_minor
       FROM users u LEFT JOIN accounts a ON a.user_id = u.id AND a.account_type = 'WALLET'
       WHERE u.id = $1`,
      [req.user.sub],
    );
    if (res.rowCount === 0) throw new UnauthorizedException();
    const u = res.rows[0];
    return {
      id: u.id,
      fullName: u.full_name,
      phone: u.phone,
      email: u.email,
      role: u.role,
      membershipLevel: u.membership_level,
      coinBalance: Number(u.coin_balance || 0),
      balanceMinor: Number(u.balance_minor || 0),
      allowMinusBalance: u.allow_minus_balance === true,
      minusLimitMinor: Number(u.minus_limit_minor || 0),
      deviceLock: u.device_lock,
      twoStep: u.two_step,
    };
  }

  @UseGuards(JwtAuthGuard)
  @Post('change-pin')
  async changePin(@Req() req: any, @Body() body: any) {
    const oldPin = String(body.oldPin || '');
    const newPin = String(body.newPin || '');
    if (newPin.length < 4) throw new BadRequestException('নতুন PIN কমপক্ষে ৪ ডিজিটের হতে হবে');
    const res = await this.db.query(`SELECT pin_hash FROM users WHERE id = $1`, [req.user.sub]);
    const valid = await bcrypt.compare(oldPin, res.rows[0].pin_hash);
    if (!valid) throw new BadRequestException('বর্তমান PIN সঠিক নয়');
    const newHash = await bcrypt.hash(newPin, 10);
    await this.db.query(`UPDATE users SET pin_hash = $1 WHERE id = $2`, [newHash, req.user.sub]);
    return { success: true, message: 'PIN সফলভাবে পরিবর্তন হয়েছে' };
  }

  @UseGuards(JwtAuthGuard)
  @Patch('security')
  async updateSecurity(@Req() req: any, @Body() body: any) {
    const updates: string[] = [];
    const params: any[] = [];
    if (typeof body.deviceLock === 'boolean') { params.push(body.deviceLock); updates.push(`device_lock = $${params.length}`); }
    if (typeof body.twoStep === 'boolean') { params.push(body.twoStep); updates.push(`two_step = $${params.length}`); }
    if (body.deviceId) { params.push(String(body.deviceId)); updates.push(`bound_device_id = $${params.length}`); }
    if (updates.length > 0) {
      params.push(req.user.sub);
      await this.db.query(`UPDATE users SET ${updates.join(', ')} WHERE id = $${params.length}`, params);
    }
    return { success: true };
  }

  @UseGuards(JwtAuthGuard)
  @Get('devices')
  async devices(@Req() req: any) {
    const res = await this.db.query(
      `SELECT id, device_id, device_name, last_ip, last_seen_at FROM user_devices WHERE user_id = $1 ORDER BY last_seen_at DESC`,
      [req.user.sub],
    );
    return { devices: res.rows };
  }
}
