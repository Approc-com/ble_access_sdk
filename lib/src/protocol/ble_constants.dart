import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';

/// Must stay in sync with `arduino/hid-reader/hid-reader.ino`.
abstract final class BleProtocol {
  static const deviceAdvertisedName = 'APPROC-Solutions-CardProxy';
  static const activationHmacKey = 'approc-ble-getway-activate-key';
  static const defaultGatewayNameHints = ['APPROC', 'Solutions', 'CardProxy'];

  static final serviceUuid = Uuid.parse(
    '12345678-1234-5678-1234-56789abcdef0',
  );
  static final characteristicUuid = Uuid.parse(
    '12345678-1234-5678-1234-56789abcdef1',
  );
  static final identityCharacteristicUuid = Uuid.parse(
    '12345678-1234-5678-1234-56789abcdef2',
  );

  static const gatewayPulseCooldown = Duration(milliseconds: 900);
  static const gatewayScanStale = Duration(seconds: 6);
  static const gatewayStaleConfirmTicks = 2;
  static const gatewayChipDebounce = Duration(milliseconds: 900);
  static const gatewayBusyHintDuration = Duration(seconds: 4);
  static const connectTimeout = Duration(seconds: 8);
  static const reconnectSettleDelay = Duration(milliseconds: 600);
  static const gattSettleDelay = Duration(milliseconds: 300);
  static const gatewayPostSessionGrace = Duration(seconds: 4);
}
