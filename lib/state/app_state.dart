import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../core/l10n/app_strings.dart';
import '../core/security/license_codec.dart';
import '../core/utils/storage_path_resolver.dart';
import '../models/domain_models.dart';
import '../models/model_config.dart';
import '../services/agent_service.dart';
import '../services/database_service.dart';
import '../services/file_storage_service.dart';
import '../services/huggingface_service.dart';
import '../services/license_service.dart';
import '../services/llm_service.dart';
import '../services/rag_service.dart';

class AppState extends ChangeNotifier {
  final String? workspaceId;
  final String? workspaceRootPath;
  final String? sharedModelsDirPath;
  final bool skipLicenseGate;

  late final DatabaseService dbService;
  late final FileStorageService storageService;
  final HuggingFaceService hfService = HuggingFaceService();
  final LicenseService licenseService = LicenseService();
  final LlmService llmService = LlmService();
  late final RagService ragService;
  late final AgentService agentService;

  final _uuid = const Uuid();
  SharedPreferences? _prefs;
  Timer? _licenseCheckTimer;

  bool get isLicensed => skipLicenseGate || licenseService.isValid;

  bool isInitialized = false;
  bool onboardingCompleted = false;
  ThemeMode themeMode = ThemeMode.dark;
  String language = 'en';
  int currentTabIndex = 0;
  String globalSearchQuery = '';

  UserProfile userProfile = const UserProfile();
  InferenceSettings inferenceSettings = const InferenceSettings();
  StoragePathConfig storagePaths = const StoragePathConfig();

  List<Catalog> catalogs = [];
  List<Instrument> instruments = [];
  List<StoredFile> files = [];
  List<InstalledModel> installedModels = [];
  List<ChatConversation> conversations = [];
  String? activeConversationId;
  List<ChatMessage> activeMessages = [];

  int totalRagChunks = 0;
  StorageStats storageStats = const StorageStats();

  bool isIndexing = false;
  double indexingProgress = 0.0;
  bool isLoadingModel = false;
  String? modelStatusMessage;
  bool isGenerating = false;
  bool wasCompactedNotice = false;
  final Map<String, List<String>> sessionAttachedDocNames = {};

  final Map<String, ModelDownloadProgress> activeDownloads = {};
  final Map<String, DownloadController> _downloadControllers = {};
  final Map<
      String,
      ({
        String repoId,
        HfModelFile weightFile,
        HfModelFile? mmprojFile,
        ModelRole role,
      })> _downloadJobs = {};

  AppStrings get strings => AppStrings(language);

  /// Current active chat model (local) if any.
  InstalledModel? get activeLocalChatModel {
    final id = inferenceSettings.activeChatModelId ??
        inferenceSettings.activeVisionModelId ??
        inferenceSettings.activeTextModelId;
    if (id == null) return null;
    return installedModels.where((m) => m.id == id).firstOrNull;
  }

  /// Whether the currently selected chat model supports image input.
  bool get activeChatSupportsVision {
    if (inferenceSettings.activeProvider == ProviderType.openAiCompatible) {
      final m = inferenceSettings.externalProvider.chatModel.toLowerCase();
      // External vision models or user-configured VL/gpt-4o/claude/gemini/llava/qwen-vl
      return m.contains('vl') ||
          m.contains('vision') ||
          m.contains('4o') ||
          m.contains('gemini') ||
          m.contains('claude') ||
          m.contains('llava');
    }
    final local = activeLocalChatModel;
    if (local == null) return false;
    return local.supportsVision || local.role == ModelRole.vision;
  }

  /// Estimated context tokens used in the active conversation.
  int get activeContextTokensUsed {
    final sysTokens = ChatMessage.estimateTokens(
      inferenceSettings.customSystemPrompt.isNotEmpty
          ? inferenceSettings.customSystemPrompt
          : 'You are DokoTrak AI industrial instrumentation assistant.',
    );
    var sum = sysTokens;
    for (final m in activeMessages) {
      sum += m.tokenCount > 0
          ? m.tokenCount
          : ChatMessage.estimateTokens(m.content);
      if (m.thinking != null && m.thinking!.isNotEmpty) {
        sum += ChatMessage.estimateTokens(m.thinking!);
      }
    }
    return sum;
  }

  double get activeContextUsageRatio {
    final ctx = inferenceSettings.contextSize;
    if (ctx <= 0) return 0.0;
    return (activeContextTokensUsed / ctx).clamp(0.0, 1.0);
  }

  List<String> get currentSessionDocNames =>
      activeConversationId == null
          ? const []
          : (sessionAttachedDocNames[activeConversationId!] ?? const []);

