import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

class BulkCatalogRow {
  String? uid;
  String name;
  String description;
  String? parentId;
  String? imageUrl;
  Map<String, dynamic> fields;
  String status; // 'pending' | 'processing' | 'success' | 'error'
  String? error;

  BulkCatalogRow({
    this.uid,
    required this.name,
    this.description = '',
    this.parentId,
    this.imageUrl,
    Map<String, dynamic>? fields,
    this.status = 'pending',
    this.error,
  }) : fields = fields ?? {};
}

class BulkInstrumentRow {
  String? uid;
  String name;
  String description;
  String catalogRef; // Can be catalog ID or catalog Name
  String? bannerImageUrl;
  List<String> images;
  List<String> files;
  Map<String, dynamic> fields;
  String status; // 'pending' | 'processing' | 'success' | 'error'
  String? error;

  BulkInstrumentRow({
    this.uid,
    required this.name,
    this.description = '',
    this.catalogRef = '',
    this.bannerImageUrl,
    List<String>? images,
    List<String>? files,
    Map<String, dynamic>? fields,
    this.status = 'pending',
    this.error,
  })  : images = images ?? [],
        files = files ?? [],
        fields = fields ?? {};
}

/// Pure-Dart CSV & Excel (.xlsx) parser for DokoTrak bulk imports.
/// Compatible with legacy DokoTrak web CSV format (with optional UID & JSON fields)
/// as well as arbitrary header-based CSV/Excel spreadsheets.
class BulkImportParser {
  static const String sampleCatalogsCsv =
      'name,description,parent_id,imageUrl,fields\n'
      '"Pressure Transmitters","Differential & gauge pressure sensors","","","{""standard"":""ISA-5.1""}"\n'
      '"Safety Valves & ESDV","Emergency shutdown & blowdown valves","","","{""sil_rating"":""SIL-2""}"\n';

  static const String sampleInstrumentsCsv =
      'name,description,category_id,bannerImageUrl,fields\n'
      '"14 PDT 0901A","Differential pressure transmitter on line 14","Pressure Transmitters","","{""PLC_Address"":""PIW256"",""Range"":""0-10 bar""}"\n'
      '"14 BDV 0905","Emergency blowdown valve","Safety Valves & ESDV","","{""PLC_Address"":""%Q4.2"",""Fail_Safe"":""Fail-Open""}"\n';

  /// Reads either a `.csv` or `.xlsx` file into a 2D table of strings.
  static Future<List<List<String>>> readSpreadsheetFile(File file) async {
    final lower = file.path.toLowerCase();
    if (lower.endsWith('.xlsx')) {
      final bytes = await file.readAsBytes();
      return parseXlsxBytes(bytes);
    }
    final text = await file.readAsString();
    return parseCsvTable(text);
  }

  /// Parses an OpenXML `.xlsx` workbook (first worksheet) using `archive` + `xml`.
  static List<List<String>> parseXlsxBytes(List<int> bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);

    // 1. Parse shared strings if present
    final sharedStrings = <String>[];
    final sstFile = archive.findFile('xl/sharedStrings.xml');
    if (sstFile != null) {
      final sstXml = XmlDocument.parse(utf8.decode(sstFile.content as List<int>));
      for (final si in sstXml.findAllElements('si')) {
        final buf = StringBuffer();
        for (final t in si.findAllElements('t')) {
          buf.write(t.innerText);
        }
        sharedStrings.add(buf.toString());
      }
    }

    // 2. Locate first worksheet
    ArchiveFile? sheetFile = archive.findFile('xl/worksheets/sheet1.xml');
    sheetFile ??= archive.files
        .where((f) =>
            f.isFile &&
            f.name.startsWith('xl/worksheets/sheet') &&
            f.name.endsWith('.xml'))
        .firstOrNull;
    if (sheetFile == null) {
      throw const FormatException('No worksheet found inside .xlsx archive.');
    }

    final sheetXml =
        XmlDocument.parse(utf8.decode(sheetFile.content as List<int>));
    final rows = <List<String>>[];

