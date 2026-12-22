# Commit: Bulk Import (CSV/Excel) & DokoTrak Projects Manager Desktop (`com.iautec.dokotrak.manager`)

- **Ticket IDs**: `T-007`, `T-008`
- **Group**: `desktop_manager`
- **Timestamp**: `2026-12-22 23:45`
- **Author**: Antigravity

---

## Previous Context
- Single-workspace DokoTrak (`com.iautec.dokotrak`) was complete and pushed to `https://github.com/coorise/dokotrak-mobile` (`main` & `dev`).
- Settings → Catalogs & Instruments had a minimal paste-only CSV dialog for instruments and no bulk import for catalogs or `.xlsx` spreadsheets.
- No desktop multi-workspace admin existed yet to prepare, index, test, and ship `.dokotrak` customer bundles or generate license keys via GUI.

---

## Current Implementation

### 1. Bulk Import Engine & Screen (CSV + Excel `.xlsx`)
- [bulk_import_parser.dart](../../lib/core/utils/bulk_import_parser.dart): Pure-Dart parser supporting RFC-4180 CSV (comma/semicolon, escaped `""` JSON fields) and OpenXML `.xlsx` (via `archive` + `xml` reading `xl/sharedStrings.xml` and `xl/worksheets/sheet1.xml`), plus downloadable sample CSV templates.
- [bulk_import_screen.dart](../../lib/ui/settings/bulk_import_screen.dart): Full bulk import UI for both **Instruments** and **Catalogs** with 3 input modes (`CSV / Excel (.xlsx)`, `Paste CSV`, `Manual Rows`), row preview, JSON fields inspector, auto-creation of missing catalogs, and live per-row import progress + automatic RAG indexing.
- [settings_screen.dart](../../lib/ui/settings/settings_screen.dart): Wired prominent **Bulk** buttons in both the Instruments and Catalogs sub-tabs.

### 2. Multi-Workspace Isolation
- [database_service.dart](../../lib/services/database_service.dart): Added `customDbDirPath`, `dbName`, and `close()` for per-workspace `ToStore` isolation.
- [file_storage_service.dart](../../lib/services/file_storage_service.dart): Added `customRootDirPath`, `sharedModelsDirPath`, and cross-device image path remapping during `.dokotrak` restore.
- [app_state.dart](../../lib/state/app_state.dart): Added `workspaceId`, `workspaceRootPath`, `sharedModelsDirPath`, `skipLicenseGate`, per-workspace `workspace_prefs.json`, and `closeWorkspace()`.

### 3. DokoTrak Projects Manager (`com.iautec.dokotrak.manager`)
- [main_manager.dart](../../lib/main_manager.dart): Standalone desktop entrypoint (`flutter run -d windows -t lib/main_manager.dart`).
- [manager_models.dart](../../lib/manager/models/manager_models.dart) & [manager_store_service.dart](../../lib/manager/services/manager_store_service.dart): Persists `workspaces.json`, `licenses.json`, `manager_settings.json`, isolated `workspaces/<id>/` folders, shared `shared_models/` cache, and `.workspaces.dokotrak` full-suite ZIP backup/restore.
- [manager_state.dart](../../lib/manager/state/manager_state.dart): Orchestrates workspace CRUD, entering/exiting isolated `AppState`, `.dokotrak` customer export/import, GUI license generation/verification/revocation, and `.workspaces.dokotrak` global backup/restore.
- Desktop UI under `lib/manager/ui/`: `manager_shell.dart`, `overview_view.dart`, `workspaces_view.dart`, `workspace_editor_view.dart`, `licenses_view.dart`, `manager_settings_view.dart`.
- Fixed Windows CMake install prefix in `windows/CMakeLists.txt` so DLLs and `data/` always install to `build/windows/x64/runner/Debug|Release/`.

### 4. Verification
- `flutter analyze --no-fatal-infos`: 0 errors, 0 warnings.
- `flutter test`: 6/6 tests passing (including CSV/XLSX bulk parsing and `.workspaces.dokotrak` roundtrip).
- Built and tested live on Windows (`1600×900`): captured walkthrough screenshots `11_manager_overview.png` through `16_manager_settings.png` in `docs/assets/images/`.

---

## Next Implementation
- Pick up backlog items from [BOARD.md](../BOARD.md) (`T-011`..`T-016`), such as native `DecisionEngine` Laya support, Windows MSIX/EXE release packaging, or production license secret rotation.
