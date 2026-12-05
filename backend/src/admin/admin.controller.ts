import { Controller, Get, Post, Param, Query, Body, Req, UseGuards } from '@nestjs/common';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { RolesGuard, Roles } from '../common/guards/roles.guard';
import { AdminService } from './admin.service';

@UseGuards(JwtAuthGuard, RolesGuard)
@Roles('APPROVER', 'SUPER_ADMIN')
@Controller('admin')
export class AdminController {
  constructor(private readonly adminService: AdminService) {}

  @Get('dashboard')
  getDashboard() {
    return this.adminService.getDashboardStats();
  }

  @Get('users')
  getUsers() {
    return this.adminService.getUsers();
  }

  @Post('users/:id/toggle-status')
  @Roles('SUPER_ADMIN')
  toggleUserStatus(@Param('id') id: string, @Req() req: any) {
    return this.adminService.toggleUserActive(id, req.user, req.ip, req.correlationId);
  }

  @Post('users/:id/unlock')
  unlockUser(@Param('id') id: string, @Req() req: any) {
    return this.adminService.unlockUser(id, req.user, req.ip, req.correlationId);
  }

  @Get('requests')
  getRequests(@Query('status') status?: string) {
    return this.adminService.getRequests(status);
  }

  @Post('requests/:id/approve')
  approve(@Param('id') id: string, @Req() req: any) {
    return this.adminService.approveRequest(id, req.user, req.ip, req.correlationId);
  }

  @Post('requests/:id/reject')
  reject(@Param('id') id: string, @Body('reason') reason: string, @Req() req: any) {
    return this.adminService.rejectRequest(id, reason, req.user, req.ip, req.correlationId);
  }

  @Get('audit-logs')
  getAuditLogs() {
    return this.adminService.getAuditLogs();
  }
}
