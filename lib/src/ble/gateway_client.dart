import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/ble_access_config.dart';
import '../models/access_result.dart';
import '../models/activation_result.dart';
import '../models/gateway_identity.dart';
import '../models/gateway_presence.dart';
import '../protocol/ble_constants.dart';
import '../protocol/encrypted_payload.dart';
import '../protocol/gateway_activation.dart';
import '../protocol/wiegand26.dart';
import 'ble_log.dart';
import 'ble_permissions.dart';

class GatewayClient extends ChangeNotifier {
  GatewayClient({required BleAccessConfig config, FlutterReactiveBle? ble})
      : _config = config,
        _bleOverride = ble;

  static const _prefGatewayId = 'ble_access_last_gateway_id';
  static const _prefGatewayUuid = 'ble_access_gateway_uuid';
  static const _prefGatewayActivated = 'ble_access_gateway_activated';

  final BleAccessConfig _config;
  final FlutterReactiveBle? _bleOverride;
  FlutterReactiveBle? _ble;
  FlutterReactiveBle get _radio => _bleOverride ?? (_ble ??= FlutterReactiveBle());

  final List<DiscoveredDevice> devices = [];
  final gatewayEvents = StreamController<Map<String, dynamic>>.broadcast();

  StreamSubscription<DiscoveredDevice>? _backgroundScanSub;
  StreamSubscription<ConnectionStateUpdate>? _connectionSubscription;
  StreamSubscription<List<int>>? _notifySubscription;

  DiscoveredDevice? _cachedGateway;
  String? _lastGatewayId;
  GatewayIdentity? _gatewayIdentity;
  bool isBusy = false;
  bool gatewayReady = false;
  GatewayPresence presence = GatewayPresence.searching;
  String statusMessage = 'Preparing…';

  DateTime? _gatewayLastSeen;
  DateTime? _gatewayLostAt;
  int _gatewayStaleStreak = 0;
  DateTime? _lastDisconnectAt;
  Timer? _gatewayStaleTimer;
  Timer? _chipDebounce;
  DateTime? _lastAccessAttempt;
  Completer<bool>? _accessDoneCompleter;
  bool _expectingDisconnect = false;
  bool _started = false;
  bool _probingIdentity = false;
  String? _probedGatewayId;

  /// True when the connected gateway has completed BLE activation.
  bool get gatewayActivated => _gatewayIdentity?.activated == true;

  /// Gateway in range but not activated — user must run setup first.
  bool get gatewayNeedsSetup =>
      gatewayReady && !gatewayActivated && !_probingIdentity;

  bool get probingGatewaySetup => _probingIdentity;

  bool get gatewayLikelyBusy {
    if (gatewayReady || isBusy) return false;
    final lost = _gatewayLostAt;
    if (lost == null) return false;
    return DateTime.now().difference(lost) < BleProtocol.gatewayBusyHintDuration;
  }

  /// Last UUID read from the connected gateway (identity char).
  GatewayIdentity? get gatewayIdentity => _gatewayIdentity;

  /// Device serial — same as [gatewayIdentity]?.uuid.
  String? get gatewaySerial => _gatewayIdentity?.uuid;

  /// Connect (if needed), read gateway UUID from BLE, optionally disconnect.
  Future<GatewayIdentity?> readGatewaySerial({
    DiscoveredDevice? device,
    bool disconnectAfter = true,
  }) async {
    if (isBusy) {
      BleLog.i('readGatewaySerial skipped — client busy');
      return _gatewayIdentity;
    }

    final permissions = await ensureBlePermissions();
    if (!permissions.granted) {
      BleLog.e('readGatewaySerial permissions', permissions.message);
      return null;
    }

    isBusy = true;
    notifyListeners();
    try {
      await _stopBackgroundScan();
      await _awaitReconnectSettle();
      final target = device ?? _cachedGateway ?? await _resolveGateway();
      if (target == null) {
        BleLog.i('readGatewaySerial: gateway not found');
        return null;
      }

      var connected = await _connectToGateway(target);
      if (!connected) {
        await Future<void>.delayed(BleProtocol.reconnectSettleDelay);
        connected = await _connectToGateway(target);
      }
      if (!connected) {
        BleLog.i('readGatewaySerial: connect failed');
        return null;
      }

      final identity = await _readGatewayIdentity(target.id);
      if (identity != null && identity.uuid.isNotEmpty) {
        await _cacheIdentity(identity);
        BleLog.i('gateway serial uuid=${identity.uuid} activated=${identity.activated}');
        notifyListeners();
      }
      return identity;
    } catch (e, st) {
      BleLog.e('readGatewaySerial', e, st);
      return null;
    } finally {
      if (disconnectAfter) await _gracefulDisconnect();
      isBusy = false;
      _refreshPresence();
      _updateStatus();
      await startScan();
    }
  }

