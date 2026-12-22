enum ModelRole {
  text,
  vision,
  embedding,
  tts,
  stt,
  decision;

  String get label => switch (this) {
        ModelRole.text => 'LLM Text',
        ModelRole.vision => 'LLM Text + Image (VL)',
        ModelRole.embedding => 'Vector Embedding',
        ModelRole.tts => 'TTS (Voice Out)',
        ModelRole.stt => 'STT (Voice In)',
        ModelRole.decision => 'Decision / Router',
      };

  static ModelRole fromStored(String raw) {
    if (raw == 'chat') return ModelRole.vision;
    return ModelRole.values.firstWhere(
      (r) => r.name == raw,
      orElse: () => ModelRole.text,
    );
  }
}

enum ProviderType {
  localLlama,
  openAiCompatible,
}

class InstalledModel {
  final String id;
  final String name;
  final String repoId;
  final ModelRole role;
  final String filePath;
  final String? mmprojPath;
  final int sizeBytes;
  final String quantization;
  final bool supportsVision;
  final int installedAt;

  const InstalledModel({
    required this.id,
    required this.name,
    this.repoId = '',
    required this.role,
    required this.filePath,
    this.mmprojPath,
    this.sizeBytes = 0,
    this.quantization = '',
    this.supportsVision = false,
    required this.installedAt,
  });

  InstalledModel copyWith({
    String? name,
    ModelRole? role,
    String? filePath,
    String? mmprojPath,
    int? sizeBytes,
    bool? supportsVision,
  }) {
    return InstalledModel(
      id: id,
      name: name ?? this.name,
      repoId: repoId,
      role: role ?? this.role,
      filePath: filePath ?? this.filePath,
      mmprojPath: mmprojPath ?? this.mmprojPath,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      quantization: quantization,
      supportsVision: supportsVision ?? this.supportsVision,
      installedAt: installedAt,
    );
  }

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'name': name,
        'repo_id': repoId,
        'role': role.name,
        'file_path': filePath,
        'mmproj_path': mmprojPath ?? '',
        'size_bytes': sizeBytes,
        'quantization': quantization,
        'supports_vision': supportsVision ? 1 : 0,
        'installed_at': installedAt,
      };

  factory InstalledModel.fromDbMap(Map<String, dynamic> map) {
    final roleStr = '${map['role'] ?? 'text'}';
    final role = ModelRole.fromStored(roleStr);
    final mm = map['mmproj_path'] as String?;
    return InstalledModel(
      id: '${map['id'] ?? ''}',
      name: '${map['name'] ?? ''}',
      repoId: '${map['repo_id'] ?? ''}',
      role: role,
      filePath: '${map['file_path'] ?? ''}',
      mmprojPath: (mm != null && mm.isNotEmpty) ? mm : null,
      sizeBytes: (map['size_bytes'] as num?)?.toInt() ?? 0,
      quantization: '${map['quantization'] ?? ''}',
      supportsVision: ((map['supports_vision'] as num?)?.toInt() ?? 0) == 1,
      installedAt: (map['installed_at'] as num?)?.toInt() ?? 0,
    );
  }
}

class ExternalProviderConfig {
  final String name;
  final String baseUrl;
  final String apiKey;
  final String chatModel;
  final String embeddingModel;

  const ExternalProviderConfig({
    this.name = 'OpenAI Compatible',
    this.baseUrl = 'http://10.0.2.2:11434/v1',
    this.apiKey = '',
    this.chatModel = 'qwen2.5:3b',
    this.embeddingModel = 'qwen3-embedding:0.6b',
  });

