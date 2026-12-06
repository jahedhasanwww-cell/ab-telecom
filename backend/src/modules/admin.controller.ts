import { Body, Controller, Delete, Get, Param, Patch, Post, Query, Req, UseGuards, BadRequestException } from '@nestjs/common';
import * as bcrypt from 'bcryptjs';
import { DatabaseService } from '../common/database.service';
import { LedgerService } from '../common/ledger.service';
import { NotificationService } from '../common/notification.service';
import { AdminRoleGuard, JwtAuthGuard } from '../common/auth.guard';

@Controller('admin')
@UseGuards(JwtAuthGuard, AdminRoleGuard)
export class AdminController {
  constructor(
    private readonly db: DatabaseService,
    private readonly ledger: LedgerService,
    private readonly notifier: NotificationService,
  ) {}

  private async logAudit(actorId: string, action: string, targetType: string, targetId: string, details: any = {}) {
    await this.db.query(
      `INSERT INTO audit_logs (actor_user_id, action, target_type, target_id, details_json)
       VALUES ($1,$2,$3,$4,$5::jsonb)`,
      [actorId, action, targetType, targetId, JSON.stringify(details)],
    );
  }

  private async requireAdminPin(adminId: string, pin?: string) {
    if (!pin) throw new BadRequestException('অ্যাডমিন PIN কোড দিন');
    const res = await this.db.query(`SELECT pin_hash FROM users WHERE id = $1`, [adminId]);
    const ok = await bcrypt.compare(String(pin).trim(), res.rows[0]?.pin_hash || '');
    if (!ok) throw new BadRequestException('ভুল অ্যাডমিন PIN কোড!');
  }

  // Zero-Miss Live Polling Endpoint (Layer 1)
  @Get('alerts/pending-summary')
  async pendingSummary() {
    const [ordCnt, addCnt, latestOrd, latestAdd] = await Promise.all([
      this.db.query(`SELECT COUNT(*)::int AS cnt FROM service_orders WHERE status = 'PENDING'`),
      this.db.query(`SELECT COUNT(*)::int AS cnt FROM add_balance_requests WHERE status = 'PENDING'`),
      this.db.query(
        `SELECT id, order_type, provider, target_phone, amount_minor, created_at
         FROM service_orders WHERE status = 'PENDING' ORDER BY created_at DESC LIMIT 1`,
      ),
      this.db.query(
        `SELECT id, 'ADD_BALANCE' AS order_type, gateway AS provider, sender_number AS target_phone, amount_minor, created_at
         FROM add_balance_requests WHERE status = 'PENDING' ORDER BY created_at DESC LIMIT 1`,
      ),
    ]);
    const candidates = [...latestOrd.rows, ...latestAdd.rows].sort(
      (a, b) => new Date(b.created_at).getTime() - new Date(a.created_at).getTime(),
    );
    const latest = candidates[0] || null;
    const totalPending = Number(ordCnt.rows[0].cnt) + Number(addCnt.rows[0].cnt);
    return {
      totalPending,
      pendingOrders: Number(ordCnt.rows[0].cnt),
      pendingAddBalance: Number(addCnt.rows[0].cnt),
      latestId: latest?.id || '',
      latestSummary: latest
        ? `${latest.order_type} (${latest.provider}) • ${latest.target_phone} • ৳${(Number(latest.amount_minor) / 100).toFixed(0)}`
        : '',
      serverTime: new Date().toISOString(),
    };
  }

  // Layer 2: Register Admin FCM Device Token
  @Post('device-token')
  async registerFcmToken(@Req() req: any, @Body() body: any) {
    const deviceId = String(body.deviceId || 'admin-console').trim();
    const fcmToken = String(body.fcmToken || '').trim();
    await this.db.query(
      `INSERT INTO user_devices (user_id, device_id, device_name, fcm_token, last_seen_at)
       VALUES ($1, $2, 'AB Telecom Admin', $3, NOW())
       ON CONFLICT (user_id, device_id) DO UPDATE SET fcm_token = $3, last_seen_at = NOW()`,
      [req.user.sub, deviceId, fcmToken],
    );
    return { success: true };
  }

