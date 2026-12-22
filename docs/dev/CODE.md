# DokoTrak — Deep Code Reference (`lib/` & `tool/`)

This document dives into the exact classes, data structures, control flow, algorithms, and package integration details of **DokoTrak (`com.iautec.dokotrak`)**.

---

## 1. Boot & Navigation Flow (`lib/main.dart`, `lib/state/app_state.dart`)

```text
main()
 └─ WidgetsFlutterBinding.ensureInitialized()
 └─ AppState().init()
     ├─ SharedPreferences.getInstance()
     ├─ licenseService.init(prefs)          # Validates stored DKTK key + updates anti-rollback UTC watermark
     ├─ storageService.init()               # Creates dokotrak_data/{files,images,models,backups}
     ├─ dbService.init()                    # Opens ToStore('dokotrak_local') with 7 TableSchemas
     ├─ _loadPrefs()                        # Restores theme, lang, UserProfile, InferenceSettings
     ├─ refreshAllData()                    # Loads catalogs, instruments, files, models, conversations, stats
     ├─ _prewarmResidentModels()            # Background non-blocking load of active Chat/VL + Embedding GGUFs
     └─ Timer.periodic(60s)                 # Revalidates license; auto-routes to LicenseActivationScreen on expiry
 └─ runApp(DokoTrakApp(appState))
     └─ AnimatedBuilder(animation: appState)
         └─ ShadApp(theme: AppTheme.light(), darkTheme: AppTheme.dark(), themeMode: appState.themeMode)
             ├─ !appState.isLicensed        → LicenseActivationScreen
             ├─ !appState.onboardingCompleted → GetStartedScreen
             └─ else                        → MainShell (Home | AI Chat | Profile)
```

---

## 2. State Management (`lib/state/app_state.dart`)

`AppState extends ChangeNotifier` is the single source of truth injected down the widget tree. Key responsibilities:

- **Vision Capability Detection (`activeChatSupportsVision`)**:
  - For `ProviderType.localLlama`: checks `activeLocalChatModel.supportsVision || role == ModelRole.vision`.
  - For `ProviderType.openAiCompatible`: inspects `externalProvider.chatModel` for `vl`, `vision`, `4o`, `gemini`, `claude`, `llava`.
  - `ChatScreen` reads this getter to show/hide the image picker button and restrict `FilePicker` extensions.
- **Context Accounting & Auto-Compaction**:
  - `activeContextTokensUsed` sums estimated system prompt tokens + all `activeMessages` (`tokenCount` + `thinking` tokens).
  - `compactActiveConversationIfNeeded({bool force = false})` triggers automatically inside `sendChatMessage()` when `activeContextUsageRatio >= compactionThresholdPercent / 100`. Older turns are summarized into a single `[Compacted Context Summary]` message, old rows are deleted from `ToStore`, and `llmService.resetChatSession()` clears the KV cache.
- **Edit-and-Truncate (`editAndResendMessage`)**:
  - Finds `targetMessage` index in `activeMessages`, calls `llmService.resetChatSession()`, deletes `targetMessage` and every subsequent message from `ToStore` via `dbService.deleteMessageById(id)`, truncates `activeMessages`, and calls `sendChatMessage(...)` with the edited prompt.
- **Session-Scoped Document Attachment (`attachSessionDocument`)**:
  - Copies file to managed storage, calls `ragService.indexSessionDocument(conversationId: ...)`, tracks filename in `sessionAttachedDocNames[convId]`, and refreshes state.

---

## 3. Embedded Database (`lib/services/database_service.dart`)

Powered by **`tostore ^3.6.6`**. All tables use `PrimaryKeyConfig(name: 'id', type: PrimaryKeyType.none)` with UUIDv4 strings.

### Vector Table (`doc_chunks`)
```dart
FieldSchema(
  name: 'embedding',
  type: DataType.vector,
  nullable: false,
  vectorConfig: VectorFieldConfig(dimensions: 256),
),
indexes: [
  IndexSchema(
    fields: ['embedding'],
    type: IndexType.vector,
    vectorConfig: VectorIndexConfig(
      indexType: VectorIndexType.ngh,
      distanceMetric: VectorDistanceMetric.cosine,
    ),
  ),
],
```
- Writes wrap `List<double>` in `VectorData.fromList(embedding)`.
- Vector retrieval uses `db.vectorSearch('doc_chunks', fieldName: 'embedding', queryVector: VectorData.fromList(q), topK: k)`, then fetches chunk metadata rows by `hit.primaryKey` (excluding the vector blob via `.select([...])` for speed).

---

## 4. Hybrid RAG Pipeline (`lib/services/rag_service.dart`, `lib/core/utils/`)

### Document Parsing & Chunking (`document_parser.dart`)
- **PDF**: `syncfusion_flutter_pdf` (`PdfDocument` + `PdfTextExtractor` per page, inserting `--- Page N ---` section markers).
- **DOCX**: `archive` (`ZipDecoder`) reading `word/document.xml` + `xml` (`XmlDocument.parse`) extracting `<p>` paragraphs and `<tr>`/`<tc>` table rows joined by ` | `.
- **Chunking (`chunkText`)**: Splits into ~700-char chunks with 2-line overlap, prepending `[Document: <name> / <section>]` and repeating any active table header (`[Header] ...`) at the top of continuation chunks.

