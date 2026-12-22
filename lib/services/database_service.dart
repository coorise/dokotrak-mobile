import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:tostore/tostore.dart';
import 'package:uuid/uuid.dart';

import '../models/domain_models.dart';
import '../models/model_config.dart';

class DocChunkRecord {
  final String id;
  final String sourceType; // 'instrument' | 'file'
  final String sourceId;
  final String sourceName;
  final String section;
  final String content;
  final int chunkIndex;

  const DocChunkRecord({
    required this.id,
    required this.sourceType,
    required this.sourceId,
    required this.sourceName,
    required this.section,
    required this.content,
    required this.chunkIndex,
  });

  factory DocChunkRecord.fromDbMap(Map<String, dynamic> m) => DocChunkRecord(
        id: '${m['id'] ?? ''}',
        sourceType: '${m['source_type'] ?? ''}',
        sourceId: '${m['source_id'] ?? ''}',
        sourceName: '${m['source_name'] ?? ''}',
        section: '${m['section'] ?? ''}',
        content: '${m['content'] ?? ''}',
        chunkIndex: (m['chunk_index'] as num?)?.toInt() ?? 0,
      );
}

class DatabaseService {
  static const int vectorDims = 256;

  final String? customDbDirPath;
  final String dbName;

  ToStore? _db;
  final _uuid = const Uuid();

  DatabaseService({
    this.customDbDirPath,
    this.dbName = 'dokotrak_local',
  });

  bool get isReady => _db != null;
  ToStore get db => _db!;

  Future<void> init() async {
    if (_db != null) return;
    final Directory dbDir;
    if (customDbDirPath != null && customDbDirPath!.isNotEmpty) {
      dbDir = Directory(customDbDirPath!);
    } else {
      final dir = await getApplicationDocumentsDirectory();
      dbDir = Directory('${dir.path}${Platform.pathSeparator}dokotrak_db');
    }
    if (!await dbDir.exists()) {
      await dbDir.create(recursive: true);
    }

    _db = await ToStore.open(
      dbPath: dbDir.path,
      dbName: dbName,
      schemas: _schemas,
    );
  }

  Future<void> close() async {
    if (_db == null) return;
    try {
      await _db!.close();
    } catch (_) {}
    _db = null;
  }