  // Layer 3: Test Telegram Bot Alert directly from Admin App
  @Post('notifications/test-telegram')
  async testTelegram(@Body() body: any) {
    const botToken = String(body.telegramBotToken || '').trim();
    const chatId = String(body.telegramChatId || '').trim();
    if (!botToken || !chatId) throw new BadRequestException('Bot Token এবং Chat ID দুটিই দিন');
    const result = await this.notifier.testTelegramAlert(botToken, chatId);
    if (!result.ok) throw new BadRequestException(`টেলিগ্রাম এরর: ${result.error || 'Failed'}`);
    return { success: true, message: 'টেস্ট মেসেজ আপনার টেলিগ্রামে পাঠানো হয়েছে!' };
  }

  // Update Admin's Own Login Credentials (Phone, Password, PIN)
  @Patch('profile/credentials')
  async updateOwnCredentials(@Req() req: any, @Body() body: any) {
    await this.requireAdminPin(req.user.sub, body.currentPin);
    const updates: string[] = [];
    const params: any[] = [];
    if (body.newPhone && String(body.newPhone).trim().length >= 10) {
      params.push(String(body.newPhone).trim());
      updates.push(`phone = $${params.length}`);
    }
    if (body.newPassword && String(body.newPassword).length >= 6) {
      params.push(await bcrypt.hash(String(body.newPassword), 10));
      updates.push(`password_hash = $${params.length}`);
    }
    if (body.newPin && String(body.newPin).trim().length >= 4) {
      params.push(await bcrypt.hash(String(body.newPin).trim(), 10));
      updates.push(`pin_hash = $${params.length}`);
    }
    if (updates.length === 0) throw new BadRequestException('পরিবর্তন করার জন্য নতুন ফোন, পাসওয়ার্ড বা PIN দিন');
    params.push(req.user.sub);
    await this.db.query(`UPDATE users SET ${updates.join(', ')} WHERE id = $${params.length}`, params);
    await this.logAudit(req.user.sub, 'ADMIN_UPDATE_CREDENTIALS', 'ADMIN', req.user.sub);
    return { success: true, message: 'অ্যাডমিন লগইন তথ্য সফলভাবে আপডেট হয়েছে!' };
  }

  @Get('dashboard')
  async dashboard() {
    const [todayRec, todayOrd, pendingOrd, pendingAdd, usersCnt, ledgerChk] = await Promise.all([
      this.db.query(`SELECT COALESCE(SUM(amount_minor),0)::bigint AS total FROM add_balance_requests WHERE status = 'COMPLETE' AND created_at::date = CURRENT_DATE`),
      this.db.query(`SELECT COUNT(*)::int AS cnt, COALESCE(SUM(amount_minor),0)::bigint AS total FROM service_orders WHERE created_at::date = CURRENT_DATE`),
      this.db.query(`SELECT COUNT(*)::int AS cnt FROM service_orders WHERE status = 'PENDING'`),
      this.db.query(`SELECT COUNT(*)::int AS cnt FROM add_balance_requests WHERE status = 'PENDING'`),
      this.db.query(`SELECT COUNT(*)::int AS cnt FROM users WHERE role = 'USER'`),
      this.db.query(`SELECT
        COALESCE(SUM(CASE WHEN direction='DEBIT' THEN amount_minor ELSE 0 END),0)::bigint AS debits,
        COALESCE(SUM(CASE WHEN direction='CREDIT' THEN amount_minor ELSE 0 END),0)::bigint AS credits
        FROM ledger_entries`),
    ]);

    const debits = Number(ledgerChk.rows[0].debits);
    const credits = Number(ledgerChk.rows[0].credits);
    return {
      todayReceiveMinor: Number(todayRec.rows[0].total),
      todayOrdersCount: Number(todayOrd.rows[0].cnt),
      todayOrdersMinor: Number(todayOrd.rows[0].total),
      pendingCount: Number(pendingOrd.rows[0].cnt) + Number(pendingAdd.rows[0].cnt),
      pendingOrdersCount: Number(pendingOrd.rows[0].cnt),
      pendingAddBalanceCount: Number(pendingAdd.rows[0].cnt),
      totalUsers: Number(usersCnt.rows[0].cnt),
      ledgerBalanced: debits === credits,
      ledgerDebitTotal: debits,
      ledgerCreditTotal: credits,
    };
  }

