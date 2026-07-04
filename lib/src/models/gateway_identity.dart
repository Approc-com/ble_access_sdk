/// ESP32 gateway identity from BLE read char `...abcdef2`.
///
/// [uuid] is the device serial burned in NVS on first boot.
class GatewayIdentity {
  const GatewayIdentity({required this.uuid, required this.activated});

  final String uuid;
  final bool activated;

  factory GatewayIdentity.fromJson(Map<String, dynamic> json) {
    return GatewayIdentity(
      uuid: json['uuid'] as String? ?? '',
      activated: json['activated'] == true || json['activated'] == 'true',
    );
  }

  Map<String, dynamic> toJson() => {'uuid': uuid, 'activated': activated};
}
