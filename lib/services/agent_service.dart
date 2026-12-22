import '../core/utils/prompt_normalizer.dart';
import '../models/domain_models.dart';
import '../models/model_config.dart';
import 'llm_service.dart';
import 'rag_service.dart';

class AgentStreamUpdate {
  final String text;
  final String thinking;
  final List<RagCitation> citations;
  final List<ToolCallRecord> toolCalls;
  final bool isDone;

  const AgentStreamUpdate({
    required this.text,
    this.thinking = '',
    this.citations = const [],
    this.toolCalls = const [],
    this.isDone = false,
  });
}

/// DokoTrak Industrial AI Agent (inspired by dokotrak_bot).
/// Combines zero-hop instrument DB prefetching, Hybrid RAG document retrieval,
/// Siemens S7/IEC address equivalence, and multimodal vision analysis.
class AgentService {
  final LlmService llm;
  final RagService rag;

  AgentService({required this.llm, required this.rag});

  static const Set<String> _queryStopwords = {
    'tell', 'me', 'about', 'details', 'detail', 'info', 'information', 'what',
    'which', 'where', 'give', 'show', 'list', 'find', 'get', 'the', 'for',
    'with', 'and', 'from', 'this', 'that', 'instrument', 'instruments',
    'donne', 'moi', 'quel', 'quelle', 'quels', 'quelles', 'est', 'sont',
    'pour', 'avec', 'dans', 'sur', 'les', 'des', 'une',
  };

  /// Strict bidirectional instrument lookup:
  /// - If the query explicitly names a specific instrument (exact name/TAG match),
  ///   returns ONLY that exact instrument (fast & zero unrelated citation noise!).
  /// - Otherwise returns only high-relevance matches above threshold.
  List<Instrument> searchInstrumentsLocal(
    String query,
    List<Instrument> instruments,
  ) {
    final qLower = PromptNormalizer.stripAccents(query.toLowerCase());
    final tags = PromptNormalizer.extractTechnicalTags(query);
    final tokens = PromptNormalizer.tokenizeForSearch(query, expand: true)
        .where((t) => t.length >= 3 && !_queryStopwords.contains(t))
        .toList();

    // 1. Direct exact instrument name / TAG hit check
    final exactMatches = <Instrument>[];
    for (final inst in instruments) {
      final nameLower = PromptNormalizer.stripAccents(inst.name.toLowerCase());
      final tagLower = PromptNormalizer.stripAccents(inst.tag.toLowerCase());
      if ((nameLower.length >= 3 && qLower.contains(nameLower)) ||
          (tagLower.length >= 3 && qLower.contains(tagLower))) {
        exactMatches.add(inst);
      }
    }
    if (exactMatches.isNotEmpty) {
      return exactMatches.take(2).toList();
    }

    // 2. Scored match on PLC addresses / specs / description
    final scored = <({Instrument inst, double score})>[];
    for (final inst in instruments) {
      var score = 0.0;
      final hay = PromptNormalizer.stripAccents(
        '${inst.name} ${inst.description} ${inst.fields.entries.map((e) => '${e.key} ${e.value}').join(' ')}'
            .toLowerCase(),
      );
      final hayUpper = hay.toUpperCase();

      for (final tag in tags) {
        for (final v in PromptNormalizer.expandSiemensEquivalents(tag)) {
          if (hayUpper.contains(v)) {
            score += 18.0;
            break;
          }
        }
      }

      for (final tok in tokens) {
        if (hay.contains(tok)) {
          score += 2.5;
        }
      }

      if (score >= 4.0) {
        scored.add((inst: inst, score: score));
      }
    }

    if (scored.isEmpty) return [];
    scored.sort((a, b) => b.score.compareTo(a.score));
    final topScore = scored.first.score;
    return scored
        .where((e) => e.score >= topScore * 0.6)
        .take(3)
        .map((e) => e.inst)
        .toList();
  }