  ExternalProviderConfig copyWith({
    String? name,
    String? baseUrl,
    String? apiKey,
    String? chatModel,
    String? embeddingModel,
  }) {
    return ExternalProviderConfig(
      name: name ?? this.name,
      baseUrl: baseUrl ?? this.baseUrl,
      apiKey: apiKey ?? this.apiKey,
      chatModel: chatModel ?? this.chatModel,
      embeddingModel: embeddingModel ?? this.embeddingModel,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'baseUrl': baseUrl,
        'apiKey': apiKey,
        'chatModel': chatModel,
        'embeddingModel': embeddingModel,
      };

  factory ExternalProviderConfig.fromJson(Map<String, dynamic> json) =>
      ExternalProviderConfig(
        name: '${json['name'] ?? 'OpenAI Compatible'}',
        baseUrl: '${json['baseUrl'] ?? 'http://10.0.2.2:11434/v1'}',
        apiKey: '${json['apiKey'] ?? ''}',
        chatModel: '${json['chatModel'] ?? 'qwen2.5:3b'}',
        embeddingModel: '${json['embeddingModel'] ?? 'qwen3-embedding:0.6b'}',
      );
}

class InferenceSettings {
  final ProviderType activeProvider;
  final String? activeChatModelId; // active text or vision model for current session
  final String? activeTextModelId; // default text-only LLM
  final String? activeVisionModelId; // default text+image VL LLM
  final String? activeEmbeddingModelId;
  final String? activeTtsModelId;
  final String? activeSttModelId;
  final String? activeDecisionModelId;
  final ExternalProviderConfig externalProvider;
  final int contextSize;
  final int threads;
  final int gpuLayers;
  final double temperature;
  final int ragTopK;
  final int chunkSize;
  final String customSystemPrompt;
  final bool autoCompactionEnabled;
  final int compactionThresholdPercent;
  final String huggingFaceToken;
  final String flashAttention; // 'auto' | 'enabled' | 'disabled'
  final String kvCacheType; // 'f16' | 'q8_0' | 'q4_0'
  final int batchSize;
  final int microBatchSize;
  final bool useMmap;
  final int maxTokens;
  final bool enableThinking;
  final int reasoningBudget; // max thinking tokens when reasoning enabled (0 = unlimited)

  const InferenceSettings({
    this.activeProvider = ProviderType.localLlama,
    this.activeChatModelId,
    this.activeTextModelId,
    this.activeVisionModelId,
    this.activeEmbeddingModelId,
    this.activeTtsModelId,
    this.activeSttModelId,
    this.activeDecisionModelId,
    this.externalProvider = const ExternalProviderConfig(),
    this.contextSize = 4096,
    this.threads = 4,
    this.gpuLayers = 0,
    this.temperature = 0.2,
    this.ragTopK = 4,
    this.chunkSize = 700,
    this.customSystemPrompt = '',
    this.autoCompactionEnabled = true,
    this.compactionThresholdPercent = 80,
    this.huggingFaceToken = '',
    this.flashAttention = 'enabled',
    this.kvCacheType = 'q8_0',
    this.batchSize = 512,
    this.microBatchSize = 256,
    this.useMmap = true,
    this.maxTokens = 512,
    this.enableThinking = false,
    this.reasoningBudget = 128,
  });

