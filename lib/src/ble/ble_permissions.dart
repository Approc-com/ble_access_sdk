import 'dart:io';

import 'package:permission_handler/permission_handler.dart';

import '../protocol/ble_constants.dart';

/// Android BLE scan needs Bluetooth + Location (runtime) on many OS versions.
/// iOS uses Info.plist strings only.
Future<BlePermissionResult> ensureBlePermissions() async {
  if (Platform.isIOS) {
    return const BlePermissionResult(granted: true);
  }

  if (!Platform.isAndroid) {
    return const BlePermissionResult(granted: true);
  }

  final toRequest = <Permission>[
    Permission.bluetoothScan,
    Permission.bluetoothConnect,
    Permission.locationWhenInUse,
  ];

  final before = await Future.wait(toRequest.map((p) => p.status));
  final needsRequest = before.any(
    (s) => s.isDenied || s.isLimited || s.isRestricted,
  );

  Map<Permission, PermissionStatus> results = {};
  if (needsRequest) {
    results = await toRequest.request();
  } else {
    for (var i = 0; i < toRequest.length; i++) {
      results[toRequest[i]] = before[i];
    }
  }
  
  final scan = _status(results, Permission.bluetoothScan);
  final connect = _status(results, Permission.bluetoothConnect);
  final location = _status(results, Permission.locationWhenInUse);

  // Android 12+: Bluetooth scan + connect
  final bluetoothOk =
      (scan.isGranted || scan.isLimited) &&
      (connect.isGranted || connect.isLimited);

  // Android 11 and below (and some OEMs): location required for BLE scan
  final locationOk = location.isGranted || location.isLimited;

  if (bluetoothOk || locationOk) {
    return const BlePermissionResult(granted: true);
  }

  final permanentlyDenied = [scan, connect, location].any(
    (s) => s.isPermanentlyDenied,
  );

  return BlePermissionResult(
    granted: false,
    permanentlyDenied: permanentlyDenied,
    message: permanentlyDenied
        ? 'Bluetooth or Location blocked. Open Settings and allow them for this app.'
        : 'Bluetooth and Location are required to find ${BleProtocol.deviceAdvertisedName}.',
  );
}

PermissionStatus _status(
  Map<Permission, PermissionStatus> map,
  Permission permission,
) {
  return map[permission] ?? PermissionStatus.denied;
}

class BlePermissionResult {
  const BlePermissionResult({
    required this.granted,
    this.permanentlyDenied = false,
    this.message,
  });

  final bool granted;
  final bool permanentlyDenied;
  final String? message;
}
