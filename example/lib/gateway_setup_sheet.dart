import 'package:ble_access_sdk/ble_access_sdk.dart';
import 'package:ble_access_example/config.dart';
import 'package:flutter/material.dart';

class GatewaySetupSheet extends StatefulWidget {
  const GatewaySetupSheet({super.key});

  @override
  State<GatewaySetupSheet> createState() => _GatewaySetupSheetState();
}

class _GatewaySetupSheetState extends State<GatewaySetupSheet> {
  final _client = BleAccessSdk.client;
  GatewayIdentity? _identity;
  String? _message;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _identity = _client.gatewayIdentity;
  }

  Future<void> _readSerial() async {
    setState(() {
      _busy = true;
      _message = 'Reading gateway serial…';
    });
    final id = await _client.readGatewaySerial();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _identity = id;
      _message = id == null ? 'Gateway not found' : 'Serial read OK';
    });
  }

  Future<void> _activate() async {
    final secret = ExampleConfig.accessSecret;
    if (secret.length < 8) {
      setState(() => _message = 'Set BLE_ACCESS_SECRET in .env (8+ chars)');
      return;
    }

    setState(() {
      _busy = true;
      _message = 'Activating gateway…';
    });

    final result = await _client.activateGateway(accessSecret: secret);
    if (!mounted) return;

    setState(() {
      _busy = false;
      _identity = result.identity ?? _client.gatewayIdentity ?? _identity;
      _message = switch (result.type) {
        ActivationResultType.activated =>
          'Gateway activated — close this sheet and tap Open door.',
        ActivationResultType.alreadyActivated =>
          'Already activated — you are done with setup.\n\n'
          '1. Close this sheet\n'
          '2. Confirm .env BLE_ACCESS_SECRET matches the secret used at first activation\n'
          '3. Tap Open door on the main screen\n\n'
          'Wrong secret? Erase ESP32 flash (Tools → Erase Flash) and activate again with a new secret.',
        ActivationResultType.secretInvalid => result.message,
        ActivationResultType.notFound => 'Gateway not found — move closer',
        ActivationResultType.connectionFailed => 'Connection failed',
        ActivationResultType.permissionDenied => result.message,
        ActivationResultType.failed => result.message.contains('Bluetooth busy')
            ? '${result.message}\n\nTip: close this sheet, wait 5 s, open again, tap Activate only (skip Read).'
            : result.message,
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final id = _identity;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Gateway setup', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(
            'Run once per ${BleProtocol.deviceAdvertisedName}. '
            'Secret must match BLE_ACCESS_SECRET in .env.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          if (id != null) ...[
            _InfoRow(label: 'UUID', value: id.uuid),
            _InfoRow(label: 'Activated', value: id.activated ? 'yes' : 'no'),
            if (id.activated) ...[
              const SizedBox(height: 8),
              Text(
                'Setup complete — close and use Open door on the home screen.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                    ),
              ),
            ],
            const SizedBox(height: 12),
          ],
          if (_message != null)
            Text(_message!, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _busy ? null : _readSerial,
            icon: const Icon(Icons.badge_outlined),
            label: const Text('Read gateway serial'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _busy ? null : _activate,
            icon: const Icon(Icons.key_outlined),
            label: const Text('Activate gateway'),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(label, style: Theme.of(context).textTheme.labelMedium),
          ),
          Expanded(
            child: Text(value, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
          ),
        ],
      ),
    );
  }
}
