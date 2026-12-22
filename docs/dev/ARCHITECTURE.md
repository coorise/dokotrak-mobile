# DokoTrak — Developer Architecture & Implementation Guide

Package ID: **`com.iautec.dokotrak`**

## 1. Architectural Shift (Local-First Single Bundle)

Previous prototypes relied on a multi-process client-server stack (`Sodular` BaaS + MongoDB + FastAPI `dokotrak_bot` + `proot` Ubuntu on Android). DokoTrak consolidates the entire stack into a single native Flutter/Dart application:

| Legacy Component | New Native Local Component |
|---|---|
| Sodular BaaS + MongoDB | `ToStore` (`lib/services/database_service.dart`) |
| External Vector Index (`embeddings.npy`) | `ToStore` NGH Dense Vector Index (`doc_chunks.embedding`) |
| FastAPI `dokotrak_bot` | `AgentService` + `RagService` + `PromptNormalizer` |
| Ollama / External Server Only | `llamadart` (`llama.cpp` GGUF) **+** OpenAI-compatible HTTP SSE |
| Next.js WebView | Native Flutter + `shadcn_ui` (`ShadApp`) |
| Server Admin Panel | Local Settings Hub (`Catalogs & Instruments`, `AI Models`, `Preferences`, `Backup & Data`) |

---

## 2. Data Layer (`ToStore` NoSQL + Vector DB)

`DatabaseService` opens a local embedded `ToStore` instance under `<AppDocuments>/dokotrak_db/dokotrak_local`.

### Tables
- **`catalogs`**: Hierarchical taxonomy (`id`, `name`, `description`, `parent_id`, `image_path`, `fields_json`).
- **`instruments`**: Industrial equipment records (`id`, `name`, `description`, `catalog_id`, `banner_image_path`, `images_json`, `files_json`, `fields_json`, `indexed_at`).
- **`files`**: Managed document metadata (`id`, `name`, `original_name`, `ext`, `size`, `local_path`, `instrument_id`, `is_indexed`, `chunk_count`).
- **`doc_chunks`**: Unified RAG index with a **256-dim `DataType.vector`** column and **`VectorIndexType.ngh`** (`VectorDistanceMetric.cosine`). Stores:
  - `source_type = 'instrument'` (certified instrument spec cards)
  - `source_type = 'file'` (parsed PDF/DOCX/TXT/MD/CSV chunks)
  - `source_type = 'session_doc'` (documents uploaded inside a specific chat conversation, scoped by `source_id = 'session:<conversationId>'`)
- **`conversations` & `messages`**: Persistent chat history including `thinking`, `citations_json`, `tools_json`, `token_count`, and `elapsed_ms`.
- **`installed_models`**: Locally downloaded or registered GGUF models with `role`, `file_path`, `mmproj_path`, `quantization`, and `supports_vision`.

---

## 3. Inference Engine (`LlmService`) & Latency Optimizations

`LlmService` abstracts local `llamadart` execution and external OpenAI-compatible endpoints behind a single `Stream<LlmStreamEvent>` interface.

### Persistent Resident `ChatSession`
To avoid re-prefilling the system prompt and conversation history on every turn, `LlmService` caches an active `ChatSession` keyed by `(conversationId, systemPrompt)`:
- Follow-up turns reuse the warm `llama.cpp` KV cache directly.
- `resetChatSession()` is invoked only on conversation switch, message edit/truncation, context compaction, or model reload.

### Startup Pre-Warm & `ModelParams` Tuning
- `AppState.init()` pre-loads active Chat/VL and Embedding models in the background on app launch.
- Configurable runtime parameters in `InferenceSettings` map directly to `llamadart`'s `ModelParams`:
  - `flashAttention` (`FlashAttention.enabled` / `auto` / `disabled`)
  - `kvCacheType` (`KvCacheType.q8_0` / `q4_0` / `f16`; automatically enforces `FlashAttention.enabled` when non-F16)
  - `contextSize` (unbounded numeric input + 4K–128K presets)
  - `numberOfThreads` & `numberOfThreadsBatch`
  - `gpuLayers` (`0` = CPU-only, `1..99` = GPU offload)
  - `batchSize` (`n_batch`) & `microBatchSize` (`n_ubatch`)
  - `useMmap`, `maxTokens`, `enableThinking`, and `reasoningBudget`

