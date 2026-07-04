import 'dart:convert';

import 'package:ble_access_sdk/ble_access_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('encode produces encg: prefix with 44-byte wire', () {
    const secret = 'test-secret-key-for-sdk-unit-tests';
    final wire = EncryptedPayload.encode(33690656, secret: secret);
    expect(wire.startsWith(EncryptedPayload.prefix), isTrue);
    final raw = base64Decode(wire.substring(EncryptedPayload.prefix.length));
    expect(raw.length, 44);
  });

  test('each encode uses unique nonce', () {
    const secret = 'test-secret-key-for-sdk-unit-tests';
    final a = EncryptedPayload.encode(33690656, secret: secret);
    final b = EncryptedPayload.encode(33690656, secret: secret);
    expect(a, isNot(equals(b)));
  });
}
