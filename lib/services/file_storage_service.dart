import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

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
  late Directory _filesDir;
  late Directory _imagesDir;
  late Directory _modelsDir;
  late Directory _backupsDir;
  bool _initialized = false;

  FileStorageService({
    this.customRootDirPath,
    this.sharedModelsDirPath,
  });

  Directory get rootDir => _rootDir;
  Directory get filesDir => _filesDir;
  Directory get imagesDir => _imagesDir;
  Directory get modelsDir => _modelsDir;
  Directory get backupsDir => _backupsDir;

  Future<void> init() async {
    if (_initialized) return;
    if (customRootDirPath != null && customRootDirPath!.isNotEmpty) {
      _rootDir = Directory(customRootDirPath!);
    } else {
      final appDoc = await getApplicationDocumentsDirectory();
      _rootDir = Directory('${appDoc.path}${Platform.pathSeparator}dokotrak_data');
    }
    _filesDir = Directory('${_rootDir.path}${Platform.pathSeparator}files');
    _imagesDir = Directory('${_rootDir.path}${Platform.pathSeparator}images');
    _modelsDir = (sharedModelsDirPath != null && sharedModelsDirPath!.isNotEmpty)
        ? Directory(sharedModelsDirPath!)
        : Directory('${_rootDir.path}${Platform.pathSeparator}models');
    _backupsDir = Directory('${_rootDir.path}${Platform.pathSeparator}backups');

    for (final d in [_rootDir, _filesDir, _imagesDir, _modelsDir, _backupsDir]) {
      if (!await d.exists()) {
        await d.create(recursive: true);
      }
    }
    _initialized = true;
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

  /// Create a portable `.dokotrak` ZIP bundle containing DB JSON, settings,
  /// uploaded documents, and images.
  Future<File> createBackupBundle({
    required DatabaseService dbService,
    required Map<String, dynamic> preferences,
    String? customOutputPath,
  }) async {
    await init();
    final archive = Archive();

    final dbJson = await dbService.exportAllTables();
    final manifest = {
      'format': 'dokotrak_bundle',
      'version': 1,
      'createdAt': DateTime.now().toIso8601String(),
    };

    void addJson(String name, Map<String, dynamic> data) {
      final bytes = utf8.encode(const JsonEncoder.withIndent('  ').convert(data));
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    }

    addJson('manifest.json', manifest);
    addJson('database.json', dbJson);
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

    await packDir(_filesDir, 'files');
    await packDir(_imagesDir, 'images');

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

  /// Restore a `.dokotrak` ZIP bundle into local storage and ToStore DB.
  /// Returns restored preferences map if present.
  Future<Map<String, dynamic>> restoreBackupBundle({
    required File bundleFile,
    required DatabaseService dbService,
  }) async {
    await init();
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
          final out = File('${_filesDir.path}${Platform.pathSeparator}$name');
          await out.writeAsBytes(content);
        }
      } else if (file.name.startsWith('images/')) {
        final name = file.name.substring('images/'.length);
        if (name.isNotEmpty) {
          final out = File('${_imagesDir.path}${Platform.pathSeparator}$name');
          await out.writeAsBytes(content);
        }
      }
    }

    if (dbData != null) {
      String remapPath(String oldPath, Directory targetDir) {
        if (oldPath.isEmpty) return oldPath;
        final baseName = oldPath.split(RegExp(r'[/\\]')).last;
        return '${targetDir.path}${Platform.pathSeparator}$baseName';
      }

      // Rewrite file local_path entries to current device storage paths
      final filesList = dbData['files'];
      if (filesList is List) {
        for (final item in filesList) {
          if (item is Map<String, dynamic>) {
            final oldPath = '${item['local_path'] ?? ''}';
            if (oldPath.isNotEmpty) {
              item['local_path'] = remapPath(oldPath, _filesDir);
            }
          }
        }
      }

      // Rewrite catalog & instrument image paths to current device storage paths
      final catalogsList = dbData['catalogs'];
      if (catalogsList is List) {
        for (final item in catalogsList) {
          if (item is Map<String, dynamic>) {
            final img = '${item['image_path'] ?? ''}';
            if (img.isNotEmpty) {
              item['image_path'] = remapPath(img, _imagesDir);
            }
          }
        }
      }
      final instList = dbData['instruments'];
      if (instList is List) {
        for (final item in instList) {
          if (item is Map<String, dynamic>) {
            final banner = '${item['banner_image_path'] ?? ''}';
            if (banner.isNotEmpty) {
              item['banner_image_path'] = remapPath(banner, _imagesDir);
            }
            final imgsJson = '${item['images_json'] ?? ''}';
            if (imgsJson.isNotEmpty) {
              try {
                final decoded = jsonDecode(imgsJson);
                if (decoded is List) {
                  final remapped = decoded
                      .map((e) => remapPath('$e', _imagesDir))
                      .toList();
                  item['images_json'] = jsonEncode(remapped);
                }
              } catch (_) {}
            }
          }
        }
      }
      await dbService.importAllTables(dbData);
    }

    return prefs;
  }
}