### Thinking Stream Handling
`LlmService._streamLocalLlama` reads both `delta.thinking` (native `llamadart` field) and `<think>...</think>` tags in `delta.content`, routing them cleanly to the collapsible Thinking panel. `casual_chat` turns force `enableThinking: false` for fast responses.

---

## 4. Orchestrator & Hybrid RAG (`AgentService` + `RagService`)

### Orchestrator Routing
`AgentService.routeIntent` classifies each incoming message into one of four routes before attaching any context:
1. **`casual_chat`**: Greetings/chitchat with no technical TAGs, PLC addresses, or industrial keywords → zero RAG, zero DB context, fast direct LLM response.
2. **`instrument_db`**: Queries mentioning exact instrument names, ISA-5.1 TAGs (`14 PDT 0901A`), Siemens S7/IEC addresses (`%I10.0` ↔ `E10.0`, `PIW256` ↔ `PEW256` ↔ `%IW256`), or industrial terms → strict relevance prefetch (exact name/TAG hit returns only that instrument to minimize prompt prefill and eliminate unrelated citations).
3. **`rag_docs`**: Queries referencing documents/manuals or chats with session-attached documents → Hybrid RAG search.
4. **`full_agent`**: Combined instrument + document queries.

### Hybrid RAG Pipeline (`RagService`)
1. **Document Parsing (`DocumentParser`)**: Extracts text from PDF (`syncfusion_flutter_pdf`), DOCX (`archive` + `xml`), TXT, MD, CSV, and JSON into ~700-char overlapping chunks while repeating detected table headers.
2. **Embeddings**: Uses active local GGUF embedding model (e.g., `Qwen3-Embedding-0.6B-GGUF`) or external `/v1/embeddings` projected & L2-normalized to 256 dims (Matryoshka-compatible), with an automatic deterministic 256-dim hashed n-gram fallback so vector search works immediately offline.
3. **Reciprocal Rank Fusion (`RRF K=60`)**: Combines `ToStore` NGH vector cosine hits + BM25 Okapi lexical scores + ISA-5.1/Siemens exact TAG bonuses + 2.0× priority boost for current-session documents.

---

## 5. High-Speed Resumable Hugging Face Downloader

`HuggingFaceService.downloadFile` implements a **4-connection parallel HTTP Range downloader**:
- Resolves Hugging Face `/resolve/main/...` redirects via `HEAD` probe and detects `Accept-Ranges: bytes`.
- Splits files ≥ 8 MB into 4 concurrent byte ranges written to a pre-allocated `.part` file via `RandomAccessFile`.
- Saves range offsets to `.meta.json` every 512 KB for true **Pause & Resume** without losing progress.
- Supports optional `Authorization: Bearer <hfToken>` for private/gated models.

---

## 6. Portable `.dokotrak` Backup & Restore

`FileStorageService.createBackupBundle` packages `manifest.json`, `database.json` (all `ToStore` tables), `preferences.json`, and all managed `files/` and `images/` into a single `.dokotrak` ZIP archive. Restoring rewrites file paths to the target device's app directory and re-indexes RAG chunks automatically.

---

## 7. Build Notes (Windows / Android)

- `android/app/build.gradle.kts` sets `minSdk = 24`, `ndkVersion = "28.2.13676358"`, and `applicationId = "com.iautec.dokotrak"`.
- `android/gradle.properties` sets `kotlin.incremental=false` to avoid cross-drive Kotlin incremental cache lock failures on Windows (`C:` pub cache vs `D:` workspace).