  /// Connect, read UUID, send signed `act:` payload (once per device).
  Future<ActivationResult> activateGateway({
    required String accessSecret,
    DiscoveredDevice? device,
  }) async {
    if (accessSecret.length < 8) {
      return const ActivationResult(
        type: ActivationResultType.secretInvalid,
        message: 'accessSecret must be at least 8 characters',
      );
    }
    if (_config.activationKey.isEmpty) {
      return const ActivationResult(
        type: ActivationResultType.failed,
        message: 'activationKey missing in BleAccessConfig',
      );
    }
    if (isBusy) {
      return const ActivationResult(
        type: ActivationResultType.failed,
        message: 'Gateway client busy',
      );
    }

    final permissions = await ensureBlePermissions();
    if (!permissions.granted) {
      return ActivationResult(
        type: ActivationResultType.permissionDenied,
        message: permissions.message ?? 'Bluetooth permissions required',
      );
    }

    isBusy = true;
    notifyListeners();
    try {
      await _stopBackgroundScan();
      await _awaitReconnectSettle();
      final target = device ?? _cachedGateway ?? await _resolveGateway();
      if (target == null) {
        return const ActivationResult(
          type: ActivationResultType.notFound,
          message: 'Gateway not found',
        );
      }

      var connected = await _connectToGateway(target);
      if (!connected) {
        await Future<void>.delayed(BleProtocol.reconnectSettleDelay);
        connected = await _connectToGateway(target);
      }
      if (!connected) {
        return const ActivationResult(
          type: ActivationResultType.connectionFailed,
          message: 'Could not connect to gateway',
        );
      }

      await _requestMtu(target.id);

      final identity = await _readGatewayIdentity(target.id);
      if (identity == null || identity.uuid.isEmpty) {
        return const ActivationResult(
          type: ActivationResultType.failed,
          message: 'Could not read gateway UUID',
        );
      }

      if (identity.activated) {
        await _cacheIdentity(identity);
        BleLog.i('activateGateway: already activated uuid=${identity.uuid}');
        return ActivationResult(
          type: ActivationResultType.alreadyActivated,
          message:
              'Gateway already activated — confirm accessSecret matches this unit (UUID ${identity.uuid})',
          identity: identity,
        );
      }

      final wire = GatewayActivation.encode(
        uuid: identity.uuid,
        secret: accessSecret,
        activationKey: _config.activationKey,
      );
      BleLog.i('activateGateway uuid=${identity.uuid} wire=${wire.length}B');

      await _writeCharacteristic(
        _characteristicFor(target.id),
        utf8.encode(wire),
      );

      await Future<void>.delayed(const Duration(milliseconds: 400));
      final after = await _readGatewayIdentity(target.id);
      if (after?.activated == true) {
        await _cacheIdentity(after!);
        BleLog.i('activateGateway OK');
        return ActivationResult(
          type: ActivationResultType.activated,
          message: 'Gateway activated',
          identity: after,
        );
      }

      return ActivationResult(
        type: ActivationResultType.failed,
        message: 'Activation rejected — check ACTIVATION_KEY matches firmware',
        identity: identity,
      );
    } catch (e, st) {
      BleLog.e('activateGateway', e, st);
      final msg = _isGattResourceError(e)
          ? 'Bluetooth busy — wait 5 s, then tap Activate again'
          : 'Activation error: $e';
      return ActivationResult(
        type: ActivationResultType.failed,
        message: msg,
      );
    } finally {
      await _gracefulDisconnect();
      isBusy = false;
      _refreshPresence();
      _updateStatus();
      await startScan();
    }
  }

  GatewayPresence get _targetPresence {
    if (isBusy) return GatewayPresence.connecting;
    if (gatewayReady) return GatewayPresence.online;
    if (gatewayLikelyBusy) return GatewayPresence.inUse;
    return GatewayPresence.searching;
  }

