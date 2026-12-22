import 'package:shared_preferences/shared_preferences.dart';

import '../core/security/license_codec.dart';

/// Manages on-device license activation, persistence, expiration checks,
/// and anti-clock-rollback watermark enforcement.
class LicenseService {
  static const String _keyPref = 'dokotrak_license_key';
  static const String _lastSeenPref = 'dokotrak_last_seen_utc_ms';

  SharedPreferences? _prefs;
  ParsedLicense _current = const ParsedLicense(
    rawKey: '',
    status: LicenseStatus.missing,
  );

  ParsedLicense get current => _current;
  bool get isValid => _current.isValid;

  Future<void> init(SharedPreferences prefs) async {
    _prefs = prefs;
    await revalidate();
  }

  DateTime _effectiveNowUtc() {
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    final lastSeenMs = _prefs?.getInt(_lastSeenPref) ?? 0;
    final effectiveMs = nowMs > lastSeenMs ? nowMs : lastSeenMs;
    _prefs?.setInt(_lastSeenPref, effectiveMs);
    return DateTime.fromMillisecondsSinceEpoch(effectiveMs, isUtc: true);
  }

  /// Re-checks stored license against current (anti-rollback) UTC timestamp.
  Future<ParsedLicense> revalidate() async {
    final savedKey = _prefs?.getString(_keyPref) ?? '';
    if (savedKey.isEmpty) {
      _current = const ParsedLicense(rawKey: '', status: LicenseStatus.missing);
      return _current;
    }
    _current = LicenseCodec.verify(
      savedKey,
      effectiveNowUtc: _effectiveNowUtc(),
    );
    return _current;
  }

  /// Validates and persists a new license key.
  Future<ParsedLicense> activate(String inputKey) async {
    final result = LicenseCodec.verify(
      inputKey,
      effectiveNowUtc: _effectiveNowUtc(),
    );
    if (result.isValid) {
      await _prefs?.setString(_keyPref, result.rawKey);
      _current = result;
    }
    return result;
  }

  Future<void> clearLicense() async {
    await _prefs?.remove(_keyPref);
    _current = const ParsedLicense(rawKey: '', status: LicenseStatus.missing);
  }
}
