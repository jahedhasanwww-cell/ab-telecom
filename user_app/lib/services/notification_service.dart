import 'package:socket_io_client/socket_io_client.dart' as io;
import 'api_service.dart';

class NotificationService {
  io.Socket? _socket;

  void connectRealtime({
    required String userId,
    required void Function(Map<String, dynamic> data) onTxUpdate,
  }) {
    final socketUrl = ApiService.baseUrl.replaceAll('/api/v1', '');
    _socket?.dispose();
    _socket = io.io(
      socketUrl,
      io.OptionBuilder().setTransports(['websocket']).enableAutoConnect().build(),
    );

    _socket?.on('user:$userId:tx_update', (data) {
      if (data is Map) {
        onTxUpdate(Map<String, dynamic>.from(data));
      }
    });
  }

  void disconnect() {
    _socket?.dispose();
    _socket = null;
  }
}
