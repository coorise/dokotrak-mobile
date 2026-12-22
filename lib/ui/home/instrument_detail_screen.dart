import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/document_parser.dart';
import '../../models/domain_models.dart';
import '../../services/file_storage_service.dart';
import '../../state/app_state.dart';

class InstrumentDetailScreen extends StatefulWidget {
  final AppState appState;
  final String instrumentId;

  const InstrumentDetailScreen({
    super.key,
    required this.appState,
    required this.instrumentId,
  });

  @override
  State<InstrumentDetailScreen> createState() => _InstrumentDetailScreenState();
}

class _InstrumentDetailScreenState extends State<InstrumentDetailScreen> {
  final PageController _pageCtrl = PageController();
  final ImagePicker _imagePicker = ImagePicker();
  int _activeImageIdx = 0;
  bool _uploading = false;

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  Instrument? get _instrument => widget.appState.instruments
      .where((i) => i.id == widget.instrumentId)
      .firstOrNull;

  Future<void> _uploadDocument() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'docx', 'txt', 'md', 'csv', 'json'],
    );
    if (file == null || file.path == null) return;

    setState(() => _uploading = true);
    try {
      await widget.appState.attachFileToInstrument(
        sourceFile: File(file.path!),
        originalName: file.name,
        instrumentId: widget.instrumentId,
        autoIndex: true,
      );
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _addPhoto({required bool asMain}) async {
    final inst = _instrument;
    if (inst == null) return;
    final picked = await _imagePicker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    final saved = await widget.appState.storageService
        .saveManagedImage(File(picked.path));

    if (asMain || inst.bannerImagePath == null) {
      await widget.appState.saveInstrument(
        inst.copyWith(bannerImagePath: saved.path),
        autoIndex: false,
      );
    } else {
      await widget.appState.saveInstrument(
        inst.copyWith(imagePaths: [...inst.imagePaths, saved.path]),
        autoIndex: false,
      );
    }
    if (mounted) setState(() {});
  }

  Future<void> _previewFile(StoredFile file) async {
    final text = await DocumentParser.extractText(file.localPath);
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(file.name),
        content: SizedBox(
          width: double.maxFinite,
          height: 360,
          child: SingleChildScrollView(
            child: SelectableText(
              text.isEmpty ? '(No extractable text found)' : text,
              style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(widget.appState.strings.t('close')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.appState;
    final s = state.strings;
    final theme = ShadTheme.of(context);
    final inst = _instrument;

    if (inst == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Instrument not found')),
      );
    }

    final catName = state.catalogs
            .where((c) => c.id == inst.catalogId)
            .firstOrNull
            ?.name ??
        'Catalog';
    final attachedFiles =
        state.files.where((f) => f.instrumentId == inst.id).toList();
    final related = state.instruments
        .where((i) => i.catalogId == inst.catalogId && i.id != inst.id)
        .take(5)
        .toList();

    final allImages = <({String path, bool isMain})>[
      if (inst.bannerImagePath != null &&
          File(inst.bannerImagePath!).existsSync())
        (path: inst.bannerImagePath!, isMain: true),
      ...inst.imagePaths
          .where((p) => File(p).existsSync())
          .map((p) => (path: p, isMain: false)),
    ];

    return Scaffold(
      backgroundColor: theme.colorScheme.background,
      appBar: AppBar(
        backgroundColor: theme.colorScheme.card,
        title: Text(inst.name, style: const TextStyle(fontSize: 16)),
        actions: [
          IconButton(
            tooltip: 'Add Photo',
            icon: const Icon(LucideIcons.imagePlus, size: 18),
            onPressed: () => _addPhoto(asMain: allImages.isEmpty),
          ),
          IconButton(
            tooltip: s.t('index_now'),
            icon: const Icon(LucideIcons.refreshCw, size: 18),
            onPressed: () async {
              await state.ragService.indexInstrument(
                inst,
                catalogName: catName,
                settings: state.inferenceSettings,
              );
              await state.refreshAllData();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Instrument indexed for RAG!')),
                );
                setState(() {});
              }
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // MAIN IMAGE + GALLERY CAROUSEL
          Container(
            height: 210,
            decoration: BoxDecoration(
              color: theme.colorScheme.card,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: theme.colorScheme.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: allImages.isEmpty
                ? Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          AppTheme.primaryIndigo.withValues(alpha: 0.22),
                          AppTheme.accentCyan.withValues(alpha: 0.1),
                        ],
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(LucideIcons.gauge,
                            size: 46, color: AppTheme.primaryIndigo),
                        const SizedBox(height: 10),
                        ShadButton.outline(
                          size: ShadButtonSize.sm,
                          leading: const Padding(
                            padding: EdgeInsets.only(right: 6),
                            child: Icon(LucideIcons.imagePlus, size: 14),
                          ),
                          onPressed: () => _addPhoto(asMain: true),
                          child: Text(s.isFr
                              ? 'Ajouter image principale'
                              : 'Add Main Image'),
                        ),
                      ],
                    ),
                  )
                : Stack(
                    children: [
                      PageView.builder(
                        controller: _pageCtrl,
                        itemCount: allImages.length,
                        onPageChanged: (i) =>
                            setState(() => _activeImageIdx = i),
                        itemBuilder: (_, idx) {
                          final item = allImages[idx];
                          return Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.file(File(item.path), fit: BoxFit.cover),
                              if (item.isMain)
                                Positioned(
                                  left: 12,
                                  top: 12,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppTheme.primaryIndigo,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: const Text(
                                      'Main',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                      if (allImages.length > 1)
                        Positioned(
                          bottom: 10,
                          left: 0,
                          right: 0,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: List.generate(allImages.length, (i) {
                              final active = i == _activeImageIdx;
                              return Container(
                                width: active ? 18 : 7,
                                height: 7,
                                margin:
                                    const EdgeInsets.symmetric(horizontal: 3),
                                decoration: BoxDecoration(
                                  color: active
                                      ? AppTheme.primaryIndigo
                                      : Colors.white60,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              );
                            }),
                          ),
                        ),
                    ],
                  ),
          ),

          // Carousel thumbnails strip when multiple images exist
          if (allImages.length > 1) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 58,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: allImages.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, idx) {
                  final active = idx == _activeImageIdx;
                  return GestureDetector(
                    onTap: () {
                      _pageCtrl.animateToPage(
                        idx,
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOut,
                      );
                    },
                    child: Container(
                      width: 68,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: active
                              ? AppTheme.primaryIndigo
                              : theme.colorScheme.border,
                          width: active ? 2 : 1,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Image.file(
                        File(allImages[idx].path),
                        fit: BoxFit.cover,
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 16),

          // Header Info Card + Ask AI CTA
          ShadCard(
            title: Row(
              children: [
                Expanded(child: Text(inst.name)),
                ShadBadge.secondary(child: Text(catName)),
              ],
            ),
            description: inst.description.isNotEmpty
                ? Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(inst.description),
                  )
                : null,
            child: Padding(
              padding: const EdgeInsets.only(top: 14),
              child: ShadButton(
                width: double.infinity,
                leading: const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: Icon(LucideIcons.sparkles, size: 16),
                ),
                onPressed: () {
                  Navigator.of(context).pop();
                  state.askAiAboutInstrument(inst);
                },
                child: Text(s.t('ask_ai_about')),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Specifications Card
          if (inst.fields.isNotEmpty) ...[
            Text(
              s.t('specs'),
              style:
                  theme.textTheme.large.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            ShadCard(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: inst.fields.entries.map((entry) {
                  return InkWell(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: entry.value));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Copied ${entry.key}: ${entry.value}'),
                          duration: const Duration(seconds: 1),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 8,
                        horizontal: 4,
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 120,
                            child: Text(
                              entry.key,
                              style: theme.textTheme.muted
                                  .copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              entry.value,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w500),
                            ),
                          ),
                          Icon(
                            LucideIcons.copy,
                            size: 13,
                            color: theme.colorScheme.mutedForeground,
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 16),
          ],

          // Attached Files & RAG Documents
          Row(
            children: [
              Expanded(
                child: Text(
                  '${s.t('attached_files')} (${attachedFiles.length})',
                  style: theme.textTheme.large
                      .copyWith(fontWeight: FontWeight.w600),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              ShadButton.outline(
                size: ShadButtonSize.sm,
                leading: _uploading
                    ? const Padding(
                        padding: EdgeInsets.only(right: 6),
                        child: SizedBox(
                          width: 13,
                          height: 13,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : const Padding(
                        padding: EdgeInsets.only(right: 6),
                        child: Icon(LucideIcons.upload, size: 14),
                      ),
                onPressed: _uploading ? null : _uploadDocument,
                child: Text(s.isFr ? 'Ajouter doc' : 'Upload'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (attachedFiles.isEmpty)
            ShadCard(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Center(
                  child: Text(
                    s.isFr
                        ? 'Aucun document attaché (PDF, DOCX, TXT, MD, CSV).'
                        : 'No attached documents yet (PDF, DOCX, TXT, MD, CSV).',
                    style: theme.textTheme.muted,
                  ),
                ),
              ),
            )
          else
            ...attachedFiles.map(
              (f) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ShadCard(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryIndigo.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          LucideIcons.fileText,
                          size: 18,
                          color: AppTheme.primaryIndigo,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              f.name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '${StorageStats.formatBytes(f.size)} • ${f.isIndexed ? '${f.chunkCount} RAG chunks' : s.t('not_indexed')}',
                              style:
                                  theme.textTheme.muted.copyWith(fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      ShadIconButton.ghost(
                        icon: const Icon(LucideIcons.eye, size: 16),
                        onPressed: () => _previewFile(f),
                      ),
                      ShadIconButton.ghost(
                        icon: const Icon(LucideIcons.trash2,
                            size: 16, color: Colors.redAccent),
                        onPressed: () async {
                          await state.deleteStoredFile(f);
                          if (mounted) setState(() {});
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // Related Instruments in same Catalog
          if (related.isNotEmpty) ...[
            const SizedBox(height: 18),
            Text(
              s.isFr ? 'Instruments similaires' : 'Related Instruments',
              style:
                  theme.textTheme.large.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 92,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: related.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (_, idx) {
                  final r = related[idx];
                  return GestureDetector(
                    onTap: () {
                      Navigator.of(context).pushReplacement(
                        MaterialPageRoute(
                          builder: (_) => InstrumentDetailScreen(
                            appState: state,
                            instrumentId: r.id,
                          ),
                        ),
                      );
                    },
                    child: Container(
                      width: 175,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.card,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: theme.colorScheme.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            r.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            r.fields['ADRESS'] ?? r.description,
                            style: theme.textTheme.muted.copyWith(fontSize: 11),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}
