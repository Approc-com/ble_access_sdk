import 'dart:async';

import 'package:ble_access_sdk/ble_access_sdk.dart';
import 'package:ble_access_example/config.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await ExampleConfig.load();
  await BleAccessSdk.initialize(
    BleAccessConfig(
      activationKey: ExampleConfig.activationKey,
      accessSecret: ExampleConfig.accessSecret,
      autoStart: false,
      labels: const BleAccessLabels(actionLabel: 'Open door'),
    ),
  );
  BleAccessSdk.session.setCredential(
    AccessCredential.fromFacilityCard(
      displayName: ExampleConfig.demoUser,
      facility: ExampleConfig.demoFacility,
      card: ExampleConfig.demoCard,
    ),
  );
  await testMain();
}
