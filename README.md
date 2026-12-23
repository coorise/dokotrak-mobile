# DokoTrak (`com.iautec.dokotrak`)

**DokoTrak** is a 100% local, offline-ready, cross-platform Flutter & Dart application for **industrial instrumentation tracking, document RAG, and on-device multimodal AI assistance** (built by IAUTEC).

It replaces legacy client-server + proot mobile deployments with a single native app powered by:

- **`tostore`**: Embedded NoSQL + NGH dense vector database for instruments, catalogs, chats, and RAG chunks.
- **`llamadart`**: Native on-device `llama.cpp` GGUF inference (Text, Vision via `mmproj`, Embeddings, and Decision routing) with persistent KV-cached chat sessions.
- **Provider-Agnostic External API**: Pure-Dart OpenAI-compatible SSE streaming client (Ollama, LM Studio, OpenAI, Groq, OpenRouter, etc.).
- **`shadcn_ui`**: Modern responsive dark/light UI with EN/FR localization.
- **Offline Cryptographic Licensing**: Signed `DKTK-...` activation keys with expiration or perpetual support and anti-clock-rollback protection.

---

## Prerequisites

- **Flutter SDK**: `>= 3.50.0` (channel `stable`)
- **Dart SDK**: `>= 3.14.0`
- **Android Toolchain**:
  - Android SDK with **API 36** (`minSdk = 24`)
  - **Android NDK `28.2.13676358`**
  - Java 17 (JDK 17)
- **Optional (Desktop/iOS)**:
  - Visual Studio 2022 (Desktop development with C++) + **`nuget.exe` on `PATH`** (required by `flutter_tts` on Windows; download from `https://dist.nuget.org/win-x86-commandline/latest/nuget.exe`)
  - Xcode for iOS / macOS builds

---

## Project Structure

```text
dokotrak-mobile/
├── android/                          # Android project (applicationId: com.iautec.dokotrak)
├── ios/                              # iOS project (bundleId: com.iautec.dokotrak)
├── tool/
│   └── license_keygen.dart           # CLI tool to generate & verify DKTK license keys
├── .commits/
│   ├── BOARD.md                      # Scrum/Kanban memory board (Backlog / Implementing / Done)
│   └── <group>/<timestamp>-<name>.md # Timestamped internal memory commits
├── docs/
│   ├── assets/images/                # App walkthrough screenshots
│   ├── dev/
│   │   ├── ARCHITECTURE.md           # Developer technical architecture & implementation guide
│   │   ├── CODE.md                   # Deep code-level reference (classes, algorithms, gotchas)
│   │   ├── INSTRUCTIONS.md           # AI coding agent handoff & MCP tools guide
│   │   └── LICENSE_SYSTEM.md         # Offline HMAC-SHA256 license specification & CLI guide
│   └── customer/
│       └── USER_GUIDE.md             # Hands-on customer guide with screenshots
├── lib/
│   ├── main.dart                     # Single-workspace App entrypoint (com.iautec.dokotrak)
│   ├── main_manager.dart             # Desktop Projects Manager entrypoint (com.iautec.dokotrak.manager)
│   ├── manager/                      # Multi-workspace admin dashboard, license GUI & .workspaces.dokotrak
│   ├── core/
│   │   ├── l10n/app_strings.dart     # EN / FR localization dictionary
│   │   ├── security/license_codec.dart # Shared pure-Dart HMAC-SHA256 license codec
│   │   ├── theme/app_theme.dart      # ShadCN dark & light themes
│   │   └── utils/
│   │       ├── bulk_import_parser.dart # CSV & Excel (.xlsx) parser for bulk catalogs/instruments
│   │       ├── document_parser.dart  # PDF, DOCX, TXT, MD, CSV, JSON extractor & chunker
│   │       └── prompt_normalizer.dart# ISA-5.1 TAG & Siemens S7/IEC address normalizer
│   ├── models/
│   │   ├── domain_models.dart        # Catalog, Instrument, StoredFile, Chat, Citations, Profile
│   │   └── model_config.dart         # ModelRole, InstalledModel, InferenceSettings, HF models
│   ├── services/
│   │   ├── agent_service.dart        # Orchestrator router & industrial AI agent
│   │   ├── database_service.dart     # ToStore NoSQL + 256-dim NGH vector database
│   │   ├── file_storage_service.dart # Local managed files & .dokotrak ZIP backup/restore
│   │   ├── huggingface_service.dart  # HF Hub search + 4-way parallel resumable downloader
│   │   ├── license_service.dart      # On-device activation & anti-rollback expiration guard
│   │   ├── llm_service.dart          # LlamaDart + OpenAI-compatible streaming, TTS & STT
│   │   └── rag_service.dart          # Hybrid RAG (ToStore Vector + BM25 + RRF K=60)
│   ├── state/app_state.dart          # Central ChangeNotifier state & lifecycle coordinator
│   └── ui/
│       ├── onboarding/               # LicenseActivationScreen & GetStartedScreen
│       ├── shell/                    # MainShell (navbar + bottom nav) & SemanticSearchModal
│       ├── home/                     # HomeScreen & InstrumentDetailScreen (image carousel)
│       ├── chat/                     # ChatScreen (streaming, citations, reasoning, edit)
│       ├── profile/                  # ProfileScreen (stats, avatar, quick backup/restore)
│       └── settings/                 # SettingsScreen (4 tabs) & HfExplorerScreen
└── test/widget_test.dart             # Unit tests (PromptNormalizer, DocumentParser, LicenseCodec)
```

---

## Commands to Run

### 1. Clone the Repository

