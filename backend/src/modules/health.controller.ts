import { Controller, Get } from '@nestjs/common';
import { DatabaseService } from '../common/database.service';

@Controller('health')
export class HealthController {
  constructor(private readonly db: DatabaseService) {}

  @Get()
  async health() {
    const ok = await this.db.checkHealth().catch(() => false);
    return { status: ok ? 'OK' : 'DEGRADED', database: ok ? 'UP' : 'DOWN', service: 'AB Telecom API v3' };
  }

  @Get('readiness')
  async readiness() {
    const ok = await this.db.checkHealth().catch(() => false);
    return { status: ok ? 'READY' : 'NOT_READY', database: ok ? 'UP' : 'DOWN', version: '3.0.0', timestamp: new Date().toISOString() };
  }
}
