import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:autoscan/core/security/license_codec.dart';
import 'package:autoscan/core/utils/bulk_import_parser.dart';
import 'package:autoscan/core/utils/prompt_normalizer.dart';
import 'package:autoscan/core/utils/document_parser.dart';
import 'package:autoscan/core/utils/storage_path_resolver.dart';
import 'package:autoscan/manager/models/manager_models.dart';
import 'package:autoscan/manager/services/manager_store_service.dart';

void main() {
  test('PromptNormalizer extracts ISA-5.1 tags and Siemens addresses', () {
    final tags = PromptNormalizer.extractTechnicalTags(
      'Check transmitter 14 PDT 0901A wired to %I10.0 and PIW256',
    );
    expect(tags, contains('%I10.0'));
    expect(tags, contains('PIW256'));
    expect(tags.any((t) => t.contains('PDT')), isTrue);
  });

  test('PromptNormalizer expands Siemens S7/IEC equivalences', () {
    final eq = PromptNormalizer.expandSiemensEquivalents('%I10.0');
    expect(eq, containsAll(['%I10.0', 'E10.0', 'I10.0']));

    final eqAnalog = PromptNormalizer.expandSiemensEquivalents('PIW256');
    expect(eqAnalog, containsAll(['PIW256', 'PEW256', '%IW256']));
  });

  test('DocumentParser chunks text preserving table headers', () {
    const sample = '''--- Section A ---
TAG | ADRESS | CARTE
14 PDT 0901A | PIW256 | AI01
3 TT 512P | %IW312 | AI04''';
    final chunks = DocumentParser.chunkText(
      text: sample,
      sourceName: 'io_list.md',
      maxChars: 120,
    );
    expect(chunks, isNotEmpty);
    expect(chunks.first.content, contains('14 PDT 0901A'));
  });

  test('LicenseCodec generates and verifies unlimited and expiring keys', () {
    final unlimitedKey = LicenseCodec.generate(unlimited: true);
    final uRes = LicenseCodec.verify(unlimitedKey);
    expect(uRes.isValid, isTrue);
    expect(uRes.isUnlimited, isTrue);

    final futureExp = DateTime.now().toUtc().add(const Duration(days: 30));
    final expKey = LicenseCodec.generate(expiresAtUtc: futureExp);
    final eRes = LicenseCodec.verify(expKey);
    expect(eRes.isValid, isTrue);
    expect(eRes.isUnlimited, isFalse);

    // Expired check with future effectiveNowUtc
    final expiredRes = LicenseCodec.verify(
      expKey,
      effectiveNowUtc: futureExp.add(const Duration(days: 2)),
    );
    expect(expiredRes.status, LicenseStatus.expired);
    expect(expiredRes.isValid, isFalse);

    // Tampered key fails signature
    final tampered = '${unlimitedKey.substring(0, unlimitedKey.length - 1)}Z';
    expect(LicenseCodec.verify(tampered).isValid, isFalse);
  });

  test('BulkImportParser parses CSV and Excel (.xlsx) for catalogs and instruments', () {
    final catTable = BulkImportParser.parseCsvTable(BulkImportParser.sampleCatalogsCsv);
    final cats = BulkImportParser.parseCatalogRows(catTable);
    expect(cats.length, 2);
    expect(cats.first.name, 'Pressure Transmitters');
    expect(cats.first.fields['standard'], 'ISA-5.1');

    final instTable = BulkImportParser.parseCsvTable(BulkImportParser.sampleInstrumentsCsv);
    final insts = BulkImportParser.parseInstrumentRows(instTable);
    expect(insts.length, 2);
    expect(insts.first.name, '14 PDT 0901A');
    expect(insts.first.catalogRef, 'Pressure Transmitters');
    expect(insts.first.fields['PLC_Address'], 'PIW256');

    // Minimal valid OpenXML .xlsx in memory
    final archive = Archive();
    const sstXml =
        '<?xml version="1.0" encoding="UTF-8"?><sst><si><t>name</t></si><si><t>category_id</t></si><si><t>PLC_Address</t></si><si><t>3 TT 512P</t></si><si><t>Temp Sensors</t></si><si><t>%IW312</t></si></sst>';
    const sheetXml =
        '<?xml version="1.0" encoding="UTF-8"?><worksheet><sheetData>'
        '<row r="1"><c r="A1" t="s"><v>0</v></c><c r="B1" t="s"><v>1</v></c><c r="C1" t="s"><v>2</v></c></row>'
        '<row r="2"><c r="A2" t="s"><v>3</v></c><c r="B2" t="s"><v>4</v></c><c r="C2" t="s"><v>5</v></c></row>'
        '</sheetData></worksheet>';
    final sstBytes = utf8.encode(sstXml);
    final sheetBytes = utf8.encode(sheetXml);
    archive.addFile(ArchiveFile('xl/sharedStrings.xml', sstBytes.length, sstBytes));
    archive.addFile(ArchiveFile('xl/worksheets/sheet1.xml', sheetBytes.length, sheetBytes));
    final xlsxBytes = ZipEncoder().encode(archive);

    final xlsxTable = BulkImportParser.parseXlsxBytes(xlsxBytes);
    final xlsxInsts = BulkImportParser.parseInstrumentRows(xlsxTable);
    expect(xlsxInsts.length, 1);
    expect(xlsxInsts.first.name, '3 TT 512P');
    expect(xlsxInsts.first.catalogRef, 'Temp Sensors');
    expect(xlsxInsts.first.fields['PLC_Address'], '%IW312');
  });

  test('ManagerStoreService exports and restores .workspaces.dokotrak suite', () async {
    final tmpDir = await Directory.systemTemp.createTemp('dokotrak_mgr_test_');
    final tmpDir2 = await Directory.systemTemp.createTemp('dokotrak_mgr_restore_');
    try {
      final store1 = ManagerStoreService(customRootPath: tmpDir.path);
      await store1.init();
      final now = DateTime.now().millisecondsSinceEpoch;
      await store1.saveWorkspaces([
        CustomerWorkspace(
          id: 'ws-1',
          name: 'Unit 14 Plant',
          customerName: 'IAUTEC Client',
          createdAt: now,
          updatedAt: now,
          instrumentCount: 12,
        ),
      ]);
      await store1.saveLicenses([
        ManagedLicenseRecord(
          id: 'lic-1',
          key: LicenseCodec.generate(unlimited: true),
          customerName: 'IAUTEC Client',
          isPerpetual: true,
          issuedAtMs: now,
        ),
      ]);

      final bundle = await store1.exportAllWorkspacesBundle();
      expect(await bundle.exists(), isTrue);
      expect(bundle.path.endsWith('.workspaces.dokotrak'), isTrue);

      final store2 = ManagerStoreService(customRootPath: tmpDir2.path);
      await store2.importAllWorkspacesBundle(bundle);
      final restoredWs = await store2.loadWorkspaces();
      final restoredLic = await store2.loadLicenses();
      expect(restoredWs.length, 1);
      expect(restoredWs.first.customerName, 'IAUTEC Client');
      expect(restoredLic.length, 1);
      expect(restoredLic.first.isPerpetual, isTrue);
    } finally {
      if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
      if (await tmpDir2.exists()) await tmpDir2.delete(recursive: true);
    }
  });

  test('StoragePathResolver tokenizes Windows paths and refactors to Android paths', () {
    final winDb = {
      'files': [
        {'id': 'f1', 'local_path': r'C:\Users\Admin\Documents\dokotrak\files\manual.pdf'},
      ],
      'catalogs': [
        {'id': 'c1', 'image_path': r'C:\Users\Admin\Documents\dokotrak\images\cat.png'},
      ],
      'instruments': [
        {
          'id': 'i1',
          'banner_image_path': r'C:\Users\Admin\Documents\dokotrak\images\banner.jpg',
          'images_json': jsonEncode([r'C:\Users\Admin\Documents\dokotrak\images\g1.jpg']),
        },
      ],
      'installed_models': [
        {
          'id': 'm1',
          'file_path': r'D:\AI_Models\LFM3-VL-2B-Q4_K_M.gguf',
          'mmproj_path': r'D:\AI_Models\mmproj-LFM3-VL-2B-f16.gguf',
        },
      ],
    };

    final tokenized = StoragePathResolver.tokenizeDatabaseExport(winDb);
    expect(
      (tokenized['files'] as List).first['local_path'],
      r'${DOKOTRAK_MEDIA_PATH}/files/manual.pdf',
    );
    expect(
      (tokenized['installed_models'] as List).first['file_path'],
      r'${DOKOTRAK_MODELS_PATH}/LFM3-VL-2B-Q4_K_M.gguf',
    );

    final resolved = StoragePathResolver.resolveDatabaseImport(
      tokenized,
      filesDirPath: '/storage/emulated/0/DokoTrak/media/files',
      imagesDirPath: '/storage/emulated/0/DokoTrak/media/images',
      modelsDirPath: '/storage/emulated/0/DokoTrak/models',
    );
    expect(
      (resolved['files'] as List).first['local_path'],
      endsWith('manual.pdf'),
    );
    expect(
      (resolved['instruments'] as List).first['banner_image_path'],
      contains('/storage/emulated/0/DokoTrak/media/images'),
    );
    expect(
      (resolved['installed_models'] as List).first['mmproj_path'],
      contains('/storage/emulated/0/DokoTrak/models'),
    );
  });
}