  AppState({
    this.workspaceId,
    this.workspaceRootPath,
    this.sharedModelsDirPath,
    this.skipLicenseGate = false,
  }) {
    final dbDir = workspaceRootPath != null
        ? '$workspaceRootPath${Platform.pathSeparator}db'
        : null;
    final dataDir = workspaceRootPath != null
        ? '$workspaceRootPath${Platform.pathSeparator}data'
        : null;
    dbService = DatabaseService(
      customDbDirPath: dbDir,
      dbName: workspaceId != null ? 'ws_${workspaceId!.replaceAll('-', '_')}' : 'dokotrak_local',
    );
    storageService = FileStorageService(
      customRootDirPath: dataDir,
      sharedModelsDirPath: sharedModelsDirPath,
    );
    ragService = RagService(db: dbService, llm: llmService);
    agentService = AgentService(llm: llmService, rag: ragService);
  }

  File? get _workspacePrefsFile => workspaceRootPath == null
      ? null
      : File('$workspaceRootPath${Platform.pathSeparator}workspace_prefs.json');

  Future<void> init() async {
    if (isInitialized) return;
    _prefs = await SharedPreferences.getInstance();
    if (!skipLicenseGate) {
      await licenseService.init(_prefs!);
    }
    await _loadPrefs();
    await storageService.init(config: storagePaths);
    await dbService.init();

    // Periodic expiration check (logs out automatically if key expires)
    if (!skipLicenseGate) {
      _licenseCheckTimer?.cancel();
      _licenseCheckTimer = Timer.periodic(const Duration(seconds: 60), (_) async {
        final wasValid = licenseService.isValid;
        await licenseService.revalidate();
        if (wasValid && !licenseService.isValid) {
          notifyListeners();
        }
      });
    }

    await refreshAllData();

    // Pre-warm active local Chat/VL + Embedding models in background at startup
    // so they stay resident like a local listening server!
    if (inferenceSettings.activeProvider == ProviderType.localLlama) {
      _prewarmResidentModels();
    }

    isInitialized = true;
    notifyListeners();
  }

  Future<void> closeWorkspace() async {
    _licenseCheckTimer?.cancel();
    await llmService.dispose();
    await dbService.close();
  }

  Future<void> _prewarmResidentModels() async {
    final chatModel = activeLocalChatModel;
    if (chatModel != null && await File(chatModel.filePath).exists()) {
      await activateLocalModel(chatModel);
    }
    final embId = inferenceSettings.activeEmbeddingModelId;
    if (embId != null) {
      final embModel = installedModels.where((m) => m.id == embId).firstOrNull;
      if (embModel != null && await File(embModel.filePath).exists()) {
        await activateLocalModel(embModel);
      }
    }
  }

  Future<void> _loadPrefs() async {
    final wsFile = _workspacePrefsFile;
    if (wsFile != null) {
      onboardingCompleted = true;
      if (await wsFile.exists()) {
        try {
          final map = jsonDecode(await wsFile.readAsString()) as Map<String, dynamic>;
          final themeStr = '${map['theme_mode'] ?? 'dark'}';
          themeMode = themeStr == 'light' ? ThemeMode.light : ThemeMode.dark;
          language = '${map['language'] ?? 'en'}';
          if (map['user_profile'] is Map<String, dynamic>) {
            userProfile = UserProfile.fromJson(map['user_profile'] as Map<String, dynamic>);
          }
          if (map['inference_settings'] is Map<String, dynamic>) {
            inferenceSettings = InferenceSettings.fromJson(
              map['inference_settings'] as Map<String, dynamic>,
            );
          }
          if (map['storage_paths'] is Map<String, dynamic>) {
            storagePaths = StoragePathConfig.fromJson(
              map['storage_paths'] as Map<String, dynamic>,
            );
          }
        } catch (_) {}
      }
      return;
    }

    final p = _prefs;
    if (p == null) return;
    onboardingCompleted = p.getBool('onboarding_completed') ?? false;
    final themeStr = p.getString('theme_mode') ?? 'dark';
    themeMode = themeStr == 'light' ? ThemeMode.light : ThemeMode.dark;
    language = p.getString('language') ?? 'en';

    final profStr = p.getString('user_profile');
    if (profStr != null) {
      try {
        userProfile = UserProfile.fromJson(
          jsonDecode(profStr) as Map<String, dynamic>,
        );
      } catch (_) {}
    }

    final infStr = p.getString('inference_settings');
    if (infStr != null) {
      try {
        inferenceSettings = InferenceSettings.fromJson(
          jsonDecode(infStr) as Map<String, dynamic>,
        );
      } catch (_) {}
    }

    final spStr = p.getString('storage_paths');
    if (spStr != null) {
      try {
        storagePaths = StoragePathConfig.fromJson(
          jsonDecode(spStr) as Map<String, dynamic>,
        );
      } catch (_) {}
    }
  }

