import 'dart:math' as math;
import 'package:uuid/uuid.dart';

import '../core/utils/document_parser.dart';
import '../core/utils/prompt_normalizer.dart';
import '../models/domain_models.dart';
import '../models/model_config.dart';
import 'database_service.dart';
import 'llm_service.dart';

/// Hybrid RAG Engine:
/// 1. Extracts & chunks instruments + attached PDF/DOCX/TXT/MD/CSV documents.
/// 2. Computes embeddings via active embedding model (Qwen3-Embedding / OpenAI)
///    with deterministic 256-dim hashed n-gram vector fallback so vector search
///    in ToStore ALWAYS works offline even before downloading an embedding GGUF.
/// 3. Hybrid Retrieval: ToStore Vector Cosine Search + BM25 Okapi + ISA-5.1/Siemens
///    TAG boost fused with Reciprocal Rank Fusion (RRF K=60).
class RagService {
  final DatabaseService db;
  final LlmService llm;
  final _uuid = const Uuid();

  RagService({required this.db, required this.llm});

  /// Project any embedding vector to fixed `DatabaseService.vectorDims` (256)
  /// with L2 normalization (Matryoshka-compatible for Qwen3-Embedding).
  List<double> _normalizeVector(List<double> raw) {
    const dims = DatabaseService.vectorDims;
    final out = List<double>.filled(dims, 0.0);
    final limit = math.min(raw.length, dims);
    for (var i = 0; i < limit; i++) {
      out[i] = raw[i];
    }
    return _l2Normalize(out);
  }

  /// Lightweight deterministic 256-dim hashed token + trigram embedding fallback.
  List<double> _fallbackEmbedding(String text) {
    const dims = DatabaseService.vectorDims;
    final vec = List<double>.filled(dims, 0.0);
    final tokens = PromptNormalizer.tokenizeForSearch(text, expand: true);
    for (final tok in tokens) {
      final h1 = _fnv1a(tok) % dims;
      vec[h1] += 1.0;
      if (tok.length >= 3) {
        for (var i = 0; i <= tok.length - 3; i++) {
          final tri = tok.substring(i, i + 3);
          final h2 = _fnv1a(tri) % dims;
          vec[h2] += 0.35;
        }
      }
    }
    return _l2Normalize(vec);
  }