```bash
# Clone main (stable)
git clone https://github.com/coorise/dokotrak-mobile.git
cd dokotrak-mobile

# Or clone the dev branch directly
git clone -b dev https://github.com/coorise/dokotrak-mobile.git
cd dokotrak-mobile
```

### 2. Install Dependencies

```bash
flutter pub get
```

### 3. Run Static Analysis & Unit Tests

```bash
flutter analyze --no-fatal-infos
flutter test
```

### 4. Generate a License Key (Required on First Launch)

```bash
# Perpetual (unlimited) key
dart run tool/license_keygen.dart --unlimited

# Expiring key (30 days from today)
dart run tool/license_keygen.dart --days 30

# Expiring key on a specific UTC date
dart run tool/license_keygen.dart --until 2027-12-31

# Batch generate 5 keys
dart run tool/license_keygen.dart --days 90 --count 5

# Verify an existing key
dart run tool/license_keygen.dart --verify DKTK-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX
```

### 5. Run on a Connected Device or Emulator

```bash
# List all connected devices and their IDs
flutter devices

# (Optional) List & launch an Android emulator if none is running
flutter emulators
flutter emulators --launch <emulator-id>

# Run on a specific device using its device ID (-d)
flutter run -d <device-id>

# Examples:
flutter run -d emulator-5554        # Android emulator
flutter run -d windows              # Windows desktop
flutter run -d <phone-serial-id>    # Physical USB/Wi-Fi Android device
```

### 6. Run & Build DokoTrak Projects Manager (Desktop Multi-Workspace Admin)

**DokoTrak Projects Manager** (`com.iautec.dokotrak.manager`) lets you manage multiple isolated customer workspaces, bulk-import catalogs & instruments (CSV / Excel `.xlsx`), test RAG + AI chat, issue license keys via GUI, export ship-ready `.dokotrak` customer bundles, and back up/restore all workspaces as `.workspaces.dokotrak`.

```bash
# Run DokoTrak Projects Manager on Windows (or -d macos / -d linux)
flutter run -d windows -t lib/main_manager.dart

# Build standalone Windows desktop binary for Projects Manager (outputs dokotrak_manager.exe)
# PowerShell:
$env:DOKOTRAK_BINARY_NAME="dokotrak_manager"; flutter build windows --release -t lib/main_manager.dart
# Bash (Linux/macOS):
DOKOTRAK_BINARY_NAME=dokotrak_manager flutter build linux --release -t lib/main_manager.dart
```

### 7. Build Android APK & Desktop Releases

```bash
# Android Debug APK (x86_64 Emulator)
flutter build apk --debug --target-platform android-x64

# Android Release APK (physical ARM64 phones)
flutter build apk --release --target-platform android-arm64

# Android Play Store App Bundle (AAB)
flutter build appbundle --release

# Windows Desktop (Single-Workspace App vs Projects Manager)
flutter build windows --release                      # Single-workspace app
flutter build windows --release -t lib/main_manager.dart  # Projects Manager

# Linux / macOS Desktop
flutter build linux --release -t lib/main_manager.dart
flutter build macos --release -t lib/main_manager.dart
```

### 8. Build Output Locations (Debug & Release by Platform)

| Platform | Debug Output Path | Release Output Path | What to Ship |
|---|---|---|---|
| **Android (APK)** | `build/app/outputs/flutter-apk/app-debug.apk` | `build/app/outputs/flutter-apk/app-release.apk` | Single `.apk` file |
| **Android (AAB)** | — | `build/app/outputs/bundle/release/app-release.aab` | Single `.aab` file (Play Store) |
| **Windows (x64)** | `build/windows/x64/runner/Debug/` | `build/windows/x64/runner/Release/` | **Entire folder** (`dokotrak.exe` or `dokotrak_manager.exe` + `data/` + all `.dll`s) |
| **Linux (x64)** | `build/linux/x64/debug/bundle/` | `build/linux/x64/release/bundle/` | **Entire `bundle/` folder** (`dokotrak` or `dokotrak_manager` + `data/` + `lib/`) |
| **macOS** | `build/macos/Build/Products/Debug/dokotrak.app` | `build/macos/Build/Products/Release/dokotrak.app` | `.app` bundle (or DMG) |
| **iOS** | `build/ios/iphoneos/Runner.app` | `build/ios/ipa/*.ipa` (`flutter build ipa`) | Signed `.ipa` archive |
| **Web** | — | `build/web/` (`flutter build web --release`) | Static `build/web/` directory |

> **Windows Tip**: Always zip or package the **entire** `build/windows/x64/runner/Release/` directory (including `data/` and all `.dll` files such as `flutter_windows.dll` and `llamadart.dll`) — copying only `dokotrak.exe` / `dokotrak_manager.exe` by itself will fail to launch.

---

## Documentation

- **Developer Architecture Guide**: [docs/dev/ARCHITECTURE.md](docs/dev/ARCHITECTURE.md)
- **Deep Code Reference**: [docs/dev/CODE.md](docs/dev/CODE.md)
- **Projects Manager Admin Guide**: [docs/dev/ADMIN_GUIDE.md](docs/dev/ADMIN_GUIDE.md)
- **AI Coding Agent Instructions & MCP Tools**: [docs/dev/INSTRUCTIONS.md](docs/dev/INSTRUCTIONS.md)
- **License Key System & CLI Reference**: [docs/dev/LICENSE_SYSTEM.md](docs/dev/LICENSE_SYSTEM.md)
- **Customer Hands-On User Guide**: [docs/customer/USER_GUIDE.md](docs/customer/USER_GUIDE.md)
- **Internal Memory & Kanban Board**: [.commits/BOARD.md](.commits/BOARD.md)
