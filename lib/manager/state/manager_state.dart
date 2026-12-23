import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/security/license_codec.dart';
import '../../core/utils/storage_path_resolver.dart';
import '../../state/app_state.dart';
import '../models/manager_models.dart';
import '../services/manager_store_service.dart';

class ManagerState extends ChangeNotifier {
  final ManagerStoreService store = ManagerStoreService();
  final _uuid = const Uuid();

  bool isInitialized = false;
  int navIndex = 0; // 0: Overview, 1: Workspaces, 2: Licenses, 3: Settings
  ThemeMode themeMode = ThemeMode.dark;
  String language = 'en';
  bool useSharedModelsCache = true;
  StoragePathConfig globalStoragePaths = const StoragePathConfig();

  List<CustomerWorkspace> workspaces = [];
  List<ManagedLicenseRecord> licenses = [];

  // Currently opened workspace (when admin enters a workspace)
  CustomerWorkspace? activeWorkspace;
  AppState? activeWorkspaceState;
  bool isOpeningWorkspace = false;

  int get totalCatalogs =>
      workspaces.fold(0, (sum, w) => sum + w.catalogCount);
  int get totalInstruments =>
      workspaces.fold(0, (sum, w) => sum + w.instrumentCount);
  int get totalFiles => workspaces.fold(0, (sum, w) => sum + w.fileCount);
  int get activeLicensesCount =>
      licenses.where((l) => l.effectiveStatus == 'active').length;

  Future<void> init() async {
    if (isInitialized) return;
    await store.init();
    final settings = await store.loadManagerSettings();
    themeMode = (settings['themeMode'] == 'light')
        ? ThemeMode.light
        : ThemeMode.dark;
    language = '${settings['language'] ?? 'en'}';
    useSharedModelsCache = settings['useSharedModelsCache'] != false;
    if (settings['globalStoragePaths'] is Map<String, dynamic>) {
      globalStoragePaths = StoragePathConfig.fromJson(
        settings['globalStoragePaths'] as Map<String, dynamic>,
      );
    }

    workspaces = await store.loadWorkspaces();
    licenses = await store.loadLicenses();
    isInitialized = true;
    notifyListeners();
  }

  void setNavIndex(int idx) {
    navIndex = idx;
    notifyListeners();
  }

  Future<void> toggleTheme() async {
    themeMode =
        themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    await _saveSettings();
    notifyListeners();
  }

  Future<void> toggleLanguage() async {
    language = language == 'en' ? 'fr' : 'en';
    await _saveSettings();
    notifyListeners();
  }

  String get effectiveSharedModelsPath =>
      globalStoragePaths.modelsRootPath.trim().isNotEmpty
          ? globalStoragePaths.modelsRootPath.trim()
          : store.sharedModelsDir.path;

  Future<void> setUseSharedModelsCache(bool value) async {
    useSharedModelsCache = value;
    await _saveSettings();
    notifyListeners();
  }

  Future<void> updateGlobalStoragePaths(StoragePathConfig next) async {
    globalStoragePaths = next;
    await _saveSettings();
    notifyListeners();
  }

  Future<void> _saveSettings() async {
    await store.saveManagerSettings({
      'themeMode': themeMode == ThemeMode.light ? 'light' : 'dark',
      'language': language,
      'useSharedModelsCache': useSharedModelsCache,
      'globalStoragePaths': globalStoragePaths.toJson(),
    });
  }

  // ==================== WORKSPACES ====================

