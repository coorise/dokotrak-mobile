# Commit: Provider-Agnostic LLM Engine, Hybrid RAG, Orchestrator, and KV-Cache Optimization

- **ID**: `T-003`
- **Group**: `ai_engine`
- **Timestamp**: `2026-12-21 20:15` (updated `2026-12-22 14:00`)
- **Author**: Antigravity

---

## Previous Context
Local `ToStore` NoSQL + NGH Vector storage and `.dokotrak` backup services were complete (`T-002`). Next was implementing on-device GGUF inference (`llamadart`), external OpenAI-compatible provider support, hybrid RAG, and an industrial agent that avoids unnecessary latency on casual queries.

## Current Implementation
- **`lib/services/llm_service.dart`**:
  - **Local (`llamadart 0.35.0`)**: Loads GGUF + optional `mmproj` projector via `LlamaEngine.load(LlamaModel(...), params: ModelParams(...))`. Exposes `flashAttention`, `cacheTypeK`/`V` (`q8_0`/`q4_0`/`f16`), `batchSize`, `microBatchSize`, `gpuLayers`, `numberOfThreads`, `useMmap`, `maxTokens`, `enableThinking`.
  - **Resident KV-Cached `ChatSession`**: Persists `_activeSession` keyed by `(conversationId, systemPrompt)` so follow-up turns reuse the warm `llama.cpp` KV cache instead of re-prefilling history. Reset via `resetChatSession()` on conversation switch, edit, compaction, or model reload.
  - **Thinking Stream**: Handles both native `delta.thinking` and `<think>...</think>` tags in `delta.content`, plus `cancelGeneration()`.
  - **External OpenAI-Compatible API**: Pure-Dart `dio` SSE streaming for `/v1/chat/completions` (with base64 vision), `/v1/embeddings`, and `/v1/models` discovery.
  - **Voice**: Wraps `flutter_tts` and `speech_to_text`.
- **`lib/services/rag_service.dart`**:
  - Indexes instruments, attached files, and chat-session-scoped documents (`sourceType = 'session_doc'`, `sourceId = 'session:<conversationId>'`).
  - Projects embeddings to 256-dim L2-normalized vectors with an offline deterministic FNV-1a hashed n-gram fallback.
  - Hybrid retrieval fusing `ToStore` NGH vector search + BM25 Okapi + ISA-5.1/Siemens exact TAG boost + 2× session-doc priority via Reciprocal Rank Fusion (`RRF K=60`).
- **`lib/services/agent_service.dart`**:
  - **Orchestrator (`routeIntent`)**: Routes messages to `casual_chat` (zero RAG/tools, `enableThinking: false`), `instrument_db`, `rag_docs`, or `full_agent`.
  - **Strict Citation Relevance**: Exact instrument name/TAG hits return only those exact instruments, filtering stopwords and cutting prompt prefill latency.
  - **Offline Retrieval Fallback**: Returns structured local retrieval cards when no LLM is loaded yet.
- **`lib/state/app_state.dart`**: Pre-warms active Chat/VL and Embedding models on startup, manages auto-compaction, token/elapsed-time tracking, and edit-and-resend message truncation.

## Next Implementation
- Implement the Hugging Face GGUF Explorer and high-speed 4-way parallel resumable download manager (`T-004`).
- Future backlog: wire `llamadart`'s native `DecisionEngine.systemOne` for Laya `.safetensors` heads (`T-011`) and 2×2 vision tile splitting for dense P&IDs (`T-013`).
