# ble_access_sdk

Flutter SDK: **encrypted BLE → ESP32 Wiegand gateway** (HID ProxPoint / elevator panel).

Host project overview: [../../README.md](../../README.md) · Firmware: [../../arduino/README.md](../../arduino/README.md) · Wiring: [../../arduino/WIRING.md](../../arduino/WIRING.md)

---

## Requirements

- Flutter **3.8+**
- **APPROC-Solutions-CardProxy** firmware (`encg:` AES-GCM)
- **Android:** Bluetooth + location permissions (SDK handles runtime)
- **iOS:** `NSBluetoothAlwaysUsageDescription` in `Info.plist`

---

## Install

```yaml
dependencies:
  ble_access_sdk:
    path: ../ble_access_sdk
```

```bash
flutter pub get
```

Example app: [`example/`](example/) — `cp .env.example .env && flutter run`

---

## Quick start

```dart
import 'package:ble_access_sdk/ble_access_sdk.dart';

await BleAccessSdk.initialize(
  BleAccessConfig(
    accessSecret: gatewaySecret,
    labels: const BleAccessLabels(
      gatewayName: 'APPROC Gateway',
      actionLabel: 'Open elevator',
    ),
  ),
);

BleAccessSdk.session.setCredential(
  AccessCredential.fromFacilityCard(
    displayName: user.name,
    facility: user.facility,
    card: user.cardId,
  ),
);

runApp(const MaterialApp(home: BleAccessScreen()));
```

---

## BleAccessConfig

| Field | Purpose |
|-------|---------|
| `accessSecret` | Door AES key — empty until gateway activated |
| `activationKey` | Defaults to `BleProtocol.activationHmacKey` |
| `gatewayNameHints` | Defaults to `APPROC`, `Solutions`, `CardProxy` |
| `labels` | UI strings |
| `autoStart` | Start BLE scan on init |

| `BleProtocol` constant | Value |
|------------------------|--------|
| `deviceAdvertisedName` | `APPROC-Solutions-CardProxy` |
| `activationHmacKey` | `approc-ble-getway-activate-key` |

---

## Activate gateway (once per ESP32)

No UART provisioning.

```dart
final result = await BleAccessSdk.client.activateGateway(
  accessSecret: gatewaySecret,
);

if (result.isFreshActivation) {
  // store gatewaySecret for this UUID
} else if (result.type == ActivationResultType.alreadyActivated) {
  // unit already activated — confirm accessSecret matches UUID
}
```

```dart
final id = await BleAccessSdk.client.readGatewaySerial();
// id.uuid → register in backend
// id.activated → true after activation
```

---

## Dev without a backend

Pick any `accessSecret` (8+ chars). Activate once; use same value in config.

```env
ACTIVATION_KEY=approc-ble-getway-activate-key
BLE_ACCESS_SECRET=dev-gateway-secret-001
```

```dart
await BleAccessSdk.initialize(BleAccessConfig(accessSecret: 'dev-gateway-secret-001'));
await BleAccessSdk.client.activateGateway(accessSecret: 'dev-gateway-secret-001');
```

With backend later: `POST /gateways { uuid }` → `{ bleSecret }` — same `activateGateway`.

---

## Custom UI

```dart
final client = BleAccessSdk.client;
await client.start();

final raw = GatewayClient.resolveRaw('33690656'); // or '1,2576'
final result = await client.triggerAccess(raw!);

switch (result.type) {
  case AccessResultType.success: break;
  case AccessResultType.cooldown:
  case AccessResultType.gatewayBusy: break; // retry ~1 s
  case AccessResultType.denied: break;
  default: break;
}
```

```dart
ListenableBuilder(
  listenable: BleAccessSdk.client,
  builder: (_, __) => Text(BleAccessSdk.client.statusMessage),
);
```

---

## Credentials

```dart
BleAccessSdk.session.setCredential(
  AccessCredential.fromFacilityCard(displayName: 'Jane', facility: 1, card: 2576),
);
// or AccessCredential.fromRaw(displayName: 'Jane', raw: '33690656');

BleAccessSdk.session.clear();
await BleAccessSdk.dispose();
```

---

## BLE protocol

| Item | Value |
|------|--------|
| Service | `12345678-1234-5678-1234-56789abcdef0` |
| Access write | `...abcdef1` — `encg:<base64>` |
| Identity read | `...abcdef2` — `{"uuid":"…","activated":bool}` |
| Crypto | AES-128-GCM, key = `SHA256(secret)[0:16]` |
| Notify OK | `{"e":"s","ok":1}` |
| Notify busy | `{"e":"s","ok":0,"m":"cd"}` |

```dart
EncryptedPayload.encode(33690656, secret: mySecret);
Wiegand26.build(facility, card);
```

---

## Platform setup

**Android** `AndroidManifest.xml`:

```xml
<uses-permission android:name="android.permission.BLUETOOTH_SCAN" />
<uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
```

**iOS** `Info.plist`:

```xml
<key>NSBluetoothAlwaysUsageDescription</key>
<string>Bluetooth is used to open the elevator near the reader.</string>
```

---

## Public API

| Export | Role |
|--------|------|
| `BleAccessSdk` | `initialize`, `client`, `session`, `config` |
| `BleAccessConfig` / `BleAccessLabels` | Configuration |
| `BleAccessScreen` | Drop-in UI |
| `GatewayClient` | Scan, connect, activate, access |
| `ActivationResult` / `ActivationResultType` | Gateway activation outcome |
| `AccessSession` / `AccessCredential` | User credential |
| `AccessResult` / `AccessResultType` | Door open outcome |
| `GatewayIdentity` | Device UUID + activated flag |
| `EncryptedPayload` / `Wiegand26` / `BleProtocol` | Protocol |

---

## Production

1. **Per-gateway secret** from API after login — not one global APK key
2. **Panel enrollment** — facility + card on physical panel
3. **Phone clock** accurate (±90 s validated on ESP32)
4. Installer runs `activateGateway` once; crew never sees raw secret

---

## Tests

```bash
cd packages/ble_access_sdk && flutter test
```
