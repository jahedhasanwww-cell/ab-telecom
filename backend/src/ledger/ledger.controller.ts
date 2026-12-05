import { Controller, Get, Post, Body, Req, UseGuards } from '@nestjs/common';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { LedgerService } from './ledger.service';
import { CreateTransferRequestDto, SandboxTopupDto } from './dto/create-request.dto';

@UseGuards(JwtAuthGuard)
@Controller('wallet')
export class LedgerController {
  constructor(private readonly ledgerService: LedgerService) {}

  @Get('balance')
  getBalance(@Req() req: any) {
    return this.ledgerService.getUserWalletBalance(req.user.userId);
  }

  @Post('requests')
  createRequest(@Body() dto: CreateTransferRequestDto, @Req() req: any) {
    return this.ledgerService.createTransferRequest(
      req.user.userId,
      dto,
      req.ip,
      req.correlationId,
    );
  }

  @Post('topup-sandbox')
  topupSandbox(@Body() dto: SandboxTopupDto, @Req() req: any) {
    return this.ledgerService.topupSandbox(
      req.user.userId,
      dto,
      req.ip,
      req.correlationId,
    );
  }

  @Get('history')
  getHistory(@Req() req: any) {
    return this.ledgerService.getUserHistory(req.user.userId);
  }
}