  // 1. Service Control
  @Get('services')
  async getServices() {
    const res = await this.db.query(`SELECT * FROM app_services ORDER BY sort_order ASC`);
    return { services: res.rows };
  }

  @Patch('services/:code')
  async updateService(@Req() req: any, @Param('code') code: string, @Body() body: any) {
    await this.db.query(
      `UPDATE app_services
       SET title = COALESCE($1, title),
           icon_key = COALESCE($2, icon_key),
           is_active = COALESCE($3, is_active),
           config_json = COALESCE($4::jsonb, config_json)
       WHERE code = $5`,
      [body.title ?? null, body.iconKey ?? null, typeof body.isActive === 'boolean' ? body.isActive : null, body.config ? JSON.stringify(body.config) : null, code],
    );
    await this.logAudit(req.user.sub, 'UPDATE_SERVICE', 'SERVICE', code, body);
    return { success: true };
  }

  // 2. Offer Manager
  @Get('operators')
  async getOperators() {
    const res = await this.db.query(`SELECT * FROM operators ORDER BY sort_order ASC, name ASC`);
    return { operators: res.rows };
  }

  @Post('operators')
  async createOperator(@Req() req: any, @Body() body: any) {
    const code = String(body.code || body.name || '').toUpperCase().replace(/[^A-Z0-9_]/g, '').slice(0, 20) || `OP_${Date.now()}`;
    const ins = await this.db.query(
      `INSERT INTO operators (code, name, logo_url, brand_color, is_active, sort_order)
       VALUES ($1,$2,$3,$4,$5,$6) RETURNING *`,
      [code, String(body.name || 'New Operator'), String(body.logoUrl || ''), String(body.brandColor || '#1565C0'), body.isActive !== false, Number(body.sortOrder || 10)],
    );
    await this.logAudit(req.user.sub, 'CREATE_OPERATOR', 'OPERATOR', ins.rows[0].id, body);
    return { operator: ins.rows[0] };
  }

  @Patch('operators/:id')
  async updateOperator(@Req() req: any, @Param('id') id: string, @Body() body: any) {
    await this.db.query(
      `UPDATE operators
       SET name = COALESCE($1, name),
           logo_url = COALESCE($2, logo_url),
           brand_color = COALESCE($3, brand_color),
           is_active = COALESCE($4, is_active)
       WHERE id = $5`,
      [body.name ?? null, body.logoUrl ?? null, body.brandColor ?? null, typeof body.isActive === 'boolean' ? body.isActive : null, id],
    );
    await this.logAudit(req.user.sub, 'UPDATE_OPERATOR', 'OPERATOR', id, body);
    return { success: true };
  }

  @Delete('operators/:id')
  async deleteOperator(@Req() req: any, @Param('id') id: string) {
    await this.db.query(`DELETE FROM operators WHERE id = $1`, [id]);
    await this.logAudit(req.user.sub, 'DELETE_OPERATOR', 'OPERATOR', id);
    return { success: true };
  }

  @Get('offers')
  async getAllOffers(@Query('operatorId') operatorId?: string) {
    const res = operatorId
      ? await this.db.query(
          `SELECT f.*, o.name AS operator_name FROM offers f JOIN operators o ON o.id = f.operator_id WHERE f.operator_id = $1 ORDER BY f.created_at DESC`,
          [operatorId],
        )
      : await this.db.query(
          `SELECT f.*, o.name AS operator_name FROM offers f JOIN operators o ON o.id = f.operator_id ORDER BY f.created_at DESC`,
        );
    return { offers: res.rows };
  }

