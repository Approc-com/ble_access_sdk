# BLE Access SDK — Example

Minimal host app showing how to integrate `ble_access_sdk`.

## Run

```bash
cd packages/ble_access_sdk/example
cp .env.example .env
flutter pub get
flutter run
```

## What it demonstrates

1. **Initialize** — `BleAccessSdk.initialize()` with activation key + door secret
2. **Credential** — `AccessSession.setCredential()` after login (demo values from `.env`)
3. **Drop-in UI** — `BleAccessScreen` with custom header and app bar actions
4. **Gateway setup** — read serial UUID + one-time `activateGateway()` (router icon)

## Files

| File | Purpose |
|------|---------|
| `lib/main.dart` | SDK init + demo credential + home screen |
| `lib/config.dart` | Loads `.env` |
| `lib/gateway_setup_sheet.dart` | Activate / read serial demo |

## Production

Replace `.env` values with your API:

- `BLE_ACCESS_SECRET` — per-gateway secret from backend
- Login flow — set `AccessCredential` from your auth response
- Remove gateway setup UI from end users (installer app only)

See [../README.md](../README.md) for full SDK docs.
