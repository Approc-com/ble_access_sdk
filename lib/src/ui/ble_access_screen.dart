import 'package:flutter/material.dart';

import '../ble/gateway_client.dart';
import '../ble_access_sdk.dart';
import '../config/ble_access_labels.dart';
import '../session/access_session.dart';
import 'gateway_chip.dart';
import 'status_banner.dart';

/// Drop-in access screen — host app supplies credential via [AccessSession].
class BleAccessScreen extends StatefulWidget {
  const BleAccessScreen({
    super.key,
    this.title,
    this.labels,
    this.header,
    this.client,
    this.session,
    this.appBarActions,
  });

  final String? title;
  final BleAccessLabels? labels;
  final Widget? header;
  final GatewayClient? client;
  final AccessSession? session;
  final List<Widget>? appBarActions;

  @override
  State<BleAccessScreen> createState() => _BleAccessScreenState();
}

class _BleAccessScreenState extends State<BleAccessScreen>
    with WidgetsBindingObserver {
  GatewayClient get _client => widget.client ?? BleAccessSdk.client;
  AccessSession get _session => widget.session ?? BleAccessSdk.session;
  BleAccessLabels get _labels => widget.labels ?? BleAccessSdk.config.labels;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _client.addListener(_onClientChanged);
    _session.addListener(_onClientChanged);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _client.removeListener(_onClientChanged);
    _session.removeListener(_onClientChanged);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_client.isBusy) {
      _client.startScan();
    }
  }

  void _onClientChanged() {
    if (mounted) setState(() {});
  }

  bool get _hasCredential => _session.hasCredential;

  bool get _isReady =>
      _hasCredential &&
      _client.gatewayReady &&
      _client.gatewayActivated &&
      !_client.isBusy;

  StatusTone get _tone {
    if (_client.isBusy || _client.gatewayLikelyBusy) return StatusTone.busy;
    if (_client.gatewayNeedsSetup) return StatusTone.warning;
    if (_isReady) return StatusTone.success;
    if (!_hasCredential) return StatusTone.warning;
    if (_client.probingGatewaySetup) return StatusTone.info;
    return StatusTone.info;
  }

  IconData get _icon {
    if (_client.isBusy) return Icons.sync_rounded;
    if (_client.gatewayLikelyBusy) return Icons.hourglass_top_rounded;
    if (_client.gatewayNeedsSetup) return Icons.settings_suggest_outlined;
    if (_isReady) return Icons.check_circle_outline_rounded;
    if (!_hasCredential) return Icons.login_rounded;
    if (!_client.gatewayReady) return Icons.bluetooth_searching_rounded;
    return Icons.info_outline_rounded;
  }

  String get _statusMessage {
    if (!_hasCredential) return 'Sign in to load your access credential.';
    if (_client.isBusy) return _client.statusMessage;
    return _client.statusMessage;
  }

  Future<void> _trigger() async {
    final raw = GatewayClient.resolveRaw(_session.credential!.raw);
    if (raw == null) return;
    await _client.triggerAccess(raw);
  }

  @override
  Widget build(BuildContext context) {
    final credential = _session.credential;
    final labels = _labels;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title ?? 'Access'),
        actions: widget.appBarActions,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.header != null) ...[widget.header!, const SizedBox(height: 20)],
              StatusBanner(message: _statusMessage, tone: _tone, icon: _icon),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: GatewayChip(
                  presence: _client.presence,
                  labels: labels,
                  onRefresh: _client.isBusy ? null : _client.refreshGateway,
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 26,
                        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                        child: Text(
                          credential?.displayName.isNotEmpty == true
                              ? credential!.displayName[0].toUpperCase()
                              : '?',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Signed in',
                              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                                    color: Theme.of(context).colorScheme.outline,
                                  ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              credential?.displayName ?? 'Waiting for login',
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (credential?.subtitle != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                credential!.subtitle!,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _isReady ? _trigger : null,
                icon: _client.isBusy
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.sensors_rounded, size: 26),
                label: Text(
                  _client.isBusy ? labels.actionBusyLabel : labels.actionLabel,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _client.isBusy
                    ? 'Hold steady near the reader…'
                    : _client.gatewayLikelyBusy
                        ? 'Another device is at the reader — try again when free.'
                        : _client.gatewayNeedsSetup
                            ? 'Complete gateway setup (Activate) before opening the door.'
                        : _isReady
                            ? 'Secure BLE access — one tap, automatic disconnect.'
                            : 'Bluetooth links your phone to the ${labels.gatewayName}.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.outline,
                      height: 1.4,
                    ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