  @Post('offers')
  async createOffer(@Req() req: any, @Body() body: any) {
    const priceMinor = Math.round(Number(body.priceMinor || 0));
    const discountMinor = Math.round(Number(body.discountMinor || 0));
    const sellPriceMinor = Math.max(100, priceMinor - discountMinor);
    const ins = await this.db.query(
      `INSERT INTO offers (operator_id, offer_type, name, price_minor, discount_minor, sell_price_minor, coin_reward, validity_days, image_url, description, expires_at, is_top, is_active, extra_commission_json)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14::jsonb) RETURNING *`,
      [
        body.operatorId,
        String(body.offerType || 'Internet'),
        String(body.name || ''),
        priceMinor,
        discountMinor,
        sellPriceMinor,
        Math.round(Number(body.coinReward || 0)),
        Math.round(Number(body.validityDays || 30)),
        String(body.imageUrl || ''),
        String(body.description || ''),
        body.expiresAt ? new Date(body.expiresAt) : null,
        Boolean(body.isTop),
        body.isActive !== false,
        JSON.stringify({
          PREMIUM: Math.round(Number(body.premiumExtraMinor || 0)),
          PRO: Math.round(Number(body.proExtraMinor || 0)),
        }),
      ],
    );
    await this.logAudit(req.user.sub, 'CREATE_OFFER', 'OFFER', ins.rows[0].id, body);
    return { offer: ins.rows[0] };
  }

  @Patch('offers/:id')
  async updateOffer(@Req() req: any, @Param('id') id: string, @Body() body: any) {
    const priceMinor = body.priceMinor != null ? Math.round(Number(body.priceMinor)) : null;
    const discountMinor = body.discountMinor != null ? Math.round(Number(body.discountMinor)) : null;
    const sellPriceMinor = priceMinor != null && discountMinor != null ? Math.max(100, priceMinor - discountMinor) : null;
    await this.db.query(
      `UPDATE offers SET
         offer_type = COALESCE($1, offer_type),
         name = COALESCE($2, name),
         price_minor = COALESCE($3, price_minor),
         discount_minor = COALESCE($4, discount_minor),
         sell_price_minor = COALESCE($5, sell_price_minor),
         coin_reward = COALESCE($6, coin_reward),
         validity_days = COALESCE($7, validity_days),
         is_top = COALESCE($8, is_top),
         is_active = COALESCE($9, is_active)
       WHERE id = $10`,
      [body.offerType ?? null, body.name ?? null, priceMinor, discountMinor, sellPriceMinor, body.coinReward ?? null, body.validityDays ?? null, typeof body.isTop === 'boolean' ? body.isTop : null, typeof body.isActive === 'boolean' ? body.isActive : null, id],
    );
    await this.logAudit(req.user.sub, 'UPDATE_OFFER', 'OFFER', id, body);
    return { success: true };
  }

  @Delete('offers/:id')
  async deleteOffer(@Req() req: any, @Param('id') id: string) {
    await this.db.query(`DELETE FROM offers WHERE id = $1`, [id]);
    await this.logAudit(req.user.sub, 'DELETE_OFFER', 'OFFER', id);
    return { success: true };
  }

  // 3. My Shop Manager
  @Get('shop/products')
  async adminShopProducts() {
    const res = await this.db.query(`SELECT * FROM shop_products ORDER BY created_at DESC`);
    return { products: res.rows };
  }

  @Post('shop/products')
  async createProduct(@Req() req: any, @Body() body: any) {
    const ins = await this.db.query(
      `INSERT INTO shop_products (name, description, price_minor, image_url, stock, is_active)
       VALUES ($1,$2,$3,$4,$5,$6) RETURNING *`,
      [String(body.name || ''), String(body.description || ''), Math.round(Number(body.priceMinor || 0)), String(body.imageUrl || ''), Math.round(Number(body.stock || 10)), body.isActive !== false],
    );
    await this.logAudit(req.user.sub, 'CREATE_PRODUCT', 'SHOP_PRODUCT', ins.rows[0].id, body);
    return { product: ins.rows[0] };
  }

  @Patch('shop/products/:id')
  async updateProduct(@Req() req: any, @Param('id') id: string, @Body() body: any) {
    await this.db.query(
      `UPDATE shop_products SET
         name = COALESCE($1, name),
         description = COALESCE($2, description),
         price_minor = COALESCE($3, price_minor),
         image_url = COALESCE($4, image_url),
         stock = COALESCE($5, stock),
         is_active = COALESCE($6, is_active)
       WHERE id = $7`,
      [body.name ?? null, body.description ?? null, body.priceMinor != null ? Math.round(Number(body.priceMinor)) : null, body.imageUrl ?? null, body.stock != null ? Math.round(Number(body.stock)) : null, typeof body.isActive === 'boolean' ? body.isActive : null, id],
    );
    await this.logAudit(req.user.sub, 'UPDATE_PRODUCT', 'SHOP_PRODUCT', id, body);
    return { success: true };
  }

