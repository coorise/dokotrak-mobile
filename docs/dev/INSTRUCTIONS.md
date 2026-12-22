# AI Coding Agent — Operational Instructions & Handoff Guide

This document is written specifically for **AI coding agents** (Antigravity, Claude Code, Cursor, Gemini CLI, Codex, etc.) picking up development on **DokoTrak (`com.iautec.dokotrak`)**.

---

## 1. Mandatory Startup Checklist (Read First!)

Before modifying any code, always read these files in order:
1. **`.commits/BOARD.md`** — Current Scrum/Kanban state (`Backlog`, `Implementing`, `Done`).
2. **Latest commit files in `.commits/<group>/`** — Understand recent architectural decisions, gotchas, and next steps without asking the user to re-explain the project.
3. **`docs/dev/CODE.md`** — Deep code map, class invariants, and known Flutter 3.50 / `shadcn_ui` / `llamadart` gotchas.
4. **`docs/dev/ARCHITECTURE.md` & `docs/dev/LICENSE_SYSTEM.md`** — System design and offline license specification.

---

## 2. Tool & MCP Capability Check

When starting a session, verify which of the following tools / MCP servers are available in your environment:

| Tool / MCP | Purpose | How to Check / Use |
|---|---|---|
| **`mcp_flutter`** ([Arenukvern/mcp_flutter](https://github.com/Arenukvern/mcp_flutter)) | Live Flutter widget tree inspection, hot reload/restart, runtime error capture, and remote UI control | Check your MCP server list for `mcp_flutter` / `flutter` tools. If not installed, fall back to `adb` + `flutter` CLI below. |
| **Flutter & Dart CLI** | Static analysis, unit tests, APK/desktop builds, license CLI | Run `flutter --version; flutter devices` |
| **Android `adb`** | Install APK, launch app, capture screenshots, inspect `logcat`, simulate taps/text | On this Windows machine: `D:\Android\Sdk\platform-tools\adb.exe` (not always on global `$PATH`; invoke via full path). |
| **Android Emulator** | End-to-end visual & on-device `llamadart` verification | Check `emulator-5554` (`android-x64`, API 36, 10 GB RAM, 20 GB storage). |

> **Shell Note (Windows)**: The workspace runs on **Windows PowerShell 5.1**. Do **not** use bash `&&` / `||` or POSIX `rm -rf` / `head` / `grep` — use `;`, `$LASTEXITCODE`, `Get-ChildItem`, `Select-String`, `Select-Object`.

---

## 3. Non-Negotiable Code Guardrails

Violating any of these will cause build failures or blank screens on Android:

1. **Never put `Flexible` or `Expanded` inside `ShadButton`'s `child`**:
   - `ShadButton` passes unbounded horizontal constraints to its `child`, causing an immediate `RenderFlex` exception that renders the entire parent `ListView` blank!
   - Always use `ShadButton(leading: Padding(..., child: Icon(...)), child: Text(...))`.
2. **Always import `package:material_ui/material_ui.dart`** (never `package:flutter/material.dart`):
   - Flutter 3.50 deprecated `flutter/material.dart`, and mixing the two causes `ThemeMode` type mismatches with `ShadApp`.
3. **Use `file_picker` v13 static API**:
   - Use `FilePicker.pickFile(...)` — **not** `FilePicker.platform.pickFiles(...)`.
4. **Keep `lib/core/security/license_codec.dart` pure Dart**:
   - Zero `package:flutter/...` or `package:material_ui/...` imports! Both the Flutter app and `dart run tool/license_keygen.dart` import this file directly.
5. **Preserve `llama.cpp` KV-cache invariant**:
   - Non-`f16` KV cache (`KvCacheType.q8_0`, `q4_0`) **requires** `FlashAttention.enabled`. Always enforce this in `LlmService.loadLocalChatModel`.
6. **Preserve `android/gradle.properties` & `android/app/build.gradle.kts`**:
   - Keep `applicationId = "com.iautec.dokotrak"`, `namespace = "com.iautec.dokotrak"`, `minSdk = 24`, `ndkVersion = "28.2.13676358"`, and `kotlin.incremental=false`.
7. **Always test with real screenshots on `emulator-5554`**:
   - Never rely solely on `flutter analyze`. Build, install, launch, and capture PNGs via:
     ```powershell
     $adb = "D:\Android\Sdk\platform-tools\adb.exe"
     & $adb -s emulator-5554 shell screencap -p /sdcard/check.png
     & $adb -s emulator-5554 pull /sdcard/check.png ./check.png
     ```
   - *(Note: never use PowerShell `>` redirection on `exec-out screencap -p`, as PowerShell 5.1 corrupts binary PNGs with UTF-16 encoding — always use `screencap -p /sdcard/...` + `adb pull`.)*

---

## 4. Standard Verification Loop

After every feature or bugfix:
```powershell
# 1. Static analysis (must exit 0 with zero errors)
flutter analyze --no-fatal-infos

# 2. Unit tests (must pass 100%)
flutter test

# 3. Build & deploy x64 debug APK to emulator-5554
flutter build apk --debug --target-platform android-x64
$adb = "D:\Android\Sdk\platform-tools\adb.exe"
& $adb -s emulator-5554 install -r build\app\outputs\flutter-apk\app-debug.apk
& $adb -s emulator-5554 shell am force-stop com.iautec.dokotrak
& $adb -s emulator-5554 shell am start -n com.iautec.dokotrak/.MainActivity
```

If testing from a fresh install on the emulator, generate a test key first:
```powershell
dart run tool/license_keygen.dart --unlimited
```

---

## 5. Maintaining Internal Memory (`.commits/`)

After completing any ticket or milestone:
1. Create a timestamped commit file under `.commits/<group_topic_name>/YYYYMMDD_HHMM-<short_slug>.md` with the 3 mandatory sections:
   - **Previous Context** (where things stood before your change)
   - **Current Implementation** (exact files, classes, behavior, and verification results)
   - **Next Implementation** (what should be tackled next or remaining edge cases)
2. Update **`.commits/BOARD.md`**:
   - Move completed tickets from `Backlog` / `Implementing` into `Done` with timestamp and link to the commit file.
   - Add any newly discovered technical debt or follow-up tasks to `Backlog`.
3. Update `docs/dev/CODE.md` if you added new services, tables, or changed architectural invariants.
