import 'ble/ble_log.dart';
import 'ble/gateway_client.dart';
import 'config/ble_access_config.dart';
import 'session/access_session.dart';

class BleAccessSdk {
  BleAccessSdk._();

  static BleAccessConfig? _config;
  static GatewayClient? _client;

  static BleAccessConfig get config {
    final c = _config;
    if (c == null) throw StateError('Call BleAccessSdk.initialize() first');
    return c;
  }

  static GatewayClient get client {
    final c = _client;
    if (c == null) throw StateError('Call BleAccessSdk.initialize() first');
    return c;
  }

  static AccessSession get session => AccessSession.instance;

  static bool get isInitialized => _config != null;

  static Future<void> initialize(BleAccessConfig config) async {
    _config = config;
    BleLog.tag = config.logTag;
    BleLog.onLog = config.onLog;
    _client?.dispose();
    _client = GatewayClient(config: config);
    if (config.autoStart) await _client!.start();
  }

  static Future<void> dispose() async {
    _client?.dispose();
    _client = null;
    _config = null;
  }
}
