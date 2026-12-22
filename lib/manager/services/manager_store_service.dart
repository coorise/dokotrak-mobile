import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:path_provider/path_provider.dart';

import '../models/manager_models.dart';

/// Persists global Projects Manager metadata (`workspaces.json`, `licenses.json`,
/// `manager_settings.json`), per-workspace directories, shared GGUF models folder,
/// and global `.workspaces.dokotrak` full-suite archive backup/restore.
class ManagerStoreService {
  static const String packageId = 'com.iautec.dokotrak.manager';
  static const String appName = 'DokoTrak Projects Manager';

  final String? customRootPath;

  late Directory _rootDir;
  late Directory _workspacesDir;
  late Directory _sharedModelsDir;
  late Directory _globalBackupsDir;
  bool _initialized = false;

  ManagerStoreService({this.customRootPath});

  Directory get rootDir => _rootDir;
  Directory get workspacesDir => _workspacesDir;
  Directory get sharedModelsDir => _sharedModelsDir;
  Directory get globalBackupsDir => _globalBackupsDir;

  File get _workspacesFile =>
      File('${_rootDir.path}${Platform.pathSeparator}workspaces.json');
  File get _licensesFile =>
      File('${_rootDir.path}${Platform.pathSeparator}licenses.json');
  File get _settingsFile =>
      File('${_rootDir.path}${Platform.pathSeparator}manager_settings.json');

  Future<void> init() async {
    if (_initialized) return;
    if (customRootPath != null && customRootPath!.isNotEmpty) {
      _rootDir = Directory(customRootPath!);
    } else {
      final appDocs = await getApplicationDocumentsDirectory();
      _rootDir =
          Directory('${appDocs.path}${Platform.pathSeparator}dokotrak_manager');
    }
    _workspacesDir =
        Directory('${_rootDir.path}${Platform.pathSeparator}workspaces');
    _sharedModelsDir =
        Directory('${_rootDir.path}${Platform.pathSeparator}shared_models');
    _globalBackupsDir =
        Directory('${_rootDir.path}${Platform.pathSeparator}global_backups');

    for (final d in [
      _rootDir,
      _workspacesDir,
      _sharedModelsDir,
      _globalBackupsDir,
    ]) {
      if (!await d.exists()) {
        await d.create(recursive: true);
      }
    }
    _initialized = true;
  }

  String workspaceRootPath(String workspaceId) =>
      '${_workspacesDir.path}${Platform.pathSeparator}$workspaceId';

  Future<List<CustomerWorkspace>> loadWorkspaces() async {
    await init();
    if (!await _workspacesFile.exists()) return [];
    try {
      final decoded = jsonDecode(await _workspacesFile.readAsString());
      if (decoded is List) {
        return decoded
            .whereType<Map<String, dynamic>>()
            .map(CustomerWorkspace.fromJson)
            .toList();
      }
    } catch (_) {}
    return [];
  }

  Future<void> saveWorkspaces(List<CustomerWorkspace> list) async {
    await init();
    await _workspacesFile.writeAsString(
      const JsonEncoder.withIndent('  ')
          .convert(list.map((w) => w.toJson()).toList()),
    );
  }

  Future<void> deleteWorkspaceDirectory(String workspaceId) async {
    await init();
    final dir = Directory(workspaceRootPath(workspaceId));
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  }

  Future<List<ManagedLicenseRecord>> loadLicenses() async {
    await init();
    if (!await _licensesFile.exists()) return [];
    try {
      final decoded = jsonDecode(await _licensesFile.readAsString());
      if (decoded is List) {
        return decoded
            .whereType<Map<String, dynamic>>()
            .map(ManagedLicenseRecord.fromJson)
            .toList();
      }
    } catch (_) {}
    return [];
  }

  Future<void> saveLicenses(List<ManagedLicenseRecord> list) async {
    await init();
    await _licensesFile.writeAsString(
      const JsonEncoder.withIndent('  ')
          .convert(list.map((l) => l.toJson()).toList()),
    );
  }

  Future<Map<String, dynamic>> loadManagerSettings() async {
    await init();
    if (!await _settingsFile.exists()) return {};
    try {
      final decoded = jsonDecode(await _settingsFile.readAsString());
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return {};
  }

  Future<void> saveManagerSettings(Map<String, dynamic> settings) async {
    await init();
    await _settingsFile.writeAsString(
      const JsonEncoder.withIndent('  ').convert(settings),
    );
  }

  /// Exports ALL workspaces, licenses, and global settings into a single
  /// `.workspaces.dokotrak` ZIP archive.
  Future<File> exportAllWorkspacesBundle({String? customOutputPath}) async {
    await init();
    final archive = Archive();

    final manifest = {
      'format': 'dokotrak_workspaces_suite',
      'packageId': packageId,
      'version': 1,
      'createdAt': DateTime.now().toIso8601String(),
    };
    final manifestBytes =
        utf8.encode(const JsonEncoder.withIndent('  ').convert(manifest));
    archive.addFile(
        ArchiveFile('manifest.json', manifestBytes.length, manifestBytes));

    Future<void> addFileIfExists(File file, String archiveName) async {
      if (await file.exists()) {
        final bytes = await file.readAsBytes();
        archive.addFile(ArchiveFile(archiveName, bytes.length, bytes));
      }
    }

    await addFileIfExists(_workspacesFile, 'workspaces.json');
    await addFileIfExists(_licensesFile, 'licenses.json');
    await addFileIfExists(_settingsFile, 'manager_settings.json');

    // Recursively pack all workspace folders (excluding massive .gguf models)
    if (await _workspacesDir.exists()) {
      final rootPrefix = _workspacesDir.path;
      await for (final entity
          in _workspacesDir.list(recursive: true, followLinks: false)) {
        if (entity is File) {
          if (entity.path.toLowerCase().endsWith('.gguf')) continue;
          final rel = entity.path
              .substring(rootPrefix.length)
              .replaceAll('\\', '/')
              .replaceFirst(RegExp(r'^/'), '');
          if (rel.isEmpty) continue;
          final bytes = await entity.readAsBytes();
          archive.addFile(ArchiveFile('workspaces/$rel', bytes.length, bytes));
        }
      }
    }

    final zipBytes = ZipEncoder().encode(archive);
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;
    final outPath = customOutputPath ??
        '${_globalBackupsDir.path}${Platform.pathSeparator}dokotrak_suite_$stamp.workspaces.dokotrak';
    final outFile = File(outPath);
    await outFile.writeAsBytes(zipBytes);
    return outFile;
  }

  /// Restores ALL workspaces, licenses, and global settings from a
  /// `.workspaces.dokotrak` ZIP archive.
  Future<void> importAllWorkspacesBundle(File bundleFile) async {
    await init();
    final bytes = await bundleFile.readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);

    for (final file in archive) {
      if (!file.isFile) continue;
      final content = file.content as List<int>;
      if (file.name == 'workspaces.json') {
        await _workspacesFile.writeAsBytes(content);
      } else if (file.name == 'licenses.json') {
        await _licensesFile.writeAsBytes(content);
      } else if (file.name == 'manager_settings.json') {
        await _settingsFile.writeAsBytes(content);
      } else if (file.name.startsWith('workspaces/')) {
        final rel = file.name.substring('workspaces/'.length);
        if (rel.isEmpty || rel.contains('..')) continue;
        final target = File(
          '${_workspacesDir.path}${Platform.pathSeparator}${rel.replaceAll('/', Platform.pathSeparator)}',
        );
        if (!await target.parent.exists()) {
          await target.parent.create(recursive: true);
        }
        await target.writeAsBytes(content);
      }
    }
  }
}