  /// Orchestrator / Router: decides whether the user message is casual talk
  /// (no RAG / no instrument context needed) vs instrument DB vs docs RAG.
  String routeIntent({
    required String query,
    required String requestedMode,
    required List<Instrument> instruments,
    required bool hasSessionDocs,
    required bool hasImages,
  }) {
    if (requestedMode == 'db') return 'instrument_db';
    if (requestedMode == 'docs') return 'rag_docs';

    final q = PromptNormalizer.stripAccents(query.trim().toLowerCase());
    if (q.isEmpty) return 'casual_chat';

    // Explicit casual greetings / chitchat with no technical tokens -> direct chat
    final casualPattern = RegExp(
      r'^(hi|hello|hey|yo|bonjour|salut|coucou|bonsoir|merci|thanks|thank you|ok|okay|bye|goodbye|au revoir|how are you|ca va|who are you|qui es[- ]?tu|help|aide)[\s!?.]*$',
      caseSensitive: false,
    );
    if (casualPattern.hasMatch(q) && !hasImages) {
      return 'casual_chat';
    }

    // Check for technical TAGs, Siemens PLC addresses, or exact instrument names
    final techTags = PromptNormalizer.extractTechnicalTags(query);
    final mentionsInstrumentName = instruments.any(
      (i) => i.name.length >= 3 && q.contains(i.name.toLowerCase()),
    );
    final industrialKeywords = RegExp(
      r'\b(tag|plc|api|siemens|adresse|address|carte|card|bornier|repere|terminal|pin|valve|vanne|bdv|esdv|pdt|psl|tt|pt|rtd|pt100|capteur|sensor|transmitter|transmetteur|pression|pressure|temperature|debit|flow|niveau|level|instrument|catalog|catalogue|armoire|cabinet|acu|hplc|alarm|alarme|interlock|pump|pompe|fail[- ]?safe)\b',
      caseSensitive: false,
    );
    final docKeywords = RegExp(
      r'\b(doc|document|pdf|manual|manuel|datasheet|fiche|schema|wiring|folio|p&id|pid|file|fichier|rag|summary|resume|resumer)\b',
      caseSensitive: false,
    );

    final wantsInstrument = techTags.isNotEmpty ||
        mentionsInstrumentName ||
        industrialKeywords.hasMatch(q);
    final wantsDocs = hasSessionDocs || docKeywords.hasMatch(q);

    if (wantsInstrument && wantsDocs) return 'full_agent';
    if (wantsInstrument) return 'instrument_db';
    if (wantsDocs) return 'rag_docs';
    return 'casual_chat';
  }

