import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/bulk_import_parser.dart';
import '../../models/domain_models.dart';
import '../../state/app_state.dart';

enum BulkImportKind { instruments, catalogs }

class BulkImportScreen extends StatefulWidget {
  final AppState appState;
  final BulkImportKind kind;

  const BulkImportScreen({
    super.key,
    required this.appState,
    required this.kind,
  });

  @override
  State<BulkImportScreen> createState() => _BulkImportScreenState();
}

class _BulkImportScreenState extends State<BulkImportScreen> {
  final _uuid = const Uuid();
  int _inputMode = 0; // 0 = File (.csv/.xlsx), 1 = Paste CSV, 2 = Manual
  final TextEditingController _csvCtrl = TextEditingController();

  String? _selectedFileName;
  List<BulkInstrumentRow> _instrumentRows = [];
  List<BulkCatalogRow> _catalogRows = [];

  bool _showPreview = false;
  bool _isProcessing = false;
  int _processedCount = 0;
  int _totalCount = 0;

  bool get _isInstruments => widget.kind == BulkImportKind.instruments;

  @override
  void dispose() {
    _csvCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickSpreadsheet() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['csv', 'xlsx', 'txt'],
    );
    if (picked == null || picked.path == null) return;

    try {
      final file = File(picked.path!);
      final table = await BulkImportParser.readSpreadsheetFile(file);
      _applyParsedTable(table, fileName: picked.name);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to parse file: $e')),
      );
    }
  }

  void _parsePastedCsv() {
    final text = _csvCtrl.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please paste CSV content first.')),
      );
      return;
    }
    try {
      final table = BulkImportParser.parseCsvTable(text);
      _applyParsedTable(table, fileName: 'pasted.csv');
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('CSV parse error: $e')),
      );
    }
  }

  void _applyParsedTable(List<List<String>> table, {required String fileName}) {
    if (_isInstruments) {
      final rows = BulkImportParser.parseInstrumentRows(table);
      if (rows.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No valid instrument rows found.')),
        );
        return;
      }
      setState(() {
        _selectedFileName = fileName;
        _instrumentRows = rows;
        _showPreview = true;
      });
    } else {
      final rows = BulkImportParser.parseCatalogRows(table);
      if (rows.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No valid catalog rows found.')),
        );
        return;
      }
      setState(() {
        _selectedFileName = fileName;
        _catalogRows = rows;
        _showPreview = true;
      });
    }
  }

  Future<void> _downloadTemplate() async {
    final csv = _isInstruments
        ? BulkImportParser.sampleInstrumentsCsv
        : BulkImportParser.sampleCatalogsCsv;
    final defaultName = _isInstruments
        ? 'dokotrak_instruments_template.csv'
        : 'dokotrak_catalogs_template.csv';

    try {
      await widget.appState.storageService.init();
      final outPath =
          '${widget.appState.storageService.backupsDir.path}${Platform.pathSeparator}$defaultName';
      await File(outPath).writeAsString(csv);
      setState(() {
        _csvCtrl.text = csv;
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Template saved to $outPath & loaded into CSV box.'),
        ),
      );
    } catch (e) {
      setState(() => _csvCtrl.text = csv);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sample CSV template loaded into editor.')),
      );
    }
  }

  void _addManualRow() {
    setState(() {
      if (_isInstruments) {
        _instrumentRows.add(BulkInstrumentRow(
          name: '',
          catalogRef: widget.appState.catalogs.isNotEmpty
              ? widget.appState.catalogs.first.name
              : '',
        ));
      } else {
        _catalogRows.add(BulkCatalogRow(name: ''));
      }
    });
  }

  Future<void> _runBulkImport() async {
    if (_isProcessing) return;
    final state = widget.appState;

    if (_isInstruments) {
      final rows = _instrumentRows.where((r) => r.name.trim().isNotEmpty).toList();
      if (rows.isEmpty) return;

      setState(() {
        _isProcessing = true;
        _processedCount = 0;
        _totalCount = rows.length;
      });

      // Map existing catalogs by id and lowercase name
      final catById = {for (final c in state.catalogs) c.id: c};
      final catByName = {
        for (final c in state.catalogs) c.name.trim().toLowerCase(): c
      };

      var successCount = 0;
      for (final row in rows) {
        setState(() => row.status = 'processing');
        try {
          String? catalogId;
          final ref = row.catalogRef.trim();
          if (ref.isNotEmpty) {
            if (catById.containsKey(ref)) {
              catalogId = ref;
            } else if (catByName.containsKey(ref.toLowerCase())) {
              catalogId = catByName[ref.toLowerCase()]!.id;
            } else {
              // Auto-create missing catalog so import never drops instruments
              final now = DateTime.now().millisecondsSinceEpoch;
              final newCat = Catalog(
                id: _uuid.v4(),
                name: ref,
                description: 'Auto-created via bulk import',
                createdAt: now,
                updatedAt: now,
              );
              await state.saveCatalog(newCat);
              catById[newCat.id] = newCat;
              catByName[newCat.name.toLowerCase()] = newCat;
              catalogId = newCat.id;
            }
          }

          final now = DateTime.now().millisecondsSinceEpoch;
          final inst = Instrument(
            id: (row.uid != null && row.uid!.trim().isNotEmpty)
                ? row.uid!.trim()
                : _uuid.v4(),
            name: row.name.trim(),
            description: row.description.trim(),
            catalogId: catalogId ?? '',
            bannerImagePath: row.bannerImageUrl,
            imagePaths: row.images,
            fileIds: row.files,
            fields: row.fields.map((k, v) => MapEntry(k, '$v')),
            createdAt: now,
            updatedAt: now,
          );
          await state.saveInstrument(inst);
          row.status = 'success';
          successCount++;
        } catch (e) {
          row.status = 'error';
          row.error = e.toString();
        }
        setState(() => _processedCount++);
      }

      setState(() => _isProcessing = false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Imported $successCount / ${rows.length} instruments & indexed for RAG.',
          ),
        ),
      );
    } else {
      final rows = _catalogRows.where((r) => r.name.trim().isNotEmpty).toList();
      if (rows.isEmpty) return;

      setState(() {
        _isProcessing = true;
        _processedCount = 0;
        _totalCount = rows.length;
      });

      var successCount = 0;
      for (final row in rows) {
        setState(() => row.status = 'processing');
        try {
          final now = DateTime.now().millisecondsSinceEpoch;
          final cat = Catalog(
            id: (row.uid != null && row.uid!.trim().isNotEmpty)
                ? row.uid!.trim()
                : _uuid.v4(),
            name: row.name.trim(),
            description: row.description.trim(),
            parentId: row.parentId,
            imagePath: row.imageUrl,
            fields: row.fields.map((k, v) => MapEntry(k, '$v')),
            createdAt: now,
            updatedAt: now,
          );
          await state.saveCatalog(cat);
          row.status = 'success';
          successCount++;
        } catch (e) {
          row.status = 'error';
          row.error = e.toString();
        }
        setState(() => _processedCount++);
      }

      setState(() => _isProcessing = false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Imported $successCount / ${rows.length} catalogs.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final isFr = widget.appState.strings.isFr;
    final title = _isInstruments
        ? (isFr ? 'Import en masse — Instruments' : 'Bulk Import — Instruments')
        : (isFr ? 'Import en masse — Catalogues' : 'Bulk Import — Catalogs');

    return Scaffold(
      backgroundColor: theme.colorScheme.background,
      appBar: AppBar(
        backgroundColor: theme.colorScheme.card,
        title: Text(title, style: const TextStyle(fontSize: 16)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: ShadButton.outline(
              size: ShadButtonSize.sm,
              onPressed: _downloadTemplate,
              leading: const Icon(LucideIcons.download, size: 14),
              child: Text(isFr ? 'Modèle CSV' : 'CSV Template'),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Mode Switcher
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: theme.colorScheme.card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: theme.colorScheme.border),
            ),
            child: Row(
              children: [
                _modePill(
                  index: 0,
                  icon: LucideIcons.fileSpreadsheet,
                  label: 'CSV / Excel (.xlsx)',
                ),
                _modePill(
                  index: 1,
                  icon: LucideIcons.fileText,
                  label: isFr ? 'Coller CSV' : 'Paste CSV',
                ),
                _modePill(
                  index: 2,
                  icon: LucideIcons.table,
                  label: isFr ? 'Manuel' : 'Manual Rows',
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          if (_inputMode == 0) _buildFileUploadCard(context),
          if (_inputMode == 1) _buildPasteCsvCard(context),
          if (_inputMode == 2) _buildManualEntryCard(context),

          if (_showPreview) ...[
            const SizedBox(height: 18),
            _buildPreviewCard(context),
          ],
        ],
      ),
    );
  }

  Widget _modePill({
    required int index,
    required IconData icon,
    required String label,
  }) {
    final active = _inputMode == index;
    final theme = ShadTheme.of(context);
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _inputMode = index),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
          decoration: BoxDecoration(
            color: active ? AppTheme.primaryIndigo : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 14,
                color: active
                    ? Colors.white
                    : theme.colorScheme.mutedForeground,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: active
                        ? Colors.white
                        : theme.colorScheme.foreground,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFileUploadCard(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colsHint = _isInstruments
        ? 'Columns: name, description, category_id (or catalog name), bannerImageUrl, fields (JSON) — plus any extra columns (PLC_Address, Range, etc.).'
        : 'Columns: name, description, parent_id, imageUrl, fields (JSON) — plus any extra metadata columns.';

    return ShadCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.upload,
                  size: 18, color: AppTheme.primaryIndigo),
              const SizedBox(width: 8),
              const Text(
                'Upload CSV or Excel (.xlsx)',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            colsHint,
            style: TextStyle(
              fontSize: 12,
              color: theme.colorScheme.mutedForeground,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ShadButton(
                onPressed: _pickSpreadsheet,
                leading: const Icon(LucideIcons.folderOpen, size: 15),
                child: const Text('Select .csv or .xlsx File'),
              ),
              if (_selectedFileName != null)
                Chip(
                  avatar: const Icon(LucideIcons.fileCheck, size: 14),
                  label: Text(_selectedFileName!),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPasteCsvCard(BuildContext context) {
    final theme = ShadTheme.of(context);
    return ShadCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Paste CSV Text',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(
            'Supports comma or semicolon delimiters, quoted fields, and nested JSON in the "fields" column.',
            style: TextStyle(
              fontSize: 12,
              color: theme.colorScheme.mutedForeground,
            ),
          ),
          const SizedBox(height: 10),
          ShadInput(
            controller: _csvCtrl,
            maxLines: 8,
            minLines: 5,
            placeholder: Text(
              _isInstruments
                  ? BulkImportParser.sampleInstrumentsCsv
                  : BulkImportParser.sampleCatalogsCsv,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              ShadButton(
                onPressed: _parsePastedCsv,
                leading: const Icon(LucideIcons.eye, size: 15),
                child: const Text('Parse & Preview'),
              ),
              const SizedBox(width: 8),
              ShadButton.outline(
                onPressed: () {
                  setState(() {
                    _csvCtrl.text = _isInstruments
                        ? BulkImportParser.sampleInstrumentsCsv
                        : BulkImportParser.sampleCatalogsCsv;
                  });
                },
                child: const Text('Fill Example'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildManualEntryCard(BuildContext context) {
    final count =
        _isInstruments ? _instrumentRows.length : _catalogRows.length;
    return ShadCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Manual Table ($count rows)',
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              Row(
                children: [
                  ShadButton.outline(
                    size: ShadButtonSize.sm,
                    onPressed: _addManualRow,
                    leading: const Icon(LucideIcons.plus, size: 14),
                    child: const Text('Add Row'),
                  ),
                  const SizedBox(width: 8),
                  ShadButton(
                    size: ShadButtonSize.sm,
                    onPressed: count == 0
                        ? null
                        : () => setState(() => _showPreview = true),
                    child: const Text('Preview'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (count == 0)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'Click "Add Row" to start entering items manually.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            )
          else if (_isInstruments)
            ...List.generate(_instrumentRows.length, (i) {
              final r = _instrumentRows[i];
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: ShadInput(
                        initialValue: r.name,
                        placeholder: const Text('Name / TAG *'),
                        onChanged: (v) => r.name = v,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: ShadInput(
                        initialValue: r.catalogRef,
                        placeholder: const Text('Catalog Name or ID'),
                        onChanged: (v) => r.catalogRef = v,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 3,
                      child: ShadInput(
                        initialValue: r.description,
                        placeholder: const Text('Description'),
                        onChanged: (v) => r.description = v,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(LucideIcons.trash2,
                          size: 16, color: Colors.redAccent),
                      onPressed: () =>
                          setState(() => _instrumentRows.removeAt(i)),
                    ),
                  ],
                ),
              );
            })
          else
            ...List.generate(_catalogRows.length, (i) {
              final r = _catalogRows[i];
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: ShadInput(
                        initialValue: r.name,
                        placeholder: const Text('Catalog Name *'),
                        onChanged: (v) => r.name = v,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 3,
                      child: ShadInput(
                        initialValue: r.description,
                        placeholder: const Text('Description'),
                        onChanged: (v) => r.description = v,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(LucideIcons.trash2,
                          size: 16, color: Colors.redAccent),
                      onPressed: () => setState(() => _catalogRows.removeAt(i)),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildPreviewCard(BuildContext context) {
    final theme = ShadTheme.of(context);
    final rowCount =
        _isInstruments ? _instrumentRows.length : _catalogRows.length;

    return ShadCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Preview ($rowCount items ready)',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
              ShadButton(
                onPressed: _isProcessing || rowCount == 0
                    ? null
                    : _runBulkImport,
                leading: _isProcessing
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(LucideIcons.checkCheck, size: 15),
                child: Text(_isProcessing
                    ? 'Importing $_processedCount/$_totalCount...'
                    : 'Import $rowCount Items'),
              ),
            ],
          ),
          if (_isProcessing && _totalCount > 0) ...[
            const SizedBox(height: 10),
            LinearProgressIndicator(value: _processedCount / _totalCount),
          ],
          const SizedBox(height: 12),
          ...List.generate(rowCount, (i) {
            final name = _isInstruments
                ? _instrumentRows[i].name
                : _catalogRows[i].name;
            final desc = _isInstruments
                ? _instrumentRows[i].description
                : _catalogRows[i].description;
            final extra = _isInstruments
                ? _instrumentRows[i].catalogRef
                : (_catalogRows[i].parentId ?? '');
            final fields = _isInstruments
                ? _instrumentRows[i].fields
                : _catalogRows[i].fields;
            final status = _isInstruments
                ? _instrumentRows[i].status
                : _catalogRows[i].status;
            final error = _isInstruments
                ? _instrumentRows[i].error
                : _catalogRows[i].error;

            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: theme.colorScheme.background,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: theme.colorScheme.border),
              ),
              child: Row(
                children: [
                  _statusIcon(status),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name.isEmpty ? '(Unnamed row)' : name,
                          style: const TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 13),
                        ),
                        if (extra.isNotEmpty || desc.isNotEmpty)
                          Text(
                            [if (extra.isNotEmpty) extra, if (desc.isNotEmpty) desc]
                                .join(' • '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: theme.colorScheme.mutedForeground,
                            ),
                          ),
                        if (error != null)
                          Text(
                            error,
                            style: const TextStyle(
                                fontSize: 11, color: Colors.redAccent),
                          ),
                      ],
                    ),
                  ),
                  if (fields.isNotEmpty)
                    IconButton(
                      tooltip: 'Inspect fields (${fields.length})',
                      icon: const Icon(LucideIcons.eye, size: 15),
                      onPressed: () {
                        showDialog(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: Text('Fields — $name'),
                            content: SingleChildScrollView(
                              child: SelectableText(
                                const JsonEncoder.withIndent('  ')
                                    .convert(fields),
                                style: const TextStyle(
                                    fontFamily: 'monospace', fontSize: 12),
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text('Close'),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _statusIcon(String status) {
    switch (status) {
      case 'success':
        return const Icon(LucideIcons.circleCheck,
            size: 16, color: Colors.greenAccent);
      case 'error':
        return const Icon(LucideIcons.circleX,
            size: 16, color: Colors.redAccent);
      case 'processing':
        return const SizedBox(
          width: 15,
          height: 15,
          child: CircularProgressIndicator(strokeWidth: 2),
        );
      default:
        return const Icon(LucideIcons.circleDot,
            size: 16, color: Colors.blueGrey);
    }
  }
}
