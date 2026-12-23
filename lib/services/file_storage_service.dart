import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../core/utils/storage_path_resolver.dart';
import 'database_service.dart';

class StorageStats {
  final int filesBytes;
  final int imagesBytes;
  final int modelsBytes;

  const StorageStats({
    this.filesBytes = 0,
    this.imagesBytes = 0,
    this.modelsBytes = 0,
  });

  int get totalBytes => filesBytes + imagesBytes + modelsBytes;

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    final mb = kb / 1024;
    if (mb < 1024) return '${mb.toStringAsFixed(1)} MB';
    final gb = mb / 1024;
    return '${gb.toStringAsFixed(2)} GB';
  }
}

/// Manages local file storage (documents, images, GGUF models) and
/// `.dokotrak` portable workspace backup/restore bundles.
class FileStorageService {
  final String? customRootDirPath;
  final String? sharedModelsDirPath;

  final _uuid = const Uuid();
  late Directory _rootDir;
  late Directory _mediaRootDir;
  late Directory _filesDir;
  late Directory _imagesDir;
  late Directory _modelsDir;
  late Directory _backupsDir;
  StoragePathConfig _pathConfig = const StoragePathConfig();
  bool _initialized = false;

  FileStorageService({
    this.customRootDirPath,
    this.sharedModelsDirPath,
  });

  Directory get rootDir => _rootDir;
  Directory get mediaRootDir => _mediaRootDir;
  Directory get filesDir => _filesDir;
  Directory get imagesDir => _imagesDir;
  Directory get modelsDir => _modelsDir;
  Directory get backupsDir => _backupsDir;
  StoragePathConfig get pathConfig => _pathConfig;

  Future<void> init({StoragePathConfig? config}) async {
    if (config != null) {
      _pathConfig = config;
      _initialized = false;
    }
    if (_initialized) return;

    final envRoot = StoragePathResolver.envRootPath;
    if (_pathConfig.dataRootPath.trim().isNotEmpty) {
      _rootDir = Directory(_pathConfig.dataRootPath.trim());
    } else if (customRootDirPath != null && customRootDirPath!.isNotEmpty) {
      _rootDir = Directory(customRootDirPath!);
    } else if (envRoot != null) {
      _rootDir = Directory(StoragePathResolver.joinPath(envRoot, 'data'));
    } else {
      final appDoc = await getApplicationDocumentsDirectory();
      _rootDir = Directory('${appDoc.path}${Platform.pathSeparator}dokotrak_data');
    }

    if (_pathConfig.mediaRootPath.trim().isNotEmpty) {
      _mediaRootDir = Directory(_pathConfig.mediaRootPath.trim());
    } else {
      _mediaRootDir = _rootDir;
    }

    _filesDir = Directory('${_mediaRootDir.path}${Platform.pathSeparator}files');
    _imagesDir =
        Directory('${_mediaRootDir.path}${Platform.pathSeparator}images');

    if (_pathConfig.modelsRootPath.trim().isNotEmpty) {
      _modelsDir = Directory(_pathConfig.modelsRootPath.trim());
    } else if (sharedModelsDirPath != null &&
        sharedModelsDirPath!.isNotEmpty) {
      _modelsDir = Directory(sharedModelsDirPath!);
    } else if (envRoot != null && customRootDirPath == null) {
      _modelsDir = Directory(StoragePathResolver.joinPath(envRoot, 'models'));
    } else {
      _modelsDir = Directory('${_rootDir.path}${Platform.pathSeparator}models');
    }

    _backupsDir = Directory('${_rootDir.path}${Platform.pathSeparator}backups');

    for (final d in [
      _rootDir,
      _mediaRootDir,
      _filesDir,
      _imagesDir,
      _modelsDir,
      _backupsDir,
    ]) {
      if (!await d.exists()) {
        await d.create(recursive: true);
      }
    }
    _initialized = true;
  }

  /// Dynamically reconfigures Data, Media, and Models directories at runtime.
  Future<void> configurePaths(StoragePathConfig config) async {
    await init(config: config);
  }

  Future<File> saveManagedFile(File source, {required String originalName}) async {
    await init();
    final ext = originalName.contains('.')
        ? originalName.split('.').last.toLowerCase()
        : 'bin';
    final fileName = '${_uuid.v4()}.$ext';
    final target = File('${_filesDir.path}${Platform.pathSeparator}$fileName');
    return source.copy(target.path);
  }

  Future<File> saveManagedImage(File source) async {
    await init();
    final ext = source.path.contains('.')
        ? source.path.split('.').last.toLowerCase()
        : 'jpg';
    final fileName = '${_uuid.v4()}.$ext';
    final target = File('${_imagesDir.path}${Platform.pathSeparator}$fileName');
    return source.copy(target.path);
  }

  Future<String> getModelDestinationPath(String fileName) async {
    await init();
    final safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    return '${_modelsDir.path}${Platform.pathSeparator}$safeName';
  }

  Future<void> deleteLocalFile(String path) async {
    try {
      final f = File(path);
      if (await f.exists()) {
        await f.delete();
      }
    } catch (_) {}
  }

  Future<StorageStats> computeStats() async {
    await init();
    Future<int> dirSize(Directory dir) async {
      var total = 0;
      if (!await dir.exists()) return 0;
      await for (final entity in dir.list(recursive: true, followLinks: false)) {
        if (entity is File) {
          total += await entity.length();
        }
      }
      return total;
    }

    return StorageStats(
      filesBytes: await dirSize(_filesDir),
      imagesBytes: await dirSize(_imagesDir),
      modelsBytes: await dirSize(_modelsDir),
    );
  }

