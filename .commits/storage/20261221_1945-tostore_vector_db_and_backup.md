# Commit: Embedded ToStore Vector DB, File Storage, and .dokotrak Backup/Restore

- **ID**: `T-002`
- **Group**: `storage`
- **Timestamp**: `2026-12-21 19:45`
- **Author**: Antigravity

---

## Previous Context
With core domain models (`Catalog`, `Instrument`, `StoredFile`, `ChatConversation`, `ChatMessage`, `InstalledModel`) and `DocumentParser` ready (`T-001`), the app needed a zero-server local database capable of both NoSQL CRUD and dense vector similarity search, plus portable workspace backup/restore.

## Current Implementation
- **`lib/services/database_service.dart`**:
  - Embedded `ToStore.open` under `<AppDocuments>/dokotrak_db/dokotrak_local`.
  - 7 tables using `PrimaryKeyType.none` (UUID string PKs): `catalogs`, `instruments`, `files`, `doc_chunks`, `conversations`, `messages`, `installed_models`.
  - `doc_chunks` defines a 256-dim `DataType.vector` column (`embedding`) with `IndexType.vector` (`VectorIndexType.ngh`, `VectorDistanceMetric.cosine`) queried via `db.vectorSearch(...)`.
  - Includes `exportAllTables()`, `importAllTables()`, `deleteMessageById()`, and `seedDemoIndustrialData()` (5 realistic IAUTEC PLC/instrumentation records across 4 catalogs).
- **`lib/services/file_storage_service.dart`**:
  - Manages `<AppDocuments>/dokotrak_data/{files,images,models,backups}`.
  - `createBackupBundle()` packs `manifest.json`, `database.json`, `preferences.json`, `files/`, and `images/` into a single `.dokotrak` ZIP file.
  - `restoreBackupBundle()` unpacks files, rewrites `local_path` entries to the current device's storage path, imports all DB tables, and returns restored preferences.

## Next Implementation
- Implement provider-agnostic LLM inference (`llamadart` + OpenAI-compatible SSE), Hybrid RAG (`RagService`), and the industrial AI Agent (`AgentService`) (`T-003`).