  Future<void> start() async {
    if (_started) return;
    _started = true;
    final prefs = await SharedPreferences.getInstance();
    _lastGatewayId = prefs.getString(_prefGatewayId);
    await _loadCachedIdentity(prefs);
    _startGatewayStaleWatch();
    await startScan();
    _updateStatus();
  }

  Future<void> startScan() async {
    final permissions = await ensureBlePermissions();
    if (!permissions.granted) {
      BleLog.e('permissions denied', permissions.message);
      statusMessage = permissions.message ?? 'Allow Bluetooth + Location';
      notifyListeners();
      return;
    }

    BleLog.i('background scan started');
    await _backgroundScanSub?.cancel();
    _backgroundScanSub = _radio
        .scanForDevices(
          withServices: const [],
          scanMode: gatewayReady ? ScanMode.lowLatency : ScanMode.balanced,
        )
        .listen(
          _onDiscoveredDevice,
          onError: (e) => BleLog.e('background scan', e),
        );
    _updateStatus();
  }

  Future<void> refreshGateway() async {
    if (isBusy) return;
    BleLog.i('manual gateway refresh');
    _chipDebounce?.cancel();
    _gatewayLostAt = null;
    _gatewayStaleStreak = 0;
    presence = GatewayPresence.searching;
    notifyListeners();
    _updateStatus();
    await _backgroundScanSub?.cancel();
    await startScan();
  }

  Future<AccessResult> triggerAccess(int rawInt) async {
    if (isBusy) {
      return const AccessResult(type: AccessResultType.error, message: 'Busy');
    }
    if (_inAccessCooldown) {
      return const AccessResult(
        type: AccessResultType.cooldown,
        message: 'Please wait a few seconds before trying again',
      );
    }

    BleLog.i('triggerAccess raw=$rawInt gatewayReady=$gatewayReady');
    isBusy = true;
    _refreshPresence();
    notifyListeners();

    try {
      final permissions = await ensureBlePermissions();
      if (!permissions.granted) {
        final msg = permissions.message ?? 'Permissions required';
        statusMessage = msg;
        notifyListeners();
        return AccessResult(
          type: AccessResultType.permissionDenied,
          message: msg,
        );
      }

      await _stopBackgroundScan();
      statusMessage = 'Connecting to ${_config.labels.gatewayName}…';
      notifyListeners();

      final sinceDisconnect = _lastDisconnectAt;
      if (sinceDisconnect != null) {
        final wait = BleProtocol.reconnectSettleDelay -
            DateTime.now().difference(sinceDisconnect);
        if (wait > Duration.zero) {
          BleLog.i('reconnect settle ${wait.inMilliseconds}ms');
          await Future<void>.delayed(wait);
        }
      }

      final device = await _resolveGateway();
      if (device == null) {
        final msg =
            '${_config.labels.gatewayName} not found — check power and Bluetooth';
        statusMessage = msg;
        notifyListeners();
        return AccessResult(type: AccessResultType.notFound, message: msg);
      }

      var connected = await _connectToGateway(device);
      if (!connected) {
        statusMessage = 'Retrying connection…';
        notifyListeners();
        await Future<void>.delayed(BleProtocol.reconnectSettleDelay);
        connected = await _connectToGateway(device);
      }
      if (!connected) {
        _cachedGateway = null;
        const msg = 'Connection failed — move closer and try again';
        statusMessage = msg;
        notifyListeners();
        return AccessResult(type: AccessResultType.connectionFailed, message: msg);
      }

      await _prepareGatewaySession(device.id);
      statusMessage = 'Sending access request…';
      notifyListeners();
      _accessDoneCompleter = Completer<bool>();

      if (_config.accessSecret.isEmpty) {
        statusMessage = 'Gateway not activated — run activateGateway first';
        notifyListeners();
        return const AccessResult(
          type: AccessResultType.error,
          message: 'Set accessSecret and run activateGateway first',
        );
      }

      if (_gatewayIdentity?.activated == false) {
        const msg = 'Gateway not activated — tap Gateway setup → Activate gateway';
        statusMessage = msg;
        notifyListeners();
        return const AccessResult(type: AccessResultType.error, message: msg);
      }

      final wire = EncryptedPayload.encode(
        rawInt,
        secret: _config.accessSecret,
      );
      BleLog.i('BLE write raw=$rawInt bytes=${wire.length}');

      await _writeCharacteristic(_characteristicFor(device.id), utf8.encode(wire));
      BleLog.i('BLE write OK');

      var success = false;
      try {
        success = await _accessDoneCompleter!.future.timeout(
          const Duration(milliseconds: 800),
        );
        BleLog.i('gateway notify received (ok=$success)');
      } on TimeoutException {
        BleLog.i('notify timeout — write may still have worked');
        statusMessage = 'Request sent — awaiting panel response';
        notifyListeners();
        return const AccessResult(
          type: AccessResultType.success,
          message: 'Request sent',
        );
      }

      if (success) {
        _markAccessCooldown();
        _gatewayLastSeen = DateTime.now();
        statusMessage = 'Access request sent successfully';
        notifyListeners();
        return const AccessResult(
          type: AccessResultType.success,
          message: 'Access request sent successfully',
        );
      }

      final busy = _lastSentMode == 'cd' || _lastSentMode == 'cooldown';
      final msg = busy
          ? 'Gateway busy — try again in a moment'
          : 'Access denied — check phone time and gateway secret.';
      statusMessage = msg;
      notifyListeners();
      return AccessResult(
        type: busy ? AccessResultType.gatewayBusy : AccessResultType.denied,
        message: msg,
      );
    } catch (e, st) {
      if (!_isBenignBleError(e)) {
        BleLog.e('triggerAccess', e, st);
        statusMessage = 'Error: $e';
        notifyListeners();
        return AccessResult(type: AccessResultType.error, message: 'Error: $e');
      }
      BleLog.i('triggerAccess benign disconnect: $e');
      return const AccessResult(type: AccessResultType.success, message: 'Request sent');
    } finally {
      _accessDoneCompleter = null;
      _lastSentMode = null;
      await _gracefulDisconnect();
      isBusy = false;
      _refreshPresence();
      notifyListeners();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await startScan();
    }
  }