  Future<void> _savePrefs() async {
    final wsFile = _workspacePrefsFile;
    if (wsFile != null) {
      if (!await wsFile.parent.exists()) {
        await wsFile.parent.create(recursive: true);
      }
      await wsFile.writeAsString(
        const JsonEncoder.withIndent('  ').convert({
          'theme_mode': themeMode == ThemeMode.light ? 'light' : 'dark',
          'language': language,
          'user_profile': userProfile.toJson(),
          'inference_settings': inferenceSettings.toJson(),
          'storage_paths': storagePaths.toJson(),
        }),
      );
      return;
    }

    final p = _prefs;
    if (p == null) return;
    await p.setBool('onboarding_completed', onboardingCompleted);
    await p.setString('theme_mode', themeMode == ThemeMode.light ? 'light' : 'dark');
    await p.setString('language', language);
    await p.setString('user_profile', jsonEncode(userProfile.toJson()));
    await p.setString(
      'inference_settings',
      jsonEncode(inferenceSettings.toJson()),
    );
    await p.setString('storage_paths', jsonEncode(storagePaths.toJson()));
  }

  Future<void> updateStoragePaths(
    StoragePathConfig next, {
    bool refactorExistingDbPaths = true,
  }) async {
    storagePaths = next;
    await storageService.configurePaths(next);
    if (refactorExistingDbPaths && dbService.isReady) {
      final exported = await dbService.exportAllTables();
      final resolved = StoragePathResolver.resolveDatabaseImport(
        exported,
        filesDirPath: storageService.filesDir.path,
        imagesDirPath: storageService.imagesDir.path,
        modelsDirPath: storageService.modelsDir.path,
      );
      await dbService.importAllTables(resolved);
    }
    await _savePrefs();
    await refreshAllData();
  }

  Future<void> refreshAllData() async {
    catalogs = await dbService.getCatalogs();
    instruments = await dbService.getInstruments();
    files = await dbService.getFiles();
    installedModels = await dbService.getInstalledModels();
    conversations = await dbService.getConversations();
    totalRagChunks = await dbService.getChunkCount();
    storageStats = await storageService.computeStats();

    if (activeConversationId != null) {
      activeMessages = await dbService.getMessages(activeConversationId!);
    } else if (conversations.isNotEmpty) {
      activeConversationId = conversations.first.id;
      activeMessages = await dbService.getMessages(activeConversationId!);
    } else {
      activeMessages = [];
    }
    notifyListeners();
  }

  // ---------------- NAVIGATION & UI PREFS ----------------

  void setTab(int index) {
    currentTabIndex = index;
    notifyListeners();
  }

  void setGlobalSearch(String query) {
    globalSearchQuery = query;
    notifyListeners();
  }

  Future<ParsedLicense> activateLicense(String key) async {
    final res = await licenseService.activate(key);
    notifyListeners();
    return res;
  }

  Future<void> toggleTheme() async {
    themeMode = themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    await _savePrefs();
    notifyListeners();
  }

  Future<void> toggleLanguage() async {
    language = language == 'en' ? 'fr' : 'en';
    await _savePrefs();
    notifyListeners();
  }

  Future<void> completeOnboarding({bool loadDemo = false}) async {
    if (loadDemo && catalogs.isEmpty && instruments.isEmpty) {
      await dbService.seedDemoIndustrialData();
      await refreshAllData();
      await reindexAllDocuments();
    }
    onboardingCompleted = true;
    await _savePrefs();
    notifyListeners();
  }

  Future<void> updateUserProfile(UserProfile profile) async {
    userProfile = profile;
    await _savePrefs();
    notifyListeners();
  }

  Future<void> updateInferenceSettings(InferenceSettings next) async {
    inferenceSettings = next;
    await _savePrefs();
    notifyListeners();
  }

  // ---------------- CATALOGS & INSTRUMENTS CRUD ----------------

  Future<void> saveCatalog(Catalog catalog) async {
    await dbService.upsertCatalog(catalog);
    await refreshAllData();
  }

  Future<void> deleteCatalog(String id) async {
    await dbService.deleteCatalog(id);
    await refreshAllData();
  }

  Future<void> saveInstrument(Instrument instrument, {bool autoIndex = true}) async {
    await dbService.upsertInstrument(instrument);
    if (autoIndex) {
      final catName = catalogs
          .where((c) => c.id == instrument.catalogId)
          .firstOrNull
          ?.name;
      await ragService.indexInstrument(
        instrument,
        catalogName: catName,
        settings: inferenceSettings,
      );
    }
    await refreshAllData();
  }

  Future<void> deleteInstrument(String id) async {
    await dbService.deleteInstrument(id);
    await refreshAllData();
  }