  @Delete('shop/products/:id')
  async deleteProduct(@Req() req: any, @Param('id') id: string) {
    await this.db.query(`DELETE FROM shop_products WHERE id = $1`, [id]);
    await this.logAudit(req.user.sub, 'DELETE_PRODUCT', 'SHOP_PRODUCT', id);
    return { success: true };
  }

  // 4. Orders & History
  @Get('orders')
  async listOrders(@Query('status') status?: string, @Query('type') type?: string) {
    const conds: string[] = ['1=1'];
    const params: any[] = [];
    if (status && status !== 'ALL') {
      params.push(status);
      conds.push(`o.status = $${params.length}`);
    }
    if (type && type !== 'ALL') {
      params.push(type);
      conds.push(`o.order_type = $${params.length}`);
    }
    const res = await this.db.query(
      `SELECT o.*, u.full_name AS user_name, u.phone AS user_phone
       FROM service_orders o JOIN users u ON u.id = o.user_id
       WHERE ${conds.join(' AND ')}
       ORDER BY o.created_at DESC LIMIT 150`,
      params,
    );
    return { orders: res.rows };
  }

  @Post('orders/:id/approve')
  async approveOrder(@Req() req: any, @Param('id') id: string, @Body() body: any) {
    const trnxNote = String(body.trnxNote || 'Completed by Admin').trim();
    await this.db.withTransaction(async (client) => {
      const oRes = await client.query(`SELECT * FROM service_orders WHERE id = $1 FOR UPDATE`, [id]);
      if (oRes.rowCount === 0) throw new BadRequestException('Order not found');
      const order = oRes.rows[0];
      if (order.status !== 'PENDING') throw new BadRequestException('Order already processed');

      if (order.order_type === 'WITHDRAWAL') {
        if (order.provider === 'Main Balance') {
          const wallet = await this.ledger.getOrCreateUserWallet(client, order.user_id);
          const sysClearing = await this.ledger.getSystemAccountId(client, 'SYS_CASH_CLEARING');
          await this.ledger.postDoubleEntry(client, {
            debitAccountId: sysClearing,
            creditAccountId: wallet.id,
            amountMinor: Number(order.amount_minor),
            txType: 'COMMISSION_WITHDRAW',
            description: 'Commission coin withdrawal to Main Balance',
          });
        }
      } else if (Number(order.cost_minor) > 0) {
        const escrowId = await this.ledger.getSystemAccountId(client, 'SYS_ESCROW');
        const revId = await this.ledger.getSystemAccountId(client, 'SYS_REVENUE');
        await this.ledger.postDoubleEntry(client, {
          debitAccountId: escrowId,
          creditAccountId: revId,
          amountMinor: Number(order.cost_minor),
          txType: `${order.order_type}_SETTLE`,
          description: `Settled order ${order.id}`,
        });
      }

      if (Number(order.coin_reward) > 0) {
        await client.query(`UPDATE users SET coin_balance = coin_balance + $1 WHERE id = $2`, [Number(order.coin_reward), order.user_id]);
      }

      await client.query(
        `UPDATE service_orders SET status = 'COMPLETE', trnx_note = $1, updated_at = NOW() WHERE id = $2`,
        [trnxNote, id],
      );
    });
    await this.logAudit(req.user.sub, 'APPROVE_ORDER', 'ORDER', id, { trnxNote });
    return { success: true };
  }

