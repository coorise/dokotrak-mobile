import 'dart:convert';
import 'dart:io';

/// User-configurable storage locations for a workspace or global manager.
/// Empty string means "use platform default (or DOKOTRAK_ROOT_PATH env var)".
class StoragePathConfig {
  final String dataRootPath;
  final String mediaRootPath;
  final String modelsRootPath;

  const StoragePathConfig({
    this.dataRootPath = '',
    this.mediaRootPath = '',
    this.modelsRootPath = '',
  });

  StoragePathConfig copyWith({
    String? dataRootPath,
    String? mediaRootPath,
    String? modelsRootPath,
  }) =>
      StoragePathConfig(
        dataRootPath: dataRootPath ?? this.dataRootPath,
        mediaRootPath: mediaRootPath ?? this.mediaRootPath,
        modelsRootPath: modelsRootPath ?? this.modelsRootPath,
      );

  Map<String, dynamic> toJson() => {
        'dataRootPath': dataRootPath,
        'mediaRootPath': mediaRootPath,
        'modelsRootPath': modelsRootPath,
      };

  factory StoragePathConfig.fromJson(Map<String, dynamic> j) =>
      StoragePathConfig(
        dataRootPath: '${j['dataRootPath'] ?? ''}',
        mediaRootPath: '${j['mediaRootPath'] ?? ''}',
        modelsRootPath: '${j['modelsRootPath'] ?? ''}',
      );
}

/// OS-agnostic path tokenizer & resolver for seamless Windows/macOS/Linux/Android/iOS
/// backup & restore.
///
/// Exported `.dokotrak` bundles store portable tokens instead of host absolute paths:
/// - `${DOKOTRAK_MEDIA_PATH}/files/<name>`
/// - `${DOKOTRAK_MEDIA_PATH}/images/<name>`
/// - `${DOKOTRAK_MODELS_PATH}/<name>`
/// - `${DOKOTRAK_ROOT_PATH}/...`
///
/// On restore, every token (or legacy absolute path) is refactored to the target
/// device's active or user-selected Media & Models folders.
class StoragePathResolver {
  static const String envRootVar = 'DOKOTRAK_ROOT_PATH';
  static const String tokenRoot = r'${DOKOTRAK_ROOT_PATH}';
  static const String tokenMedia = r'${DOKOTRAK_MEDIA_PATH}';
  static const String tokenModels = r'${DOKOTRAK_MODELS_PATH}';
  static const String tokenData = r'${DOKOTRAK_DATA_PATH}';

  /// Returns `DOKOTRAK_ROOT_PATH` from the OS environment if configured.
  static String? get envRootPath {
    final v = Platform.environment[envRootVar]?.trim();
    return (v != null && v.isNotEmpty) ? v : null;
  }

  /// Extracts the filename segment from either a Windows (`\`) or POSIX (`/`) path.
  static String basename(String rawPath) {
    if (rawPath.isEmpty) return '';
    final parts = rawPath.split(RegExp(r'[/\\]')).where((p) => p.isNotEmpty);
    return parts.isEmpty ? '' : parts.last;
  }

  static String joinPath(String base, String segment) {
    final cleanBase = base.replaceAll(RegExp(r'[/\\]+$'), '');
    final cleanSeg = segment.replaceAll(RegExp(r'^[/\\]+'), '');
    if (cleanBase.isEmpty) return cleanSeg;
    if (cleanSeg.isEmpty) return cleanBase;
    return '$cleanBase${Platform.pathSeparator}$cleanSeg';
  }

  /// Converts a host path to a portable token string for `.dokotrak` export.
  static String tokenizeFilePath(String rawPath, {required String category}) {
    if (rawPath.isEmpty) return '';
    // Keep already-tokenized paths intact
    if (rawPath.startsWith(tokenMedia) ||
        rawPath.startsWith(tokenModels) ||
        rawPath.startsWith(tokenData) ||
        rawPath.startsWith(tokenRoot)) {
      return rawPath;
    }
    final name = basename(rawPath);
    if (name.isEmpty) return '';
    switch (category) {
      case 'file':
        return '$tokenMedia/files/$name';
      case 'image':
        return '$tokenMedia/images/$name';
      case 'model':
        return '$tokenModels/$name';
      default:
        return '$tokenRoot/$name';
    }
  }

  /// Resolves a tokenized (or legacy absolute) path to a concrete path on the
  /// current device using the chosen [filesDirPath], [imagesDirPath], and
  /// [modelsDirPath].
  static String resolvePath(
    String rawPath, {
    required String category,
    required String filesDirPath,
    required String imagesDirPath,
    required String modelsDirPath,
  }) {
    if (rawPath.isEmpty) return '';
    final name = basename(rawPath);
    if (name.isEmpty) return '';

    switch (category) {
      case 'file':
        return joinPath(filesDirPath, name);
      case 'image':
        return joinPath(imagesDirPath, name);
      case 'model':
        return joinPath(modelsDirPath, name);
      default:
        return rawPath;
    }
  }

