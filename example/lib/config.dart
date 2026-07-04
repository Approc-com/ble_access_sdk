import 'package:ble_access_sdk/ble_access_sdk.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

abstract final class ExampleConfig {
  static Future<void> load() async {
    await dotenv.load(fileName: '.env');
  }

  static String get accessSecret => dotenv.env['BLE_ACCESS_SECRET'] ?? '';
  static String get activationKey =>
      dotenv.env['ACTIVATION_KEY'] ?? BleProtocol.activationHmacKey;

  static String get demoUser => dotenv.env['DEMO_USER'] ?? 'Demo User';
  static int get demoFacility => int.tryParse(dotenv.env['DEMO_FACILITY'] ?? '') ?? 1;
  static int get demoCard => int.tryParse(dotenv.env['DEMO_CARD'] ?? '') ?? 2576;
}