  @Post('orders/:id/cancel')
  async cancelOrder(@Req() req: any, @Param('id') id: string, @Body() body: any) {
    const reason = String(body.reason || 'Cancelled by Admin').trim();
    await this.db.withTransaction(async (client) => {
      const oRes = await client.query(`SELECT * FROM service_orders WHERE id = $1 FOR UPDATE`, [id]);
      if (oRes.rowCount === 0) throw new BadRequestException('Order not found');
      const order = oRes.rows[0];
      if (order.status !== 'PENDING') throw new BadRequestException('Order already processed');

      if (order.order_type === 'WITHDRAWAL') {
        const coins = Math.round(Number(order.amount_minor) / 100);
        await client.query(`UPDATE users SET coin_balance = coin_balance + $1 WHERE id = $2`, [coins, order.user_id]);
      } else if (Number(order.cost_minor) > 0) {
        const escrowId = await this.ledger.getSystemAccountId(client, 'SYS_ESCROW');
        const wallet = await this.ledger.getOrCreateUserWallet(client, order.user_id);
        await this.ledger.postDoubleEntry(client, {
          debitAccountId: escrowId,
          creditAccountId: wallet.id,
          amountMinor: Number(order.cost_minor),
          txType: `${order.order_type}_REFUND`,
          description: `Refund cancelled order ${order.id}: ${reason}`,
        });
      }

      await client.query(
        `UPDATE service_orders SET status = 'CANCEL', trnx_note = $1, updated_at = NOW() WHERE id = $2`,
        [reason, id],
      );
    });
    await this.logAudit(req.user.sub, 'CANCEL_ORDER', 'ORDER', id, { reason });
    return { success: true };
  }

  // 5. Balance & Gateway (PIN protected for sensitive financial credit actions)
  @Get('add-balance-requests')
  async listAddBalance(@Query('status') status?: string) {
    const res = status && status !== 'ALL'
      ? await this.db.query(
          `SELECT r.*, u.full_name AS user_name, u.phone AS user_phone
           FROM add_balance_requests r JOIN users u ON u.id = r.user_id
           WHERE r.status = $1 ORDER BY r.created_at DESC LIMIT 100`,
          [status],
        )
      : await this.db.query(
          `SELECT r.*, u.full_name AS user_name, u.phone AS user_phone
           FROM add_balance_requests r JOIN users u ON u.id = r.user_id
           ORDER BY r.created_at DESC LIMIT 100`,
        );
    return { requests: res.rows };
  }

  @Post('add-balance-requests/:id/approve')
  async approveAddBalance(@Req() req: any, @Param('id') id: string, @Body() body: any) {
    await this.requireAdminPin(req.user.sub, body.pin);
    const note = String(body.note || 'Approved by Admin').trim();
    await this.db.withTransaction(async (client) => {
      const rRes = await client.query(`SELECT * FROM add_balance_requests WHERE id = $1 FOR UPDATE`, [id]);
      if (rRes.rowCount === 0) throw new BadRequestException('Request not found');
      const r = rRes.rows[0];
      if (r.status !== 'PENDING') throw new BadRequestException('Already processed');

      const sysClearing = await this.ledger.getSystemAccountId(client, 'SYS_CASH_CLEARING');
      const wallet = await this.ledger.getOrCreateUserWallet(client, r.user_id);
      await this.ledger.postDoubleEntry(client, {
        debitAccountId: sysClearing,
        creditAccountId: wallet.id,
        amountMinor: Number(r.amount_minor),
        txType: 'ADD_BALANCE',
        description: `${r.gateway} TrxID: ${r.trx_id}`,
      });
      await client.query(`UPDATE add_balance_requests SET status = 'COMPLETE', admin_note = $1, updated_at = NOW() WHERE id = $2`, [note, id]);
    });
    await this.logAudit(req.user.sub, 'APPROVE_ADD_BALANCE', 'ADD_BALANCE', id, { note });
    return { success: true };
  }

  @Post('add-balance-requests/:id/cancel')
  async cancelAddBalance(@Req() req: any, @Param('id') id: string, @Body() body: any) {
    const note = String(body.reason || 'Invalid TrxID').trim();
    await this.db.query(`UPDATE add_balance_requests SET status = 'CANCEL', admin_note = $1, updated_at = NOW() WHERE id = $2 AND status = 'PENDING'`, [note, id]);
    await this.logAudit(req.user.sub, 'CANCEL_ADD_BALANCE', 'ADD_BALANCE', id, { note });
    return { success: true };
  }