  Stream<AgentStreamUpdate> runAgent({
    required String userQuery,
    required String mode, // 'auto' | 'db' | 'docs'
    required String lang,
    required InferenceSettings settings,
    required List<Catalog> catalogs,
    required List<Instrument> instruments,
    required List<ChatMessage> history,
    List<String> imagePaths = const [],
    String? conversationId,
    bool hasSessionDocs = false,
    bool? reasoningEnabledOverride,
  }) async* {
    final recentUserTurns = history
        .where((m) => m.role == 'user')
        .map((m) => m.content)
        .toList();
    final resolvedQuery =
        PromptNormalizer.resolveFollowUpQuery(userQuery, recentUserTurns);
    final catMap = {for (final c in catalogs) c.id: c.name};

    final route = routeIntent(
      query: resolvedQuery,
      requestedMode: mode,
      instruments: instruments,
      hasSessionDocs: hasSessionDocs,
      hasImages: imagePaths.isNotEmpty,
    );

    final toolCalls = <ToolCallRecord>[
      ToolCallRecord(
        name: 'orchestrator',
        summary: 'Routed → $route',
      ),
    ];
    final citations = <RagCitation>[];
    final contextBuffer = StringBuffer();

    // 1. Instruments DB Prefetch (only when routed to instrument_db or full_agent)
    if (route == 'instrument_db' || route == 'full_agent') {
      final matched = searchInstrumentsLocal(resolvedQuery, instruments);
      toolCalls.add(
        ToolCallRecord(
          name: 'search_instruments',
          summary: 'Found ${matched.length} matching instrument(s)',
        ),
      );
      if (matched.isNotEmpty) {
        contextBuffer.writeln('[CERTIFIED INSTRUMENTS DATABASE]');
        for (final inst in matched.take(3)) {
          final card = inst.toCertifiedCard(catalogName: catMap[inst.catalogId]);
          contextBuffer.writeln(card);
          contextBuffer.writeln('---');
          citations.add(
            RagCitation(
              sourceName: inst.name,
              section: catMap[inst.catalogId] ?? 'Catalog',
              snippet: inst.description.isNotEmpty
                  ? inst.description
                  : inst.fields.entries
                      .take(3)
                      .map((e) => '${e.key}: ${e.value}')
                      .join(' • '),
              score: 1.0,
              instrumentId: inst.id,
            ),
          );
        }
      }
    }

    // 2. Hybrid RAG Docs Prefetch (only when routed to rag_docs or full_agent)
    if (route == 'rag_docs' || route == 'full_agent') {
      final ragHits = await rag.search(
        resolvedQuery,
        settings: settings,
        conversationId: conversationId,
      );
      toolCalls.add(
        ToolCallRecord(
          name: 'search_documents_rag',
          summary: 'Retrieved ${ragHits.length} relevant chunk(s)',
        ),
      );
      if (ragHits.isNotEmpty) {
        contextBuffer.writeln('[TECHNICAL DOCUMENTS & RAG EXCERPTS]');
        var charBudget = 1800;
        for (final hit in ragHits) {
          if (charBudget <= 0) break;
          final snip = hit.snippet.length > charBudget
              ? hit.snippet.substring(0, charBudget)
              : hit.snippet;
          contextBuffer.writeln('Source: ${hit.sourceName} (${hit.section})\n$snip\n---');
          charBudget -= snip.length;
          if (!citations.any((c) =>
              c.sourceName == hit.sourceName && c.section == hit.section)) {
            citations.add(hit);
          }
        }
      }
    }

    if (imagePaths.isNotEmpty) {
      toolCalls.add(
        ToolCallRecord(
          name: 'vision_analyze',
          summary: 'Attached ${imagePaths.length} image(s) for visual analysis',
        ),
      );
    }

    // Emit initial tool-call status immediately
    yield AgentStreamUpdate(
      text: '',
      citations: citations,
      toolCalls: toolCalls,
    );

    final canRunLlm = (settings.activeProvider == ProviderType.localLlama &&
            llm.isLocalChatLoaded) ||
        (settings.activeProvider == ProviderType.openAiCompatible &&
            settings.externalProvider.baseUrl.trim().isNotEmpty &&
            settings.externalProvider.chatModel.trim().isNotEmpty);

    if (!canRunLlm) {
      if (route == 'casual_chat') {
        yield AgentStreamUpdate(
          text: lang == 'fr'
              ? 'Bonjour ! Je suis **DokoTrak AI** (mode hors-ligne). Posez-moi une question sur vos instruments ou chargez un modèle GGUF dans **Paramètres → Modèles IA** pour discuter librement.'
              : 'Hello! I\'m **DokoTrak AI** (offline retrieval mode). Ask me about your instruments/PLC addresses, or load a local GGUF model in **Settings → AI Models** for full conversational AI.',
          citations: citations,
          toolCalls: toolCalls,
          isDone: true,
        );
        return;
      }
      final offlineReply = _buildOfflineRetrievalResponse(
        lang: lang,
        query: resolvedQuery,
        citations: citations,
        instruments: searchInstrumentsLocal(resolvedQuery, instruments),
        catMap: catMap,
      );
      yield AgentStreamUpdate(
        text: offlineReply,
        citations: citations,
        toolCalls: toolCalls,
        isDone: true,
      );
      return;
    }

    final systemPrompt = route == 'casual_chat'
        ? (settings.customSystemPrompt.trim().isNotEmpty
            ? settings.customSystemPrompt.trim()
            : (lang == 'fr'
                ? 'Tu es DokoTrak AI, un assistant IA local concis et serviable. Réponds brièvement en français.'
                : 'You are DokoTrak AI, a concise and helpful local AI assistant. Reply briefly and clearly.'))
        : _buildSystemPrompt(
            lang: lang,
            mode: mode,
            customPrompt: settings.customSystemPrompt,
          );
    final enrichedUserPrompt = contextBuffer.isEmpty
        ? userQuery
        : '$contextBuffer\n\nUser Question: $userQuery';

    final recentHistory = history
        .skip(history.length > 6 ? history.length - 6 : 0)
        .map((m) => (role: m.role, content: m.content))
        .toList();

    final textBuf = StringBuffer();
    final thinkBuf = StringBuffer();

    final useReasoning = route == 'casual_chat'
        ? false
        : (reasoningEnabledOverride ?? settings.enableThinking);
    final budgetNote = (useReasoning && settings.reasoningBudget > 0)
        ? '\nKeep internal thinking under ${settings.reasoningBudget} tokens.'
        : '';

    try {
      await for (final ev in llm.streamChat(
        settings: settings,
        systemPrompt: '$systemPrompt$budgetNote',
        history: recentHistory,
        userPrompt: enrichedUserPrompt,
        imagePaths: imagePaths,
        enableThinking: useReasoning,
        conversationId: conversationId,
      )) {
        if (ev.thinkingDelta.isNotEmpty) thinkBuf.write(ev.thinkingDelta);
        if (ev.textDelta.isNotEmpty) textBuf.write(ev.textDelta);
        yield AgentStreamUpdate(
          text: textBuf.toString(),
          thinking: thinkBuf.toString(),
          citations: citations,
          toolCalls: toolCalls,
          isDone: ev.isDone,
        );
      }
    } catch (e) {
      final errText = textBuf.isEmpty
          ? '⚠️ Inference error: $e\n\n${_buildOfflineRetrievalResponse(lang: lang, query: resolvedQuery, citations: citations, instruments: searchInstrumentsLocal(resolvedQuery, instruments), catMap: catMap)}'
          : '${textBuf.toString()}\n\n⚠️ Stream interrupted: $e';
      yield AgentStreamUpdate(
        text: errText,
        thinking: thinkBuf.toString(),
        citations: citations,
        toolCalls: toolCalls,
        isDone: true,
      );
    }
  }