  InferenceSettings copyWith({
    ProviderType? activeProvider,
    String? activeChatModelId,
    bool clearChatModel = false,
    String? activeTextModelId,
    bool clearTextModel = false,
    String? activeVisionModelId,
    bool clearVisionModel = false,
    String? activeEmbeddingModelId,
    bool clearEmbeddingModel = false,
    String? activeTtsModelId,
    bool clearTtsModel = false,
    String? activeSttModelId,
    bool clearSttModel = false,
    String? activeDecisionModelId,
    bool clearDecisionModel = false,
    ExternalProviderConfig? externalProvider,
    int? contextSize,
    int? threads,
    int? gpuLayers,
    double? temperature,
    int? ragTopK,
    int? chunkSize,
    String? customSystemPrompt,
    bool? autoCompactionEnabled,
    int? compactionThresholdPercent,
    String? huggingFaceToken,
    String? flashAttention,
    String? kvCacheType,
    int? batchSize,
    int? microBatchSize,
    bool? useMmap,
    int? maxTokens,
    bool? enableThinking,
    int? reasoningBudget,
  }) {
    return InferenceSettings(
      activeProvider: activeProvider ?? this.activeProvider,
      activeChatModelId: clearChatModel
          ? null
          : (activeChatModelId ?? this.activeChatModelId),
      activeTextModelId: clearTextModel
          ? null
          : (activeTextModelId ?? this.activeTextModelId),
      activeVisionModelId: clearVisionModel
          ? null
          : (activeVisionModelId ?? this.activeVisionModelId),
      activeEmbeddingModelId: clearEmbeddingModel
          ? null
          : (activeEmbeddingModelId ?? this.activeEmbeddingModelId),
      activeTtsModelId:
          clearTtsModel ? null : (activeTtsModelId ?? this.activeTtsModelId),
      activeSttModelId:
          clearSttModel ? null : (activeSttModelId ?? this.activeSttModelId),
      activeDecisionModelId: clearDecisionModel
          ? null
          : (activeDecisionModelId ?? this.activeDecisionModelId),
      externalProvider: externalProvider ?? this.externalProvider,
      contextSize: contextSize ?? this.contextSize,
      threads: threads ?? this.threads,
      gpuLayers: gpuLayers ?? this.gpuLayers,
      temperature: temperature ?? this.temperature,
      ragTopK: ragTopK ?? this.ragTopK,
      chunkSize: chunkSize ?? this.chunkSize,
      customSystemPrompt: customSystemPrompt ?? this.customSystemPrompt,
      autoCompactionEnabled:
          autoCompactionEnabled ?? this.autoCompactionEnabled,
      compactionThresholdPercent:
          compactionThresholdPercent ?? this.compactionThresholdPercent,
      huggingFaceToken: huggingFaceToken ?? this.huggingFaceToken,
      flashAttention: flashAttention ?? this.flashAttention,
      kvCacheType: kvCacheType ?? this.kvCacheType,
      batchSize: batchSize ?? this.batchSize,
      microBatchSize: microBatchSize ?? this.microBatchSize,
      useMmap: useMmap ?? this.useMmap,
      maxTokens: maxTokens ?? this.maxTokens,
      enableThinking: enableThinking ?? this.enableThinking,
      reasoningBudget: reasoningBudget ?? this.reasoningBudget,
    );
  }

  Map<String, dynamic> toJson() => {
        'activeProvider': activeProvider.name,
        'activeChatModelId': activeChatModelId,
        'activeTextModelId': activeTextModelId,
        'activeVisionModelId': activeVisionModelId,
        'activeEmbeddingModelId': activeEmbeddingModelId,
        'activeTtsModelId': activeTtsModelId,
        'activeSttModelId': activeSttModelId,
        'activeDecisionModelId': activeDecisionModelId,
        'externalProvider': externalProvider.toJson(),
        'contextSize': contextSize,
        'threads': threads,
        'gpuLayers': gpuLayers,
        'temperature': temperature,
        'ragTopK': ragTopK,
        'chunkSize': chunkSize,
        'customSystemPrompt': customSystemPrompt,
        'autoCompactionEnabled': autoCompactionEnabled,
        'compactionThresholdPercent': compactionThresholdPercent,
        'huggingFaceToken': huggingFaceToken,
        'flashAttention': flashAttention,
        'kvCacheType': kvCacheType,
        'batchSize': batchSize,
        'microBatchSize': microBatchSize,
        'useMmap': useMmap,
        'maxTokens': maxTokens,
        'enableThinking': enableThinking,
        'reasoningBudget': reasoningBudget,
      };

