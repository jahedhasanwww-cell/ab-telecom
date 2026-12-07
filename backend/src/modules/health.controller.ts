import { Controller, Get } from '@nestjs/common';
import { DatabaseService } from '../common/database.service';

@Controller('health')
export class HealthController {
  constructor(private readonly db: DatabaseService) {}

  @Get()
  async health() {
    const ok = await this.db.checkHealth().catch(() => false);
    const dbInfo = this.db.getDbProviderInfo();
    return { status: ok ? 'OK' : 'DEGRADED', database: ok ? 'UP' : 'DOWN', dbProvider: dbInfo.provider, isPermanentDb: dbInfo.isPermanent, service: 'AB Telecom API v5' };
  }

  @Get('readiness')
  async readiness() {
    const ok = await this.db.checkHealth().catch(() => false);
    const dbInfo = this.db.getDbProviderInfo();
    return { status: ok ? 'READY' : 'NOT_READY', database: ok ? 'UP' : 'DOWN', dbProvider: dbInfo.provider, isPermanentDb: dbInfo.isPermanent, version: '5.0.0', timestamp: new Date().toISOString() };
  }
}