  String _buildSystemPrompt({
    required String lang,
    required String mode,
    String customPrompt = '',
  }) {
    if (customPrompt.trim().isNotEmpty) {
      return customPrompt.trim();
    }
    if (lang == 'fr') {
      return '''Tu es DokoTrak AI, un assistant expert en instrumentation industrielle, automatisme API (Siemens S7 / IEC 61131-3) et schémas électriques.
Règles strictes :
- Appuie-toi uniquement sur les données certifiées [CERTIFIED INSTRUMENTS DATABASE] et [TECHNICAL DOCUMENTS & RAG EXCERPTS] fournies.
- Respecte les équivalences d'adresses Siemens : %I = E, %Q = A, PIW = PEW = %IW, PQW = PAW = %QW.
- Ne jamais inventer de TAG, d'adresse API, de borne ou de carte E/S. Si une information manque, indique clairement : "Cette information n'est pas renseignée dans la base DokoTrak locale."
- Cite les TAGs et noms de documents sources de manière concise et structurée en Markdown.''';
    }
    return '''You are DokoTrak AI, an expert industrial instrumentation, PLC automation (Siemens S7 / IEC 61131-3), and electrical schematic assistant.
Strict guidelines:
- Rely strictly on the provided [CERTIFIED INSTRUMENTS DATABASE] and [TECHNICAL DOCUMENTS & RAG EXCERPTS].
- Respect Siemens address equivalences: %I = E, %Q = A, PIW = PEW = %IW, PQW = PAW = %QW.
- Never fabricate TAGs, PLC addresses, terminal pins, or I/O cards. If missing, state clearly: "This information is not available in the local DokoTrak database."
- Cite instrument TAGs and source documents concisely using clean Markdown.''';
  }

  String _buildOfflineRetrievalResponse({
    required String lang,
    required String query,
    required List<RagCitation> citations,
    required List<Instrument> instruments,
    required Map<String, String> catMap,
  }) {
    final isFr = lang == 'fr';
    final sb = StringBuffer();

    if (instruments.isEmpty && citations.isEmpty) {
      sb.writeln(
        isFr
            ? 'Aucun instrument ou document correspondant trouvé pour **"$query"** dans la base locale.'
            : 'No matching instrument or document found for **"$query"** in the local database.',
      );
      sb.writeln();
      sb.writeln(
        isFr
            ? '> 💡 *Astuce : Chargez un modèle GGUF local (ex. LiquidAI LFM3-VL-2B) ou configurez une API externe dans **Paramètres → Modèles IA** pour activer la synthèse IA complète.*'
            : '> 💡 *Tip: Download a local GGUF model (e.g. LiquidAI LFM3-VL-2B) or connect an external API in **Settings → AI Models** for full LLM synthesis.*',
      );
      return sb.toString();
    }

    sb.writeln(
      isFr
          ? '### Résultats de recherche locale (Mode Retrieval Hors-Ligne)'
          : '### Local Retrieval Results (Offline Retrieval Mode)',
    );
    sb.writeln();

    if (instruments.isNotEmpty) {
      for (final inst in instruments.take(3)) {
        sb.writeln('#### 🔧 ${inst.name}');
        if (catMap[inst.catalogId] != null) {
          sb.writeln('**Catalog:** ${catMap[inst.catalogId]}');
        }
        if (inst.description.isNotEmpty) {
          sb.writeln(inst.description);
        }
        if (inst.fields.isNotEmpty) {
          sb.writeln();
          for (final e in inst.fields.entries) {
            sb.writeln('- **${e.key}**: `${e.value}`');
          }
        }
        sb.writeln();
      }
    }

    final fileCitations = citations.where((c) => c.fileId != null).toList();
    if (fileCitations.isNotEmpty) {
      sb.writeln(isFr ? '#### 📄 Extraits documentaires (RAG)' : '#### 📄 Document Excerpts (RAG)');
      for (final c in fileCitations.take(3)) {
        sb.writeln('- **${c.sourceName}** (${c.section}): ${c.snippet}');
      }
      sb.writeln();
    }

    sb.writeln(
      isFr
          ? '_Aucun modèle LLM chargé — configurez un modèle dans **Paramètres → Modèles IA** pour la synthèse conversationnelle._'
          : '_No LLM loaded yet — configure a local GGUF or external provider in **Settings → AI Models** for conversational synthesis._',
    );
    return sb.toString();
  }
}