  factory InferenceSettings.fromJson(Map<String, dynamic> json) {
    final provStr = '${json['activeProvider'] ?? 'localLlama'}';
    final prov = ProviderType.values.firstWhere(
      (p) => p.name == provStr,
      orElse: () => ProviderType.localLlama,
    );
    return InferenceSettings(
      activeProvider: prov,
      activeChatModelId: json['activeChatModelId'] as String?,
      activeTextModelId: json['activeTextModelId'] as String?,
      activeVisionModelId: json['activeVisionModelId'] as String?,
      activeEmbeddingModelId: json['activeEmbeddingModelId'] as String?,
      activeTtsModelId: json['activeTtsModelId'] as String?,
      activeSttModelId: json['activeSttModelId'] as String?,
      activeDecisionModelId: json['activeDecisionModelId'] as String?,
      externalProvider: json['externalProvider'] is Map<String, dynamic>
          ? ExternalProviderConfig.fromJson(
              json['externalProvider'] as Map<String, dynamic>,
            )
          : const ExternalProviderConfig(),
      contextSize: (json['contextSize'] as num?)?.toInt() ?? 4096,
      threads: (json['threads'] as num?)?.toInt() ?? 4,
      gpuLayers: (json['gpuLayers'] as num?)?.toInt() ?? 0,
      temperature: (json['temperature'] as num?)?.toDouble() ?? 0.2,
      ragTopK: (json['ragTopK'] as num?)?.toInt() ?? 4,
      chunkSize: (json['chunkSize'] as num?)?.toInt() ?? 700,
      customSystemPrompt: '${json['customSystemPrompt'] ?? ''}',
      autoCompactionEnabled: json['autoCompactionEnabled'] as bool? ?? true,
      compactionThresholdPercent:
          (json['compactionThresholdPercent'] as num?)?.toInt() ?? 80,
      huggingFaceToken: '${json['huggingFaceToken'] ?? ''}',
      flashAttention: '${json['flashAttention'] ?? 'enabled'}',
      kvCacheType: '${json['kvCacheType'] ?? 'q8_0'}',
      batchSize: (json['batchSize'] as num?)?.toInt() ?? 512,
      microBatchSize: (json['microBatchSize'] as num?)?.toInt() ?? 256,
      useMmap: json['useMmap'] as bool? ?? true,
      maxTokens: (json['maxTokens'] as num?)?.toInt() ?? 512,
      enableThinking: json['enableThinking'] as bool? ?? false,
      reasoningBudget: (json['reasoningBudget'] as num?)?.toInt() ?? 128,
    );
  }
}

class HfModelFile {
  final String path;
  final int size;
  final bool isMmproj;

  const HfModelFile({
    required this.path,
    required this.size,
    required this.isMmproj,
  });

  String get fileName => path.split('/').last;

  String get formattedSize {
    if (size <= 0) return 'Unknown size';
    final gb = size / (1024 * 1024 * 1024);
    if (gb >= 1) return '${gb.toStringAsFixed(2)} GB';
    final mb = size / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }
}

class HfModelInfo {
  final String repoId;
  final String author;
  final String name;
  final String pipelineTag;
  final int downloads;
  final int likes;
  final List<String> tags;
  final bool isRecommended;
  final ModelRole suggestedRole;
  final String? description;

  const HfModelInfo({
    required this.repoId,
    required this.author,
    required this.name,
    required this.pipelineTag,
    this.downloads = 0,
    this.likes = 0,
    this.tags = const [],
    this.isRecommended = false,
    this.suggestedRole = ModelRole.text,
    this.description,
  });

  bool get isVision =>
      pipelineTag.contains('image') ||
      repoId.toLowerCase().contains('-vl') ||
      tags.any((t) => t.toLowerCase().contains('vision'));
}

class ModelDownloadProgress {
  final String id;
  final String fileName;
  final int receivedBytes;
  final int totalBytes;
  final double bytesPerSec;
  final bool isPaused;
  final bool isCompleted;
  final String? error;

  const ModelDownloadProgress({
    required this.id,
    required this.fileName,
    this.receivedBytes = 0,
    this.totalBytes = 0,
    this.bytesPerSec = 0,
    this.isPaused = false,
    this.isCompleted = false,
    this.error,
  });

  double get fraction =>
      totalBytes > 0 ? (receivedBytes / totalBytes).clamp(0.0, 1.0) : 0.0;

  String get formattedSpeed {
    if (isPaused) return 'Paused';
    if (bytesPerSec <= 0) return 'Connecting...';
    final mb = bytesPerSec / (1024 * 1024);
    if (mb >= 1) return '${mb.toStringAsFixed(1)} MB/s';
    final kb = bytesPerSec / 1024;
    return '${kb.toStringAsFixed(0)} KB/s';
  }