  Future<StoredFile> attachFileToInstrument({
    required File sourceFile,
    required String originalName,
    String? instrumentId,
    bool autoIndex = true,
  }) async {
    final saved = await storageService.saveManagedFile(
      sourceFile,
      originalName: originalName,
    );
    final ext = originalName.contains('.')
        ? originalName.split('.').last.toLowerCase()
        : 'txt';
    final stored = StoredFile(
      id: _uuid.v4(),
      name: originalName,
      originalName: originalName,
      ext: ext,
      size: await saved.length(),
      localPath: saved.path,
      instrumentId: instrumentId,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    await dbService.upsertFile(stored);

    if (instrumentId != null) {
      final inst = instruments.where((i) => i.id == instrumentId).firstOrNull;
      if (inst != null) {
        final nextIds = [...inst.fileIds, stored.id];
        await dbService.upsertInstrument(inst.copyWith(fileIds: nextIds));
      }
    }

    if (autoIndex) {
      await ragService.indexFile(stored, settings: inferenceSettings);
    }
    await refreshAllData();
    return stored;
  }

  Future<void> deleteStoredFile(StoredFile file) async {
    await storageService.deleteLocalFile(file.localPath);
    await dbService.deleteFile(file.id);
    await refreshAllData();
  }

  Future<void> reindexAllDocuments() async {
    if (isIndexing) return;
    isIndexing = true;
    indexingProgress = 0.0;
    notifyListeners();
    try {
      await ragService.reindexAll(
        catalogs: catalogs,
        instruments: instruments,
        files: files,
        settings: inferenceSettings,
        onProgress: (done, total) {
          indexingProgress = total > 0 ? done / total : 1.0;
          notifyListeners();
        },
      );
    } finally {
      isIndexing = false;
      indexingProgress = 1.0;
      await refreshAllData();
    }
  }

  /// Bulk import instruments from CSV text (columns: name,description,catalog,TAG,ADRESS,CARTE,DEVICE,REPERE)
  Future<int> importInstrumentsCsv(String csvText) async {
    final lines = csvText
        .split(RegExp(r'\r?\n'))
        .where((l) => l.trim().isNotEmpty)
        .toList();
    if (lines.length < 2) return 0;

    final headers = lines.first.split(',').map((h) => h.trim()).toList();
    var count = 0;
    final now = DateTime.now().millisecondsSinceEpoch;

    for (var i = 1; i < lines.length; i++) {
      final cols = lines[i].split(',').map((c) => c.trim()).toList();
      if (cols.isEmpty || cols.first.isEmpty) continue;

      final rowMap = <String, String>{};
      for (var c = 0; c < headers.length && c < cols.length; c++) {
        if (cols[c].isNotEmpty) rowMap[headers[c]] = cols[c];
      }

      final name = rowMap.remove('name') ?? rowMap['TAG'] ?? 'Instrument $i';
      final desc = rowMap.remove('description') ?? '';
      final catName = rowMap.remove('catalog') ?? 'Imported';

      var cat = catalogs
          .where((c) => c.name.toLowerCase() == catName.toLowerCase())
          .firstOrNull;
      if (cat == null) {
        cat = Catalog(
          id: _uuid.v4(),
          name: catName,
          createdAt: now,
          updatedAt: now,
        );
        await dbService.upsertCatalog(cat);
        catalogs = [...catalogs, cat];
      }

      final inst = Instrument(
        id: _uuid.v4(),
        name: name,
        description: desc,
        catalogId: cat.id,
        fields: rowMap,
        createdAt: now + i,
        updatedAt: now + i,
      );
      await dbService.upsertInstrument(inst);
      count++;
    }

    await refreshAllData();
    return count;
  }

  // ---------------- MODELS MANAGEMENT & HF DOWNLOADS ----------------

  Future<void> registerLocalModelFile({
    required String filePath,
    String? mmprojPath,
    required ModelRole role,
    String? customName,
    String repoId = '',
  }) async {
    final f = File(filePath);
    final size = await f.exists() ? await f.length() : 0;
    final baseName = customName ?? f.path.split(RegExp(r'[/\\]')).last;
    final quantMatch = RegExp(
      r'(Q\d_[A-Z0-9_]+|F16|FP16|BF16|IQ\d_[A-Z]+)',
      caseSensitive: false,
    ).firstMatch(baseName);

    final model = InstalledModel(
      id: _uuid.v4(),
      name: baseName,
      repoId: repoId,
      role: role,
      filePath: filePath,
      mmprojPath: mmprojPath,
      sizeBytes: size,
      quantization: quantMatch?.group(0)?.toUpperCase() ?? 'GGUF',
      supportsVision: (mmprojPath != null && mmprojPath.isNotEmpty) ||
          baseName.toLowerCase().contains('-vl'),
      installedAt: DateTime.now().millisecondsSinceEpoch,
    );

    await dbService.upsertInstalledModel(model);
    await refreshAllData();

    if ((role == ModelRole.text || role == ModelRole.vision) &&
        inferenceSettings.activeChatModelId == null) {
      await activateLocalModel(model);
    } else if (role == ModelRole.embedding &&
        inferenceSettings.activeEmbeddingModelId == null) {
      await activateLocalModel(model);
    }
  }

  Future<void> activateLocalModel(InstalledModel model) async {
    isLoadingModel = true;
    modelStatusMessage = 'Loading ${model.name}...';
    notifyListeners();

    try {
      if (model.role == ModelRole.text || model.role == ModelRole.vision) {
        await llmService.loadLocalChatModel(
          modelPath: model.filePath,
          mmprojPath: model.mmprojPath,
          contextSize: inferenceSettings.contextSize,
          gpuLayers: inferenceSettings.gpuLayers,
          threads: inferenceSettings.threads,
          flashAttention: inferenceSettings.flashAttention,
          kvCacheType: inferenceSettings.kvCacheType,
          batchSize: inferenceSettings.batchSize,
          microBatchSize: inferenceSettings.microBatchSize,
          useMmap: inferenceSettings.useMmap,
        );
        inferenceSettings = inferenceSettings.copyWith(
          activeProvider: ProviderType.localLlama,
          activeChatModelId: model.id,
          activeTextModelId: model.role == ModelRole.text
              ? model.id
              : inferenceSettings.activeTextModelId,
          activeVisionModelId: model.role == ModelRole.vision
              ? model.id
              : inferenceSettings.activeVisionModelId,
        );
      } else if (model.role == ModelRole.embedding) {
        await llmService.loadLocalEmbeddingModel(
          modelPath: model.filePath,
          threads: inferenceSettings.threads,
        );
        inferenceSettings = inferenceSettings.copyWith(
          activeEmbeddingModelId: model.id,
        );
      } else if (model.role == ModelRole.tts) {
        inferenceSettings =
            inferenceSettings.copyWith(activeTtsModelId: model.id);
      } else if (model.role == ModelRole.stt) {
        inferenceSettings =
            inferenceSettings.copyWith(activeSttModelId: model.id);
      } else if (model.role == ModelRole.decision) {
        inferenceSettings =
            inferenceSettings.copyWith(activeDecisionModelId: model.id);
      }
      await _savePrefs();
      modelStatusMessage = 'Ready: ${model.name}';
    } catch (e) {
      modelStatusMessage = 'Failed to load ${model.name}: $e';
    } finally {
      isLoadingModel = false;
      notifyListeners();
    }
  }

  Future<void> updateInstalledModelRole(
    InstalledModel model,
    ModelRole newRole,
  ) async {
    final updated = model.copyWith(
      role: newRole,
      supportsVision: newRole == ModelRole.vision || model.mmprojPath != null,
    );
    await dbService.upsertInstalledModel(updated);
    await refreshAllData();
  }

  Future<void> reloadActiveChatModel() async {
    final active = activeLocalChatModel;
    if (active != null) {
      await activateLocalModel(active);
    }
  }

  Future<void> stopGeneration() async {
    await llmService.cancelGeneration();
  }

  Future<void> deleteInstalledModel(InstalledModel model) async {
    if (inferenceSettings.activeChatModelId == model.id) {
      await llmService.unloadLocalChatModel();
      inferenceSettings = inferenceSettings.copyWith(clearChatModel: true);
      await _savePrefs();
    }
    if (inferenceSettings.activeEmbeddingModelId == model.id) {
      await llmService.unloadLocalEmbeddingModel();
      inferenceSettings = inferenceSettings.copyWith(clearEmbeddingModel: true);
      await _savePrefs();
    }
    await storageService.deleteLocalFile(model.filePath);
    if (model.mmprojPath != null) {
      await storageService.deleteLocalFile(model.mmprojPath!);
    }
    await dbService.deleteInstalledModel(model.id);
    await refreshAllData();
  }

  Future<void> downloadFromHuggingFace({
    required String repoId,
    required HfModelFile weightFile,
    HfModelFile? mmprojFile,
    required ModelRole role,
  }) async {
    final dlId = '$repoId/${weightFile.fileName}';
    _downloadJobs[dlId] = (
      repoId: repoId,
      weightFile: weightFile,
      mmprojFile: mmprojFile,
      role: role,
    );
    await _runDownloadJob(dlId);
  }

  Future<void> _runDownloadJob(String dlId) async {
    final job = _downloadJobs[dlId];
    if (job == null) return;

    final controller = DownloadController();
    _downloadControllers[dlId] = controller;
    final hfToken = inferenceSettings.huggingFaceToken;

    final prev = activeDownloads[dlId];
    activeDownloads[dlId] = ModelDownloadProgress(
      id: dlId,
      fileName: job.weightFile.fileName,
      receivedBytes: prev?.receivedBytes ?? 0,
      totalBytes: job.weightFile.size,
      isPaused: false,
    );
    notifyListeners();

    try {
      final weightDest =
          await storageService.getModelDestinationPath(job.weightFile.fileName);
      if (!await File(weightDest).exists()) {
        await hfService.downloadFile(
          repoId: job.repoId,
          remotePath: job.weightFile.path,
          destinationPath: weightDest,
          controller: controller,
          hfToken: hfToken,
          knownSize: job.weightFile.size,
          onProgress: (rec, tot, speed) {
            activeDownloads[dlId] = ModelDownloadProgress(
              id: dlId,
              fileName: job.weightFile.fileName,
              receivedBytes: rec,
              totalBytes: tot > 0 ? tot : job.weightFile.size,
              bytesPerSec: speed,
            );
            notifyListeners();
          },
        );
      }

      String? mmprojDest;
      if (job.mmprojFile != null) {
        mmprojDest = await storageService
            .getModelDestinationPath(job.mmprojFile!.fileName);
        if (!await File(mmprojDest).exists()) {
          activeDownloads[dlId] = ModelDownloadProgress(
            id: dlId,
            fileName: job.mmprojFile!.fileName,
            totalBytes: job.mmprojFile!.size,
          );
          notifyListeners();
          await hfService.downloadFile(
            repoId: job.repoId,
            remotePath: job.mmprojFile!.path,
            destinationPath: mmprojDest,
            controller: controller,
            hfToken: hfToken,
            knownSize: job.mmprojFile!.size,
            onProgress: (rec, tot, speed) {
              activeDownloads[dlId] = ModelDownloadProgress(
                id: dlId,
                fileName: job.mmprojFile!.fileName,
                receivedBytes: rec,
                totalBytes: tot > 0 ? tot : job.mmprojFile!.size,
                bytesPerSec: speed,
              );
              notifyListeners();
            },
          );
        }
      }

      activeDownloads[dlId] = ModelDownloadProgress(
        id: dlId,
        fileName: job.weightFile.fileName,
        receivedBytes: job.weightFile.size,
        totalBytes: job.weightFile.size,
        isCompleted: true,
      );

      await registerLocalModelFile(
        filePath: weightDest,
        mmprojPath: mmprojDest,
        role: job.role,
        customName: '${job.repoId.split('/').last} (${job.weightFile.fileName})',
        repoId: job.repoId,
      );
      _downloadJobs.remove(dlId);
    } on DownloadPausedException {
      final cur = activeDownloads[dlId];
      if (cur != null) {
        activeDownloads[dlId] = ModelDownloadProgress(
          id: dlId,
          fileName: cur.fileName,
          receivedBytes: cur.receivedBytes,
          totalBytes: cur.totalBytes,
          bytesPerSec: 0,
          isPaused: true,
        );
      }
    } on DownloadCancelledException {
      activeDownloads.remove(dlId);
      _downloadJobs.remove(dlId);
    } catch (e) {
      final cur = activeDownloads[dlId];
      activeDownloads[dlId] = ModelDownloadProgress(
        id: dlId,
        fileName: cur?.fileName ?? job.weightFile.fileName,
        receivedBytes: cur?.receivedBytes ?? 0,
        totalBytes: cur?.totalBytes ?? job.weightFile.size,
        error: '$e',
      );
    } finally {
      _downloadControllers.remove(dlId);
      notifyListeners();
    }
  }

  void pauseDownload(String dlId) {
    _downloadControllers[dlId]?.pause();
    final cur = activeDownloads[dlId];
    if (cur != null) {
      activeDownloads[dlId] = ModelDownloadProgress(
        id: dlId,
        fileName: cur.fileName,
        receivedBytes: cur.receivedBytes,
        totalBytes: cur.totalBytes,
        bytesPerSec: 0,
        isPaused: true,
      );
      notifyListeners();
    }
  }

  Future<void> resumeDownload(String dlId) async {
    if (_downloadJobs.containsKey(dlId)) {
      await _runDownloadJob(dlId);
    }
  }

  void cancelDownload(String dlId) {
    _downloadControllers[dlId]?.cancel();
    _downloadControllers.remove(dlId);
    _downloadJobs.remove(dlId);
    activeDownloads.remove(dlId);
    notifyListeners();
  }

  // ---------------- CHAT & AGENT ----------------

  Future<ChatConversation> createNewConversation({String mode = 'auto'}) async {
    llmService.resetChatSession();
    final now = DateTime.now().millisecondsSinceEpoch;
    final conv = ChatConversation(
      id: _uuid.v4(),
      title: language == 'fr' ? 'Nouvelle discussion' : 'New Chat',
      mode: mode,
      createdAt: now,
      updatedAt: now,
    );
    await dbService.upsertConversation(conv);
    activeConversationId = conv.id;
    activeMessages = [];
    await refreshAllData();
    return conv;
  }

  Future<void> selectConversation(String id) async {
    if (activeConversationId != id) {
      llmService.resetChatSession();
    }
    activeConversationId = id;
    activeMessages = await dbService.getMessages(id);
    notifyListeners();
  }

  Future<void> togglePinConversation(ChatConversation conv) async {
    await dbService.upsertConversation(conv.copyWith(isPinned: !conv.isPinned));
    await refreshAllData();
  }

  Future<void> renameConversation(ChatConversation conv, String newTitle) async {
    if (newTitle.trim().isEmpty) return;
    await dbService.upsertConversation(
      conv.copyWith(title: newTitle.trim()),
    );
    await refreshAllData();
  }

  Future<void> deleteConversation(String id) async {
    await dbService.deleteConversation(id);
    if (activeConversationId == id) {
      activeConversationId = null;
      activeMessages = [];
    }
    await refreshAllData();
  }

  /// Attach & embed a document scoped to the current chat session for RAG Q&A.
  Future<int> attachSessionDocument({
    required File sourceFile,
    required String originalName,
  }) async {
    if (activeConversationId == null) {
      await createNewConversation();
    }
    final convId = activeConversationId!;
    final saved = await storageService.saveManagedFile(
      sourceFile,
      originalName: originalName,
    );
    final count = await ragService.indexSessionDocument(
      conversationId: convId,
      filePath: saved.path,
      fileName: originalName,
      settings: inferenceSettings,
    );
    final list = sessionAttachedDocNames.putIfAbsent(convId, () => []);
    if (!list.contains(originalName)) {
      list.add(originalName);
    }
    await refreshAllData();
    return count;
  }

  /// Compact older messages in the active conversation when context usage exceeds threshold.
  Future<bool> compactActiveConversationIfNeeded({bool force = false}) async {
    if (activeConversationId == null || activeMessages.length < 4) return false;
    final threshold = inferenceSettings.compactionThresholdPercent / 100.0;
    if (!force &&
        (!inferenceSettings.autoCompactionEnabled ||
            activeContextUsageRatio < threshold)) {
      return false;
    }

    final convId = activeConversationId!;
    final keepCount = activeMessages.length > 4 ? 4 : 2;
    final toCompact =
        activeMessages.sublist(0, activeMessages.length - keepCount);
    final kept = activeMessages.sublist(activeMessages.length - keepCount);

    final summaryBuf = StringBuffer('[Compacted Context Summary]\n');
    for (final m in toCompact) {
      final snippet = m.content.length > 140
          ? '${m.content.substring(0, 140)}...'
          : m.content;
      summaryBuf.writeln('- ${m.role}: $snippet');
    }
    final summaryText = summaryBuf.toString().trim();

    for (final old in toCompact) {
      await dbService.deleteMessageById(old.id);
    }

    final summaryMsg = ChatMessage(
      id: _uuid.v4(),
      conversationId: convId,
      role: 'assistant',
      content: summaryText,
      tokenCount: ChatMessage.estimateTokens(summaryText),
      createdAt: toCompact.first.createdAt,
    );
    await dbService.upsertMessage(summaryMsg);
    activeMessages = [summaryMsg, ...kept];
    llmService.resetChatSession();
    wasCompactedNotice = true;
    notifyListeners();
    return true;
  }

  /// Edit a previous user message: removes it and all subsequent messages,
  /// then sends the edited prompt cleanly.
  Future<void> editAndResendMessage({
    required ChatMessage targetMessage,
    required String newText,
    String mode = 'auto',
    bool? reasoningEnabled,
  }) async {
    if (isGenerating || newText.trim().isEmpty) return;
    final idx = activeMessages.indexWhere((m) => m.id == targetMessage.id);
    if (idx < 0) return;

    llmService.resetChatSession();
    final toDelete = activeMessages.sublist(idx);
    for (final m in toDelete) {
      await dbService.deleteMessageById(m.id);
    }
    activeMessages = activeMessages.sublist(0, idx);
    notifyListeners();

    await sendChatMessage(
      text: newText.trim(),
      mode: mode,
      imagePaths: targetMessage.imagePaths,
      reasoningEnabled: reasoningEnabled,
    );
  }

  Future<void> sendChatMessage({
    required String text,
    String mode = 'auto',
    List<String> imagePaths = const [],
    bool? reasoningEnabled,
  }) async {
    if (isGenerating || text.trim().isEmpty) return;

    if (activeConversationId == null) {
      await createNewConversation(mode: mode);
    }
    final convId = activeConversationId!;

    // Run auto-compaction if threshold exceeded
    wasCompactedNotice = false;
    await compactActiveConversationIfNeeded();

    final now = DateTime.now().millisecondsSinceEpoch;
    final stopwatch = Stopwatch()..start();

    // Auto-title conversation on first message
    final conv = conversations.where((c) => c.id == convId).firstOrNull;
    if (conv != null && activeMessages.isEmpty) {
      final title = text.trim().length > 40
          ? '${text.trim().substring(0, 40)}...'
          : text.trim();
      await dbService.upsertConversation(
        conv.copyWith(title: title, mode: mode, updatedAt: now),
      );
    }

    final userMsg = ChatMessage(
      id: _uuid.v4(),
      conversationId: convId,
      role: 'user',
      content: text.trim(),
      imagePaths: imagePaths,
      tokenCount: ChatMessage.estimateTokens(text.trim()),
      createdAt: now,
    );
    await dbService.upsertMessage(userMsg);

    final assistantMsgId = _uuid.v4();
    var assistantMsg = ChatMessage(
      id: assistantMsgId,
      conversationId: convId,
      role: 'assistant',
      content: '',
      createdAt: now + 1,
    );

    activeMessages = [...activeMessages, userMsg, assistantMsg];
    isGenerating = true;
    notifyListeners();

    try {
      await for (final update in agentService.runAgent(
        userQuery: text.trim(),
        mode: mode,
        lang: language,
        settings: inferenceSettings,
        catalogs: catalogs,
        instruments: instruments,
        history: activeMessages.sublist(0, activeMessages.length - 2),
        imagePaths: imagePaths,
        conversationId: convId,
        hasSessionDocs: currentSessionDocNames.isNotEmpty,
        reasoningEnabledOverride: reasoningEnabled,
      )) {
        final fullTokens = ChatMessage.estimateTokens(update.text) +
            ChatMessage.estimateTokens(update.thinking);
        assistantMsg = assistantMsg.copyWith(
          content: update.text,
          thinking: update.thinking.isNotEmpty ? update.thinking : null,
          citations: update.citations,
          toolCalls: update.toolCalls,
          tokenCount: fullTokens,
          elapsedMs: stopwatch.elapsedMilliseconds,
        );
        activeMessages = [
          ...activeMessages.sublist(0, activeMessages.length - 1),
          assistantMsg,
        ];
        notifyListeners();
      }
      stopwatch.stop();
      assistantMsg = assistantMsg.copyWith(
        elapsedMs: stopwatch.elapsedMilliseconds,
        tokenCount: ChatMessage.estimateTokens(assistantMsg.content) +
            ChatMessage.estimateTokens(assistantMsg.thinking ?? ''),
      );
      await dbService.upsertMessage(assistantMsg);
    } finally {
      stopwatch.stop();
      isGenerating = false;
      await refreshAllData();
    }
  }

  /// Open Chat tab and immediately ask AI about a specific instrument.
  Future<void> askAiAboutInstrument(Instrument inst) async {
    await createNewConversation(mode: 'auto');
    currentTabIndex = 1;
    notifyListeners();
    final q = language == 'fr'
        ? 'Donne-moi un résumé technique complet de l\'instrument ${inst.name} (TAG, adresse API, carte E/S, repère et documents associés).'
        : 'Give me a complete technical summary of instrument ${inst.name} (TAG, PLC address, I/O card, terminal block, and related docs).';
    await sendChatMessage(text: q, mode: 'auto');
  }

  // ---------------- BACKUP & RESTORE ----------------

  Future<File> exportBackup({
    String? customPath,
    bool includeMedia = true,
    String? targetMediaPathHint,
    String? targetModelsPathHint,
  }) async {
    final prefsMap = {
      'userProfile': userProfile.toJson(),
      'language': language,
      'themeMode': themeMode == ThemeMode.light ? 'light' : 'dark',
    };
    return storageService.createBackupBundle(
      dbService: dbService,
      preferences: prefsMap,
      customOutputPath: customPath,
      includeMedia: includeMedia,
      targetMediaPathHint: targetMediaPathHint,
      targetModelsPathHint: targetModelsPathHint,
    );
  }

  Future<void> restoreBackup(
    File bundleFile, {
    String? overrideMediaRootPath,
    String? overrideModelsRootPath,
    bool applyOverridesToActivePaths = true,
  }) async {
    if (applyOverridesToActivePaths &&
        ((overrideMediaRootPath != null &&
                overrideMediaRootPath.trim().isNotEmpty) ||
            (overrideModelsRootPath != null &&
                overrideModelsRootPath.trim().isNotEmpty))) {
      storagePaths = storagePaths.copyWith(
        mediaRootPath: (overrideMediaRootPath != null &&
                overrideMediaRootPath.trim().isNotEmpty)
            ? overrideMediaRootPath.trim()
            : storagePaths.mediaRootPath,
        modelsRootPath: (overrideModelsRootPath != null &&
                overrideModelsRootPath.trim().isNotEmpty)
            ? overrideModelsRootPath.trim()
            : storagePaths.modelsRootPath,
      );
      await storageService.configurePaths(storagePaths);
    }

    final restoredPrefs = await storageService.restoreBackupBundle(
      bundleFile: bundleFile,
      dbService: dbService,
      overrideMediaRootPath: overrideMediaRootPath,
      overrideModelsRootPath: overrideModelsRootPath,
    );
    if (restoredPrefs['userProfile'] is Map<String, dynamic>) {
      userProfile = UserProfile.fromJson(
        restoredPrefs['userProfile'] as Map<String, dynamic>,
      );
    }
    if (restoredPrefs['language'] is String) {
      language = restoredPrefs['language'] as String;
    }
    await _savePrefs();
    await refreshAllData();
    await reindexAllDocuments();
  }

  @override
  void dispose() {
    _licenseCheckTimer?.cancel();
    llmService.dispose();
    super.dispose();
  }
}