  @Post('balance/send')
  async adminSendBalance(@Req() req: any, @Body() body: any) {
    await this.requireAdminPin(req.user.sub, body.pin);
    const phone = String(body.targetPhone || '').trim();
    const amountMinor = Math.round(Number(body.amountMinor || 0));
    const note = String(body.note || 'Admin Deposit').trim();
    if (!phone || amountMinor <= 0) throw new BadRequestException('সঠিক নম্বর এবং পরিমাণ দিন');

    const uRes = await this.db.query(`SELECT id, full_name FROM users WHERE phone = $1 LIMIT 1`, [phone]);
    if (uRes.rowCount === 0) throw new BadRequestException('এই নম্বরে কোনো ইউজার পাওয়া যায়নি');
    const targetUser = uRes.rows[0];

    await this.db.withTransaction(async (client) => {
      const sysClearing = await this.ledger.getSystemAccountId(client, 'SYS_CASH_CLEARING');
      const wallet = await this.ledger.getOrCreateUserWallet(client, targetUser.id);
      const txId = await this.ledger.postDoubleEntry(client, {
        debitAccountId: sysClearing,
        creditAccountId: wallet.id,
        amountMinor,
        txType: 'ADMIN_SEND',
        description: note,
      });
      await client.query(
        `INSERT INTO service_orders (user_id, order_type, provider, target_phone, amount_minor, cost_minor, status, trnx_note, ledger_tx_id)
         VALUES ($1, 'ADMIN_RECEIVE', 'Admin', $2, $3, 0, 'COMPLETE', $4, $5)`,
        [targetUser.id, phone, amountMinor, note, txId],
      );
    });
    await this.logAudit(req.user.sub, 'ADMIN_SEND_BALANCE', 'USER', targetUser.id, { phone, amountMinor, note });
    return { success: true, message: `${targetUser.full_name}-কে ব্যালেন্স পাঠানো হয়েছে!` };
  }

  // 6. Membership Levels
  @Get('memberships')
  async getMemberships() {
    const res = await this.db.query(`SELECT * FROM membership_plans ORDER BY price_minor ASC`);
    return { memberships: res.rows };
  }

  @Patch('memberships/:code')
  async updateMembership(@Req() req: any, @Param('code') code: string, @Body() body: any) {
    await this.db.query(
      `UPDATE membership_plans SET
         price_minor = COALESCE($1, price_minor),
         recharge_commission_pct = COALESCE($2, recharge_commission_pct),
         mbanking_charge_pct = COALESCE($3, mbanking_charge_pct),
         offer_extra_discount_minor = COALESCE($4, offer_extra_discount_minor)
       WHERE code = $5`,
      [body.priceMinor ?? null, body.rechargeCommissionPct ?? null, body.mbankingChargePct ?? null, body.offerExtraDiscountMinor ?? null, code.toUpperCase()],
    );
    await this.logAudit(req.user.sub, 'UPDATE_MEMBERSHIP', 'MEMBERSHIP', code, body);
    return { success: true };
  }

  // 7. Notice & Settings
  @Get('notices')
  async adminNotices() {
    const res = await this.db.query(`SELECT * FROM notices ORDER BY sort_order ASC, created_at DESC`);
    return { notices: res.rows };
  }

  @Post('notices')
  async createNotice(@Req() req: any, @Body() body: any) {
    const ins = await this.db.query(
      `INSERT INTO notices (title, body, is_active, sort_order) VALUES ($1,$2,$3,$4) RETURNING *`,
      [String(body.title || 'Notice'), String(body.body || ''), body.isActive !== false, Number(body.sortOrder || 0)],
    );
    await this.logAudit(req.user.sub, 'CREATE_NOTICE', 'NOTICE', ins.rows[0].id);
    return { notice: ins.rows[0] };
  }

  @Delete('notices/:id')
  async deleteNotice(@Req() req: any, @Param('id') id: string) {
    await this.db.query(`DELETE FROM notices WHERE id = $1`, [id]);
    await this.logAudit(req.user.sub, 'DELETE_NOTICE', 'NOTICE', id);
    return { success: true };
  }

  @Get('settings')
  async getSettings() {
    const res = await this.db.query(`SELECT setting_key, value_json FROM app_settings`);
    const out: Record<string, any> = {};
    for (const r of res.rows) out[r.setting_key] = r.value_json;
    return out;
  }