  String? _lastSentMode;

  static int? resolveRaw(String text) {
    final parsed = Wiegand26.parseRaw(text);
    if (parsed != null) return parsed;
    final comma = text.indexOf(',');
    if (comma <= 0) return null;
    final fac = Wiegand26.parseFacility(text.substring(0, comma));
    final card = Wiegand26.parseCard(text.substring(comma + 1));
    if (fac == null || card == null) return null;
    return Wiegand26.build(fac, card);
  }

  @override
  void dispose() {
    _gatewayStaleTimer?.cancel();
    _chipDebounce?.cancel();
    _backgroundScanSub?.cancel();
    _connectionSubscription?.cancel();
    _notifySubscription = null;
    gatewayEvents.close();
    super.dispose();
  }

  void _updateStatus() {
    if (isBusy) return;
    statusMessage = _readyStatusMessage();
    notifyListeners();
  }

  String _readyStatusMessage() {
    if (gatewayReady) {
      if (_probingIdentity) return 'Checking gateway setup…';
      if (_gatewayIdentity?.activated == false) {
        return 'Gateway not set up — open Gateway setup and tap Activate.';
      }
      if (gatewayActivated) {
        return 'Ready — hold phone near the reader and tap below.';
      }
      return 'Checking gateway setup…';
    }
    if (gatewayLikelyBusy) {
      return 'Reader in use — wait a moment, then try again.';
    }
    return 'Move closer to the ${_config.labels.gatewayName}.';
  }

  void _refreshPresence() {
    final target = _targetPresence;
    final promote =
        target == GatewayPresence.online || target == GatewayPresence.connecting;
    if (promote) {
      _chipDebounce?.cancel();
      if (presence != target) {
        presence = target;
        notifyListeners();
      }
      return;
    }
    if (presence == target) return;
    _chipDebounce?.cancel();
    _chipDebounce = Timer(BleProtocol.gatewayChipDebounce, () {
      final next = _targetPresence;
      if (next == GatewayPresence.online || next == GatewayPresence.connecting) {
        return;
      }
      if (presence != next) {
        presence = next;
        notifyListeners();
      }
    });
  }

