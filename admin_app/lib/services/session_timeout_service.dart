import 'dart:async';
import 'package:flutter/material.dart';

/// Step 5 & 8: Enforces 2-hour admin session inactivity timeout.
class SessionTimeoutService {
  static const Duration adminTimeout = Duration(hours: 2);
  Timer? _timer;
  VoidCallback? _onTimeout;

  void start(VoidCallback onTimeout) {
    _onTimeout = onTimeout;
    reset();
  }

  void reset() {
    _timer?.cancel();
    _timer = Timer(adminTimeout, () {
      _onTimeout?.call();
    });
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }
}
