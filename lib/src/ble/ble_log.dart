import 'package:flutter/foundation.dart';

abstract final class BleLog {
  static String tag = 'BLE-ACCESS';
  static void Function(String message)? onLog;

  static void i(String message) {
    final line = '[$tag] $message';
    debugPrint(line);
    onLog?.call(line);
  }

  static void e(String message, [Object? error, StackTrace? stack]) {
    final line = '[$tag] ERROR: $message${error != null ? ' — $error' : ''}';
    debugPrint(line);
    onLog?.call(line);
    if (stack != null) debugPrint('[$tag] $stack');
  }
}
