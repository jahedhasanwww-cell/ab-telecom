import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { DatabaseService } from './common/database.service';
import { LedgerService } from './common/ledger.service';
import { NotificationService } from './common/notification.service';
import { JwtAuthGuard, AdminRoleGuard } from './common/auth.guard';
import { HealthController } from './modules/health.controller';
import { AuthController } from './modules/auth.controller';
import { UserController } from './modules/user.controller';
import { AdminController } from './modules/admin.controller';

@Module({
  imports: [ConfigModule.forRoot({ isGlobal: true })],
  controllers: [HealthController, AuthController, UserController, AdminController],
  providers: [DatabaseService, LedgerService, NotificationService, JwtAuthGuard, AdminRoleGuard],
})
export class AppModule {}
