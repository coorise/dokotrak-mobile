import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:llamadart/llamadart.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../models/model_config.dart';

class LlmStreamEvent {
  final String textDelta;
  final String thinkingDelta;
  final bool isDone;

  const LlmStreamEvent({
    this.textDelta = '',
    this.thinkingDelta = '',
    this.isDone = false,
  });
}

/// Provider-agnostic LLM, Embedding, Vision, TTS & STT Service.
/// Supports local on-device GGUF inference via `llamadart` AND
/// any external OpenAI-compatible HTTP API (Ollama, LM Studio, OpenAI, Groq, OpenRouter...).
class LlmService {
  LlamaEngine? _chatEngine;
  String? _loadedChatModelPath;
  String? _loadedMmprojPath;

  // Persistent resident ChatSession (keeps KV cache warm across turns like a local server)
  ChatSession? _activeSession;
  String? _activeSessionConvId;
  String? _activeSessionSysPrompt;

  LlamaEngine? _embedEngine;
  String? _loadedEmbedModelPath;

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(minutes: 5),
    ),
  );

  final FlutterTts _tts = FlutterTts();
  final stt.SpeechToText _stt = stt.SpeechToText();
  bool _sttInitialized = false;
  bool _isSpeaking = false;

  bool get isLocalChatLoaded => _chatEngine != null;
  bool get isLocalEmbedLoaded => _embedEngine != null;
  bool get hasVisionLoaded =>
      _chatEngine != null &&
      _loadedMmprojPath != null &&
      _loadedMmprojPath!.isNotEmpty;
  bool get isSpeaking => _isSpeaking;
  String? get loadedChatModelPath => _loadedChatModelPath;

  // ---------------- LOCAL LLAMADART LIFECYCLE ----------------

  Future<void> loadLocalChatModel({
    required String modelPath,
    String? mmprojPath,
    int contextSize = 4096,
    int gpuLayers = 0,
    int threads = 4,
    String flashAttention = 'enabled',
    String kvCacheType = 'q8_0',
    int batchSize = 512,
    int microBatchSize = 256,
    bool useMmap = true,
  }) async {
    await unloadLocalChatModel();

    final file = File(modelPath);
    if (!await file.exists()) {
      throw Exception('Model file not found: $modelPath');
    }

    final hasProj = mmprojPath != null &&
        mmprojPath.isNotEmpty &&
        await File(mmprojPath).exists();

    final model = LlamaModel(
      ModelSource.path(modelPath),
      projector: hasProj ? ModelSource.path(mmprojPath) : null,
    );

    final fa = switch (flashAttention) {
      'enabled' => FlashAttention.enabled,
      'disabled' => FlashAttention.disabled,
      _ => FlashAttention.auto,
    };

    // llama.cpp requires FlashAttention.enabled when KV cache is non-F16
    final kv = switch (kvCacheType) {
      'q8_0' => fa == FlashAttention.disabled ? KvCacheType.f16 : KvCacheType.q8_0,
      'q4_0' => fa == FlashAttention.disabled ? KvCacheType.f16 : KvCacheType.q4_0,
      _ => KvCacheType.f16,
    };

    final optimalThreads =
        threads > 0 ? threads : Platform.numberOfProcessors.clamp(2, 8);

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
    _loadedChatModelPath = modelPath;
    _loadedMmprojPath = hasProj ? mmprojPath : null;
    resetChatSession();
  }

  /// Clear the cached resident ChatSession (call on conversation switch, edit, or compact).
  void resetChatSession() {
    _activeSession?.reset();
    _activeSession = null;
    _activeSessionConvId = null;
    _activeSessionSysPrompt = null;
  }

  Future<void> cancelGeneration() async {
    try {
      _chatEngine?.cancelGeneration();
    } catch (_) {}
  }

  Future<void> unloadLocalChatModel() async {
    resetChatSession();
    final old = _chatEngine;
    _chatEngine = null;
    _loadedChatModelPath = null;
    _loadedMmprojPath = null;
    if (old != null) {
      await old.dispose();
    }
  }

  Future<void> loadLocalEmbeddingModel({
    required String modelPath,
    int threads = 4,
  }) async {
    if (_embedEngine != null && _loadedEmbedModelPath == modelPath) return;
    await unloadLocalEmbeddingModel();

    if (!await File(modelPath).exists()) {
      throw Exception('Embedding model file not found: $modelPath');
    }

    final model = LlamaModel(ModelSource.path(modelPath));
    final params = ModelParams(
      contextSize: 1024,
      gpuLayers: 0,
      numberOfThreads: threads,
    );
    _embedEngine = await LlamaEngine.load(model, params: params);
    _loadedEmbedModelPath = modelPath;
  }

  Future<void> unloadLocalEmbeddingModel() async {
    final old = _embedEngine;
    _embedEngine = null;
    _loadedEmbedModelPath = null;
    if (old != null) {
      await old.dispose();
    }
  }

  // ---------------- CHAT STREAMING (AGNOSTIC) ----------------

  Stream<LlmStreamEvent> streamChat({
    required InferenceSettings settings,
    required String systemPrompt,
    required List<({String role, String content})> history,
    required String userPrompt,
    List<String> imagePaths = const [],
    bool? enableThinking,
    String? conversationId,
  }) async* {
    if (settings.activeProvider == ProviderType.localLlama) {
      yield* _streamLocalLlama(
        systemPrompt: systemPrompt,
        history: history,
        userPrompt: userPrompt,
        imagePaths: imagePaths,
        temperature: settings.temperature,
        maxTokens: settings.maxTokens,
        enableThinking: enableThinking ?? settings.enableThinking,
        conversationId: conversationId,
      );
    } else {
      yield* _streamOpenAiCompatible(
        config: settings.externalProvider,
        systemPrompt: systemPrompt,
        history: history,
        userPrompt: userPrompt,
        imagePaths: imagePaths,
        temperature: settings.temperature,
      );
    }
  }

  Stream<LlmStreamEvent> _streamLocalLlama({
    required String systemPrompt,
    required List<({String role, String content})> history,
    required String userPrompt,
    required List<String> imagePaths,
    required double temperature,
    int maxTokens = 512,
    bool enableThinking = false,
    String? conversationId,
  }) async* {
    final engine = _chatEngine;
    if (engine == null) {
      throw StateError('No local GGUF model is loaded.');
    }

    // Reuse persistent resident ChatSession (keeps KV cache warm across turns!)
    ChatSession session;
    final canReuse = _activeSession != null &&
        conversationId != null &&
        _activeSessionConvId == conversationId &&
        _activeSessionSysPrompt == systemPrompt;

    if (canReuse) {
      session = _activeSession!;
    } else {
      _activeSession?.reset();
      session = ChatSession(engine, systemPrompt: systemPrompt);
      for (final turn in history) {
        session.addMessage(
          LlamaChatMessage.fromText(
            role: turn.role == 'assistant'
                ? LlamaChatRole.assistant
                : LlamaChatRole.user,
            text: turn.content,
          ),
        );
      }
      _activeSession = session;
      _activeSessionConvId = conversationId;
      _activeSessionSysPrompt = systemPrompt;
    }

    final parts = <LlamaContentPart>[];
    for (final img in imagePaths) {
      if (await File(img).exists()) {
        parts.add(LlamaImageContent(path: img));
      }
    }
    parts.add(LlamaTextContent(userPrompt));

    var inThink = false;
    await for (final chunk in session.create(
      parts,
      enableThinking: enableThinking,
      params: GenerationParams(
        temp: temperature,
        topK: 40,
        topP: 0.9,
        maxTokens: maxTokens,
      ),
    )) {
      if (chunk.choices.isEmpty) continue;
      final delta = chunk.choices.first.delta;

      // Handle native LlamaDart delta.thinking stream
      final thinkTok = delta.thinking ?? '';
      if (thinkTok.isNotEmpty) {
        yield LlmStreamEvent(thinkingDelta: thinkTok);
      }

      final token = delta.content ?? '';
      if (token.isEmpty) continue;

      if (token.contains('<think>')) {
        inThink = true;
        final cleaned = token.replaceAll('<think>', '');
        if (cleaned.isNotEmpty) {
          yield LlmStreamEvent(thinkingDelta: cleaned);
        }
        continue;
      }
      if (token.contains('</think>')) {
        inThink = false;
        final partsSplit = token.split('</think>');
        if (partsSplit.first.isNotEmpty) {
          yield LlmStreamEvent(thinkingDelta: partsSplit.first);
        }
        if (partsSplit.length > 1 && partsSplit.last.isNotEmpty) {
          yield LlmStreamEvent(textDelta: partsSplit.last);
        }
        continue;
      }

      if (inThink) {
        yield LlmStreamEvent(thinkingDelta: token);
      } else {
        yield LlmStreamEvent(textDelta: token);
      }
    }
    yield const LlmStreamEvent(isDone: true);
  }

  Stream<LlmStreamEvent> _streamOpenAiCompatible({
    required ExternalProviderConfig config,
    required String systemPrompt,
    required List<({String role, String content})> history,
    required String userPrompt,
    required List<String> imagePaths,
    required double temperature,
  }) async* {
    final base = config.baseUrl.replaceAll(RegExp(r'/+$'), '');
    final url = '$base/chat/completions';

    final messages = <Map<String, dynamic>>[
      {'role': 'system', 'content': systemPrompt},
      for (final h in history) {'role': h.role, 'content': h.content},
    ];

    if (imagePaths.isEmpty) {
      messages.add({'role': 'user', 'content': userPrompt});
    } else {
      final contentParts = <Map<String, dynamic>>[
        {'type': 'text', 'text': userPrompt},
      ];
      for (final img in imagePaths) {
        final f = File(img);
        if (await f.exists()) {
          final b64 = base64Encode(await f.readAsBytes());
          contentParts.add({
            'type': 'image_url',
            'image_url': {'url': 'data:image/jpeg;base64,$b64'},
          });
        }
      }
      messages.add({'role': 'user', 'content': contentParts});
    }

    final headers = <String, dynamic>{
      'Content-Type': 'application/json',
      if (config.apiKey.trim().isNotEmpty)
        'Authorization': 'Bearer ${config.apiKey.trim()}',
    };

    final resp = await _dio.post<ResponseBody>(
      url,
      options: Options(
        headers: headers,
        responseType: ResponseType.stream,
      ),
      data: {
        'model': config.chatModel,
        'messages': messages,
        'temperature': temperature,
        'stream': true,
      },
    );

    final stream = resp.data?.stream;
    if (stream == null) return;

    final lineBuffer = StringBuffer();
    var inThink = false;

    await for (final chunkBytes in stream) {
      lineBuffer.write(utf8.decode(chunkBytes, allowMalformed: true));
      final raw = lineBuffer.toString();
      final lines = raw.split('\n');
      lineBuffer.clear();
      if (!raw.endsWith('\n')) {
        lineBuffer.write(lines.removeLast());
      }

      for (final line in lines) {
        final trimmed = line.trim();
        if (!trimmed.startsWith('data:')) continue;
        final payload = trimmed.substring(5).trim();
        if (payload == '[DONE]' || payload.isEmpty) continue;
        try {
          final json = jsonDecode(payload) as Map<String, dynamic>;
          final choices = json['choices'] as List?;
          if (choices == null || choices.isEmpty) continue;
          final delta = choices.first['delta'] as Map<String, dynamic>? ?? {};
          final reasoning = delta['reasoning_content'] ?? delta['reasoning'];
          if (reasoning is String && reasoning.isNotEmpty) {
            yield LlmStreamEvent(thinkingDelta: reasoning);
          }
          final content = delta['content'];
          if (content is String && content.isNotEmpty) {
            if (content.contains('<think>')) {
              inThink = true;
              continue;
            }
            if (content.contains('</think>')) {
              inThink = false;
              continue;
            }
            yield inThink
                ? LlmStreamEvent(thinkingDelta: content)
                : LlmStreamEvent(textDelta: content);
          }
        } catch (_) {}
      }
    }
    yield const LlmStreamEvent(isDone: true);
  }

  // ---------------- EXTERNAL MODEL DISCOVERY ----------------

  Future<List<String>> fetchExternalModels(ExternalProviderConfig config) async {
    final base = config.baseUrl.replaceAll(RegExp(r'/+$'), '');
    final headers = <String, dynamic>{
      if (config.apiKey.trim().isNotEmpty)
        'Authorization': 'Bearer ${config.apiKey.trim()}',
    };
    final resp = await _dio.get<Map<String, dynamic>>(
      '$base/models',
      options: Options(headers: headers),
    );
    final data = resp.data?['data'] as List? ?? [];
    return data
        .whereType<Map<String, dynamic>>()
        .map((m) => '${m['id'] ?? ''}')
        .where((id) => id.isNotEmpty)
        .toList();
  }

  // ---------------- EMBEDDINGS (AGNOSTIC) ----------------

  Future<List<double>?> computeEmbedding(
    String text, {
    required InferenceSettings settings,
  }) async {
    if (settings.activeProvider == ProviderType.localLlama) {
      if (_embedEngine != null) {
        try {
          return await _embedEngine!.embed(text, normalize: true);
        } catch (_) {}
      }
      return null;
    }

    try {
      final cfg = settings.externalProvider;
      if (cfg.embeddingModel.trim().isEmpty) return null;
      final base = cfg.baseUrl.replaceAll(RegExp(r'/+$'), '');
      final resp = await _dio.post<Map<String, dynamic>>(
        '$base/embeddings',
        options: Options(
          headers: {
            'Content-Type': 'application/json',
            if (cfg.apiKey.trim().isNotEmpty)
              'Authorization': 'Bearer ${cfg.apiKey.trim()}',
          },
        ),
        data: {
          'model': cfg.embeddingModel,
          'input': text,
        },
      );
      final list = resp.data?['data'] as List?;
      if (list != null && list.isNotEmpty) {
        final vec = (list.first['embedding'] as List?)
            ?.map((e) => (e as num).toDouble())
            .toList();
        return vec;
      }
    } catch (_) {}
    return null;
  }

  // ---------------- TTS & STT ----------------

  Future<void> speak(String text, {String lang = 'en'}) async {
    final clean = text
        .replaceAll(RegExp(r'```[\s\S]*?```'), ' code block ')
        .replaceAll(RegExp(r'[#*_`>]'), '');
    await _tts.setLanguage(lang == 'fr' ? 'fr-FR' : 'en-US');
    await _tts.setSpeechRate(0.5);
    _isSpeaking = true;
    _tts.setCompletionHandler(() => _isSpeaking = false);
    await _tts.speak(clean);
  }

  Future<void> stopSpeaking() async {
    _isSpeaking = false;
    await _tts.stop();
  }

  Future<bool> startListening({
    required void Function(String recognizedText) onResult,
    String lang = 'en',
  }) async {
    if (!_sttInitialized) {
      _sttInitialized = await _stt.initialize();
    }
    if (!_sttInitialized) return false;
    await _stt.listen(
      localeId: lang == 'fr' ? 'fr_FR' : 'en_US',
      onResult: (res) => onResult(res.recognizedWords),
    );
    return true;
  }

  Future<void> stopListening() async {
    await _stt.stop();
  }

  Future<void> dispose() async {
    await unloadLocalChatModel();
    await unloadLocalEmbeddingModel();
    await _tts.stop();
  }
}