  Future<CustomerWorkspace> createWorkspace({
    required String name,
    required String customerName,
    String description = '',
    File? initialBackupBundle,
    bool seedDemoData = false,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final id = _uuid.v4();
    var ws = CustomerWorkspace(
      id: id,
      name: name.trim(),
      customerName: customerName.trim(),
      description: description.trim(),
      createdAt: now,
      updatedAt: now,
    );

    final wsRoot = store.workspaceRootPath(id);
    final tempState = AppState(
      workspaceId: id,
      workspaceRootPath: wsRoot,
      sharedModelsDirPath:
          useSharedModelsCache ? effectiveSharedModelsPath : null,
      skipLicenseGate: true,
    );
    await tempState.init();

    if (initialBackupBundle != null) {
      await tempState.restoreBackup(initialBackupBundle);
    } else if (seedDemoData) {
      await tempState.completeOnboarding(loadDemo: true);
    }

    ws = ws.copyWith(
      catalogCount: tempState.catalogs.length,
      instrumentCount: tempState.instruments.length,
      fileCount: tempState.files.length,
      ragChunkCount: tempState.totalRagChunks,
    );
    await tempState.closeWorkspace();

    workspaces = [ws, ...workspaces];
    await store.saveWorkspaces(workspaces);
    notifyListeners();
    return ws;
  }

  Future<void> updateWorkspaceMetadata(
    String workspaceId, {
    required String name,
    required String customerName,
    required String description,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    workspaces = workspaces.map((w) {
      if (w.id != workspaceId) return w;
      return w.copyWith(
        name: name.trim(),
        customerName: customerName.trim(),
        description: description.trim(),
        updatedAt: now,
      );
    }).toList();
    if (activeWorkspace?.id == workspaceId) {
      activeWorkspace = workspaces.firstWhere((w) => w.id == workspaceId);
    }
    await store.saveWorkspaces(workspaces);
    notifyListeners();
  }

  Future<void> deleteWorkspace(String workspaceId) async {
    if (activeWorkspace?.id == workspaceId) {
      await exitWorkspace();
    }
    await store.deleteWorkspaceDirectory(workspaceId);
    workspaces = workspaces.where((w) => w.id != workspaceId).toList();
    await store.saveWorkspaces(workspaces);
    notifyListeners();
  }

  Future<void> openWorkspace(CustomerWorkspace workspace) async {
    if (isOpeningWorkspace) return;
    isOpeningWorkspace = true;
    notifyListeners();

    try {
      if (activeWorkspaceState != null) {
        await exitWorkspace();
      }
      final wsRoot = store.workspaceRootPath(workspace.id);
      final appState = AppState(
        workspaceId: workspace.id,
        workspaceRootPath: wsRoot,
        sharedModelsDirPath:
            useSharedModelsCache ? store.sharedModelsDir.path : null,
        skipLicenseGate: true,
      );
      await appState.init();
      activeWorkspace = workspace;
      activeWorkspaceState = appState;
      await _syncActiveWorkspaceStats();
    } finally {
      isOpeningWorkspace = false;
      notifyListeners();
    }
  }

  Future<void> _syncActiveWorkspaceStats() async {
    final ws = activeWorkspace;
    final state = activeWorkspaceState;
    if (ws == null || state == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final updated = ws.copyWith(
      updatedAt: now,
      catalogCount: state.catalogs.length,
      instrumentCount: state.instruments.length,
      fileCount: state.files.length,
      ragChunkCount: state.totalRagChunks,
    );
    activeWorkspace = updated;
    workspaces =
        workspaces.map((w) => w.id == updated.id ? updated : w).toList();
    await store.saveWorkspaces(workspaces);
  }

  Future<void> exitWorkspace() async {
    await _syncActiveWorkspaceStats();
    final state = activeWorkspaceState;
    activeWorkspace = null;
    activeWorkspaceState = null;
    notifyListeners();
    if (state != null) {
      await state.closeWorkspace();
    }
  }

  Future<File> exportWorkspaceBundle(
    CustomerWorkspace workspace, {
    String? customOutputPath,
    bool includeMedia = true,
    String? targetMediaPathHint,
    String? targetModelsPathHint,
  }) async {
    final bool isAlreadyOpen = activeWorkspace?.id == workspace.id &&
        activeWorkspaceState != null;
    late File outFile;

    if (isAlreadyOpen) {
      outFile = await activeWorkspaceState!.exportBackup(
        customPath: customOutputPath,
        includeMedia: includeMedia,
        targetMediaPathHint: targetMediaPathHint,
        targetModelsPathHint: targetModelsPathHint,
      );
      await _syncActiveWorkspaceStats();
    } else {
      final wsRoot = store.workspaceRootPath(workspace.id);
      final tempState = AppState(
        workspaceId: workspace.id,
        workspaceRootPath: wsRoot,
        sharedModelsDirPath:
            useSharedModelsCache ? effectiveSharedModelsPath : null,
        skipLicenseGate: true,
      );
      await tempState.init();
      outFile = await tempState.exportBackup(
        customPath: customOutputPath,
        includeMedia: includeMedia,
        targetMediaPathHint: targetMediaPathHint,
        targetModelsPathHint: targetModelsPathHint,
      );
      await tempState.closeWorkspace();
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    workspaces = workspaces.map((w) {
      if (w.id != workspace.id) return w;
      return w.copyWith(lastExportedAt: now, updatedAt: now);
    }).toList();
    if (activeWorkspace?.id == workspace.id) {
      activeWorkspace = workspaces.firstWhere((w) => w.id == workspace.id);
    }
    await store.saveWorkspaces(workspaces);
    notifyListeners();
    return outFile;
  }

  Future<void> importBackupIntoActiveWorkspace(
    File bundleFile, {
    String? overrideMediaRootPath,
    String? overrideModelsRootPath,
  }) async {
    final state = activeWorkspaceState;
    if (state == null) return;
    await state.restoreBackup(
      bundleFile,
      overrideMediaRootPath: overrideMediaRootPath,
      overrideModelsRootPath: overrideModelsRootPath,
    );
    await _syncActiveWorkspaceStats();
    notifyListeners();
  }

  // ==================== LICENSES ====================

  Future<List<ManagedLicenseRecord>> generateLicenses({
    required String customerName,
    CustomerWorkspace? workspace,
    required bool isPerpetual,
    int? durationDays,
    DateTime? expiresAtUtc,
    int count = 1,
    String notes = '',
  }) async {
    DateTime? expiry;
    if (!isPerpetual) {
      if (expiresAtUtc != null) {
        expiry = DateTime.utc(
          expiresAtUtc.year,
          expiresAtUtc.month,
          expiresAtUtc.day,
          23,
          59,
          59,
        );
      } else {
        final days = (durationDays ?? 30).clamp(1, 36500);
        expiry = DateTime.now().toUtc().add(Duration(days: days));
      }
    }

    final created = <ManagedLicenseRecord>[];
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    for (var i = 0; i < count.clamp(1, 50); i++) {
      final key = LicenseCodec.generate(
        unlimited: isPerpetual,
        expiresAtUtc: expiry,
      );
      created.add(
        ManagedLicenseRecord(
          id: _uuid.v4(),
          key: key,
          customerName: customerName.trim(),
          workspaceId: workspace?.id,
          workspaceName: workspace?.name,
          isPerpetual: isPerpetual,
          expiresAtMs: expiry?.millisecondsSinceEpoch,
          issuedAtMs: nowMs,
          status: 'active',
          notes: notes.trim(),
        ),
      );
    }

    licenses = [...created, ...licenses];
    await store.saveLicenses(licenses);
    notifyListeners();
    return created;
  }

  Future<void> toggleRevokeLicense(String licenseId) async {
    licenses = licenses.map((l) {
      if (l.id != licenseId) return l;
      return l.copyWith(
        status: l.status == 'revoked' ? 'active' : 'revoked',
      );
    }).toList();
    await store.saveLicenses(licenses);
    notifyListeners();
  }

  Future<void> deleteLicenseRecord(String licenseId) async {
    licenses = licenses.where((l) => l.id != licenseId).toList();
    await store.saveLicenses(licenses);
    notifyListeners();
  }

  ParsedLicense verifyLicenseKey(String key) => LicenseCodec.verify(key);

  // ==================== GLOBAL SUITE BACKUP / RESTORE ====================

  Future<File> exportGlobalWorkspacesSuite({String? customOutputPath}) async {
    if (activeWorkspaceState != null) {
      await _syncActiveWorkspaceStats();
    }
    return store.exportAllWorkspacesBundle(customOutputPath: customOutputPath);
  }

  Future<void> importGlobalWorkspacesSuite(File bundleFile) async {
    if (activeWorkspaceState != null) {
      await exitWorkspace();
    }
    await store.importAllWorkspacesBundle(bundleFile);
    workspaces = await store.loadWorkspaces();
    licenses = await store.loadLicenses();
    notifyListeners();
  }
}