  QualifiedCharacteristic _characteristicFor(String deviceId) {
    return QualifiedCharacteristic(
      serviceId: BleProtocol.serviceUuid,
      characteristicId: BleProtocol.characteristicUuid,
      deviceId: deviceId,
    );
  }

  QualifiedCharacteristic _identityCharacteristicFor(String deviceId) {
    return QualifiedCharacteristic(
      serviceId: BleProtocol.serviceUuid,
      characteristicId: BleProtocol.identityCharacteristicUuid,
      deviceId: deviceId,
    );
  }

  Future<GatewayIdentity?> _readGatewayIdentity(String deviceId) async {
    try {
      final raw = await _radio
          .readCharacteristic(_identityCharacteristicFor(deviceId))
          .timeout(const Duration(seconds: 2));
      final identity = GatewayIdentity.fromJson(
        jsonDecode(utf8.decode(raw)) as Map<String, dynamic>,
      );
      return identity.uuid.isEmpty ? null : identity;
    } catch (e) {
      BleLog.i('identity read: $e');
      return null;
    }
  }

  void _handleBleNotification(List<int> data) {
    final text = utf8.decode(data);
    BleLog.i('notify: $text');

    if (_tryHandleSentNotify(text)) return;

    try {
      final json = jsonDecode(text) as Map<String, dynamic>;
      gatewayEvents.add(json);
      final event = json['event'] ?? json['e'];
      if (event == 'sent' || event == 's') {
        _finishSentNotify(
          ok: json['ok'] == true || json['ok'] == 1,
          mode: json['mode'] ?? json['m']?.toString(),
        );
      }
    } catch (_) {
      _tryHandleSentNotify(text);
    }
  }

  bool _tryHandleSentNotify(String text) {
    final isSent = text.contains('"event":"sent"') || text.contains('"e":"s"');
    if (!isSent) return false;

    final bool? ok = text.contains('"ok":true') || text.contains('"ok":1')
        ? true
        : text.contains('"ok":false') || text.contains('"ok":0')
            ? false
            : text.contains('"ok":t')
                ? true
                : null;
    if (ok == null) return false;

    final mode = text.contains('"m":"cd"') || text.contains('"mode":"cooldown"')
        ? 'cd'
        : null;
    _finishSentNotify(ok: ok, mode: mode);
    return true;
  }

  void _finishSentNotify({required bool ok, String? mode}) {
    _lastSentMode = mode;
    final done = _accessDoneCompleter;
    if (done != null && !done.isCompleted) done.complete(ok);
  }

  bool _isRecommendedDevice(DiscoveredDevice device) {
    final name = device.name.toUpperCase();
    for (final hint in _config.gatewayNameHints) {
      if (name.contains(hint.toUpperCase())) return true;
    }
    return device.serviceUuids.contains(BleProtocol.serviceUuid);
  }

  void _rememberGateway(DiscoveredDevice device) {
    final wasReady = gatewayReady;
    final sameId = _lastGatewayId == device.id;
    _gatewayLastSeen = DateTime.now();
    _gatewayStaleStreak = 0;
    _gatewayLostAt = null;
    _cachedGateway = device;
    _lastGatewayId = device.id;
    gatewayReady = true;
    unawaited(_persistGatewayId(device.id));
    if (!wasReady || !sameId) {
      BleLog.i('gateway found: ${device.name} id=${device.id} rssi=${device.rssi}');
    }
    if (!isBusy && _probedGatewayId != device.id) {
      unawaited(_probeGatewayIdentity());
    }
    _refreshPresence();
    _updateStatus();
  }

  Future<void> _loadCachedIdentity(SharedPreferences prefs) async {
    final uuid = prefs.getString(_prefGatewayUuid);
    final activated = prefs.getBool(_prefGatewayActivated);
    if (uuid == null || activated == null) return;
    _gatewayIdentity = GatewayIdentity(uuid: uuid, activated: activated);
  }