  int _fnv1a(String s) {
    var hash = 0x811c9dc5;
    for (var i = 0; i < s.length; i++) {
      hash ^= s.codeUnitAt(i);
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash;
  }

  List<double> _l2Normalize(List<double> v) {
    var sumSq = 0.0;
    for (final x in v) {
      sumSq += x * x;
    }
    if (sumSq <= 1e-12) {
      final out = List<double>.from(v);
      out[0] = 1.0;
      return out;
    }
    final norm = math.sqrt(sumSq);
    return v.map((x) => x / norm).toList();
  }

  Future<List<double>> _embedText(
    String text,
    InferenceSettings settings,
  ) async {
    final modelVec = await llm.computeEmbedding(text, settings: settings);
    if (modelVec != null && modelVec.isNotEmpty) {
      return _normalizeVector(modelVec);
    }
    return _fallbackEmbedding(text);
  }

  /// Index an instrument's metadata, description, and specs into ToStore vector DB.
  Future<int> indexInstrument(
    Instrument instrument, {
    String? catalogName,
    required InferenceSettings settings,
  }) async {
    await db.deleteChunksBySource(instrument.id);
    final card = instrument.toCertifiedCard(catalogName: catalogName);
    final vec = await _embedText(card, settings);
    await db.insertChunk(
      id: _uuid.v4(),
      sourceType: 'instrument',
      sourceId: instrument.id,
      sourceName: instrument.name,
      section: catalogName ?? 'Instrument Spec',
      content: card,
      chunkIndex: 0,
      embedding: vec,
    );
    await db.upsertInstrument(
      instrument.copyWith(indexedAt: DateTime.now().millisecondsSinceEpoch),
    );
    return 1;
  }

  /// Extract, chunk, embed, and store an uploaded file in ToStore vector DB.
  Future<int> indexFile(
    StoredFile file, {
    required InferenceSettings settings,
  }) async {
    await db.deleteChunksBySource(file.id);
    final rawText = await DocumentParser.extractText(file.localPath);
    if (rawText.trim().isEmpty) {
      await db.upsertFile(file.copyWith(isIndexed: true, chunkCount: 0));
      return 0;
    }

    final chunks = DocumentParser.chunkText(
      text: rawText,
      sourceName: file.name,
      maxChars: settings.chunkSize,
    );

    for (final c in chunks) {
      final vec = await _embedText(c.content, settings);
      await db.insertChunk(
        id: _uuid.v4(),
        sourceType: 'file',
        sourceId: file.id,
        sourceName: file.name,
        section: c.sectionTitle,
        content: c.content,
        chunkIndex: c.chunkIndex,
        embedding: vec,
      );
    }

    await db.upsertFile(
      file.copyWith(isIndexed: true, chunkCount: chunks.length),
    );
    return chunks.length;
  }

  /// Re-index all instruments and uploaded files with progress reporting.
  Future<int> reindexAll({
    required List<Catalog> catalogs,
    required List<Instrument> instruments,
    required List<StoredFile> files,
    required InferenceSettings settings,
    void Function(int done, int total)? onProgress,
  }) async {
    final catMap = {for (final c in catalogs) c.id: c.name};
    final total = instruments.length + files.length;
    var done = 0;
    var totalChunks = 0;

    for (final inst in instruments) {
      totalChunks += await indexInstrument(
        inst,
        catalogName: catMap[inst.catalogId],
        settings: settings,
      );
      done++;
      onProgress?.call(done, total);
    }

    for (final f in files) {
      totalChunks += await indexFile(f, settings: settings);
      done++;
      onProgress?.call(done, total);
    }

    return totalChunks;
  }

  /// Extract, chunk, embed, and store a document specifically scoped to a chat session.
  Future<int> indexSessionDocument({
    required String conversationId,
    required String filePath,
    required String fileName,
    required InferenceSettings settings,
  }) async {
    final rawText = await DocumentParser.extractText(filePath);
    if (rawText.trim().isEmpty) return 0;

    final chunks = DocumentParser.chunkText(
      text: rawText,
      sourceName: fileName,
      maxChars: settings.chunkSize,
    );

    final sourceId = 'session:$conversationId';
    for (final c in chunks) {
      final vec = await _embedText(c.content, settings);
      await db.insertChunk(
        id: _uuid.v4(),
        sourceType: 'session_doc',
        sourceId: sourceId,
        sourceName: fileName,
        section: c.sectionTitle,
        content: c.content,
        chunkIndex: c.chunkIndex,
        embedding: vec,
      );
    }
    return chunks.length;
  }

  /// Hybrid Search (ToStore Vector ANN + BM25 Okapi + Exact TAG/Siemens Boost)
  /// fused using Reciprocal Rank Fusion (K=60).
  /// When [conversationId] is provided, session-attached document chunks are
  /// boosted so the agent answers questions about uploaded session docs first.
  Future<List<RagCitation>> search(
    String query, {
    required InferenceSettings settings,
    int? topK,
    String? conversationId,
  }) async {
    final k = topK ?? settings.ragTopK;
    final allChunks = await db.getAllChunks();
    if (allChunks.isEmpty) return [];

    // Filter out other conversations' private session_doc chunks
    final sessionPrefix =
        conversationId != null ? 'session:$conversationId' : null;
    final eligibleChunks = allChunks.where((c) {
      if (c.sourceType == 'session_doc') {
        return sessionPrefix != null && c.sourceId == sessionPrefix;
      }
      return true;
    }).toList();
    if (eligibleChunks.isEmpty) return [];

    // 1. Dense Vector Search via ToStore NGH index
    final queryVec = await _embedText(query, settings);
    final vecHits = (await db.vectorSearchChunks(queryVec, topK: k * 2))
        .where((h) =>
            h.chunk.sourceType != 'session_doc' ||
            (sessionPrefix != null && h.chunk.sourceId == sessionPrefix))
        .toList();

    // 2. BM25 Okapi + Exact Technical TAG / Siemens Address Boost
    final queryTokens = PromptNormalizer.tokenizeForSearch(query, expand: true);
    final techTags = PromptNormalizer.extractTechnicalTags(query);
    final bm25Scored = _scoreBm25(eligibleChunks, queryTokens, techTags);

    // 3. Reciprocal Rank Fusion (K = 60) with priority boost for current session docs
    const rrfK = 60.0;
    final rrfScores = <String, double>{};
    final chunkById = <String, DocChunkRecord>{};

    for (var i = 0; i < vecHits.length; i++) {
      final c = vecHits[i].chunk;
      chunkById[c.id] = c;
      final boost = c.sourceType == 'session_doc' ? 1.8 : 1.0;
      rrfScores[c.id] = (rrfScores[c.id] ?? 0) + boost / (rrfK + i + 1);
    }

    for (var i = 0; i < bm25Scored.length && i < k * 3; i++) {
      final c = bm25Scored[i].chunk;
      if (bm25Scored[i].score <= 0) break;
      chunkById[c.id] = c;
      final boost = c.sourceType == 'session_doc' ? 2.0 : 1.2;
      rrfScores[c.id] = (rrfScores[c.id] ?? 0) + boost / (rrfK + i + 1);
    }

    final rankedIds = rrfScores.keys.toList()
      ..sort((a, b) => (rrfScores[b] ?? 0).compareTo(rrfScores[a] ?? 0));

    final results = <RagCitation>[];
    for (final id in rankedIds.take(k)) {
      final c = chunkById[id]!;
      results.add(
        RagCitation(
          sourceName: c.sourceName,
          section: c.section,
          snippet: c.content.length > 500
              ? '${c.content.substring(0, 500)}...'
              : c.content,
          score: rrfScores[id] ?? 0,
          instrumentId: c.sourceType == 'instrument' ? c.sourceId : null,
          fileId: (c.sourceType == 'file' || c.sourceType == 'session_doc')
              ? c.sourceId
              : null,
        ),
      );
    }
    return results;
  }

  List<({DocChunkRecord chunk, double score})> _scoreBm25(
    List<DocChunkRecord> chunks,
    List<String> queryTokens,
    List<String> techTags,
  ) {
    if (queryTokens.isEmpty && techTags.isEmpty) return [];

    const k1 = 1.4;
    const b = 0.75;
    final docTokens = <List<String>>[];
    var totalLen = 0;
    final df = <String, int>{};

    for (final c in chunks) {
      final toks = PromptNormalizer.tokenizeForSearch(c.content, expand: false);
      docTokens.add(toks);
      totalLen += toks.length;
      for (final t in toks.toSet()) {
        df[t] = (df[t] ?? 0) + 1;
      }
    }

    final avgDl = chunks.isEmpty ? 1.0 : totalLen / chunks.length;
    final n = chunks.length.toDouble();
    final scored = <({DocChunkRecord chunk, double score})>[];

    for (var i = 0; i < chunks.length; i++) {
      final toks = docTokens[i];
      final tf = <String, int>{};
      for (final t in toks) {
        tf[t] = (tf[t] ?? 0) + 1;
      }

      var score = 0.0;
      for (final qt in queryTokens) {
        final f = (tf[qt] ?? 0).toDouble();
        if (f <= 0) continue;
        final docFreq = (df[qt] ?? 0).toDouble();
        final idf = math.log((n - docFreq + 0.5) / (docFreq + 0.5) + 1.0);
        score += idf * (f * (k1 + 1)) / (f + k1 * (1 - b + b * toks.length / avgDl));
      }

      // Exact technical TAG / Siemens address domain boost
      final upperContent = chunks[i].content.toUpperCase();
      for (final tag in techTags) {
        final variants = PromptNormalizer.expandSiemensEquivalents(tag);
        for (final v in variants) {
          if (upperContent.contains(v)) {
            score += 4.5;
            break;
          }
        }
      }

      scored.add((chunk: chunks[i], score: score));
    }

    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored;
  }
}
