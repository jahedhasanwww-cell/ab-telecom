import { NestFactory } from '@nestjs/core';
import helmet from 'helmet';
import * as express from 'express';
import { AppModule } from './app.module';

function createRateLimiter(windowMs: number, maxHits: number, message: string) {
  const buckets = new Map<string, { count: number; resetAt: number }>();
  setInterval(() => {
    const now = Date.now();
    for (const [k, v] of buckets.entries()) {
      if (v.resetAt <= now) buckets.delete(k);
    }
  }, 60000);

  return (req: any, res: any, next: any) => {
    const ip = String(req.headers['x-forwarded-for'] || req.ip || 'unknown').split(',')[0].trim();
    const now = Date.now();
    const cur = buckets.get(ip);
    if (!cur || cur.resetAt <= now) {
      buckets.set(ip, { count: 1, resetAt: now + windowMs });
      return next();
    }
    cur.count += 1;
    if (cur.count > maxHits) {
      return res.status(429).json({ statusCode: 429, message });
    }
    return next();
  };
}

async function bootstrap() {
  const app = await NestFactory.create(AppModule);
  app.use(helmet());

  // Large JSON limit ONLY for receipt/logo/product images & backup restore; strict 1MB everywhere else!
  const largeJson = express.json({ limit: '12mb' });
  const smallJson = express.json({ limit: '1mb' });
  app.use((req: any, res: any, next: any) => {
    const u = String(req.url || '');
    if (
      u.includes('/admin/orders/') ||
      u.includes('/admin/shop/products') ||
      u.includes('/admin/operators') ||
      u.includes('/admin/settings/') ||
      u.includes('/admin/backup/restore')
    ) {
      return largeJson(req, res, next);
    }
    return smallJson(req, res, next);
  });
  app.use(express.urlencoded({ limit: '1mb', extended: true }));

  // Sliding-window Rate Limiters (Brute-force & DDoS protection)
  const authLimiter = createRateLimiter(60000, 12, 'অতিরিক্ত চেষ্টা করা হয়েছে! ১ মিনিট পর আবার চেষ্টা করুন।');
  const apiLimiter = createRateLimiter(60000, 120, 'অনুগ্রহ করে একটু ধীরে চেষ্টা করুন (Rate limit exceeded)।');
  app.use('/api/v1/auth/login', authLimiter);
  app.use('/api/v1/auth/register', authLimiter);
  app.use('/api/v1/auth/verify-pin', authLimiter);
  app.use('/api/v1/auth/forgot-pin', authLimiter);
  app.use('/api/v1', apiLimiter);

  app.enableCors({ origin: true, credentials: true });
  app.setGlobalPrefix('api/v1');
  const port = process.env.PORT || 3000;
  await app.listen(port, '0.0.0.0');
  console.log(`AB Telecom API v7 Security-Hardened listening on port ${port}`);
}
bootstrap();
