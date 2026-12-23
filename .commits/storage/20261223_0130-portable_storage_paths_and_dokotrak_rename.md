# Commit: Configurable Storage Paths, OS-Agnostic Backup Refactoring & `dokotrak` Rename

- **Ticket ID**: `T-010`
- **Group**: `storage`
- **Timestamp**: `2026-12-23 01:30`
- **Author**: Antigravity

---

## Previous Context
- `T-009` completed the Admin Guide, brand icons, and responsive multi-device layouts.
- Media, Models, and Data paths were fixed to platform defaults, and exporting a workspace from Windows to Android needed explicit support for custom folders and shipping `media/` & `models/` folders separately.
- Legacy Dart package and desktop binary names still referenced `autoscan` instead of `dokotrak` / `dokotrak_manager`.

---

## Current Implementation

### 1. OS-Agnostic Portable Path Tokens & Configurable Storage Locations
- [storage_path_resolver.dart](../../lib/core/utils/storage_path_resolver.dart):
  - Added `StoragePathConfig` (`dataRootPath`, `mediaRootPath`, `modelsRootPath`) and `StoragePathResolver`.
  - Honors `DOKOTRAK_ROOT_PATH` OS environment variable as fallback root.
  - Tokenizes all DB paths on `.dokotrak` export (`${DOKOTRAK_MEDIA_PATH}/files/...`, `${DOKOTRAK_MEDIA_PATH}/images/...`, `${DOKOTRAK_MODELS_PATH}/...`) and refactors all tokens or legacy absolute paths on import to the target device's Media & Models directories.
- [file_storage_service.dart](../../lib/services/file_storage_service.dart) & [app_state.dart](../../lib/state/app_state.dart):
  - Added `configurePaths(StoragePathConfig)` and `updateStoragePaths(...)` (persisted in `SharedPreferences` or `workspace_prefs.json`).
  - Added `includeMedia` toggle and `targetMediaPathHint`/`targetModelsPathHint` in `manifest.json` (bundle v2), plus `inspectBackupManifest(...)` and `overrideMediaRootPath`/`overrideModelsRootPath` on restore.
- [backup_transfer_dialogs.dart](../../lib/ui/widgets/backup_transfer_dialogs.dart):
  - Reusable Export Options & Import Options dialogs wired into `settings_screen.dart`, `workspaces_view.dart`, and `workspace_editor_view.dart`.
- Added **Storage Locations** folder pickers (Browse + Reset) in both Mobile/Workspace Settings → Preferences and Global Manager Settings.

### 2. Full `autoscan` → `dokotrak` / `dokotrak_manager` Refactor
- Renamed Dart package to `name: dokotrak` in `pubspec.yaml` and updated all `package:dokotrak/...` imports (`test/widget_test.dart`, `tool/license_keygen.dart`).
- Updated Windows (`windows/CMakeLists.txt`, `windows/runner/Runner.rc`) and Linux (`linux/CMakeLists.txt`, `linux/runner/my_application.cc`) to output `dokotrak` by default and `dokotrak_manager` when `DOKOTRAK_BINARY_NAME=dokotrak_manager` is set.
- Updated macOS (`AppInfo.xcconfig`, `Runner.xcscheme`, `project.pbxproj`), iOS (`Info.plist`), Web (`index.html`, `manifest.json`), `README.md`, and `docs/dev/ADMIN_GUIDE.md` with exact Debug/Release output paths per platform.

### 3. Verification
- `flutter pub get` + `flutter analyze --no-fatal-infos`: 0 errors, 0 warnings.
- `flutter test`: **7/7 unit tests passing** (including Windows → Tokenized → Android `StoragePathResolver` roundtrip).

---

## Next Implementation
- Pick up remaining Backlog items from [BOARD.md](../BOARD.md) (`T-011`–`T-016`): native `llamadart` `DecisionEngine` Laya support, native GGUF TTS/STT, 2×2 vision tile splitting, buffered HF downloads, production license secret rotation, and signed release installers.
