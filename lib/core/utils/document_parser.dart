import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:xml/xml.dart';

class ParsedChunk {
  final String content;
  final int chunkIndex;
  final String sectionTitle;

  const ParsedChunk({
    required this.content,
    required this.chunkIndex,
    required this.sectionTitle,
  });
}

/// Pure-Dart multi-format document text extractor & overlapping chunker.
/// Supports PDF, DOCX, TXT, MD, CSV, JSON.
class DocumentParser {
  static Future<String> extractText(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) return '';

    final ext = filePath.split('.').last.toLowerCase();
    try {
      switch (ext) {
        case 'pdf':
          return await _extractPdf(file);
        case 'docx':
          return await _extractDocx(file);
        case 'txt':
        case 'md':
        case 'markdown':
        case 'csv':
        case 'json':
        case 'log':
        case 'yaml':
        case 'yml':
          return await file.readAsString();
        default:
          // Attempt UTF-8 read for unknown text-like files
          try {
            final bytes = await file.readAsBytes();
            return utf8.decode(bytes, allowMalformed: true);
          } catch (_) {
            return '';
          }
      }
    } catch (_) {
      return '';
    }
  }

  static Future<String> _extractPdf(File file) async {
    final bytes = await file.readAsBytes();
    final document = PdfDocument(inputBytes: bytes);
    final extractor = PdfTextExtractor(document);
    final sb = StringBuffer();
    for (var i = 0; i < document.pages.count; i++) {
      final pageText = extractor.extractText(startPageIndex: i, endPageIndex: i);
      if (pageText.trim().isNotEmpty) {
        sb.writeln('--- Page ${i + 1} ---');
        sb.writeln(pageText.trim());
      }
    }
    document.dispose();
    return sb.toString();
  }

  static Future<String> _extractDocx(File file) async {
    final bytes = await file.readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);
    final docXml = archive.findFile('word/document.xml');
    if (docXml == null) return '';

    final xmlStr = utf8.decode(docXml.content as List<int>, allowMalformed: true);
    final doc = XmlDocument.parse(xmlStr);
    final sb = StringBuffer();

    for (final node in doc.descendants) {
      if (node is XmlElement && node.name.local == 'p') {
        final texts = node
            .findAllElements('t')
            .map((e) => e.innerText)
            .join();
        if (texts.trim().isNotEmpty) {
          sb.writeln(texts.trim());
        }
      } else if (node is XmlElement && node.name.local == 'tr') {
        final cells = node.findAllElements('tc').map((tc) {
          return tc.findAllElements('t').map((t) => t.innerText).join().trim();
        }).where((c) => c.isNotEmpty).toList();
        if (cells.isNotEmpty) {
          sb.writeln(cells.join(' | '));
        }
      }
    }
    return sb.toString();
  }

  /// Split document text into ~700-char chunks with 2-line overlap and
  /// preserved table headers (inspired by dokotrak_bot/src/utils/doc_rag.py).
  static List<ParsedChunk> chunkText({
    required String text,
    required String sourceName,
    int maxChars = 700,
    int overlapLines = 2,
  }) {
    if (text.trim().isEmpty) return [];

    final lines = text
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trimRight())
        .where((l) => l.trim().isNotEmpty)
        .toList();

    final chunks = <ParsedChunk>[];
    var currentSection = sourceName;
    String? activeTableHeader;
    final bufferLines = <String>[];
    var currentLen = 0;

    void flushChunk() {
      if (bufferLines.isEmpty) return;
      final header = '[Document: $sourceName / $currentSection]';
      final tablePrefix =
          activeTableHeader != null && !bufferLines.first.contains(activeTableHeader)
              ? '[Header] $activeTableHeader\n'
              : '';
      final body = '$header\n$tablePrefix${bufferLines.join('\n')}';
      chunks.add(
        ParsedChunk(
          content: body,
          chunkIndex: chunks.length,
          sectionTitle: currentSection,
        ),
      );

      // Keep overlap lines for context continuity
      final keep = bufferLines.length > overlapLines
          ? bufferLines.sublist(bufferLines.length - overlapLines)
          : List<String>.from(bufferLines);
      bufferLines
        ..clear()
        ..addAll(keep);
      currentLen = bufferLines.fold(0, (sum, l) => sum + l.length + 1);
    }

    for (final line in lines) {
      if (line.startsWith('--- ') || line.startsWith('# ')) {
        if (bufferLines.isNotEmpty && currentLen > 120) {
          flushChunk();
          bufferLines.clear();
          currentLen = 0;
        }
        currentSection = line.replaceAll(RegExp(r'^[#-]+\s*|\s*-+$'), '').trim();
        activeTableHeader = null;
        continue;
      }

      if (line.contains(' | ') && activeTableHeader == null) {
        activeTableHeader = line;
      }

      if (currentLen + line.length + 1 > maxChars && bufferLines.isNotEmpty) {
        flushChunk();
      }
      bufferLines.add(line);
      currentLen += line.length + 1;
    }

    if (bufferLines.isNotEmpty) {
      flushChunk();
    }

    return chunks;
  }
}
