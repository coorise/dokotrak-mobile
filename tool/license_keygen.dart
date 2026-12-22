import 'dart:io';

import 'package:autoscan/core/security/license_codec.dart';

/// DokoTrak Offline License Key Generator CLI
///
/// Usage:
///   dart run tool/license_keygen.dart --unlimited
///   dart run tool/license_keygen.dart --days 30
///   dart run tool/license_keygen.dart --until 2027-12-31
///   dart run tool/license_keygen.dart --days 90 --count 5
///   dart run tool/license_keygen.dart --verify DKTK-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX
void main(List<String> args) {
  if (args.isEmpty || args.contains('--help') || args.contains('-h')) {
    _printUsage();
    return;
  }

  final verifyIdx = args.indexOf('--verify');
  if (verifyIdx != -1 && verifyIdx + 1 < args.length) {
    final key = args[verifyIdx + 1];
    final res = LicenseCodec.verify(key);
    stdout.writeln('Key      : ${res.rawKey}');
    stdout.writeln('Status   : ${res.status.name.toUpperCase()}');
    stdout.writeln('Serial   : ${res.serialHex}');
    stdout.writeln(
      'Validity : ${res.isUnlimited ? 'UNLIMITED' : (res.expiresAtUtc?.toIso8601String() ?? 'N/A')}',
    );
    exitCode = res.isValid ? 0 : 1;
    return;
  }

  final unlimited = args.contains('--unlimited');
  int? days;
  DateTime? until;
  var count = 1;

  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--days' && i + 1 < args.length) {
      days = int.tryParse(args[++i]);
    } else if (args[i] == '--until' && i + 1 < args.length) {
      until = DateTime.tryParse(args[++i])?.toUtc();
      if (until != null) {
        until = DateTime.utc(until.year, until.month, until.day, 23, 59, 59);
      }
    } else if (args[i] == '--count' && i + 1 < args.length) {
      count = (int.tryParse(args[++i]) ?? 1).clamp(1, 100);
    }
  }

  if (!unlimited && days == null && until == null) {
    stderr.writeln('Error: specify --unlimited, --days <N>, or --until <YYYY-MM-DD>.');
    _printUsage();
    exitCode = 2;
    return;
  }

  final DateTime? exp = unlimited
      ? null
      : (until ?? DateTime.now().toUtc().add(Duration(days: days!)));

  stdout.writeln('=== DokoTrak License Key Generator (com.iautec.dokotrak) ===');
  stdout.writeln(
    'Type : ${unlimited ? 'UNLIMITED (Perpetual)' : 'EXPIRES ${exp!.toIso8601String()}'}',
  );
  stdout.writeln('');

  for (var i = 0; i < count; i++) {
    final key = LicenseCodec.generate(expiresAtUtc: exp, unlimited: unlimited);
    stdout.writeln(count > 1 ? '${i + 1}. $key' : key);
  }
}

void _printUsage() {
  stdout.writeln('''
DokoTrak License Key Generator CLI

Examples:
  dart run tool/license_keygen.dart --unlimited
  dart run tool/license_keygen.dart --days 30
  dart run tool/license_keygen.dart --until 2027-12-31
  dart run tool/license_keygen.dart --days 90 --count 5
  dart run tool/license_keygen.dart --verify DKTK-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX
''');
}