  /// Create a portable `.dokotrak` ZIP bundle containing tokenized OS-agnostic
  /// DB JSON, settings, and (optionally) uploaded documents & images.
  Future<File> createBackupBundle({
    required DatabaseService dbService,
    required Map<String, dynamic> preferences,
    String? customOutputPath,
    bool includeMedia = true,
    String? targetMediaPathHint,
    String? targetModelsPathHint,
  }) async {
    await init();
    final archive = Archive();

    final rawDbJson = await dbService.exportAllTables();
    final tokenizedDbJson =
        StoragePathResolver.tokenizeDatabaseExport(rawDbJson);

    final manifest = {
      'format': 'dokotrak_bundle',
      'version': 2,
      'portableTokens': true,
      'includesMedia': includeMedia,
      'targetMediaPathHint': targetMediaPathHint ?? '',
      'targetModelsPathHint': targetModelsPathHint ?? '',
      'createdAt': DateTime.now().toIso8601String(),
    };

    void addJson(String name, Map<String, dynamic> data) {
      final bytes = utf8.encode(const JsonEncoder.withIndent('  ').convert(data));
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    }

    addJson('manifest.json', manifest);
    addJson('database.json', tokenizedDbJson);
    addJson('preferences.json', preferences);

    Future<void> packDir(Directory dir, String prefix) async {
      if (!await dir.exists()) return;
      await for (final entity in dir.list(recursive: false)) {
        if (entity is File) {
          final bytes = await entity.readAsBytes();
          final name = entity.uri.pathSegments.last;
          archive.addFile(ArchiveFile('$prefix/$name', bytes.length, bytes));
        }
      }
    }

    if (includeMedia) {
      await packDir(_filesDir, 'files');
      await packDir(_imagesDir, 'images');
    }

    final zipBytes = ZipEncoder().encode(archive);
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;
    final outPath = customOutputPath ??
        '${_backupsDir.path}${Platform.pathSeparator}backup_$stamp.dokotrak';
    final outFile = File(outPath);
    await outFile.writeAsBytes(zipBytes);
    return outFile;
  }

  /// Reads the `manifest.json` from a `.dokotrak` bundle without extracting it,
  /// so the UI can show target path hints before restoring.
  Future<Map<String, dynamic>> inspectBackupManifest(File bundleFile) async {
    try {
      final bytes = await bundleFile.readAsBytes();
      final archive = ZipDecoder().decodeBytes(bytes);
      final mf = archive.findFile('manifest.json');
      if (mf != null) {
        final decoded = jsonDecode(utf8.decode(mf.content as List<int>));
        if (decoded is Map<String, dynamic>) return decoded;
      }
    } catch (_) {}
    return {};
  }

  /// Restore a `.dokotrak` ZIP bundle into local storage and ToStore DB.
  /// Refactors all portable tokens & legacy absolute paths to match either
  /// [overrideMediaRootPath] / [overrideModelsRootPath] or active directories.
  Future<Map<String, dynamic>> restoreBackupBundle({
    required File bundleFile,
    required DatabaseService dbService,
    String? overrideMediaRootPath,
    String? overrideModelsRootPath,
  }) async {
    await init();

    final targetMediaRoot =
        (overrideMediaRootPath != null && overrideMediaRootPath.trim().isNotEmpty)
            ? Directory(overrideMediaRootPath.trim())
            : _mediaRootDir;
    final targetFilesDir =
        Directory('${targetMediaRoot.path}${Platform.pathSeparator}files');
    final targetImagesDir =
        Directory('${targetMediaRoot.path}${Platform.pathSeparator}images');
    final targetModelsDir = (overrideModelsRootPath != null &&
            overrideModelsRootPath.trim().isNotEmpty)
        ? Directory(overrideModelsRootPath.trim())
        : _modelsDir;

    for (final d in [targetMediaRoot, targetFilesDir, targetImagesDir, targetModelsDir]) {
      if (!await d.exists()) {
        await d.create(recursive: true);
      }
    }

    final bytes = await bundleFile.readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);

    Map<String, dynamic>? dbData;
    Map<String, dynamic> prefs = {};

    for (final file in archive) {
      if (!file.isFile) continue;
      final content = file.content as List<int>;
      if (file.name == 'database.json') {
        final decoded = jsonDecode(utf8.decode(content));
        if (decoded is Map<String, dynamic>) dbData = decoded;
      } else if (file.name == 'preferences.json') {
        final decoded = jsonDecode(utf8.decode(content));
        if (decoded is Map<String, dynamic>) prefs = decoded;
      } else if (file.name.startsWith('files/')) {
        final name = file.name.substring('files/'.length);
        if (name.isNotEmpty) {
          final out =
              File('${targetFilesDir.path}${Platform.pathSeparator}$name');
          await out.writeAsBytes(content);
        }
      } else if (file.name.startsWith('images/')) {
        final name = file.name.substring('images/'.length);
        if (name.isNotEmpty) {
          final out =
              File('${targetImagesDir.path}${Platform.pathSeparator}$name');
          await out.writeAsBytes(content);
        }
      }
    }

    if (dbData != null) {
      final resolvedDb = StoragePathResolver.resolveDatabaseImport(
        dbData,
        filesDirPath: targetFilesDir.path,
        imagesDirPath: targetImagesDir.path,
        modelsDirPath: targetModelsDir.path,
      );
      await dbService.importAllTables(resolvedDb);
    }

    return prefs;
  }
}
