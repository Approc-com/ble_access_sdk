import 'ble_access_labels.dart';
import '../protocol/ble_constants.dart';

class BleAccessConfig {
  const BleAccessConfig({
    this.accessSecret = '',
    this.activationKey = BleProtocol.activationHmacKey,
    this.labels = const BleAccessLabels(),
    this.gatewayNameHints = BleProtocol.defaultGatewayNameHints,
    this.logTag = 'BLE-ACCESS',
    this.onLog,
    this.autoStart = true,
  });

  /// Door crypto secret — set after [GatewayClient.activateGateway]. Empty until activated.
  final String accessSecret;

  /// Fleet activation key — must match ESP32 `ACTIVATION_HMAC_KEY` ([BleProtocol.activationHmacKey]).
  final String activationKey;
  final BleAccessLabels labels;
  final List<String> gatewayNameHints;
  final String logTag;
  final void Function(String message)? onLog;
  final bool autoStart;
}
