# Commit: Package Rename (com.iautec.dokotrak), Offline License System & Documentation

- **ID**: `T-006`
- **Group**: `licensing`
- **Timestamp**: `2026-12-22 14:20`
- **Author**: Antigravity

---

## Previous Context
The full local-first DokoTrak app was built, tested with live on-device `LFM3-VL-2B-GGUF` inference on `emulator-5554`, and UI-polished (`T-005`). Before handoff, the app needed its production package identifier (`com.iautec.dokotrak`), an offline customer license key activation & expiration system with a terminal keygen CLI, walkthrough screenshots, and full developer/customer docs.

## Current Implementation
- **Package ID Rename**:
  - Updated `android/app/build.gradle.kts` (`namespace` & `applicationId = "com.iautec.dokotrak"`), moved `MainActivity.kt` to `android/app/src/main/kotlin/com/iautec/dokotrak/MainActivity.kt`, removed `com/example/autoscan`, and updated `ios/Runner.xcodeproj/project.pbxproj`.
- **Offline Cryptographic License System**:
  - `lib/core/security/license_codec.dart`: Pure-Dart HMAC-SHA256 signed Crockford Base32 codec (`DKTK-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX`) supporting both perpetual (`0x02`) and UTC-expiring (`0x01`) keys.
  - `tool/license_keygen.dart`: Terminal CLI (`--unlimited`, `--days <N>`, `--until <YYYY-MM-DD>`, `--count <N>`, `--verify <KEY>`).
  - `lib/services/license_service.dart`: Persists active key + `dokotrak_last_seen_utc_ms` anti-clock-rollback watermark in `SharedPreferences`.
  - `lib/ui/onboarding/license_activation_screen.dart` + `lib/main.dart` + `lib/state/app_state.dart`: Gates first launch and auto-logs out via a 60s revalidation timer upon expiration (preserving all local data). Added **DokoTrak License** details & **Update License Key** dialog in **Settings → Preferences**.
  - Added `LicenseCodec` unit tests in `test/widget_test.dart` (4/4 tests passing).
- **Documentation & Screenshots**:
  - Captured 10 verified emulator screenshots into `docs/assets/images/`.
  - Wrote `README.md`, `docs/dev/ARCHITECTURE.md`, `docs/dev/LICENSE_SYSTEM.md`, and `docs/customer/USER_GUIDE.md`.

## Next Implementation
- Write deep code reference (`docs/dev/CODE.md`) and AI coding agent operational instructions (`docs/dev/INSTRUCTIONS.md`), then continue with Backlog tickets (`T-011`–`T-016`) in `.commits/BOARD.md`.
