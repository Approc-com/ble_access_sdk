/// HID Wiegand 26-bit encode/decode — matches `arduino/hid-reader/hid-reader.ino`.
///
/// Build uses [CC Design Works calculator](https://www.ccdesignworks.com/wiegand_calc.htm)
/// (even parity left 13 bits, odd parity right 13 bits).
class Wiegand26 {
  static const int maxFacility = 255;
  static const int maxCard = 65535;
  static const int rawMask = 0x3ffffff;

  static int countOnes(int value) {
    var n = 0;
    var v = value;
    while (v != 0) {
      n += v & 1;
      v >>= 1;
    }
    return n;
  }

  static bool isEvenOnes(int value) => countOnes(value) % 2 == 0;

  /// MSB: P(even) · Facility(8) · Card(16) · P(odd)
  /// Example: `build(1, 2576)` → `33690656`.
  static int build(int facility, int card) {
    final target = (facility << 17) | (card << 1);
    for (var ep = 0; ep <= 1; ep++) {
      for (var op = 0; op <= 1; op++) {
        final raw = target | (ep << 25) | op;
        final left13 = (raw >> 13) & 0x1fff;
        final right13 = raw & 0x1fff;
        if (isEvenOnes(left13) && !isEvenOnes(right13)) {
          return raw & rawMask;
        }
      }
    }
    return target & rawMask;
  }

  static Wiegand26Decoded decode(int raw) {
    final d = raw & rawMask;
    final facility = (d >> 17) & 0xff;
    final card = (d >> 1) & 0xffff;
    return Wiegand26Decoded(
      raw: d,
      facility: facility,
      card: card,
      hid: hidNumber(facility, card),
    );
  }

  static int hidNumber(int facility, int card) => (facility << 16) | card;

  static int? parseFacility(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    final value = int.tryParse(trimmed);
    if (value == null || value < 0 || value > maxFacility) return null;
    return value;
  }

  static int? parseCard(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    final value = int.tryParse(trimmed);
    if (value == null || value < 0 || value > maxCard) return null;
    return value;
  }

  static int? parseRaw(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    final value = int.tryParse(trimmed);
    if (value == null || value <= 0) return null;
    return value;
  }

  static Wiegand26Decoded? fromFields(String facilityText, String cardText) {
    final facility = parseFacility(facilityText);
    final card = parseCard(cardText);
    if (facility == null || card == null) return null;
    final raw = build(facility, card);
    return Wiegand26Decoded(
      raw: raw,
      facility: facility,
      card: card,
      hid: hidNumber(facility, card),
    );
  }

  static List<String> arduinoSerialLines(Wiegand26Decoded decoded) {
    return [
      'Facility: ${decoded.facility}',
      'Card ID : ${decoded.card}',
      'Wiegand raw (use in app): ${decoded.raw}',
      'HID #   : ${decoded.hid}',
    ];
  }

  static CredentialVerifyResult verify(
    Wiegand26Decoded typed,
    Wiegand26Decoded? cardTap,
  ) {
    if (cardTap == null) {
      return const CredentialVerifyResult(
        match: null,
        message: 'Tap card on 6005 near gateway first',
      );
    }
    if (typed.raw == cardTap.raw) {
      return CredentialVerifyResult(
        match: true,
        message: 'Match — mobile raw ${typed.raw} equals card tap',
        typed: typed,
        cardTap: cardTap,
      );
    }
    return CredentialVerifyResult(
      match: false,
      message:
          'Mismatch — app raw ${typed.raw} ≠ card ${cardTap.raw}. '
          'Use Card ID ${cardTap.card} (not badge number).',
      typed: typed,
      cardTap: cardTap,
    );
  }
}

class Wiegand26Decoded {
  const Wiegand26Decoded({
    required this.raw,
    required this.facility,
    required this.card,
    required this.hid,
  });

  final int raw;
  final int facility;
  final int card;
  final int hid;

  factory Wiegand26Decoded.fromJson(Map<String, dynamic> json) {
    final raw = int.tryParse(json['raw']?.toString() ?? '') ?? 0;
    if (raw > 0) return Wiegand26.decode(raw);
    final facility = int.tryParse(json['facility']?.toString() ?? '') ?? 0;
    final card = int.tryParse(json['card']?.toString() ?? '') ?? 0;
    return Wiegand26.decode(Wiegand26.build(facility, card));
  }
}

class CredentialVerifyResult {
  const CredentialVerifyResult({
    required this.match,
    required this.message,
    this.typed,
    this.cardTap,
  });

  final bool? match;
  final String message;
  final Wiegand26Decoded? typed;
  final Wiegand26Decoded? cardTap;
}
