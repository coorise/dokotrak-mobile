# Commit: Revamped ShadCN UI/UX — Shell, Home, Semantic Search, Detail, Chat, Profile & Settings

- **ID**: `T-005`
- **Group**: `ui_ux`
- **Timestamp**: `2026-12-22 02:10` (updated `2026-12-22 14:00`)
- **Author**: Antigravity

---

## Previous Context
With the local database, hybrid RAG, provider-agnostic LLM engine, and HF downloader operational (`T-001`–`T-004`), we built and iteratively refined the complete native ShadCN UI on `emulator-5554`, resolving `ShadButton` unbounded-flex layout crashes (never place `Flexible` inside `ShadButton.child`; use `leading:` instead) and pixel overflows.

## Current Implementation
- **`lib/ui/onboarding/get_started_screen.dart`**: 3-step onboarding with `.dokotrak` restore, primary VL/Text + `d1-omni-600M` Orchestrator model suggestions (or local GGUF pick / skip), and demo vs empty workspace init.
- **`lib/ui/shell/main_shell.dart` & `semantic_search_modal.dart`**:
  - Top Navbar: `DokoTrak` brand logo + clickable Search pill (opens `SemanticSearchModal` with instant auto-suggestions + `ToStore` hybrid Semantic Search), Day/Night theme switcher, `EN`/`FR` language pill, Settings gear.
  - Bottom Navigation: **Home**, **AI Chat**, **Profile**.
- **`lib/ui/home/home_screen.dart` & `instrument_detail_screen.dart`**:
  - Home: Catalogs filter with List/Grid toggle, Featured Instruments carousel, Instruments Grid/List + sorting.
  - Detail: Interactive **Main Image + Gallery Carousel** (`PageView` + thumbnails + `+ Add Photo`), copyable Specifications table, Attached Documents (Upload/Preview/RAG index/Delete), Related Instruments, and one-tap **Ask AI about this instrument**.
- **`lib/ui/chat/chat_screen.dart`**:
  - Header: Conversations drawer (with Pin/Rename/Delete), inline-editable Session Title, blue `+` New Chat button.
  - Sub-bar: Per-session LLM Model Selector, `Fast`/`Think` Reasoning toggle, live Context Usage meter (`Ctx used / max (%)`) + manual compact button.
  - Messages: `GptMarkdown`, collapsible Thinking panel, Orchestrator/Tool badges, **clickable Citation chips** (Instrument → Detail screen, File → Preview modal), bottom-left `tok • elapsed` badges, Edit-and-Resend on user messages, Stop Generation button, vision-gated image picker, session-scoped document attachment, and voice input/TTS output.
- **`lib/ui/profile/profile_screen.dart`**: Editable avatar & profile, 2×2 workspace KPI cards, Active AI Engine card, quick Backup/Restore, and Local Activity summary.
- **`lib/ui/settings/settings_screen.dart`**: 4 tabs (`Catalogs & Instruments` with dedicated searchable `Instruments` & `Catalogs` sub-tabs + full Instrument Editor with Main/Carousel images, docs & dynamic specs; `AI Models` with role switching; `Preferences` with 6 model role dropdowns, unbounded editable Context Window, Auto-Compaction, LlamaDart runtime params, Reasoning Budget, HF Token, Custom System Prompt; `Backup & Data` as the last tab).

## Next Implementation
- Rename package ID to `com.iautec.dokotrak`, build the offline cryptographic License Key CLI + Activation screen, capture emulator screenshots, and write developer/customer documentation (`T-006`).
