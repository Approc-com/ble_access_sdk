import '../protocol/wiegand26.dart';

/// Credential from your backend after login — inject via [AccessSession].
class AccessCredential {
  const AccessCredential({
    required this.displayName,
    required this.raw,
    this.facility,
    this.card,
  });

  final String displayName;
  final String raw;
  final String? facility;
  final String? card;

  factory AccessCredential.fromFacilityCard({
    required String displayName,
    required int facility,
    required int card,
  }) {
    final built = Wiegand26.build(facility, card);
    return AccessCredential(
      displayName: displayName,
      raw: built.toString(),
      facility: facility.toString(),
      card: card.toString(),
    );
  }

  factory AccessCredential.fromRaw({
    required String displayName,
    required String raw,
  }) =>
      AccessCredential(displayName: displayName, raw: raw.trim());

  String? get subtitle {
    if (facility != null && card != null) {
      return 'Facility $facility • Card $card';
    }
    return null;
  }
}
