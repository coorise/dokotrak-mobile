# Commit: Core Foundation — Theme, i18n, Models, and Industrial Parsers

- **ID**: `T-001`
- **Group**: `foundation`
- **Timestamp**: `2026-12-21 19:30`
- **Author**: Antigravity

---

## Previous Context
The legacy DokoTrak prototype ran a multi-service client-server architecture (`Sodular` BaaS + MongoDB + FastAPI `dokotrak_bot` + Next.js WebView + `proot` Ubuntu on Android), which was too complex to install and caused high latency on mobile. We started fresh inside the Flutter 3.50.3 / Dart 3.14.3 project to build a 100% local, single-install native cross-platform app.

## Current Implementation
- **Dependencies**: Added `shadcn_ui`, `tostore`, `llamadart`, `dio`, `path_provider`, `file_picker` (v13), `image_picker`, `archive`, `uuid`, `flutter_tts`, `speech_to_text`, `syncfusion_flutter_pdf`, `gpt_markdown`, `intl`, `shared_preferences`, `material_ui`, `xml`, `crypto`.
- **Android Configuration**: Set `minSdk = 24`, `ndkVersion = "28.2.13676358"`, `kotlin.incremental=false` in `android/gradle.properties` (fixes Windows cross-drive Kotlin cache locks), and added `INTERNET`, `RECORD_AUDIO`, `CAMERA`, `READ_MEDIA_IMAGES`, and optional `libOpenCL.so` in `AndroidManifest.xml`.
- **Theme & i18n**:
  - `lib/core/theme/app_theme.dart`: Obsidian dark (`#090D16` / `#111827` / `#5B6EF5` indigo) and crisp light `ShadThemeData`.
  - `lib/core/l10n/app_strings.dart`: Full reactive `en` / `fr` string dictionary.
- **Domain & Config Models**:
  - `lib/models/domain_models.dart`: `Catalog`, `Instrument` (with `toCertifiedCard()`), `StoredFile`, `RagCitation`, `ToolCallRecord`, `ChatConversation`, `ChatMessage` (with `tokenCount`, `elapsedMs`, `estimateTokens()`), `UserProfile`.
  - `lib/models/model_config.dart`: `ModelRole` (`text`, `vision`, `embedding`, `tts`, `stt`, `decision`), `ProviderType`, `InstalledModel`, `ExternalProviderConfig`, `InferenceSettings`, `HfModelInfo`, `HfModelFile`, `ModelDownloadProgress`, `CuratedModels`.
- **Industrial Utilities**:
  - `lib/core/utils/prompt_normalizer.dart`: ISA-5.1 TAG extraction, Siemens S7/IEC address extraction (`(?<![A-Za-z0-9_%])` lookbehind for `%I10.0`), `%I`↔`E` / `%Q`↔`A` / `PIW`↔`PEW`↔`%IW` expansion, bilingual FR/EN industrial synonyms, and anaphora follow-up tag inheritance.
  - `lib/core/utils/document_parser.dart`: Pure-Dart extractor for PDF, DOCX (zip+XML), TXT, MD, CSV, JSON + 700-char overlapping chunker preserving table headers.

## Next Implementation
- Build the embedded `ToStore` NoSQL + NGH Vector database service and `.dokotrak` ZIP backup/restore storage layer (`T-002`).
