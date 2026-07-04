import 'package:ble_access_sdk/ble_access_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('decode known card capture from reader', () {
    const capturedRaw = 33690656;
    final decoded = Wiegand26.decode(capturedRaw);
    expect(decoded.facility, 1);
    expect(decoded.card, 2576);
    expect(decoded.hid, 68112);
  });

  test('build matches Arduino (facility 1, card 2576)', () {
    expect(Wiegand26.build(1, 2576), 33690656);
    expect(Wiegand26.fromFields('1', '2576')?.raw, 33690656);
  });
}
