# DokoTrak (`com.iautec.dokotrak`) — Engineering Kanban Board

> Internal Scrum/Agile memory board for developers and AI coding agents.
> Read this file first before picking up any task, then inspect the relevant commit logs under `.commits/<group>/`.

---

## Backlog

| ID | Author | Date-Hour | Item | Group | Notes |
|---|---|---|---|---|---|
| T-011 | Team / AI | 2026-12-22 17:30 | Native `llamadart` `DecisionEngine.systemOne` integration for Laya models | `ai_engine` | Bind `DecisionEngine.load(DecisionModel(encoder, head))` when a `.safetensors` head is present alongside a Laya GGUF (e.g. `fr0stbit3/laya-gguf`). |
| T-012 | Team / AI | 2026-12-22 17:30 | Native on-device `llamadart` TTS & STT GGUF runtime integration | `ai_engine` | Wire `llamadart`'s `SpeechToText` / `TextToSpeech` engines as optional alternatives to system `flutter_tts` / `speech_to_text`. |
| T-013 | Team / AI | 2026-12-22 17:30 | 2×2 image tile splitting for dense P&ID & electrical wiring schematics | `ai_engine` | Port `dokotrak_bot`'s `split_image_for_vision` (full image + 4 high-res crops) for small terminal pin / TAG legibility. |
| T-014 | Team / AI | 2026-12-22 17:30 | Buffered 256 KB disk writes for `HuggingFaceService` range downloads | `ai_engine` | Batch network chunks in memory before `RandomAccessFile.writeFrom` to reduce virtual disk syscalls on low-end flash storage. |
| T-015 | Team / AI | 2026-12-22 17:30 | Production signing secret rotation & Android release keystore setup | `licensing` | Replace `_defaultSecret` in `license_codec.dart` via `--dart-define` / env secret and configure release `signingConfigs` in `android/app/build.gradle.kts`. |
| T-016 | Team / AI | 2026-12-22 17:30 | Windows / iOS / macOS desktop & mobile release packaging | `release` | Build signed ARM64 APK/AAB, Windows MSIX/EXE installer, and iOS IPA. |

---

## Implementing

| ID | Author | Date-Hour | Item | Group | Notes |
|---|---|---|---|---|---|
| — | — | — | *(No active tasks in progress)* | — | Pick next ticket from Backlog above. |

---

## Done

| ID | Author | Date-Hour | Item | Group | Notes |
|---|---|---|---|---|---|
| T-001 | Antigravity | 2026-12-21 19:30 | Core foundation: Flutter 3.50 setup, ShadCN theme, EN/FR i18n, domain models, parsers | `foundation` | `.commits/foundation/20261221_1930-core_models_theme_i18n.md` |
| T-002 | Antigravity | 2026-12-21 19:45 | Embedded `ToStore` NoSQL + 256-dim NGH vector DB, file storage, `.dokotrak` ZIP backup/restore | `storage` | `.commits/storage/20261221_1945-tostore_vector_db_and_backup.md` |
| T-003 | Antigravity | 2026-12-21 20:15 | Provider-agnostic `LlmService` (`llamadart` + OpenAI SSE), Hybrid RAG (`RRF K=60`), `AgentService` | `ai_engine` | `.commits/ai_engine/20261221_2015-llamadart_openai_rag_agent.md` |
| T-004 | Antigravity | 2026-12-21 22:05 | Hugging Face GGUF Explorer (VL/Text/Embed/STT/TTS/Decision + Date/Size filters) & 4-way parallel resumable downloader | `ai_engine` | `.commits/ai_engine/20261221_2205-hf_explorer_parallel_downloader.md` |
| T-005 | Antigravity | 2026-12-22 02:10 | Full UI/UX: Onboarding, Brand Navbar + Semantic Search Modal, Home, Instrument Detail carousel, Chat (Orchestrator, KV-cache, Fast/Think, clickable citations, edit/truncate), Profile, 4-tab Settings | `ui_ux` | `.commits/ui_ux/20261222_0210-shell_home_search_detail_chat_settings.md` |
| T-006 | Antigravity | 2026-12-22 14:20 | Rename package to `com.iautec.dokotrak`, Offline HMAC-SHA256 License CLI + Activation gate + Settings renewal, Emulator screenshots & Docs (`README.md`, `docs/dev`, `docs/customer`) | `licensing` | `.commits/licensing/20261222_1420-package_rename_license_cli_and_docs.md` |
| T-007 | Antigravity | 2026-12-22 23:45 | Restored & upgraded Bulk Import (CSV + Excel `.xlsx`, Paste CSV, Manual table, Templates, Live preview) for both Instruments & Catalogs | `desktop_manager` | `.commits/desktop_manager/20261222_2345-bulk_import_and_projects_manager.md` |
| T-008 | Antigravity | 2026-12-22 23:45 | **DokoTrak Projects Manager** (`com.iautec.dokotrak.manager`, `lib/main_manager.dart`): Desktop multi-workspace admin (Overview, Workspaces, Isolated Workspace Editor, License Manager GUI, `.workspaces.dokotrak` global backup/restore) verified live on Windows | `desktop_manager` | `.commits/desktop_manager/20261222_2345-bulk_import_and_projects_manager.md` |
| T-009 | Antigravity | 2026-12-23 00:50 | Projects Manager Admin Guide (`docs/dev/ADMIN_GUIDE.md`), official DokoTrak logo & native app icons (Android/Windows/iOS/macOS/Web), and responsive Mobile/Tablet/Desktop layouts (`Responsive`, adaptive grids & nav rails) | `desktop_manager` | `.commits/desktop_manager/20261223_0050-admin_guide_branding_and_responsive_ui.md` |
| T-010 | Antigravity | 2026-12-23 01:30 | Configurable Models/Media/Data storage paths, OS-agnostic `DOKOTRAK_ROOT_PATH` / token backup refactoring (`StoragePathResolver`), smart Export/Import dialogs, and full `autoscan` → `dokotrak` / `dokotrak_manager` rename | `storage` | `.commits/storage/20261223_0130-portable_storage_paths_and_dokotrak_rename.md` |
