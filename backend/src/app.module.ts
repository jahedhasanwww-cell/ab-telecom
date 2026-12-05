import { Module, MiddlewareConsumer, NestModule } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { APP_GUARD } from '@nestjs/core';
import { ThrottlerModule, ThrottlerGuard } from '@nestjs/throttler';
import { LoggerModule } from 'nestjs-pino';
import { DatabaseModule } from './common/database.module';
import { AuthModule } from './auth/auth.module';
import { LedgerModule } from './ledger/ledger.module';
import { AdminModule } from './admin/admin.module';
import { NotificationsModule } from './notifications/notifications.module';
import { HealthModule } from './health/health.module';
import { CorrelationIdMiddleware } from './common/correlation-id.middleware';

@Module({
  imports: [
    ConfigModule.forRoot({ isGlobal: true }),
    DatabaseModule,
    // Step 8: Rate Limiting — 100 requests per 15 minutes (900,000 ms) per IP
    ThrottlerModule.forRoot([
      {
        ttl: 900_000,
        limit: 100,
      },
    ]),
    // Step 13: Structured Logging with Pino + Correlation ID
    LoggerModule.forRoot({
      pinoHttp: {
        customProps: (req: any) => ({
          correlationId: req.correlationId,
        }),
        redact: ['req.headers.authorization', 'req.body.password'],
      },
    }),
    AuthModule,
    LedgerModule,
    AdminModule,
    NotificationsModule,
    HealthModule,
  ],
  providers: [
    {
      provide: APP_GUARD,
      useClass: ThrottlerGuard,
    },
  ],
})
export class AppModule implements NestModule {
  configure(consumer: MiddlewareConsumer) {
    consumer.apply(CorrelationIdMiddleware).forRoutes('*');
  }
}
