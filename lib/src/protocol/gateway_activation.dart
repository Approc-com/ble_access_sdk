import 'dart:convert';

import 'package:crypto/crypto.dart';

/// One-time BLE activation: `act:<base64(json)>`.
/// HMAC key: [BleProtocol.activationHmacKey] (ESP32 `ACTIVATION_HMAC_KEY`).
abstract final class GatewayActivation {
  static const prefix = 'act:';

  static String encode({
    required String uuid,
    required String secret,
    required String activationKey,
    Duration ttl = const Duration(minutes: 5),
  }) {
    if (secret.length < 8) {
      throw ArgumentError('secret must be at least 8 characters');
    }
    final exp = DateTime.now().add(ttl).millisecondsSinceEpoch ~/ 1000;
    final canonical = '$uuid|$secret|$exp';
    final h = Hmac(sha256, utf8.encode(activationKey))
        .convert(utf8.encode(canonical))
        .toString();
    final json = jsonEncode({'u': uuid, 's': secret, 'e': exp, 'h': h});
    return '$prefix${base64Encode(utf8.encode(json))}';
  }
}