    for (final rowEl in sheetXml.findAllElements('row')) {
      final cellsMap = <int, String>{};
      var maxCol = -1;

      for (final c in rowEl.findElements('c')) {
        final ref = c.getAttribute('r') ?? '';
        final colIdx = _excelColIndex(ref);
        final type = c.getAttribute('t') ?? '';
        String val = '';

        if (type == 's') {
          final vText = c.findElements('v').firstOrNull?.innerText ?? '';
          final idx = int.tryParse(vText);
          if (idx != null && idx >= 0 && idx < sharedStrings.length) {
            val = sharedStrings[idx];
          }
        } else if (type == 'inlineStr') {
          val = c.findAllElements('t').map((e) => e.innerText).join();
        } else if (type == 'b') {
          val = (c.findElements('v').firstOrNull?.innerText == '1')
              ? 'true'
              : 'false';
        } else {
          val = c.findElements('v').firstOrNull?.innerText ?? '';
        }

        final targetCol = colIdx >= 0 ? colIdx : (maxCol + 1);
        cellsMap[targetCol] = val.trim();
        if (targetCol > maxCol) maxCol = targetCol;
      }

      if (maxCol >= 0) {
        final rowList = List<String>.generate(
          maxCol + 1,
          (i) => cellsMap[i] ?? '',
        );
        if (rowList.any((cell) => cell.isNotEmpty)) {
          rows.add(rowList);
        }
      }
    }
    return rows;
  }

  static int _excelColIndex(String cellRef) {
    final letters = cellRef.replaceAll(RegExp(r'[0-9]'), '').toUpperCase();
    if (letters.isEmpty) return -1;
    var index = 0;
    for (var i = 0; i < letters.length; i++) {
      index = index * 26 + (letters.codeUnitAt(i) - 64);
    }
    return index - 1;
  }

  /// Parses RFC-4180 CSV text (auto-detecting comma or semicolon delimiter).
  static List<List<String>> parseCsvTable(String csvText) {
    final normalized = csvText.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
    if (normalized.isEmpty) return [];

    // Detect delimiter from first line
    final firstLineEnd = normalized.indexOf('\n');
    final firstLine =
        firstLineEnd == -1 ? normalized : normalized.substring(0, firstLineEnd);
    final commaCount = ','.allMatches(firstLine).length;
    final semiCount = ';'.allMatches(firstLine).length;
    final delimiter = (semiCount > commaCount) ? ';' : ',';

    final rows = <List<String>>[];
    var currentRow = <String>[];
    final currentField = StringBuffer();
    var inQuotes = false;

    for (var i = 0; i < normalized.length; i++) {
      final ch = normalized[i];
      if (ch == '"') {
        if (inQuotes && i + 1 < normalized.length && normalized[i + 1] == '"') {
          currentField.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (ch == delimiter && !inQuotes) {
        currentRow.add(currentField.toString().trim());
        currentField.clear();
      } else if (ch == '\n' && !inQuotes) {
        currentRow.add(currentField.toString().trim());
        currentField.clear();
        if (currentRow.any((c) => c.isNotEmpty)) {
          rows.add(currentRow);
        }
        currentRow = [];
      } else {
        currentField.write(ch);
      }
    }

    currentRow.add(currentField.toString().trim());
    if (currentRow.any((c) => c.isNotEmpty)) {
      rows.add(currentRow);
    }
    return rows;
  }

  /// Converts a 2D table (from CSV or XLSX) into [BulkCatalogRow] list.
  static List<BulkCatalogRow> parseCatalogRows(List<List<String>> table) {
    if (table.isEmpty) return [];
    final firstLower = table.first.map((e) => e.toLowerCase().trim()).toList();
    final hasHeader = firstLower.any((h) =>
        h == 'name' || h == 'nom' || h == 'catalog' || h == 'category');

    final headers = hasHeader
        ? firstLower
        : <String>['name', 'description', 'parent_id', 'imageurl', 'fields'];
    final startIdx = hasHeader ? 1 : 0;

    final results = <BulkCatalogRow>[];
    for (var i = startIdx; i < table.length; i++) {
      final row = table[i];
      if (row.every((c) => c.trim().isEmpty)) continue;

      String? uid;
      String name = '';
      String description = '';
      String? parentId;
      String? imageUrl;
      final fields = <String, dynamic>{};

      for (var c = 0; c < row.length; c++) {
        final rawVal = row[c].trim();
        if (rawVal.isEmpty) continue;
        final colName = c < headers.length ? headers[c] : 'col_$c';

        if (colName == 'uid' || colName == 'id') {
          uid = rawVal;
        } else if (colName == 'name' ||
            colName == 'nom' ||
            colName == 'catalog' ||
            colName == 'category') {
          name = rawVal;
        } else if (colName == 'description' || colName == 'desc') {
          description = rawVal;
        } else if (colName == 'parent_id' || colName == 'parent') {
          parentId = rawVal;
        } else if (colName == 'imageurl' ||
            colName == 'image_url' ||
            colName == 'image') {
          imageUrl = rawVal;
        } else if (colName == 'fields' || colName == 'metadata') {
          final parsed = _tryParseJsonMap(rawVal);
          if (parsed != null) fields.addAll(parsed);
        } else {
          // Any extra column is preserved as a custom field
          fields[c < table.first.length && hasHeader ? table.first[c].trim() : colName] =
              rawVal;
        }
      }

      if (name.isEmpty && row.isNotEmpty) {
        name = row.first.trim();
      }
      if (name.isNotEmpty) {
        results.add(BulkCatalogRow(
          uid: uid,
          name: name,
          description: description,
          parentId: parentId,
          imageUrl: imageUrl,
          fields: fields,
        ));
      }
    }
    return results;
  }

  /// Converts a 2D table (from CSV or XLSX) into [BulkInstrumentRow] list.
  static List<BulkInstrumentRow> parseInstrumentRows(List<List<String>> table) {
    if (table.isEmpty) return [];
    final firstLower = table.first.map((e) => e.toLowerCase().trim()).toList();
    final hasHeader = firstLower.any((h) =>
        h == 'name' ||
        h == 'nom' ||
        h == 'tag' ||
        h == 'instrument' ||
        h == 'product');

    final headers = hasHeader
        ? firstLower
        : <String>[
            'name',
            'description',
            'category_id',
            'bannerimageurl',
            'images',
            'files',
            'fields',
          ];
    final startIdx = hasHeader ? 1 : 0;

    final results = <BulkInstrumentRow>[];
    for (var i = startIdx; i < table.length; i++) {
      final row = table[i];
      if (row.every((c) => c.trim().isEmpty)) continue;

      String? uid;
      String name = '';
      String description = '';
      String catalogRef = '';
      String? bannerImageUrl;
      final images = <String>[];
      final files = <String>[];
      final fields = <String, dynamic>{};

      for (var c = 0; c < row.length; c++) {
        final rawVal = row[c].trim();
        if (rawVal.isEmpty) continue;
        final colName = c < headers.length ? headers[c] : 'col_$c';

        if (colName == 'uid' || colName == 'id') {
          uid = rawVal;
        } else if (colName == 'name' ||
            colName == 'nom' ||
            colName == 'instrument' ||
            colName == 'product' ||
            (colName == 'tag' && name.isEmpty)) {
          name = rawVal;
        } else if (colName == 'description' || colName == 'desc') {
          description = rawVal;
        } else if (colName == 'category_id' ||
            colName == 'catalog_id' ||
            colName == 'catalog' ||
            colName == 'category' ||
            colName == 'catalogue') {
          catalogRef = rawVal;
        } else if (colName == 'bannerimageurl' ||
            colName == 'banner_image_url' ||
            colName == 'banner_image' ||
            colName == 'image') {
          bannerImageUrl = rawVal;
        } else if (colName == 'images') {
          images.addAll(_tryParseJsonStringList(rawVal, 'imageUrl'));
        } else if (colName == 'files') {
          files.addAll(_tryParseJsonStringList(rawVal, 'fileUrl'));
        } else if (colName == 'fields' || colName == 'metadata') {
          final parsed = _tryParseJsonMap(rawVal);
          if (parsed != null) fields.addAll(parsed);
        } else {
          // Preserve custom industrial columns (PLC_Address, Range, Manufacturer, etc.)
          final key = c < table.first.length && hasHeader
              ? table.first[c].trim()
              : colName;
          fields[key] = rawVal;
        }
      }

      if (name.isEmpty && row.isNotEmpty) {
        name = row.first.trim();
      }
      if (name.isNotEmpty) {
        results.add(BulkInstrumentRow(
          uid: uid,
          name: name,
          description: description,
          catalogRef: catalogRef,
          bannerImageUrl: bannerImageUrl,
          images: images,
          files: files,
          fields: fields,
        ));
      }
    }
    return results;
  }

  static Map<String, dynamic>? _tryParseJsonMap(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {
      try {
        final cleaned = raw.replaceAll('""', '"');
        final decoded = jsonDecode(cleaned);
        if (decoded is Map<String, dynamic>) return decoded;
      } catch (_) {}
    }
    return null;
  }

  static List<String> _tryParseJsonStringList(String raw, String key) {
    try {
      final decoded = jsonDecode(raw.replaceAll('""', '"'));
      if (decoded is List) {
        return decoded
            .map((e) {
              if (e is String) return e;
              if (e is Map && e[key] != null) return '${e[key]}';
              return '';
            })
            .where((e) => e.isNotEmpty)
            .toList();
      }
    } catch (_) {}
    return [];
  }
}
