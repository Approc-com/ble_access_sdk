import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart';

/// AES-128-GCM payload: raw + timestamp + nonce. Wire: `encg:<base64(nonce+cipher+tag)>`.
abstract final class EncryptedPayload {
  static const prefix = 'encg:';
  static const _magic = [0x45, 0x50, 0x41, 0x32];
  static const _plainLen = 16;
  static const _nonceLen = 12;
  static const _tagLen = 16;

  static Key _aesKey(String secret) {
    final hash = sha256.convert(utf8.encode(secret));
    return Key(Uint8List.fromList(hash.bytes.sublist(0, 16)));
  }

  static String encode(int raw, {required String secret}) {
    final nonce = IV.fromSecureRandom(_nonceLen);
    final ts = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final n = Random.secure().nextInt(0xFFFFFFFF);

    final plain = Uint8List(_plainLen);
    final bd = ByteData.sublistView(plain);
    bd.setUint32(0, raw, Endian.big);
    bd.setUint32(4, ts, Endian.big);
    bd.setUint32(8, n, Endian.big);
    for (var i = 0; i < 4; i++) {
      plain[12 + i] = _magic[i];
    }

    final encrypter = Encrypter(AES(_aesKey(secret), mode: AESMode.gcm));
    final encrypted = encrypter.encryptBytes(plain, iv: nonce);
    final combined = encrypted.bytes;
    if (combined.length != _plainLen + _tagLen) {
      throw StateError('unexpected GCM wire length ${combined.length}');
    }

    final wire = Uint8List.fromList([...nonce.bytes, ...combined]);
    return '$prefix${base64Encode(wire)}';
  }
}
