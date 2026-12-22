import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

enum LicenseStatus {
  valid,
  expired,
  invalidFormat,
  invalidSignature,
  missing,
}

class ParsedLicense {
  final String rawKey;
  final LicenseStatus status;
  final bool isUnlimited;
  final DateTime? expiresAtUtc;
  final String serialHex;

  const ParsedLicense({
    required this.rawKey,
    required this.status,
    this.isUnlimited = false,
    this.expiresAtUtc,
    this.serialHex = '',
  });

  bool get isValid => status == LicenseStatus.valid;

  int? get daysRemaining {
    if (isUnlimited || expiresAtUtc == null) return null;
    final diff = expiresAtUtc!.difference(DateTime.now().toUtc()).inDays;
    return diff < 0 ? 0 : diff;
  }

  String get maskedKey {
    final clean = rawKey.trim().toUpperCase();
    if (clean.length < 14) return clean;
    return '${clean.substring(0, 9)}-••••-••••-••••-${clean.substring(clean.length - 4)}';
  }
}

/// Offline HMAC-SHA256 signed License Key Codec (pure Dart — shared by app & CLI).
///
/// Key format: `DKTK-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX` (24 Crockford Base32 chars = 15 bytes)
/// Binary layout (15 bytes):
/// - Byte 0     : Flags (`0x01` = expiring, `0x02` = unlimited)
/// - Bytes 1..4 : uint32 big-endian UTC Unix timestamp (seconds) of expiration (`0` if unlimited)
/// - Bytes 5..8 : 4-byte random unique serial
/// - Bytes 9..14: 6-byte (48-bit) truncated HMAC-SHA256 over bytes 0..8
class LicenseCodec {
  static const String prefix = 'DKTK';
  static const String _alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

  /// Developer signing secret (rotate before production release if desired).
  static const String _defaultSecret = 'IAUTEC-DOKOTRAK-2026-SIGNING-KEY-V1';

  static String generate({
    DateTime? expiresAtUtc,
    bool unlimited = false,
    String secret = _defaultSecret,
  }) {
    final rng = Random.secure();
    final payload = Uint8List(9);
    final bd = ByteData.sublistView(payload);

    if (unlimited || expiresAtUtc == null) {
      payload[0] = 0x02;
      bd.setUint32(1, 0, Endian.big);
    } else {
      payload[0] = 0x01;
      final unixSec = expiresAtUtc.toUtc().millisecondsSinceEpoch ~/ 1000;
      bd.setUint32(1, unixSec, Endian.big);
    }

    for (var i = 5; i < 9; i++) {
      payload[i] = rng.nextInt(256);
    }

    final sig = _sign(payload, secret);
    final full = Uint8List(15)
      ..setRange(0, 9, payload)
      ..setRange(9, 15, sig);

    final encoded = _encodeBase32(full); // 24 chars
    final groups = <String>[prefix];
    for (var i = 0; i < encoded.length; i += 4) {
      groups.add(encoded.substring(i, i + 4));
    }
    return groups.join('-');
  }

  static ParsedLicense verify(
    String inputKey, {
    DateTime? effectiveNowUtc,
    String secret = _defaultSecret,
  }) {
    final normalized = inputKey
        .trim()
        .toUpperCase()
        .replaceAll(RegExp(r'[\s-]+'), '');

    if (normalized.isEmpty) {
      return const ParsedLicense(rawKey: '', status: LicenseStatus.missing);
    }

    final body = normalized.startsWith(prefix)
        ? normalized.substring(prefix.length)
        : normalized;

    if (body.length != 24) {
      return ParsedLicense(
        rawKey: inputKey.trim().toUpperCase(),
        status: LicenseStatus.invalidFormat,
      );
    }

    final bytes = _decodeBase32(body);
    if (bytes == null || bytes.length != 15) {
      return ParsedLicense(
        rawKey: inputKey.trim().toUpperCase(),
        status: LicenseStatus.invalidFormat,
      );
    }

    final payload = bytes.sublist(0, 9);
    final providedSig = bytes.sublist(9, 15);
    final expectedSig = _sign(payload, secret);

    var sigOk = true;
    for (var i = 0; i < 6; i++) {
      if (providedSig[i] != expectedSig[i]) {
        sigOk = false;
        break;
      }
    }

    final formattedKey = _formatBody(body);
    if (!sigOk) {
      return ParsedLicense(
        rawKey: formattedKey,
        status: LicenseStatus.invalidSignature,
      );
    }

    final flags = payload[0];
    final bd = ByteData.sublistView(payload);
    final expSec = bd.getUint32(1, Endian.big);
    final serialHex = payload
        .sublist(5, 9)
        .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
        .join();

    if (flags == 0x02 || expSec == 0) {
      return ParsedLicense(
        rawKey: formattedKey,
        status: LicenseStatus.valid,
        isUnlimited: true,
        serialHex: serialHex,
      );
    }

    if (flags != 0x01) {
      return ParsedLicense(
        rawKey: formattedKey,
        status: LicenseStatus.invalidFormat,
      );
    }

    final expiresAt =
        DateTime.fromMillisecondsSinceEpoch(expSec * 1000, isUtc: true);
    final now = (effectiveNowUtc ?? DateTime.now()).toUtc();
    final isExpired = now.isAfter(expiresAt);

    return ParsedLicense(
      rawKey: formattedKey,
      status: isExpired ? LicenseStatus.expired : LicenseStatus.valid,
      isUnlimited: false,
      expiresAtUtc: expiresAt,
      serialHex: serialHex,
    );
  }

  static String _formatBody(String body24) {
    final groups = <String>[prefix];
    for (var i = 0; i < 24; i += 4) {
      groups.add(body24.substring(i, i + 4));
    }
    return groups.join('-');
  }

  static Uint8List _sign(Uint8List payload, String secret) {
    final hmac = Hmac(sha256, utf8.encode(secret));
    final digest = hmac.convert(payload);
    return Uint8List.fromList(digest.bytes.sublist(0, 6));
  }

  static String _encodeBase32(Uint8List data) {
    final sb = StringBuffer();
    var buffer = 0;
    var bitsLeft = 0;
    for (final byte in data) {
      buffer = (buffer << 8) | byte;
      bitsLeft += 8;
      while (bitsLeft >= 5) {
        bitsLeft -= 5;
        sb.write(_alphabet[(buffer >> bitsLeft) & 0x1F]);
      }
    }
    if (bitsLeft > 0) {
      sb.write(_alphabet[(buffer << (5 - bitsLeft)) & 0x1F]);
    }
    return sb.toString();
  }

  static Uint8List? _decodeBase32(String input) {
    final out = <int>[];
    var buffer = 0;
    var bitsLeft = 0;
    for (var i = 0; i < input.length; i++) {
      var ch = input[i];
      if (ch == 'O') ch = '0';
      if (ch == 'I' || ch == 'L') ch = '1';
      final val = _alphabet.indexOf(ch);
      if (val < 0) return null;
      buffer = (buffer << 5) | val;
      bitsLeft += 5;
      if (bitsLeft >= 8) {
        bitsLeft -= 8;
        out.add((buffer >> bitsLeft) & 0xFF);
      }
    }
    return Uint8List.fromList(out);
  }
}