  List<TableSchema> get _schemas => [
        const TableSchema(
          name: 'catalogs',
          primaryKeyConfig: PrimaryKeyConfig(
            name: 'id',
            type: PrimaryKeyType.none,
          ),
          fields: [
            FieldSchema(name: 'name', type: DataType.text, nullable: false),
            FieldSchema(name: 'description', type: DataType.text),
            FieldSchema(name: 'parent_id', type: DataType.text),
            FieldSchema(name: 'image_path', type: DataType.text),
            FieldSchema(name: 'fields_json', type: DataType.text),
            FieldSchema(name: 'created_at', type: DataType.integer),
            FieldSchema(name: 'updated_at', type: DataType.integer),
          ],
        ),
        const TableSchema(
          name: 'instruments',
          primaryKeyConfig: PrimaryKeyConfig(
            name: 'id',
            type: PrimaryKeyType.none,
          ),
          fields: [
            FieldSchema(name: 'name', type: DataType.text, nullable: false),
            FieldSchema(name: 'description', type: DataType.text),
            FieldSchema(name: 'catalog_id', type: DataType.text),
            FieldSchema(name: 'banner_image_path', type: DataType.text),
            FieldSchema(name: 'images_json', type: DataType.text),
            FieldSchema(name: 'files_json', type: DataType.text),
            FieldSchema(name: 'fields_json', type: DataType.text),
            FieldSchema(name: 'indexed_at', type: DataType.integer),
            FieldSchema(name: 'created_at', type: DataType.integer),
            FieldSchema(name: 'updated_at', type: DataType.integer),
          ],
        ),
        const TableSchema(
          name: 'files',
          primaryKeyConfig: PrimaryKeyConfig(
            name: 'id',
            type: PrimaryKeyType.none,
          ),
          fields: [
            FieldSchema(name: 'name', type: DataType.text, nullable: false),
            FieldSchema(name: 'original_name', type: DataType.text),
            FieldSchema(name: 'ext', type: DataType.text),
            FieldSchema(name: 'size', type: DataType.integer),
            FieldSchema(name: 'local_path', type: DataType.text),
            FieldSchema(name: 'instrument_id', type: DataType.text),
            FieldSchema(name: 'is_indexed', type: DataType.integer),
            FieldSchema(name: 'chunk_count', type: DataType.integer),
            FieldSchema(name: 'created_at', type: DataType.integer),
          ],
        ),
        const TableSchema(
          name: 'doc_chunks',
          primaryKeyConfig: PrimaryKeyConfig(
            name: 'id',
            type: PrimaryKeyType.none,
          ),
          fields: [
            FieldSchema(name: 'source_type', type: DataType.text),
            FieldSchema(name: 'source_id', type: DataType.text),
            FieldSchema(name: 'source_name', type: DataType.text),
            FieldSchema(name: 'section', type: DataType.text),
            FieldSchema(name: 'content', type: DataType.text),
            FieldSchema(name: 'chunk_index', type: DataType.integer),
            FieldSchema(
              name: 'embedding',
              type: DataType.vector,
              nullable: false,
              vectorConfig: VectorFieldConfig(dimensions: vectorDims),
            ),
          ],
          indexes: [
            IndexSchema(
              fields: ['embedding'],
              type: IndexType.vector,
              vectorConfig: VectorIndexConfig(
                indexType: VectorIndexType.ngh,
                distanceMetric: VectorDistanceMetric.cosine,
              ),
            ),
          ],
        ),
        const TableSchema(
          name: 'conversations',
          primaryKeyConfig: PrimaryKeyConfig(
            name: 'id',
            type: PrimaryKeyType.none,
          ),
          fields: [
            FieldSchema(name: 'title', type: DataType.text),
            FieldSchema(name: 'is_pinned', type: DataType.integer),
            FieldSchema(name: 'mode', type: DataType.text),
            FieldSchema(name: 'created_at', type: DataType.integer),
            FieldSchema(name: 'updated_at', type: DataType.integer),
          ],
        ),
        const TableSchema(
          name: 'messages',
          primaryKeyConfig: PrimaryKeyConfig(
            name: 'id',
            type: PrimaryKeyType.none,
          ),
          fields: [
            FieldSchema(name: 'conversation_id', type: DataType.text),
            FieldSchema(name: 'role', type: DataType.text),
            FieldSchema(name: 'content', type: DataType.text),
            FieldSchema(name: 'thinking', type: DataType.text),
            FieldSchema(name: 'images_json', type: DataType.text),
            FieldSchema(name: 'citations_json', type: DataType.text),
            FieldSchema(name: 'tools_json', type: DataType.text),
            FieldSchema(name: 'token_count', type: DataType.integer),
            FieldSchema(name: 'elapsed_ms', type: DataType.integer),
            FieldSchema(name: 'created_at', type: DataType.integer),
          ],
        ),
        const TableSchema(
          name: 'installed_models',
          primaryKeyConfig: PrimaryKeyConfig(
            name: 'id',
            type: PrimaryKeyType.none,
          ),
          fields: [
            FieldSchema(name: 'name', type: DataType.text),
            FieldSchema(name: 'repo_id', type: DataType.text),
            FieldSchema(name: 'role', type: DataType.text),
            FieldSchema(name: 'file_path', type: DataType.text),
            FieldSchema(name: 'mmproj_path', type: DataType.text),
            FieldSchema(name: 'size_bytes', type: DataType.integer),
            FieldSchema(name: 'quantization', type: DataType.text),
            FieldSchema(name: 'supports_vision', type: DataType.integer),
            FieldSchema(name: 'installed_at', type: DataType.integer),
          ],
        ),
      ];

