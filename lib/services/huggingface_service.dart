import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:dio/dio.dart';

import '../models/model_config.dart';

/// Signal used to pause or cancel a running multi-range download.
class DownloadController {
  bool _isPaused = false;
  bool _isCancelled = false;
  final List<HttpClient> _activeClients = [];

  bool get isPaused => _isPaused;
  bool get isCancelled => _isCancelled;
  bool get isStopped => _isPaused || _isCancelled;

  void registerClient(HttpClient client) => _activeClients.add(client);

  void pause() {
    _isPaused = true;
    for (final c in _activeClients) {
      c.close(force: true);
    }
    _activeClients.clear();
  }

  void cancel() {
    _isCancelled = true;
    for (final c in _activeClients) {
      c.close(force: true);
    }
    _activeClients.clear();
  }
}

class DownloadPausedException implements Exception {
  const DownloadPausedException();
}

class DownloadCancelledException implements Exception {
  const DownloadCancelledException();
}

/// High-speed Hugging Face Hub client with:
/// - Optional Bearer Token authentication (private/gated models + higher throughput)
/// - 4-connection parallel HTTP Range chunked downloads
/// - Persistent `.part` + `.meta.json` checkpoints for true Pause & Resume
/// - Real-time download speed (bytes/sec) reporting
class HuggingFaceService {
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 40),
      headers: {'User-Agent': 'DokoTrak-Flutter/1.0'},
    ),
  );

  Map<String, dynamic> _authHeaders(String? hfToken) => {
        'User-Agent': 'DokoTrak-Flutter/1.0',
        if (hfToken != null && hfToken.trim().isNotEmpty)
          'Authorization': 'Bearer ${hfToken.trim()}',
      };

  /// Search small GGUF models on Hugging Face Hub with pipeline, sort (date/trending/downloads),
  /// and parameter size filtering.
  Future<List<HfModelInfo>> searchModels({
    String query = '',
    String? pipelineTag,
    String sort = 'trendingScore', // 'trendingScore' | 'lastModified' | 'downloads'
    String maxParamFilter = 'all', // 'all' | '1B' | '3B' | '7B'
    String? hfToken,
    int limit = 30,
  }) async {
    try {
      final params = <String, dynamic>{
        'filter': 'gguf',
        'sort': sort,
        'direction': '-1',
        'limit': limit,
      };
      if (query.trim().isNotEmpty) {
        params['search'] = query.trim();
      }
      if (pipelineTag != null && pipelineTag.isNotEmpty) {
        params['pipeline_tag'] = pipelineTag;
      }

      final resp = await _dio.get<List<dynamic>>(
        'https://huggingface.co/api/models',
        queryParameters: params,
        options: Options(headers: _authHeaders(hfToken)),
      );

      final data = resp.data ?? [];
      final results = <HfModelInfo>[];
      for (final raw in data) {
        if (raw is! Map<String, dynamic>) continue;
        final id = '${raw['id'] ?? raw['modelId'] ?? ''}';
        if (id.isEmpty) continue;
        if (!_matchesParamFilter(id, maxParamFilter)) continue;

        final parts = id.split('/');
        final author = parts.length > 1 ? parts.first : 'community';
        final name = parts.length > 1 ? parts.sublist(1).join('/') : id;
        final pipe = '${raw['pipeline_tag'] ?? ''}';
        final tags = (raw['tags'] as List?)?.map((e) => '$e').toList() ?? [];
        final lowerId = id.toLowerCase();

        final role = lowerId.contains('d1-omni') ||
                lowerId.contains('laya') ||
                pipe.contains('classification')
            ? ModelRole.decision
            : (pipe.contains('feature-extraction') || lowerId.contains('embed')
                ? ModelRole.embedding
                : (pipe.contains('text-to-speech') ||
                        lowerId.contains('tts') ||
                        lowerId.contains('kokoro') ||
                        lowerId.contains('orpheus')
                    ? ModelRole.tts
                    : (pipe.contains('automatic-speech-recognition') ||
                            lowerId.contains('whisper') ||
                            lowerId.contains('moonshine') ||
                            lowerId.contains('parakeet')
                        ? ModelRole.stt
                        : (pipe.contains('image') || lowerId.contains('-vl')
                            ? ModelRole.vision
                            : ModelRole.text))));

        results.add(
          HfModelInfo(
            repoId: id,
            author: author,
            name: name,
            pipelineTag: pipe.isEmpty ? 'text-generation' : pipe,
            downloads: (raw['downloads'] as num?)?.toInt() ?? 0,
            likes: (raw['likes'] as num?)?.toInt() ?? 0,
            tags: tags,
            suggestedRole: role,
          ),
        );
      }
      return results;
    } catch (_) {
      return [];
    }
  }

  bool _matchesParamFilter(String repoId, String filter) {
    if (filter == 'all') return true;
    final maxB = switch (filter) {
      '1B' => 1.2,
      '3B' => 3.5,
      '7B' => 8.0,
      _ => 999.0,
    };
    final mB = RegExp(r'(\d+(?:\.\d+)?)\s*[bB]\b').firstMatch(repoId);
    if (mB != null) {
      final val = double.tryParse(mB.group(1) ?? '');
      if (val != null) return val <= maxB;
    }
    final mM = RegExp(r'(\d+)\s*[mM]\b').firstMatch(repoId);
    if (mM != null) {
      final val = double.tryParse(mM.group(1) ?? '');
      if (val != null) return (val / 1000.0) <= maxB;
    }
    return true;
  }

  /// List `.gguf` files in a Hugging Face repo, detecting `mmproj` vision projectors.
  Future<List<HfModelFile>> listGgufFiles(
    String repoId, {
    String? hfToken,
  }) async {
    try {
      final resp = await _dio.get<List<dynamic>>(
        'https://huggingface.co/api/models/$repoId/tree/main',
        options: Options(headers: _authHeaders(hfToken)),
      );
      final data = resp.data ?? [];
      final files = <HfModelFile>[];
      for (final raw in data) {
        if (raw is! Map<String, dynamic>) continue;
        final path = '${raw['path'] ?? ''}';
        if (!path.toLowerCase().endsWith('.gguf')) continue;
        final size = (raw['size'] as num?)?.toInt() ??
            ((raw['lfs'] as Map?)?['size'] as num?)?.toInt() ??
            0;
        final isMmproj = path.toLowerCase().contains('mmproj');
        files.add(HfModelFile(path: path, size: size, isMmproj: isMmproj));
      }
      files.sort((a, b) {
        if (a.isMmproj != b.isMmproj) return a.isMmproj ? 1 : -1;
        return a.size.compareTo(b.size);
      });
      return files;
    } catch (_) {
      return [];
    }
  }

  /// Pick the best default quantization (`Q4_K_M` or `Q4_0`) and `mmproj` (`F16` / `FP16`).
  ({HfModelFile? weights, HfModelFile? mmproj}) pickRecommendedFiles(
    List<HfModelFile> files,
  ) {
    final weightFiles = files.where((f) => !f.isMmproj).toList();
    final mmprojFiles = files.where((f) => f.isMmproj).toList();

    HfModelFile? bestWeight;
    for (final pattern in ['q4_k_m', 'q4_0', 'q4_k_s', 'q5_k_m', 'q8_0']) {
      final match = weightFiles.where(
        (f) => f.fileName.toLowerCase().contains(pattern),
      );
      if (match.isNotEmpty) {
        bestWeight = match.first;
        break;
      }
    }
    bestWeight ??= weightFiles.isNotEmpty ? weightFiles.first : null;

    HfModelFile? bestMmproj;
    for (final pattern in ['f16', 'fp16', 'bf16', 'q8_0']) {
      final match = mmprojFiles.where(
        (f) => f.fileName.toLowerCase().contains(pattern),
      );
      if (match.isNotEmpty) {
        bestMmproj = match.first;
        break;
      }
    }
    bestMmproj ??= mmprojFiles.isNotEmpty ? mmprojFiles.first : null;

    return (weights: bestWeight, mmproj: bestMmproj);
  }

  /// Resolve final CDN URL and content length via HEAD/GET probe.
  Future<({Uri finalUri, int totalBytes, bool supportsRange})> _probeUrl(
    Uri startUri, {
    String? hfToken,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      var current = startUri;
      for (var hop = 0; hop < 10; hop++) {
        final req = await client.openUrl('HEAD', current);
        req.followRedirects = false;
        req.headers.set('User-Agent', 'DokoTrak-Flutter/1.0');
        req.headers.set('Accept-Encoding', 'identity');
        if (hop == 0 && hfToken != null && hfToken.trim().isNotEmpty) {
          req.headers.set('Authorization', 'Bearer ${hfToken.trim()}');
        }
        final resp = await req.close();
        await resp.drain<void>();

        if (resp.isRedirect && resp.headers.value('location') != null) {
          current = current.resolve(resp.headers.value('location')!);
          continue;
        }
        final len = resp.contentLength;
        final acceptRanges =
            (resp.headers.value('accept-ranges') ?? '').toLowerCase();
        return (
          finalUri: current,
          totalBytes: len > 0 ? len : 0,
          supportsRange: acceptRanges.contains('bytes') && len > 0,
        );
      }
      return (finalUri: current, totalBytes: 0, supportsRange: false);
    } finally {
      client.close(force: true);
    }
  }

  /// High-speed 4-connection parallel HTTP Range download with Pause/Resume checkpoints.
  Future<File> downloadFile({
    required String repoId,
    required String remotePath,
    required String destinationPath,
    required void Function(int received, int total, double bytesPerSec)
        onProgress,
    DownloadController? controller,
    String? hfToken,
    int knownSize = 0,
    int concurrency = 4,
  }) async {
    final encodedPath =
        remotePath.split('/').map(Uri.encodeComponent).join('/');
    final startUri =
        Uri.parse('https://huggingface.co/$repoId/resolve/main/$encodedPath');

    final partFile = File('$destinationPath.part');
    final metaFile = File('$destinationPath.meta.json');

    final probe = await _probeUrl(startUri, hfToken: hfToken);
    final totalBytes = probe.totalBytes > 0 ? probe.totalBytes : knownSize;

    // If file is small (< 8 MB) or server doesn't support Range, use single-stream resumable download
    if (!probe.supportsRange || totalBytes < 8 * 1024 * 1024) {
      return _singleStreamDownload(
        uri: probe.finalUri,
        partFile: partFile,
        destPath: destinationPath,
        totalBytes: totalBytes,
        hfToken: probe.finalUri.host.contains('huggingface.co') ? hfToken : null,
        controller: controller,
        onProgress: onProgress,
      );
    }

    // Load or initialize 4 parallel range segments
    List<Map<String, int>> segments;
    if (await metaFile.exists() && await partFile.exists()) {
      try {
        final decoded = jsonDecode(await metaFile.readAsString());
        if (decoded is Map &&
            decoded['totalBytes'] == totalBytes &&
            decoded['segments'] is List) {
          segments = (decoded['segments'] as List)
              .map((s) => {
                    'start': (s['start'] as num).toInt(),
                    'end': (s['end'] as num).toInt(),
                    'current': (s['current'] as num).toInt(),
                  })
              .toList();
        } else {
          segments = _buildSegments(totalBytes, concurrency);
        }
      } catch (_) {
        segments = _buildSegments(totalBytes, concurrency);
      }
    } else {
      segments = _buildSegments(totalBytes, concurrency);
    }

    // Pre-allocate .part file once
    if (!await partFile.exists() || await partFile.length() != totalBytes) {
      final raf = await partFile.open(mode: FileMode.write);
      await raf.truncate(totalBytes);
      await raf.close();
    }

    int totalDownloaded() {
      var sum = 0;
      for (final s in segments) {
        sum += s['current']! - s['start']!;
      }
      return sum;
    }

    var lastReportTime = DateTime.now().millisecondsSinceEpoch;
    var lastReportBytes = totalDownloaded();
    var smoothSpeed = 0.0;

    void reportProgress({bool force = false}) {
      final now = DateTime.now().millisecondsSinceEpoch;
      final dtMs = now - lastReportTime;
      if (!force && dtMs < 250) return;
      final downloaded = totalDownloaded();
      if (dtMs > 0) {
        final instSpeed = (downloaded - lastReportBytes) * 1000.0 / dtMs;
        smoothSpeed = smoothSpeed <= 0
            ? instSpeed
            : (smoothSpeed * 0.65 + instSpeed * 0.35);
      }
      lastReportTime = now;
      lastReportBytes = downloaded;
      onProgress(downloaded, totalBytes, math.max(0.0, smoothSpeed));
    }

    Future<void> saveMeta() async {
      try {
        await metaFile.writeAsString(jsonEncode({
          'totalBytes': totalBytes,
          'segments': segments,
        }));
      } catch (_) {}
    }

    // Report initial resumed state immediately
    reportProgress(force: true);

    final sendAuth = probe.finalUri.host.contains('huggingface.co') &&
        hfToken != null &&
        hfToken.trim().isNotEmpty;

    final futures = <Future<void>>[];
    for (var idx = 0; idx < segments.length; idx++) {
      final seg = segments[idx];
      if (seg['current']! > seg['end']!) continue;

      futures.add(() async {
        final client = HttpClient()
          ..connectionTimeout = const Duration(seconds: 25)
          ..idleTimeout = const Duration(seconds: 60);
        controller?.registerClient(client);

        final raf = await partFile.open(mode: FileMode.writeOnlyAppend);
        try {
          final startPos = seg['current']!;
          final endPos = seg['end']!;
          await raf.setPosition(startPos);

          final req = await client.getUrl(probe.finalUri);
          req.headers.set('User-Agent', 'DokoTrak-Flutter/1.0');
          req.headers.set('Accept-Encoding', 'identity');
          req.headers.set('Range', 'bytes=$startPos-$endPos');
          if (sendAuth) {
            req.headers.set('Authorization', 'Bearer ${hfToken.trim()}');
          }

          final resp = await req.close();
          if (resp.statusCode != 206 && resp.statusCode != 200) {
            throw HttpException('HTTP ${resp.statusCode} on range download');
          }

          var pos = startPos;
          var sinceMetaSave = 0;
          await for (final chunk in resp) {
            if (controller?.isStopped ?? false) break;
            await raf.writeFrom(chunk);
            pos += chunk.length;
            seg['current'] = pos;
            sinceMetaSave += chunk.length;
            reportProgress();
            if (sinceMetaSave >= 512 * 1024) {
              sinceMetaSave = 0;
              await saveMeta();
            }
          }
          await raf.flush();
          await saveMeta();
        } finally {
          await raf.close();
          client.close(force: true);
        }
      }());
    }

    try {
      await Future.wait(futures);
    } catch (e) {
      await saveMeta();
      if (controller?.isPaused ?? false) {
        throw const DownloadPausedException();
      }
      if (controller?.isCancelled ?? false) {
        await _cleanupPartFiles(partFile, metaFile);
        throw const DownloadCancelledException();
      }
      rethrow;
    }

    if (controller?.isPaused ?? false) {
      await saveMeta();
      throw const DownloadPausedException();
    }
    if (controller?.isCancelled ?? false) {
      await _cleanupPartFiles(partFile, metaFile);
      throw const DownloadCancelledException();
    }

    reportProgress(force: true);
    if (await metaFile.exists()) await metaFile.delete();
    final destFile = File(destinationPath);
    if (await destFile.exists()) await destFile.delete();
    return partFile.rename(destinationPath);
  }

  List<Map<String, int>> _buildSegments(int totalBytes, int count) {
    final segSize = (totalBytes / count).ceil();
    final list = <Map<String, int>>[];
    for (var i = 0; i < count; i++) {
      final start = i * segSize;
      if (start >= totalBytes) break;
      final end = math.min(totalBytes - 1, start + segSize - 1);
      list.add({'start': start, 'end': end, 'current': start});
    }
    return list;
  }

  Future<File> _singleStreamDownload({
    required Uri uri,
    required File partFile,
    required String destPath,
    required int totalBytes,
    String? hfToken,
    DownloadController? controller,
    required void Function(int received, int total, double bytesPerSec)
        onProgress,
  }) async {
    final existingLen = await partFile.exists() ? await partFile.length() : 0;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 25);
    controller?.registerClient(client);

    final sink = partFile.openWrite(
      mode: existingLen > 0 ? FileMode.append : FileMode.write,
    );
    var received = existingLen;
    var lastTime = DateTime.now().millisecondsSinceEpoch;
    var lastBytes = received;

    try {
      final req = await client.getUrl(uri);
      req.headers.set('User-Agent', 'DokoTrak-Flutter/1.0');
      req.headers.set('Accept-Encoding', 'identity');
      if (existingLen > 0) {
        req.headers.set('Range', 'bytes=$existingLen-');
      }
      if (hfToken != null && hfToken.trim().isNotEmpty) {
        req.headers.set('Authorization', 'Bearer ${hfToken.trim()}');
      }
      final resp = await req.close();
      final finalTotal = totalBytes > 0
          ? totalBytes
          : (resp.contentLength > 0 ? existingLen + resp.contentLength : 0);

      await for (final chunk in resp) {
        if (controller?.isStopped ?? false) break;
        sink.add(chunk);
        received += chunk.length;
        final now = DateTime.now().millisecondsSinceEpoch;
        if (now - lastTime >= 250) {
          final speed = (received - lastBytes) * 1000.0 / (now - lastTime);
          lastTime = now;
          lastBytes = received;
          onProgress(received, finalTotal, math.max(0.0, speed));
        }
      }
      await sink.flush();
    } catch (e) {
      if (controller?.isPaused ?? false) throw const DownloadPausedException();
      if (controller?.isCancelled ?? false) {
        await sink.close();
        if (await partFile.exists()) await partFile.delete();
        throw const DownloadCancelledException();
      }
      rethrow;
    } finally {
      await sink.close();
      client.close(force: true);
    }

    if (controller?.isPaused ?? false) throw const DownloadPausedException();
    if (controller?.isCancelled ?? false) {
      if (await partFile.exists()) await partFile.delete();
      throw const DownloadCancelledException();
    }

    final destFile = File(destPath);
    if (await destFile.exists()) await destFile.delete();
    return partFile.rename(destPath);
  }

  Future<void> _cleanupPartFiles(File partFile, File metaFile) async {
    try {
      if (await partFile.exists()) await partFile.delete();
      if (await metaFile.exists()) await metaFile.delete();
    } catch (_) {}
  }
}
