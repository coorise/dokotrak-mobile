# Commit: Hugging Face GGUF Explorer & 4-Way Parallel Resumable Downloader

- **ID**: `T-004`
- **Group**: `ai_engine`
- **Timestamp**: `2026-12-21 22:05` (updated `2026-12-22 02:30`)
- **Author**: Antigravity

---

## Previous Context
Users needed an in-app way to discover, inspect quantizations/`mmproj` files, and download small GGUF models directly on mobile without external tools. The initial single-stream `dio.download` suffered from frozen UI progress (missing `AnimatedBuilder`) and single-connection CDN throttling.

## Current Implementation
- **`lib/services/huggingface_service.dart`**:
  - `searchModels()`: Queries Hugging Face Hub API with `filter=gguf`, pipeline filters (`image-text-to-text`, `text-generation`, `feature-extraction`, `automatic-speech-recognition`, `text-to-speech`, `text-classification`), sorting (`trendingScore`, `lastModified`, `downloads`), parameter size filtering (`≤1B`, `≤3B`, `≤7B`, `Any`), and optional `Authorization: Bearer <hfToken>`.
  - Auto-detects roles including `d1-omni` / `laya` → `ModelRole.decision`.
  - `listGgufFiles()` & `pickRecommendedFiles()`: Detects `.gguf` weights + `mmproj` vision projectors, auto-picking `Q4_K_M` + `mmproj F16/FP16`.
  - **4-Way Parallel HTTP Range Downloader**: Probes redirects & `Accept-Ranges: bytes`, pre-allocates `.part` file, splits files ≥ 8 MB into 4 concurrent range workers with `.meta.json` checkpoints every 512 KB, supports true **Pause / Resume / Cancel** via `DownloadController`, and computes smoothed real-time speed (`bytesPerSec`) and ETA.
- **`lib/ui/settings/hf_explorer_screen.dart`**:
  - Wrapped in `AnimatedBuilder(animation: widget.appState)` for live progress repaints.
  - Displays curated defaults (`LiquidAI/LFM3-VL-2B-GGUF`, `Qwen/Qwen3-Embedding-0.6B-GGUF`, `LiquidAI/d1-omni-600M-GGUF`, `fr0stbit3/laya-gguf`, `Qwen/Qwen2.5-1.5B-Instruct-GGUF`, `SmolLM2-360M`).
  - Live download banner with progress bar, `MB / GB (%)`, speed (`MB/s`), ETA, and Pause/Resume/Cancel buttons (also mirrored as a slim bar in `MainShell`).

## Next Implementation
- Complete the full ShadCN UI/UX across Onboarding, Home, Semantic Search, Instrument Detail, Chat, Profile, and Settings (`T-005`).
- Future backlog: add 256 KB in-memory write buffering before `RandomAccessFile.writeFrom` (`T-014`).
