import { Controller, Get, ServiceUnavailableException } from '@nestjs/common';
import { SkipThrottle } from '@nestjs/throttler';
import { DatabaseService } from '../common/database.service';

@SkipThrottle()
@Controller('health')
export class HealthController {
  constructor(private readonly db: DatabaseService) {}

  @Get('liveness')
  liveness() {
    return {
      status: 'UP',
      timestamp: new Date().toISOString(),
      uptimeSeconds: Math.floor(process.uptime()),
    };
  }

  @Get('readiness')
  async readiness() {
    try {
      const dbOk = await this.db.checkHealth();
      if (!dbOk) throw new Error('DB check failed');
      return {
        status: 'READY',
        database: 'UP',
        timestamp: new Date().toISOString(),
      };
    } catch {
      throw new ServiceUnavailableException({
        status: 'NOT_READY',
        database: 'DOWN',
      });
    }
  }
}
