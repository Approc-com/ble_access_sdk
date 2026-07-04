import 'package:ble_access_sdk/ble_access_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('GatewayIdentity fromJson', () {
    final id = GatewayIdentity.fromJson({
      'uuid': 'f47ac10b-58cc-4372-a567-0e02b2c3d479',
      'activated': true,
    });
    expect(id.uuid, 'f47ac10b-58cc-4372-a567-0e02b2c3d479');
    expect(id.activated, isTrue);
  });

  test('GatewayIdentity toJson roundtrip', () {
    const id = GatewayIdentity(uuid: 'abc', activated: false);
    final back = GatewayIdentity.fromJson(id.toJson());
    expect(back.uuid, 'abc');
    expect(back.activated, isFalse);
  });
}