  /// Tokenizes all file, image, and model paths inside an exported `database.json`
  /// map so the archive is 100% OS-agnostic.
  static Map<String, dynamic> tokenizeDatabaseExport(
    Map<String, dynamic> dbData,
  ) {
    final copy = jsonDecode(jsonEncode(dbData)) as Map<String, dynamic>;

    void mapList(String table, void Function(Map<String, dynamic>) fn) {
      final list = copy[table];
      if (list is List) {
        for (final item in list) {
          if (item is Map<String, dynamic>) fn(item);
        }
      }
    }

    mapList('files', (item) {
      final p = '${item['local_path'] ?? ''}';
      if (p.isNotEmpty) {
        item['local_path'] = tokenizeFilePath(p, category: 'file');
      }
    });

    mapList('catalogs', (item) {
      final img = '${item['image_path'] ?? ''}';
      if (img.isNotEmpty) {
        item['image_path'] = tokenizeFilePath(img, category: 'image');
      }
    });

    mapList('instruments', (item) {
      final banner = '${item['banner_image_path'] ?? ''}';
      if (banner.isNotEmpty) {
        item['banner_image_path'] = tokenizeFilePath(banner, category: 'image');
      }
      final imgsJson = '${item['images_json'] ?? ''}';
      if (imgsJson.isNotEmpty) {
        try {
          final decoded = jsonDecode(imgsJson);
          if (decoded is List) {
            item['images_json'] = jsonEncode(
              decoded
                  .map((e) => tokenizeFilePath('$e', category: 'image'))
                  .where((e) => e.isNotEmpty)
                  .toList(),
            );
          }
        } catch (_) {}
      }
    });

    mapList('installed_models', (item) {
      final fp = '${item['file_path'] ?? ''}';
      if (fp.isNotEmpty) {
        item['file_path'] = tokenizeFilePath(fp, category: 'model');
      }
      final mp = '${item['mmproj_path'] ?? ''}';
      if (mp.isNotEmpty) {
        item['mmproj_path'] = tokenizeFilePath(mp, category: 'model');
      }
    });

    return copy;
  }

  /// Refactors all tokenized (or legacy absolute) paths inside a restored
  /// `database.json` map to match the target device's Media & Models directories.
  static Map<String, dynamic> resolveDatabaseImport(
    Map<String, dynamic> dbData, {
    required String filesDirPath,
    required String imagesDirPath,
    required String modelsDirPath,
  }) {
    final copy = jsonDecode(jsonEncode(dbData)) as Map<String, dynamic>;

    void mapList(String table, void Function(Map<String, dynamic>) fn) {
      final list = copy[table];
      if (list is List) {
        for (final item in list) {
          if (item is Map<String, dynamic>) fn(item);
        }
      }
    }

    mapList('files', (item) {
      final p = '${item['local_path'] ?? ''}';
      if (p.isNotEmpty) {
        item['local_path'] = resolvePath(
          p,
          category: 'file',
          filesDirPath: filesDirPath,
          imagesDirPath: imagesDirPath,
          modelsDirPath: modelsDirPath,
        );
      }
    });

    mapList('catalogs', (item) {
      final img = '${item['image_path'] ?? ''}';
      if (img.isNotEmpty) {
        item['image_path'] = resolvePath(
          img,
          category: 'image',
          filesDirPath: filesDirPath,
          imagesDirPath: imagesDirPath,
          modelsDirPath: modelsDirPath,
        );
      }
    });

    mapList('instruments', (item) {
      final banner = '${item['banner_image_path'] ?? ''}';
      if (banner.isNotEmpty) {
        item['banner_image_path'] = resolvePath(
          banner,
          category: 'image',
          filesDirPath: filesDirPath,
          imagesDirPath: imagesDirPath,
          modelsDirPath: modelsDirPath,
        );
      }
      final imgsJson = '${item['images_json'] ?? ''}';
      if (imgsJson.isNotEmpty) {
        try {
          final decoded = jsonDecode(imgsJson);
          if (decoded is List) {
            item['images_json'] = jsonEncode(
              decoded
                  .map((e) => resolvePath(
                        '$e',
                        category: 'image',
                        filesDirPath: filesDirPath,
                        imagesDirPath: imagesDirPath,
                        modelsDirPath: modelsDirPath,
                      ))
                  .where((e) => e.isNotEmpty)
                  .toList(),
            );
          }
        } catch (_) {}
      }
    });

    mapList('installed_models', (item) {
      final fp = '${item['file_path'] ?? ''}';
      if (fp.isNotEmpty) {
        item['file_path'] = resolvePath(
          fp,
          category: 'model',
          filesDirPath: filesDirPath,
          imagesDirPath: imagesDirPath,
          modelsDirPath: modelsDirPath,
        );
      }
      final mp = '${item['mmproj_path'] ?? ''}';
      if (mp.isNotEmpty) {
        item['mmproj_path'] = resolvePath(
          mp,
          category: 'model',
          filesDirPath: filesDirPath,
          imagesDirPath: imagesDirPath,
          modelsDirPath: modelsDirPath,
        );
      }
    });

    return copy;
  }
}
