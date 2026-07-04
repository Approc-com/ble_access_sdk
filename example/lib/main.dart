import 'package:ble_access_sdk/ble_access_sdk.dart';
import 'package:ble_access_example/config.dart';
import 'package:ble_access_example/gateway_setup_sheet.dart';
import 'package:flutter/material.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ExampleConfig.load();

  await BleAccessSdk.initialize(
    BleAccessConfig(
      activationKey: ExampleConfig.activationKey,
      accessSecret: ExampleConfig.accessSecret,
      logTag: 'BLE-EXAMPLE',
      onLog: debugPrint,
      labels: const BleAccessLabels(
        gatewayName: 'APPROC Gateway',
        actionLabel: 'Open door',
      ),
    ),
  );

  // Replace with your login API → AccessCredential
  BleAccessSdk.session.setCredential(
    AccessCredential.fromFacilityCard(
      displayName: ExampleConfig.demoUser,
      facility: ExampleConfig.demoFacility,
      card: ExampleConfig.demoCard,
    ),
  );

  runApp(const ExampleApp());
}

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BLE Access Example',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF00897B)),
        useMaterial3: true,
      ),
      home: const ExampleHome(),
    );
  }
}

class ExampleHome extends StatelessWidget {
  const ExampleHome({super.key});

  void _openGatewaySetup(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const GatewaySetupSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BleAccessScreen(
      title: 'BLE Access',
      labels: BleAccessSdk.config.labels,
      header: const _ExampleHeader(),
      appBarActions: [
        IconButton(
          tooltip: 'Gateway setup',
          onPressed: () => _openGatewaySetup(context),
          icon: const Icon(Icons.router_outlined),
        ),
      ],
    );
  }
}

class _ExampleHeader extends StatelessWidget {
  const _ExampleHeader();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Theme.of(context).colorScheme.primary,
            Theme.of(context).colorScheme.primary.withValues(alpha: 0.85),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ble_access_sdk example',
            style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700),
          ),
          SizedBox(height: 4),
          Text(
            'Drop-in UI + gateway activation demo',
            style: TextStyle(color: Colors.white70, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