  // ---------------- CATALOGS ----------------

  Future<List<Catalog>> getCatalogs() async {
    final res = await db.query('catalogs');
    final list = res.data.map(Catalog.fromDbMap).toList();
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  Future<void> upsertCatalog(Catalog catalog) async {
    await db.upsert('catalogs', catalog.toDbMap());
  }

  Future<void> deleteCatalog(String id) async {
    await db.delete('catalogs').where('id', '=', id);
  }

  // ---------------- INSTRUMENTS ----------------

  Future<List<Instrument>> getInstruments() async {
    final res = await db.query('instruments');
    final list = res.data.map(Instrument.fromDbMap).toList();
    list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list;
  }

  Future<void> upsertInstrument(Instrument instrument) async {
    await db.upsert('instruments', instrument.toDbMap());
  }

  Future<void> deleteInstrument(String id) async {
    await db.delete('instruments').where('id', '=', id);
    await deleteChunksBySource(id);
  }

  // ---------------- FILES ----------------

  Future<List<StoredFile>> getFiles() async {
    final res = await db.query('files');
    final list = res.data.map(StoredFile.fromDbMap).toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  Future<void> upsertFile(StoredFile file) async {
    await db.upsert('files', file.toDbMap());
  }

  Future<void> deleteFile(String id) async {
    await db.delete('files').where('id', '=', id);
    await deleteChunksBySource(id);
  }

  // ---------------- DOC CHUNKS & VECTOR SEARCH ----------------

  Future<void> insertChunk({
    required String id,
    required String sourceType,
    required String sourceId,
    required String sourceName,
    required String section,
    required String content,
    required int chunkIndex,
    required List<double> embedding,
  }) async {
    await db.upsert('doc_chunks', {
      'id': id,
      'source_type': sourceType,
      'source_id': sourceId,
      'source_name': sourceName,
      'section': section,
      'content': content,
      'chunk_index': chunkIndex,
      'embedding': VectorData.fromList(embedding),
    });
  }

  Future<void> deleteChunksBySource(String sourceId) async {
    await db.delete('doc_chunks').where('source_id', '=', sourceId);
  }

  Future<void> clearAllChunks() async {
    final all = await db.query('doc_chunks').select(['id']);
    for (final row in all.data) {
      final id = row['id'];
      if (id != null) {
        await db.delete('doc_chunks').where('id', '=', id);
      }
    }
  }

  Future<List<DocChunkRecord>> getAllChunks() async {
    final res = await db.query('doc_chunks').select([
      'id',
      'source_type',
      'source_id',
      'source_name',
      'section',
      'content',
      'chunk_index',
    ]);
    return res.data.map(DocChunkRecord.fromDbMap).toList();
  }

  Future<int> getChunkCount() async {
    final res = await db.query('doc_chunks').select(['id']);
    return res.data.length;
  }

  Future<List<({DocChunkRecord chunk, double score})>> vectorSearchChunks(
    List<double> queryVector, {
    int topK = 10,
  }) async {
    try {
      final hits = await db.vectorSearch(
        'doc_chunks',
        fieldName: 'embedding',
        queryVector: VectorData.fromList(queryVector),
        topK: topK,
      );
      if (hits.isEmpty) return [];

      final results = <({DocChunkRecord chunk, double score})>[];
      for (final hit in hits) {
        final rec = await db
            .query('doc_chunks')
            .select([
              'id',
              'source_type',
              'source_id',
              'source_name',
              'section',
              'content',
              'chunk_index',
            ])
            .where('id', '=', hit.primaryKey);
        if (rec.data.isNotEmpty) {
          results.add((
            chunk: DocChunkRecord.fromDbMap(rec.data.first),
            score: hit.score,
          ));
        }
      }
      return results;
    } catch (_) {
      return [];
    }
  }

  // ---------------- CONVERSATIONS & MESSAGES ----------------

  Future<List<ChatConversation>> getConversations() async {
    final res = await db.query('conversations');
    final list = res.data.map(ChatConversation.fromDbMap).toList();
    list.sort((a, b) {
      if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
      return b.updatedAt.compareTo(a.updatedAt);
    });
    return list;
  }

  Future<void> upsertConversation(ChatConversation conv) async {
    await db.upsert('conversations', conv.toDbMap());
  }

  Future<void> deleteConversation(String id) async {
    await db.delete('conversations').where('id', '=', id);
    await db.delete('messages').where('conversation_id', '=', id);
  }

  Future<List<ChatMessage>> getMessages(String conversationId) async {
    final res = await db
        .query('messages')
        .where('conversation_id', '=', conversationId);
    final list = res.data.map(ChatMessage.fromDbMap).toList();
    list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return list;
  }

  Future<void> upsertMessage(ChatMessage msg) async {
    await db.upsert('messages', msg.toDbMap());
  }

  Future<void> deleteMessageById(String id) async {
    await db.delete('messages').where('id', '=', id);
  }

  Future<void> deleteMessagesForConversation(String conversationId) async {
    await db.delete('messages').where('conversation_id', '=', conversationId);
  }

  // ---------------- INSTALLED MODELS ----------------

  Future<List<InstalledModel>> getInstalledModels() async {
    final res = await db.query('installed_models');
    final list = res.data.map(InstalledModel.fromDbMap).toList();
    list.sort((a, b) => b.installedAt.compareTo(a.installedAt));
    return list;
  }

  Future<void> upsertInstalledModel(InstalledModel model) async {
    await db.upsert('installed_models', model.toDbMap());
  }

  Future<void> deleteInstalledModel(String id) async {
    await db.delete('installed_models').where('id', '=', id);
  }

  // ---------------- BACKUP EXPORT / IMPORT ----------------

  Future<Map<String, dynamic>> exportAllTables() async {
    final catalogs = (await db.query('catalogs')).data;
    final instruments = (await db.query('instruments')).data;
    final files = (await db.query('files')).data;
    final conversations = (await db.query('conversations')).data;
    final messages = (await db.query('messages')).data;
    return {
      'version': 1,
      'exportedAt': DateTime.now().millisecondsSinceEpoch,
      'catalogs': catalogs,
      'instruments': instruments,
      'files': files,
      'conversations': conversations,
      'messages': messages,
    };
  }

  Future<void> importAllTables(Map<String, dynamic> data) async {
    Future<void> importTable(String table, String key) async {
      final rows = data[key];
      if (rows is List) {
        for (final r in rows) {
          if (r is Map<String, dynamic>) {
            await db.upsert(table, r);
          }
        }
      }
    }

    await importTable('catalogs', 'catalogs');
    await importTable('instruments', 'instruments');
    await importTable('files', 'files');
    await importTable('conversations', 'conversations');
    await importTable('messages', 'messages');
  }

  // ---------------- DEMO SEED ----------------

  Future<void> seedDemoIndustrialData() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final catPressureId = _uuid.v4();
    final catTempId = _uuid.v4();
    final catValvesId = _uuid.v4();
    final catPlcId = _uuid.v4();

    final catalogs = [
      Catalog(
        id: catPressureId,
        name: 'Pressure Transmitters',
        description:
            'Differential & gauge pressure transmitters (PDT, PT, PSL) for process lines.',
        createdAt: now,
        updatedAt: now,
      ),
      Catalog(
        id: catTempId,
        name: 'Temperature Sensors',
        description: 'RTD Pt100, thermocouples and temperature transmitters (TT, TE).',
        createdAt: now,
        updatedAt: now,
      ),
      Catalog(
        id: catValvesId,
        name: 'Safety Valves & ESDV',
        description: 'Blowdown valves (BDV), emergency shutdown valves (ESDV) and solenoids.',
        createdAt: now,
        updatedAt: now,
      ),
      Catalog(
        id: catPlcId,
        name: 'PLC I/O & Cabinets',
        description: 'Siemens S7-1500 / ACU / HPLC I/O modules, terminal blocks and wiring.',
        createdAt: now,
        updatedAt: now,
      ),
    ];

    for (final c in catalogs) {
      await upsertCatalog(c);
    }

    final instruments = [
      Instrument(
        id: _uuid.v4(),
        name: '14 PDT 0901A',
        description:
            'Differential pressure transmitter across Separator Unit 14 filter bank A. 4-20mA HART output connected to ACU analog input.',
        catalogId: catPressureId,
        fields: {
          'TAG': '14 PDT 0901A',
          'ADRESS': 'PIW256',
          'CARTE': 'AI01 (6ES7 531-7KF00)',
          'DEVICE': 'ACU-PLC-01',
          'REPERE': 'TB-14A / Pins 11-12',
          'Range': '0 - 2.5 bar',
          'Manufacturer': 'Rosemount 3051CD',
          'Alarm High': '1.8 bar',
        },
        createdAt: now,
        updatedAt: now,
      ),
      Instrument(
        id: _uuid.v4(),
        name: 'PAL_14_PSL_0901_A',
        description:
            'Low pressure safety switch on Unit 14 suction header. Triggers PLC alarm and pump interlock on pressure drop below 0.8 bar.',
        catalogId: catPressureId,
        fields: {
          'TAG': 'PAL_14_PSL_0901_A',
          'ADRESS': '%I10.0',
          'CARTE': 'DI01 (6ES7 521-1BL00)',
          'DEVICE': 'ACU-PLC-01',
          'REPERE': 'TB-14B / Pins 01-02',
          'Setpoint': '0.8 bar falling',
          'Contact': 'NC (Fail-Safe)',
        },
        createdAt: now - 1000,
        updatedAt: now - 1000,
      ),
      Instrument(
        id: _uuid.v4(),
        name: '3 TT 512P',
        description:
            'Reactor outlet temperature transmitter with dual Pt100 RTD probe. Connected to HPLC temperature monitoring rack.',
        catalogId: catTempId,
        fields: {
          'TAG': '3 TT 512P',
          'ADRESS': '%IW312',
          'CARTE': 'AI04-RTD',
          'DEVICE': 'HPLC-PLC-02',
          'REPERE': 'TB-03T / Pins 05-08',
          'Range': '0 - 450 °C',
          'Sensor Type': 'Pt100 4-wire',
        },
        createdAt: now - 2000,
        updatedAt: now - 2000,
      ),
      Instrument(
        id: _uuid.v4(),
        name: '14 BDV 0905',
        description:
            'Emergency blowdown valve on Unit 14 flare header. Fail-open pneumatic actuator controlled by 24VDC solenoid valve.',
        catalogId: catValvesId,
        fields: {
          'TAG': '14 BDV 0905',
          'ADRESS': '%Q4.2',
          'CARTE': 'DO02 (6ES7 522-1BH01)',
          'DEVICE': 'ESD-PLC-01',
          'REPERE': 'TB-ESD / Pins 21-22',
          'Fail Position': 'Fail-Open (FO)',
          'Actuator': 'Pneumatic 6 bar',
        },
        createdAt: now - 3000,
        updatedAt: now - 3000,
      ),
      Instrument(
        id: _uuid.v4(),
        name: 'ACU-PLC-01',
        description:
            'Main Siemens S7-1500 Automation Control Unit cabinet handling Unit 14 instrumentation loops, interlocks, and Modbus TCP telemetry.',
        catalogId: catPlcId,
        fields: {
          'TAG': 'ACU-PLC-01',
          'CPU': 'CPU 1516-3 PN/DP',
          'IP Address': '192.168.14.10',
          'Cabinet': 'ARM-14-ACU',
          'Power Supply': '24VDC Redundant SITOP',
        },
        createdAt: now - 4000,
        updatedAt: now - 4000,
      ),
    ];

    for (final inst in instruments) {
      await upsertInstrument(inst);
    }
  }
}
