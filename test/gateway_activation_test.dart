import 'dart:convert';

import 'package:ble_access_sdk/ble_access_sdk.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const uuid = 'f47ac10b-58cc-4372-a567-0e02b2c3d479';
  const secret = 'test-gateway-secret-12';
  const key = BleProtocol.activationHmacKey;

  test('encode starts with act:', () {
    final wire = GatewayActivation.encode(
      uuid: uuid,
      secret: secret,
      activationKey: key,
    );
    expect(wire.startsWith(GatewayActivation.prefix), isTrue);
  });

  test('encode hmac matches canonical', () {
    final wire = GatewayActivation.encode(
      uuid: uuid,
      secret: secret,
      activationKey: key,
    );
    final json = utf8.decode(base64Decode(wire.substring(GatewayActivation.prefix.length)));
    final map = jsonDecode(json) as Map<String, dynamic>;
    final exp = map['e'] as int;
    final canonical = '$uuid|$secret|$exp';
    final expected = Hmac(sha256, utf8.encode(key)).convert(utf8.encode(canonical)).toString();
    expect(map['h'], expected);
    expect(map['u'], uuid);
    expect(map['s'], secret);
  });

  test('act wire exceeds default ATT size — needs MTU before BLE write', () {
    final wire = GatewayActivation.encode(
      uuid: uuid,
      secret: secret,
      activationKey: key,
    );
    expect(wire.length, greaterThan(23));
  });
}
