import { CanActivate, ExecutionContext, Injectable, UnauthorizedException, ForbiddenException } from '@nestjs/common';
import * as jwt from 'jsonwebtoken';
import { DatabaseService } from './database.service';

export interface JwtUser {
  sub: string;
  role: string;
  phone: string;
  email: string;
  tv?: number;
}

@Injectable()
export class JwtAuthGuard implements CanActivate {
  constructor(private readonly db: DatabaseService) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const req = context.switchToHttp().getRequest();
    const authHeader: string = req.headers['authorization'] || '';
    if (!authHeader.startsWith('Bearer ')) {
      throw new UnauthorizedException('Authorization token missing');
    }
    const token = authHeader.slice(7).trim();
    const { accessSecret } = this.db.getJwtSecrets();
    let payload: JwtUser;
    try {
      payload = jwt.verify(token, accessSecret) as JwtUser;
    } catch {
      throw new UnauthorizedException('সেশনের মেয়াদ শেষ হয়েছে, আবার লগইন করুন');
    }

    // Real-time DB session check (instant logout on suspend / password change / logout-all!)
    const uRes = await this.db.query(
      `SELECT role, is_active, locked_until, token_version FROM users WHERE id = $1 LIMIT 1`,
      [payload.sub],
    );
    if (uRes.rowCount === 0) {
      throw new UnauthorizedException('অ্যাকাউন্ট পাওয়া যায়নি, আবার লগইন করুন');
    }
    const u = uRes.rows[0];
    if (!u.is_active) {
      throw new ForbiddenException('আপনার অ্যাকাউন্টটি সাময়িকভাবে বন্ধ আছে।');
    }
    if (u.locked_until && new Date(u.locked_until) > new Date()) {
      throw new ForbiddenException('নিরাপত্তার কারণে অ্যাকাউন্টটি সাময়িকভাবে লক আছে।');
    }
    if (payload.tv != null && Number(u.token_version || 1) !== Number(payload.tv)) {
      throw new UnauthorizedException('পাসওয়ার্ড/সেশন পরিবর্তিত হয়েছে। অনুগ্রহ করে আবার লগইন করুন।');
    }

    req.user = { ...payload, role: u.role };
    return true;
  }
}

@Injectable()
export class AdminRoleGuard implements CanActivate {
  canActivate(context: ExecutionContext): boolean {
    const req = context.switchToHttp().getRequest();
    if (!req.user || req.user.role !== 'ADMIN') {
      throw new ForbiddenException('শুধুমাত্র অ্যাডমিন অ্যাকাউন্ট অনুমোদিত');
    }
    return true;
  }
}