  @Patch('settings/:key')
  async updateSetting(@Req() req: any, @Param('key') key: string, @Body() body: any) {
    await this.db.query(
      `INSERT INTO app_settings (setting_key, value_json, updated_at) VALUES ($1, $2::jsonb, NOW())
       ON CONFLICT (setting_key) DO UPDATE SET value_json = $2::jsonb, updated_at = NOW()`,
      [key, JSON.stringify(body)],
    );
    await this.logAudit(req.user.sub, 'UPDATE_SETTING', 'SETTING', key, body);
    return { success: true };
  }

  // 8. Users, Devices & Audit Logs
  @Get('users')
  async listUsers() {
    const res = await this.db.query(
      `SELECT u.id, u.full_name, u.phone, u.email, u.role, u.membership_level, u.coin_balance,
              u.device_lock, u.two_step, u.failed_attempts, u.locked_until, u.is_active, u.created_at,
              COALESCE(a.balance_minor, 0)::bigint AS balance_minor
       FROM users u LEFT JOIN accounts a ON a.user_id = u.id AND a.account_type = 'WALLET'
       ORDER BY u.created_at DESC LIMIT 200`,
    );
    return { users: res.rows };
  }

  @Post('users')
  async createUserByAdmin(@Req() req: any, @Body() body: any) {
    const fullName = String(body.fullName || '').trim();
    const phone = String(body.phone || '').trim();
    const password = String(body.password || 'User@123456');
    const pin = String(body.pin || '1234');
    const level = ['PREMIUM', 'PRO'].includes(String(body.membershipLevel || '').toUpperCase())
      ? String(body.membershipLevel).toUpperCase()
      : 'PREMIUM';
    if (!fullName || phone.length < 10) throw new BadRequestException('সঠিক নাম ও মোবাইল নম্বর দিন');

    const pwHash = await bcrypt.hash(password, 10);
    const pinHash = await bcrypt.hash(pin, 10);
    const created = await this.db.withTransaction(async (client) => {
      const ins = await client.query(
        `INSERT INTO users (full_name, email, phone, password_hash, pin_hash, role, membership_level)
         VALUES ($1, $2, $3, $4, $5, 'USER', $6) RETURNING id, full_name, phone, membership_level`,
        [fullName, `${phone}@abtelecom.app`, phone, pwHash, pinHash, level],
      );
      await this.ledger.getOrCreateUserWallet(client, ins.rows[0].id);
      return ins.rows[0];
    });
    await this.logAudit(req.user.sub, 'ADMIN_CREATE_USER', 'USER', created.id, { phone, level });
    return { user: created };
  }

  @Patch('users/:id')
  async updateUserByAdmin(@Req() req: any, @Param('id') id: string, @Body() body: any) {
    if (body.unlock) {
      await this.db.query(`UPDATE users SET failed_attempts = 0, locked_until = NULL WHERE id = $1`, [id]);
    }
    if (body.resetDeviceLock) {
      await this.db.query(`UPDATE users SET device_lock = FALSE, bound_device_id = NULL WHERE id = $1`, [id]);
    }
    await this.db.query(
      `UPDATE users SET
         membership_level = COALESCE($1, membership_level),
         is_active = COALESCE($2, is_active)
       WHERE id = $3`,
      [body.membershipLevel ?? null, typeof body.isActive === 'boolean' ? body.isActive : null, id],
    );
    await this.logAudit(req.user.sub, 'ADMIN_UPDATE_USER', 'USER', id, body);
    return { success: true };
  }

  @Get('devices')
  async allDevices() {
    const res = await this.db.query(
      `SELECT d.*, u.full_name, u.phone, u.device_lock
       FROM user_devices d JOIN users u ON u.id = d.user_id
       ORDER BY d.last_seen_at DESC LIMIT 100`,
    );
    return { devices: res.rows };
  }

  @Get('audit-logs')
  async auditLogs() {
    const res = await this.db.query(
      `SELECT a.*, u.full_name AS actor_name, u.phone AS actor_phone
       FROM audit_logs a LEFT JOIN users u ON u.id = a.actor_user_id
       ORDER BY a.created_at DESC LIMIT 120`,
    );
    return { logs: res.rows };
  }
}