  String get formattedEta {
    if (isPaused || bytesPerSec <= 0 || totalBytes <= receivedBytes) return '';
    final secs = ((totalBytes - receivedBytes) / bytesPerSec).round();
    if (secs < 60) return '${secs}s left';
    final mins = secs ~/ 60;
    final rem = secs % 60;
    return '${mins}m ${rem}s left';
  }
}

class CuratedModels {
  static const List<HfModelInfo> defaults = [
    HfModelInfo(
      repoId: 'LiquidAI/LFM3-VL-2B-GGUF',
      author: 'LiquidAI',
      name: 'LFM3-VL-2B-GGUF',
      pipelineTag: 'image-text-to-text',
      isRecommended: true,
      suggestedRole: ModelRole.vision,
      tags: ['gguf', 'vision', '2B', 'q4_k_m', 'mmproj'],
      description:
          'Default Vision-Language model (2B). Pick Q4_K_M + mmproj FP16 for fast on-device text & schematic analysis.',
    ),
    HfModelInfo(
      repoId: 'Qwen/Qwen3-Embedding-0.6B-GGUF',
      author: 'Qwen',
      name: 'Qwen3-Embedding-0.6B-GGUF',
      pipelineTag: 'feature-extraction',
      isRecommended: true,
      suggestedRole: ModelRole.embedding,
      tags: ['gguf', 'embedding', '0.6B', 'rag'],
      description:
          'High-accuracy multilingual (FR/EN) embedding model for ToStore local RAG vector search.',
    ),
    HfModelInfo(
      repoId: 'Qwen/Qwen2.5-1.5B-Instruct-GGUF',
      author: 'Qwen',
      name: 'Qwen2.5-1.5B-Instruct-GGUF',
      pipelineTag: 'text-generation',
      isRecommended: true,
      suggestedRole: ModelRole.text,
      tags: ['gguf', '1.5B', 'fast', 'cpu'],
      description:
          'Ultra-lightweight 1.5B text model with strong French & technical reasoning on low-RAM phones.',
    ),
    HfModelInfo(
      repoId: 'LiquidAI/LFM2-VL-1.6B-GGUF',
      author: 'LiquidAI',
      name: 'LFM2-VL-1.6B-GGUF',
      pipelineTag: 'image-text-to-text',
      isRecommended: false,
      suggestedRole: ModelRole.vision,
      tags: ['gguf', 'vision', '1.6B'],
      description: 'Compact 1.6B LiquidAI vision-language edge model.',
    ),
    HfModelInfo(
      repoId: 'LiquidAI/d1-omni-600M-GGUF',
      author: 'LiquidAI',
      name: 'd1-omni-600M-GGUF',
      pipelineTag: 'text-classification',
      isRecommended: true,
      suggestedRole: ModelRole.decision,
      tags: ['gguf', '600M', 'decision', 'router', 'omni'],
      description:
          'Default LiquidAI 600M Decision / Orchestrator model for routing casual chat vs instrument/RAG agent.',
    ),
    HfModelInfo(
      repoId: 'fr0stbit3/laya-gguf',
      author: 'fr0stbit3',
      name: 'laya-gguf',
      pipelineTag: 'text-classification',
      isRecommended: false,
      suggestedRole: ModelRole.decision,
      tags: ['gguf', 'laya', 'decision', 'llamadart'],
      description:
          'Native LlamaDart DecisionEngine (Laya encoder + safetensors head) for single-pass routing.',
    ),
    HfModelInfo(
      repoId: 'unsloth/SmolLM2-360M-Instruct-GGUF',
      author: 'unsloth',
      name: 'SmolLM2-360M-Instruct-GGUF',
      pipelineTag: 'text-generation',
      isRecommended: false,
      suggestedRole: ModelRole.decision,
      tags: ['gguf', '360M', 'decision', 'router'],
      description: 'Tiny 360M model ideal for fast intent/routing decisions.',
    ),
  ];
}
