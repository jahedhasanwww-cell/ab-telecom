import { CanActivate, ExecutionContext, Injectable, UnauthorizedException, ForbiddenException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import * as jwt from 'jsonwebtoken';

export interface JwtUser {
  sub: string;
  role: string;
  phone: string;
  email: string;
}

@Injectable()
export class JwtAuthGuard implements CanActivate {
  constructor(private readonly config: ConfigService) {}

  canActivate(context: ExecutionContext): boolean {
    const req = context.switchToHttp().getRequest();
    const authHeader: string = req.headers['authorization'] || '';
    if (!authHeader.startsWith('Bearer ')) {
      throw new UnauthorizedException('Authorization token missing');
    }
    const token = authHeader.slice(7).trim();
    const secret = this.config.get<string>('JWT_ACCESS_SECRET') || 'ab_telecom_default_access_secret';
    try {
      const payload = jwt.verify(token, secret) as JwtUser;
      req.user = payload;
      return true;
    } catch {
      throw new UnauthorizedException('সেশনের মেয়াদ শেষ হয়েছে, আবার লগইন করুন');
    }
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