  Future<void> _cacheIdentity(GatewayIdentity identity) async {
    _gatewayIdentity = identity;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefGatewayUuid, identity.uuid);
    await prefs.setBool(_prefGatewayActivated, identity.activated);
  }

  Future<void> _probeGatewayIdentity() async {
    final device = _cachedGateway;
    if (device == null || isBusy || _probingIdentity) return;

    _probingIdentity = true;
    _probedGatewayId = device.id;
    notifyListeners();
    try {
      await _stopBackgroundScan();
      await _awaitReconnectSettle();
      var connected = await _connectToGateway(device);
      if (!connected) {
        await Future<void>.delayed(BleProtocol.reconnectSettleDelay);
        connected = await _connectToGateway(device);
      }
      if (!connected) return;

      final identity = await _readGatewayIdentity(device.id);
      if (identity != null) {
        await _cacheIdentity(identity);
        BleLog.i('gateway probe uuid=${identity.uuid} activated=${identity.activated}');
      }
    } catch (e, st) {
      BleLog.e('probeGatewayIdentity', e, st);
    } finally {
      await _gracefulDisconnect();
      _probingIdentity = false;
      _updateStatus();
      if (!isBusy) await startScan();
    }
  }

  Future<void> _persistGatewayId(String id) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefGatewayId, id);
  }

  void _onDiscoveredDevice(DiscoveredDevice device) {
    if (!_isRecommendedDevice(device)) return;
    _rememberGateway(device);
    if (!devices.any((d) => d.id == device.id)) {
      devices.add(device);
      notifyListeners();
    }
  }

  void _startGatewayStaleWatch() {
    _gatewayStaleTimer?.cancel();
    _gatewayStaleTimer = Timer.periodic(
      const Duration(milliseconds: 400),
      (_) => _checkGatewayStale(),
    );
  }

  void _checkGatewayStale() {
    if (isBusy || !gatewayReady) return;
    final disconnected = _lastDisconnectAt;
    if (disconnected != null &&
        DateTime.now().difference(disconnected) <
            BleProtocol.gatewayPostSessionGrace) {
      return;
    }
    final seen = _gatewayLastSeen;
    if (seen == null) return;
    if (DateTime.now().difference(seen) <= BleProtocol.gatewayScanStale) {
      _gatewayStaleStreak = 0;
      return;
    }
    _gatewayStaleStreak++;
    if (_gatewayStaleStreak < BleProtocol.gatewayStaleConfirmTicks) return;

    BleLog.i('gateway stale — not seen in scan');
    _gatewayStaleStreak = 0;
    gatewayReady = false;
    _gatewayLostAt = DateTime.now();
    _refreshPresence();
    _updateStatus();
  }

  Future<DiscoveredDevice?> _resolveGateway() async {
    final cached = _cachedGateway;
    if (cached != null) {
      for (final d in devices) {
        if (d.id == cached.id) return d;
      }
    }
    if (_lastGatewayId != null) {
      for (final d in devices) {
        if (d.id == _lastGatewayId) return d;
      }
    }
    final fromList = devices.where(_isRecommendedDevice).toList();
    if (fromList.isNotEmpty) return fromList.first;

    final completer = Completer<DiscoveredDevice?>();
    late StreamSubscription<DiscoveredDevice> sub;
    final timer = Timer(const Duration(seconds: 8), () {
      if (!completer.isCompleted) completer.complete(null);
      sub.cancel();
    });

    sub = _radio
        .scanForDevices(withServices: const [], scanMode: ScanMode.lowLatency)
        .listen((device) {
      if (_isRecommendedDevice(device) && !completer.isCompleted) {
        _rememberGateway(device);
        completer.complete(device);
        timer.cancel();
        sub.cancel();
      }
    });

    final found = await completer.future;
    await sub.cancel();
    BleLog.i(found == null ? 'resolveGateway: not found' : 'resolveGateway: ${found.name}');
    return found;
  }

  Future<void> _subscribeNotifications(String deviceId) async {
    // Do not cancel prior subscription — rxandroidble crashes if cancel races disconnect.
    _notifySubscription = null;
    _notifySubscription = _radio
        .subscribeToCharacteristic(_characteristicFor(deviceId))
        .listen(
          _handleBleNotification,
          onError: (e) {
            if (_expectingDisconnect || _isBenignBleError(e)) return;
            BleLog.e('notify', e);
          },
          cancelOnError: false,
        );
  }

  Future<void> _prepareGatewaySession(String deviceId) async {
    await _requestMtu(deviceId);
    await _subscribeNotifications(deviceId);
    final identity = await _readGatewayIdentity(deviceId);
    if (identity != null) {
      await _cacheIdentity(identity);
      BleLog.i('gateway serial uuid=${identity.uuid} activated=${identity.activated}');
    }
  }

  Future<void> _stopBackgroundScan() async {
    await _backgroundScanSub?.cancel();
    _backgroundScanSub = null;
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }

  Future<void> _requestMtu(String deviceId) async {
    try {
      final mtu = await _radio
          .requestMtu(deviceId: deviceId, mtu: 185)
          .timeout(const Duration(seconds: 3));
      BleLog.i('MTU negotiated: $mtu');
    } catch (e) {
      BleLog.i('MTU request: $e');
    }
    await Future<void>.delayed(BleProtocol.gattSettleDelay);
  }

  Future<bool> _connectToGateway(DiscoveredDevice device) async {
    final completer = Completer<bool>();
    Timer? guard;
    await _teardownBleSession();

    guard = Timer(BleProtocol.connectTimeout, () {
      if (!completer.isCompleted) completer.complete(false);
    });

    _connectionSubscription = _radio
        .connectToDevice(
          id: device.id,
          connectionTimeout: BleProtocol.connectTimeout,
        )
        .listen(
          (update) {
            final state = update.connectionState;
            if (state == DeviceConnectionState.connected) {
              guard?.cancel();
              if (!completer.isCompleted) completer.complete(true);
            } else if (state == DeviceConnectionState.disconnected &&
                !completer.isCompleted) {
              guard?.cancel();
              completer.complete(false);
            }
          },
          onError: (e) {
            if (_expectingDisconnect || _isBenignBleError(e)) return;
            BleLog.e('connection', e);
            guard?.cancel();
            if (!completer.isCompleted) completer.complete(false);
          },
          cancelOnError: false,
        );

    return completer.future.then((ok) async {
      if (ok) await Future<void>.delayed(BleProtocol.gattSettleDelay);
      return ok;
    });
  }

  Future<void> _awaitReconnectSettle() async {
    final since = _lastDisconnectAt;
    if (since == null) return;
    final wait =
        BleProtocol.reconnectSettleDelay - DateTime.now().difference(since);
    if (wait > Duration.zero) {
      BleLog.i('reconnect settle ${wait.inMilliseconds}ms');
      await Future<void>.delayed(wait);
    }
  }

  Future<void> _writeCharacteristic(
    QualifiedCharacteristic characteristic,
    List<int> value,
  ) async {
    Object? lastError;
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        await _radio.writeCharacteristicWithResponse(
          characteristic,
          value: value,
        );
        return;
      } catch (e) {
        lastError = e;
        if (!_isGattResourceError(e) || attempt == 2) rethrow;
        BleLog.i('GATT write retry ${attempt + 1}: $e');
        await Future<void>.delayed(Duration(milliseconds: 400 * (attempt + 1)));
      }
    }
    throw lastError ?? StateError('write failed');
  }

  bool _isGattResourceError(Object e) {
    final text = e.toString().toLowerCase();
    return text.contains('status 17') ||
        text.contains('insufficient') ||
        text.contains('gatt_insufficient');
  }

  bool _isBenignBleError(Object e) {
    final text = e.toString();
    return text.contains('BleDisconnectedException') ||
        text.contains('Disconnected') ||
        text.contains('GATT_CONN') ||
        text.contains('status 19');
  }

  Future<void> _teardownBleSession() async {
    _expectingDisconnect = true;
    final notify = _notifySubscription;
    _notifySubscription = null;
    final conn = _connectionSubscription;

    if (notify != null && conn != null) {
      try {
        await notify
            .cancel()
            .timeout(const Duration(seconds: 2), onTimeout: () {});
      } catch (_) {}
      await Future<void>.delayed(BleProtocol.gattSettleDelay);
    }

    try {
      await conn?.cancel();
    } catch (_) {}
    _connectionSubscription = null;
    await Future<void>.delayed(BleProtocol.gattSettleDelay);
    _expectingDisconnect = false;
    _lastDisconnectAt = DateTime.now();
  }

  Future<void> _gracefulDisconnect() => _teardownBleSession();

  void _markAccessCooldown() => _lastAccessAttempt = DateTime.now();

  bool get _inAccessCooldown {
    final last = _lastAccessAttempt;
    return last != null &&
        DateTime.now().difference(last) < BleProtocol.gatewayPulseCooldown;
  }
}
