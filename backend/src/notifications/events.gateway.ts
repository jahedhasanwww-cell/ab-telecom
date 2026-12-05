import { WebSocketGateway, WebSocketServer } from '@nestjs/websockets';
import { Server } from 'socket.io';

@WebSocketGateway({ cors: { origin: '*' } })
export class EventsGateway {
  @WebSocketServer()
  server: Server;

  emitNewPendingRequest(payload: Record<string, any>) {
    this.server.emit('admin:new_request', payload);
  }

  emitUserTransactionUpdate(userId: string, payload: Record<string, any>) {
    this.server.emit(`user:${userId}:tx_update`, payload);
  }
}