### Vector Normalization & Offline Fallback (`rag_service.dart`)
- `_embedText(text, settings)`: Calls `llm.computeEmbedding(...)` (local `llamadart` Qwen3-Embedding or external `/v1/embeddings`).
  - If returned, `_normalizeVector(raw)` slices/pads to 256 dimensions (Matryoshka-compatible) and L2-normalizes.
  - If no embedding model is loaded, `_fallbackEmbedding(text)` computes a deterministic 256-dim L2-normalized FNV-1a token + character trigram vector so `ToStore` ANN search always functions offline.

### Reciprocal Rank Fusion (`search`)
1. Filters out `session_doc` chunks belonging to *other* conversations.
2. Runs `db.vectorSearchChunks(queryVec, topK: k * 2)`.
3. Runs `_scoreBm25(eligibleChunks, queryTokens, techTags)` (`k1 = 1.4, b = 0.75`) with `+4.5` exact hit bonus for ISA-5.1 TAGs and Siemens S7/IEC equivalents (`PromptNormalizer.expandSiemensEquivalents`).
4. Fuses ranks via `RRF (K = 60)` with `1.8×` (vector) and `2.0×` (BM25) priority boost for current-conversation `session_doc` chunks.

---

## 5. LLM Inference & Resident KV-Cache (`lib/services/llm_service.dart`)

### Loading Local Models (`loadLocalChatModel`)
```dart
final model = LlamaModel(
  ModelSource.path(modelPath),
  projector: hasProj ? ModelSource.path(mmprojPath) : null,
);
final params = ModelParams(
  contextSize: contextSize,
  device: gpuLayers > 0 ? ComputeDevice.auto : ComputeDevice.cpu,
  gpuLayers: gpuLayers,
  numberOfThreads: optimalThreads,
  numberOfThreadsBatch: optimalThreads,
  batchSize: batchSize,
  microBatchSize: microBatchSize,
  useMmap: useMmap,
  flashAttention: kv != KvCacheType.f16 ? FlashAttention.enabled : fa,
  cacheTypeK: kv,
  cacheTypeV: kv,
);
_chatEngine = await LlamaEngine.load(model, params: params);
```
> **Important `llama.cpp` invariant**: Non-`f16` KV cache (`q8_0`, `q4_0`) requires `FlashAttention.enabled`. `loadLocalChatModel` automatically enforces this so users cannot accidentally crash model load with an invalid combo.

### Persistent Resident `ChatSession`
`_activeSession` is reused across consecutive turns when `(conversationId, systemPrompt)` match, keeping the KV cache warm in memory. Streaming reads **both** `delta.thinking` (native `llamadart` extension) and `<think>...</think>` inside `delta.content`, and forwards `enableThinking` (`false` by default for fast mobile replies; always `false` on `casual_chat`).

---

## 6. Orchestrator & Strict Relevance (`lib/services/agent_service.dart`)

- `routeIntent(...)`: Classifies queries in `<1 ms` into `casual_chat`, `instrument_db`, `rag_docs`, or `full_agent`.
- `searchInstrumentsLocal(...)`:
  1. Checks for **exact instrument name or TAG substring match** first; if found, returns only those exact instruments (prevents unrelated instruments sharing a generic word like `"instrument"` or `"ACU-PLC-01"` in `DEVICE` from polluting prompt & citations).
  2. Falls back to scored matching (filtering `_queryStopwords`, threshold `>= 4.0`, keeping items within `60%` of top score).

---

## 7. 4-Way Parallel Resumable Downloader (`lib/services/huggingface_service.dart`)

- `_probeUrl(startUri, hfToken)`: Follows up to 10 `HEAD` redirects (only sending `Authorization` to `huggingface.co`, never leaking tokens to third-party CDN hosts) to obtain `finalUri`, `totalBytes`, and `supportsRange`.
- Files `>= 8 MB` with `Accept-Ranges: bytes` are split into 4 segments (`{'start', 'end', 'current'}`), pre-allocated in `<dest>.part`, and written concurrently via `RandomAccessFile` with `.meta.json` checkpoints every 512 KB.
- `DownloadController` tracks active `HttpClient` instances; `pause()` force-closes sockets and throws `DownloadPausedException` while preserving `.part` + `.meta.json`; `cancel()` deletes partial files.

---

## 8. Offline License Codec (`lib/core/security/license_codec.dart`, `tool/license_keygen.dart`)

- Pure Dart (zero `flutter` imports) so both the Flutter app and `dart run tool/license_keygen.dart` execute the identical HMAC-SHA256 + Crockford Base32 encoding/decoding logic.
- `LicenseService` (`lib/services/license_service.dart`) maintains `dokotrak_last_seen_utc_ms` so `effectiveNowUtc = max(now, lastSeen)` prevents clock-rollback tampering.

---

## 9. Critical Platform & Package Gotchas

1. **Flutter 3.50+ `material_ui` migration**: `package:flutter/material.dart` is deprecated in Flutter 3.50 and its `ThemeMode` conflicts with `shadcn_ui`'s `material_ui` `ThemeMode`. **Always import `package:material_ui/material_ui.dart`**.
2. **`shadcn_ui` `ShadButton` flex crash**: `ShadButton` passes unbounded horizontal constraints to its `child`. **Never place `Flexible` or `Expanded` inside a `ShadButton`'s `child`** — use `ShadButton(leading: Icon(...), child: Text(...))` instead.
3. **`file_picker` v13 breaking change**: `FilePicker.platform.pickFiles(...)` was removed. Use `FilePicker.pickFile(...)` (returns `Future<PlatformFile?>`) or `FilePicker.pickFiles(...)`.
4. **Windows Gradle Kotlin cache**: Keep `kotlin.incremental=false` in `android/gradle.properties` to prevent cross-drive incremental cache lock errors (`C:` pub cache vs `D:` project).
