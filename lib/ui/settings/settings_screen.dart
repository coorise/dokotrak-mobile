import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/theme/app_theme.dart';
import '../../core/ui/responsive.dart';
import '../../core/utils/storage_path_resolver.dart';
import '../../models/domain_models.dart';
import '../../models/model_config.dart';
import '../../services/file_storage_service.dart';
import '../../state/app_state.dart';
import '../widgets/backup_transfer_dialogs.dart';
import 'bulk_import_screen.dart';
import 'hf_explorer_screen.dart';

class SettingsScreen extends StatefulWidget {
  final AppState appState;
  final int initialTab;

  const SettingsScreen({
    super.key,
    required this.appState,
    this.initialTab = 0,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  final _uuid = const Uuid();
  final ImagePicker _imagePicker = ImagePicker();

  bool _catalogsGrid = false;
  bool _instrumentsGrid = false;
  int _catalogSubTab = 0; // 0 = Instruments, 1 = Catalogs
  String _instSearch = '';
  String? _instCatalogFilter;
  String _instSort = 'newest'; // 'newest' | 'az' | 'za'
  String _catSearch = '';
  String _catSort = 'az'; // 'az' | 'za' | 'count'
  final TextEditingController _instSearchCtrl = TextEditingController();
  final TextEditingController _catSearchCtrl = TextEditingController();

  late TextEditingController _extUrlCtrl;
  late TextEditingController _extKeyCtrl;
  late TextEditingController _extChatModelCtrl;
  late TextEditingController _extEmbedModelCtrl;
  late TextEditingController _systemPromptCtrl;
  late TextEditingController _contextSizeCtrl;
  late TextEditingController _hfTokenCtrl;
  late TextEditingController _reasoningBudgetCtrl;
  bool _obscureHfToken = true;

  List<String> _discoveredModels = [];
  bool _discovering = false;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(
      length: 4,
      vsync: this,
      initialIndex: widget.initialTab,
    );
    final inf = widget.appState.inferenceSettings;
    final ext = inf.externalProvider;
    _extUrlCtrl = TextEditingController(text: ext.baseUrl);
    _extKeyCtrl = TextEditingController(text: ext.apiKey);
    _extChatModelCtrl = TextEditingController(text: ext.chatModel);
    _extEmbedModelCtrl = TextEditingController(text: ext.embeddingModel);
    _systemPromptCtrl = TextEditingController(text: inf.customSystemPrompt);
    _contextSizeCtrl = TextEditingController(text: '${inf.contextSize}');
    _hfTokenCtrl = TextEditingController(text: inf.huggingFaceToken);
    _reasoningBudgetCtrl = TextEditingController(text: '${inf.reasoningBudget}');
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _extUrlCtrl.dispose();
    _extKeyCtrl.dispose();
    _extChatModelCtrl.dispose();
    _extEmbedModelCtrl.dispose();
    _systemPromptCtrl.dispose();
    _contextSizeCtrl.dispose();
    _hfTokenCtrl.dispose();
    _reasoningBudgetCtrl.dispose();
    _instSearchCtrl.dispose();
    _catSearchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.appState.strings;
    final theme = ShadTheme.of(context);

    return AnimatedBuilder(
      animation: widget.appState,
      builder: (context, _) => Scaffold(
        backgroundColor: theme.colorScheme.background,
        appBar: AppBar(
          backgroundColor: theme.colorScheme.card,
          title: Text(s.t('settings'), style: const TextStyle(fontSize: 16)),
          bottom: TabBar(
            controller: _tabCtrl,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: s.t('tab_catalogs')),
              Tab(text: s.t('tab_models')),
              Tab(text: s.t('tab_prefs')),
              Tab(text: s.t('tab_backup')),
            ],
          ),
        ),
        body: TabBarView(
          controller: _tabCtrl,
          children: [
            _buildCatalogsTab(context),
            _buildModelsTab(context),
            _buildPrefsTab(context),
            _buildBackupTab(context),
          ],
        ),
      ),
    );
  }

  // ==================== TAB 1: CATALOGS & INSTRUMENTS (SUB-TABS) ====================

  Widget _buildCatalogsTab(BuildContext context) {
    final state = widget.appState;
    final s = state.strings;
    final theme = ShadTheme.of(context);

    return Column(
      children: [
        // Top Sub-Tab Switcher: Instruments | Catalogs + Quick Actions
        Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
          decoration: BoxDecoration(
            color: theme.colorScheme.card.withValues(alpha: 0.5),
            border: Border(bottom: BorderSide(color: theme.colorScheme.border)),
          ),
          child: Column(
            children: [
              // Sub-tabs pill bar
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: theme.colorScheme.background,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: theme.colorScheme.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _catalogSubTab = 0),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: _catalogSubTab == 0
                                ? AppTheme.primaryIndigo
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                LucideIcons.gauge,
                                size: 14,
                                color: _catalogSubTab == 0
                                    ? Colors.white
                                    : theme.colorScheme.mutedForeground,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '${s.t('instruments')} (${state.instruments.length})',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: _catalogSubTab == 0
                                      ? Colors.white
                                      : theme.colorScheme.foreground,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _catalogSubTab = 1),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: _catalogSubTab == 1
                                ? AppTheme.primaryIndigo
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                LucideIcons.folderTree,
                                size: 14,
                                color: _catalogSubTab == 1
                                    ? Colors.white
                                    : theme.colorScheme.mutedForeground,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '${s.t('catalogs')} (${state.catalogs.length})',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: _catalogSubTab == 1
                                      ? Colors.white
                                      : theme.colorScheme.foreground,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (state.isIndexing) ...[
                const SizedBox(height: 8),
                LinearProgressIndicator(value: state.indexingProgress),
              ],
            ],
          ),
        ),

        Expanded(
          child: _catalogSubTab == 0
              ? _buildInstrumentsSubTab(context)
              : _buildCatalogsSubTab(context),
        ),
      ],
    );
  }

  Widget _buildInstrumentsSubTab(BuildContext context) {
    final state = widget.appState;
    final s = state.strings;
    final theme = ShadTheme.of(context);
    final q = _instSearch.trim().toLowerCase();

    final filtered = state.instruments.where((inst) {
      if (_instCatalogFilter != null && inst.catalogId != _instCatalogFilter) {
        return false;
      }
      if (q.isEmpty) return true;
      final fieldsStr =
          inst.fields.entries.map((e) => '${e.key} ${e.value}').join(' ');
      return '${inst.name} ${inst.description} $fieldsStr'
          .toLowerCase()
          .contains(q);
    }).toList();

    switch (_instSort) {
      case 'az':
        filtered.sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        break;
      case 'za':
        filtered.sort(
            (a, b) => b.name.toLowerCase().compareTo(a.name.toLowerCase()));
        break;
      default:
        filtered.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    }

    return ResponsiveCenter(
      maxWidth: 1440,
      child: ListView(
        padding: Responsive.pagePadding(context),
        children: [
        // Search bar (matching Home style)
        ShadInput(
          controller: _instSearchCtrl,
          placeholder: Text(s.isFr
              ? 'Rechercher instruments, TAGs, adresses API...'
              : 'Search instruments, TAGs, PLC addresses...'),
          leading: const Padding(
            padding: EdgeInsets.only(right: 6),
            child: Icon(LucideIcons.search, size: 15),
          ),
          trailing: _instSearch.isNotEmpty
              ? GestureDetector(
                  onTap: () {
                    _instSearchCtrl.clear();
                    setState(() => _instSearch = '');
                  },
                  child: const Icon(LucideIcons.x, size: 15),
                )
              : null,
          onChanged: (v) => setState(() => _instSearch = v),
        ),
        const SizedBox(height: 10),

        // Catalog filter chips
        SizedBox(
          height: 32,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _SettingsFilterChip(
                label: '${s.t('all_catalogs')} (${state.instruments.length})',
                active: _instCatalogFilter == null,
                onTap: () => setState(() => _instCatalogFilter = null),
              ),
              ...state.catalogs.map((cat) {
                final cnt = state.instruments
                    .where((i) => i.catalogId == cat.id)
                    .length;
                return Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: _SettingsFilterChip(
                    label: '${cat.name} ($cnt)',
                    active: _instCatalogFilter == cat.id,
                    onTap: () => setState(() => _instCatalogFilter = cat.id),
                  ),
                );
              }),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Toolbar: Sort, List/Grid, RAG Re-index, CSV, + Create
        Row(
          children: [
            DropdownButton<String>(
              value: _instSort,
              underline: const SizedBox.shrink(),
              dropdownColor: theme.colorScheme.card,
              style: theme.textTheme.small.copyWith(fontSize: 12),
              items: [
                DropdownMenuItem(
                    value: 'newest', child: Text(s.t('sort_newest'))),
                DropdownMenuItem(value: 'az', child: Text(s.t('sort_name_az'))),
                DropdownMenuItem(value: 'za', child: Text(s.t('sort_name_za'))),
              ],
              onChanged: (v) => setState(() => _instSort = v ?? 'newest'),
            ),
            const Spacer(),
            ShadIconButton.ghost(
              icon: const Icon(LucideIcons.refreshCw, size: 15),
              onPressed: state.isIndexing ? null : state.reindexAllDocuments,
            ),
            ShadIconButton.ghost(
              icon: Icon(
                _instrumentsGrid ? LucideIcons.list : LucideIcons.layoutGrid,
                size: 16,
              ),
              onPressed: () =>
                  setState(() => _instrumentsGrid = !_instrumentsGrid),
            ),
            const SizedBox(width: 4),
            ShadButton.outline(
              size: ShadButtonSize.sm,
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => BulkImportScreen(
                    appState: widget.appState,
                    kind: BulkImportKind.instruments,
                  ),
                ),
              ),
              leading: const Icon(LucideIcons.fileSpreadsheet, size: 14),
              child: const Text('Bulk'),
            ),
            const SizedBox(width: 4),
            ShadButton(
              size: ShadButtonSize.sm,
              onPressed: () => _openInstrumentEditor(),
              child: Text('+ ${s.t('create')}'),
            ),
          ],
        ),
        const SizedBox(height: 10),

        if (filtered.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Center(
              child: Text(
                s.isFr ? 'Aucun instrument trouvé.' : 'No matching instruments.',
                style: theme.textTheme.muted,
              ),
            ),
          )
        else if (_instrumentsGrid)
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: Responsive.instrumentGrid(context, cardHeight: 196),
            itemCount: filtered.length,
            itemBuilder: (_, idx) {
              final inst = filtered[idx];
              final hasBanner = inst.bannerImagePath != null &&
                  File(inst.bannerImagePath!).existsSync();
              return Container(
                decoration: BoxDecoration(
                  color: theme.colorScheme.card,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: theme.colorScheme.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      height: 64,
                      width: double.infinity,
                      color: AppTheme.primaryIndigo.withValues(alpha: 0.14),
                      child: hasBanner
                          ? Image.file(File(inst.bannerImagePath!),
                              fit: BoxFit.cover)
                          : const Center(
                              child: Icon(LucideIcons.gauge,
                                  color: AppTheme.primaryIndigo),
                            ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              inst.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              inst.fields['ADRESS'] ?? inst.description,
                              style:
                                  theme.textTheme.muted.copyWith(fontSize: 11),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const Spacer(),
                            Row(
                              children: [
                                Text(
                                  '${inst.imagePaths.length + (hasBanner ? 1 : 0)} img • ${inst.fileIds.length} doc',
                                  style: const TextStyle(fontSize: 10),
                                ),
                                const Spacer(),
                                InkWell(
                                  onTap: () =>
                                      _openInstrumentEditor(existing: inst),
                                  child:
                                      const Icon(LucideIcons.pencil, size: 14),
                                ),
                                const SizedBox(width: 8),
                                InkWell(
                                  onTap: () => state.deleteInstrument(inst.id),
                                  child: const Icon(LucideIcons.trash2,
                                      size: 14, color: Colors.redAccent),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          )
        else
          ...filtered.map((inst) {
            final hasBanner = inst.bannerImagePath != null &&
                File(inst.bannerImagePath!).existsSync();
            final docCount =
                state.files.where((f) => f.instrumentId == inst.id).length;
            return Card(
              color: theme.colorScheme.card,
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: hasBanner
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.file(
                          File(inst.bannerImagePath!),
                          width: 42,
                          height: 42,
                          fit: BoxFit.cover,
                        ),
                      )
                    : Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: AppTheme.primaryIndigo.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(LucideIcons.gauge,
                            size: 18, color: AppTheme.primaryIndigo),
                      ),
                title: Text(inst.name),
                subtitle: Text(
                  '${inst.fields['ADRESS'] ?? ''} • $docCount doc(s) • ${inst.description}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(LucideIcons.pencil, size: 16),
                      onPressed: () => _openInstrumentEditor(existing: inst),
                    ),
                    IconButton(
                      icon: const Icon(LucideIcons.trash2,
                          size: 16, color: Colors.redAccent),
                      onPressed: () => state.deleteInstrument(inst.id),
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
      ),
    );
  }

  Widget _buildCatalogsSubTab(BuildContext context) {
    final state = widget.appState;
    final s = state.strings;
    final theme = ShadTheme.of(context);
    final q = _catSearch.trim().toLowerCase();

    final filtered = state.catalogs.where((cat) {
      if (q.isEmpty) return true;
      return '${cat.name} ${cat.description}'.toLowerCase().contains(q);
    }).toList();

    int countOf(String catId) =>
        state.instruments.where((i) => i.catalogId == catId).length;

    switch (_catSort) {
      case 'za':
        filtered.sort(
            (a, b) => b.name.toLowerCase().compareTo(a.name.toLowerCase()));
        break;
      case 'count':
        filtered.sort((a, b) => countOf(b.id).compareTo(countOf(a.id)));
        break;
      default:
        filtered.sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    }

    return ResponsiveCenter(
      maxWidth: 1440,
      child: ListView(
        padding: Responsive.pagePadding(context),
        children: [
        ShadInput(
          controller: _catSearchCtrl,
          placeholder: Text(s.isFr
              ? 'Rechercher un catalogue...'
              : 'Search catalogs by name or description...'),
          leading: const Padding(
            padding: EdgeInsets.only(right: 6),
            child: Icon(LucideIcons.search, size: 15),
          ),
          trailing: _catSearch.isNotEmpty
              ? GestureDetector(
                  onTap: () {
                    _catSearchCtrl.clear();
                    setState(() => _catSearch = '');
                  },
                  child: const Icon(LucideIcons.x, size: 15),
                )
              : null,
          onChanged: (v) => setState(() => _catSearch = v),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            DropdownButton<String>(
              value: _catSort,
              underline: const SizedBox.shrink(),
              dropdownColor: theme.colorScheme.card,
              style: theme.textTheme.small.copyWith(fontSize: 12),
              items: [
                DropdownMenuItem(value: 'az', child: Text(s.t('sort_name_az'))),
                DropdownMenuItem(value: 'za', child: Text(s.t('sort_name_za'))),
                const DropdownMenuItem(
                    value: 'count', child: Text('Most Instruments')),
              ],
              onChanged: (v) => setState(() => _catSort = v ?? 'az'),
            ),
            const Spacer(),
            ShadIconButton.ghost(
              icon: Icon(
                _catalogsGrid ? LucideIcons.list : LucideIcons.layoutGrid,
                size: 16,
              ),
              onPressed: () => setState(() => _catalogsGrid = !_catalogsGrid),
            ),
            const SizedBox(width: 4),
            ShadButton.outline(
              size: ShadButtonSize.sm,
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => BulkImportScreen(
                    appState: widget.appState,
                    kind: BulkImportKind.catalogs,
                  ),
                ),
              ),
              leading: const Icon(LucideIcons.fileSpreadsheet, size: 14),
              child: const Text('Bulk'),
            ),
            const SizedBox(width: 4),
            ShadButton(
              size: ShadButtonSize.sm,
              onPressed: () => _showCatalogDialog(),
              child: Text('+ ${s.t('create')}'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (filtered.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Center(
              child: Text(
                s.isFr ? 'Aucun catalogue trouvé.' : 'No matching catalogs.',
                style: theme.textTheme.muted,
              ),
            ),
          )
        else if (_catalogsGrid)
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: Responsive.catalogGrid(context, cardHeight: 118),
            itemCount: filtered.length,
            itemBuilder: (_, idx) {
              final cat = filtered[idx];
              return Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.card,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: theme.colorScheme.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(LucideIcons.folder,
                            size: 16, color: AppTheme.primaryIndigo),
                        const SizedBox(width: 6),
                        ShadBadge.secondary(child: Text('${countOf(cat.id)}')),
                        const Spacer(),
                        InkWell(
                          onTap: () => _showCatalogDialog(existing: cat),
                          child: const Icon(LucideIcons.pencil, size: 14),
                        ),
                        const SizedBox(width: 8),
                        InkWell(
                          onTap: () => state.deleteCatalog(cat.id),
                          child: const Icon(LucideIcons.trash2,
                              size: 14, color: Colors.redAccent),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      cat.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Expanded(
                      child: Text(
                        cat.description,
                        style: theme.textTheme.muted.copyWith(fontSize: 11),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              );
            },
          )
        else
          ...filtered.map(
            (cat) => Card(
              color: theme.colorScheme.card,
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading:
                    cat.imagePath != null && File(cat.imagePath!).existsSync()
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.file(
                              File(cat.imagePath!),
                              width: 40,
                              height: 40,
                              fit: BoxFit.cover,
                            ),
                          )
                        : const Icon(LucideIcons.folder,
                            color: AppTheme.primaryIndigo),
                title: Text('${cat.name} (${countOf(cat.id)})'),
                subtitle: cat.description.isNotEmpty
                    ? Text(cat.description,
                        maxLines: 1, overflow: TextOverflow.ellipsis)
                    : null,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(LucideIcons.pencil, size: 16),
                      onPressed: () => _showCatalogDialog(existing: cat),
                    ),
                    IconButton(
                      icon: const Icon(LucideIcons.trash2,
                          size: 16, color: Colors.redAccent),
                      onPressed: () => state.deleteCatalog(cat.id),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
      ),
    );
  }

  void _showCatalogDialog({Catalog? existing}) {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    String? imagePath = existing?.imagePath;
    final s = widget.appState.strings;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'New Catalog' : 'Edit Catalog'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ShadInput(
                  controller: nameCtrl,
                  placeholder: const Text('Catalog Name')),
              const SizedBox(height: 10),
              ShadInput(
                controller: descCtrl,
                placeholder: const Text('Description'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  ShadButton.outline(
                    size: ShadButtonSize.sm,
                    leading: const Padding(
                      padding: EdgeInsets.only(right: 6),
                      child: Icon(LucideIcons.imagePlus, size: 14),
                    ),
                    onPressed: () async {
                      final picked = await _imagePicker.pickImage(
                          source: ImageSource.gallery);
                      if (picked == null) return;
                      final saved = await widget.appState.storageService
                          .saveManagedImage(File(picked.path));
                      setDialogState(() => imagePath = saved.path);
                    },
                    child: const Text('Cover Image'),
                  ),
                  const SizedBox(width: 8),
                  if (imagePath != null && File(imagePath!).existsSync())
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.file(File(imagePath!),
                          width: 36, height: 36, fit: BoxFit.cover),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(s.t('cancel')),
            ),
            ShadButton(
              size: ShadButtonSize.sm,
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                final now = DateTime.now().millisecondsSinceEpoch;
                final cat = existing?.copyWith(
                      name: nameCtrl.text.trim(),
                      description: descCtrl.text.trim(),
                      imagePath: imagePath,
                    ) ??
                    Catalog(
                      id: _uuid.v4(),
                      name: nameCtrl.text.trim(),
                      description: descCtrl.text.trim(),
                      imagePath: imagePath,
                      createdAt: now,
                      updatedAt: now,
                    );
                await widget.appState.saveCatalog(cat);
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: Text(s.t('save')),
            ),
          ],
        ),
      ),
    );
  }

  /// Full-featured Instrument Editor Sheet:
  /// - Name, Catalog, Description
  /// - Main Banner Image + Additional Carousel Images
  /// - Upload & manage Documents (auto-indexed for RAG)
  /// - Dynamic Key-Value Specifications editor
  void _openInstrumentEditor({Instrument? existing}) {
    final state = widget.appState;
    final instId = existing?.id ?? _uuid.v4();
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    var selectedCatId = existing?.catalogId ??
        (state.catalogs.isNotEmpty ? state.catalogs.first.id : '');

    String? bannerPath = existing?.bannerImagePath;
    final galleryPaths = List<String>.from(existing?.imagePaths ?? []);
    final pendingDocs = <({File file, String name})>[];
    final existingDocs = existing == null
        ? <StoredFile>[]
        : state.files.where((f) => f.instrumentId == existing.id).toList();

    // Dynamic spec pairs
    final specEntries = <({
      TextEditingController key,
      TextEditingController val,
    })>[];
    if (existing != null && existing.fields.isNotEmpty) {
      for (final e in existing.fields.entries) {
        specEntries.add((
          key: TextEditingController(text: e.key),
          val: TextEditingController(text: e.value),
        ));
      }
    } else {
      for (final k in ['TAG', 'ADRESS', 'CARTE', 'DEVICE', 'REPERE']) {
        specEntries.add((
          key: TextEditingController(text: k),
          val: TextEditingController(),
        ));
      }
    }

    final theme = ShadTheme.of(context);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: theme.colorScheme.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => DraggableScrollableSheet(
          initialChildSize: 0.88,
          minChildSize: 0.5,
          maxChildSize: 0.95,
          expand: false,
          builder: (_, scrollCtrl) => Padding(
            padding: EdgeInsets.fromLTRB(
              18,
              16,
              18,
              MediaQuery.of(ctx).viewInsets.bottom + 16,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      existing == null ? 'New Instrument' : 'Edit Instrument',
                      style: theme.textTheme.h4
                          .copyWith(fontWeight: FontWeight.bold),
                    ),
                    const Spacer(),
                    ShadButton(
                      size: ShadButtonSize.sm,
                      onPressed: () async {
                        if (nameCtrl.text.trim().isEmpty) return;
                        final fields = <String, String>{};
                        for (final pair in specEntries) {
                          final k = pair.key.text.trim();
                          final v = pair.val.text.trim();
                          if (k.isNotEmpty && v.isNotEmpty) {
                            fields[k] = v;
                          }
                        }

                        final now = DateTime.now().millisecondsSinceEpoch;
                        final inst = existing?.copyWith(
                              name: nameCtrl.text.trim(),
                              description: descCtrl.text.trim(),
                              catalogId: selectedCatId,
                              bannerImagePath: bannerPath,
                              imagePaths: galleryPaths,
                              fields: fields,
                            ) ??
                            Instrument(
                              id: instId,
                              name: nameCtrl.text.trim(),
                              description: descCtrl.text.trim(),
                              catalogId: selectedCatId,
                              bannerImagePath: bannerPath,
                              imagePaths: galleryPaths,
                              fields: fields,
                              createdAt: now,
                              updatedAt: now,
                            );

                        await state.saveInstrument(inst, autoIndex: true);

                        for (final doc in pendingDocs) {
                          await state.attachFileToInstrument(
                            sourceFile: doc.file,
                            originalName: doc.name,
                            instrumentId: inst.id,
                            autoIndex: true,
                          );
                        }

                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      child: Text(state.strings.t('save')),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: ListView(
                    controller: scrollCtrl,
                    children: [
                      ShadInput(
                        controller: nameCtrl,
                        placeholder: const Text('Instrument Name / TAG'),
                      ),
                      const SizedBox(height: 10),
                      if (state.catalogs.isNotEmpty)
                        DropdownButtonFormField<String>(
                          initialValue:
                              state.catalogs.any((c) => c.id == selectedCatId)
                                  ? selectedCatId
                                  : state.catalogs.first.id,
                          dropdownColor: theme.colorScheme.card,
                          items: state.catalogs
                              .map((c) => DropdownMenuItem(
                                  value: c.id, child: Text(c.name)))
                              .toList(),
                          onChanged: (v) => setSheetState(
                              () => selectedCatId = v ?? selectedCatId),
                          decoration:
                              const InputDecoration(labelText: 'Catalog'),
                        ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: descCtrl,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Description',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // MAIN BANNER IMAGE + GALLERY CAROUSEL IMAGES
                      Text(
                        'Images (Main Banner + Carousel)',
                        style: theme.textTheme.large
                            .copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          ShadButton.outline(
                            size: ShadButtonSize.sm,
                            leading: const Padding(
                              padding: EdgeInsets.only(right: 6),
                              child: Icon(LucideIcons.image, size: 14),
                            ),
                            onPressed: () async {
                              final picked = await _imagePicker.pickImage(
                                  source: ImageSource.gallery);
                              if (picked == null) return;
                              final saved = await state.storageService
                                  .saveManagedImage(File(picked.path));
                              setSheetState(() => bannerPath = saved.path);
                            },
                            child: const Text('Main Image'),
                          ),
                          const SizedBox(width: 8),
                          ShadButton.secondary(
                            size: ShadButtonSize.sm,
                            leading: const Padding(
                              padding: EdgeInsets.only(right: 6),
                              child: Icon(LucideIcons.images, size: 14),
                            ),
                            onPressed: () async {
                              final pickedList =
                                  await _imagePicker.pickMultiImage();
                              for (final p in pickedList) {
                                final saved = await state.storageService
                                    .saveManagedImage(File(p.path));
                                galleryPaths.add(saved.path);
                              }
                              setSheetState(() {});
                            },
                            child: const Text('+ Carousel Images'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (bannerPath != null || galleryPaths.isNotEmpty)
                        SizedBox(
                          height: 84,
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            children: [
                              if (bannerPath != null &&
                                  File(bannerPath!).existsSync())
                                _EditableImageThumb(
                                  path: bannerPath!,
                                  badge: 'Main',
                                  onRemove: () =>
                                      setSheetState(() => bannerPath = null),
                                ),
                              ...galleryPaths.asMap().entries.map((entry) {
                                if (!File(entry.value).existsSync()) {
                                  return const SizedBox.shrink();
                                }
                                return _EditableImageThumb(
                                  path: entry.value,
                                  onRemove: () => setSheetState(
                                      () => galleryPaths.removeAt(entry.key)),
                                );
                              }),
                            ],
                          ),
                        ),
                      const SizedBox(height: 16),

                      // ATTACHED DOCUMENTS (RAG)
                      Row(
                        children: [
                          Text(
                            'Documents (PDF, DOCX, TXT, MD, CSV)',
                            style: theme.textTheme.large
                                .copyWith(fontWeight: FontWeight.w600),
                          ),
                          const Spacer(),
                          ShadButton.outline(
                            size: ShadButtonSize.sm,
                            leading: const Padding(
                              padding: EdgeInsets.only(right: 4),
                              child: Icon(LucideIcons.upload, size: 13),
                            ),
                            onPressed: () async {
                              final file = await FilePicker.pickFile(
                                type: FileType.custom,
                                allowedExtensions: [
                                  'pdf',
                                  'docx',
                                  'txt',
                                  'md',
                                  'csv',
                                  'json',
                                ],
                              );
                              if (file == null || file.path == null) return;
                              setSheetState(() {
                                pendingDocs.add((
                                  file: File(file.path!),
                                  name: file.name,
                                ));
                              });
                            },
                            child: const Text('+ Doc'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ...existingDocs.map(
                        (f) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(LucideIcons.fileText,
                              size: 16, color: AppTheme.accentEmerald),
                          title: Text(f.name,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(
                              '${StorageStats.formatBytes(f.size)} • ${f.chunkCount} chunks'),
                          trailing: IconButton(
                            icon: const Icon(LucideIcons.trash2,
                                size: 15, color: Colors.redAccent),
                            onPressed: () async {
                              await state.deleteStoredFile(f);
                              setSheetState(() => existingDocs.remove(f));
                            },
                          ),
                        ),
                      ),
                      ...pendingDocs.asMap().entries.map(
                        (entry) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(LucideIcons.filePlus,
                              size: 16, color: AppTheme.accentCyan),
                          title: Text(entry.value.name,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: const Text('Will be indexed on Save'),
                          trailing: IconButton(
                            icon: const Icon(LucideIcons.x, size: 15),
                            onPressed: () => setSheetState(
                                () => pendingDocs.removeAt(entry.key)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // DYNAMIC SPECIFICATIONS KEY-VALUE EDITOR
                      Row(
                        children: [
                          Text(
                            'Specifications (TAG, PLC, Specs)',
                            style: theme.textTheme.large
                                .copyWith(fontWeight: FontWeight.w600),
                          ),
                          const Spacer(),
                          ShadButton.secondary(
                            size: ShadButtonSize.sm,
                            onPressed: () => setSheetState(() {
                              specEntries.add((
                                key: TextEditingController(),
                                val: TextEditingController(),
                              ));
                            }),
                            child: const Text('+ Field'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ...specEntries.asMap().entries.map((entry) {
                        final i = entry.key;
                        final pair = entry.value;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 2,
                                child: ShadInput(
                                  controller: pair.key,
                                  placeholder: const Text('Key'),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                flex: 3,
                                child: ShadInput(
                                  controller: pair.val,
                                  placeholder: const Text('Value'),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(LucideIcons.x, size: 15),
                                onPressed: () =>
                                    setSheetState(() => specEntries.removeAt(i)),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ==================== TAB 2: AI MODELS & PROVIDERS ====================

  Widget _buildModelsTab(BuildContext context) {
    final state = widget.appState;
    final s = state.strings;
    final theme = ShadTheme.of(context);
    final inf = state.inferenceSettings;
    final isLocal = inf.activeProvider == ProviderType.localLlama;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Provider Switcher
        Row(
          children: [
            Expanded(
              child: isLocal
                  ? ShadButton(
                      onPressed: () => state.updateInferenceSettings(
                        inf.copyWith(activeProvider: ProviderType.localLlama),
                      ),
                      child: const Text('Local (LlamaDart)'),
                    )
                  : ShadButton.outline(
                      onPressed: () => state.updateInferenceSettings(
                        inf.copyWith(activeProvider: ProviderType.localLlama),
                      ),
                      child: const Text('Local (LlamaDart)'),
                    ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: !isLocal
                  ? ShadButton(
                      onPressed: () => state.updateInferenceSettings(
                        inf.copyWith(
                            activeProvider: ProviderType.openAiCompatible),
                      ),
                      child: const Text('External OpenAI API'),
                    )
                  : ShadButton.outline(
                      onPressed: () => state.updateInferenceSettings(
                        inf.copyWith(
                            activeProvider: ProviderType.openAiCompatible),
                      ),
                      child: const Text('External OpenAI API'),
                    ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        if (isLocal) ...[
          // Actions: Hugging Face Explorer + Pick Local GGUF
          Row(
            children: [
              Expanded(
                child: ShadButton(
                  leading: const Padding(
                    padding: EdgeInsets.only(right: 6),
                    child: Icon(LucideIcons.globe, size: 15),
                  ),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => HfExplorerScreen(appState: state),
                      ),
                    );
                  },
                  child: const Text('Hugging Face GGUF'),
                ),
              ),
              const SizedBox(width: 8),
              ShadButton.outline(
                onPressed: _pickLocalModelWithRole,
                child: const Text('+ Local File'),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Active Model Slots Summary (Chat/VL, Embedding, TTS, STT, Decision)
          ShadCard(
            title: const Text('Active Model Roles'),
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Column(
                children: [
                  _RoleSlotRow(
                    role: 'LLM Text + Image (VL)',
                    modelName: _modelNameById(inf.activeVisionModelId) ??
                        'Default: LiquidAI LFM3-VL-2B (Not downloaded)',
                  ),
                  _RoleSlotRow(
                    role: 'LLM Text Only',
                    modelName: _modelNameById(inf.activeTextModelId) ??
                        'None selected',
                  ),
                  _RoleSlotRow(
                    role: 'RAG Embedding',
                    modelName: _modelNameById(inf.activeEmbeddingModelId) ??
                        'Built-in Offline Hybrid Vector (Qwen3 optional)',
                  ),
                  _RoleSlotRow(
                    role: 'TTS (Voice Out)',
                    modelName: _modelNameById(inf.activeTtsModelId) ??
                        'System On-Device TTS',
                  ),
                  _RoleSlotRow(
                    role: 'STT (Voice In)',
                    modelName: _modelNameById(inf.activeSttModelId) ??
                        'System On-Device STT',
                  ),
                  _RoleSlotRow(
                    role: 'Decision / Router',
                    modelName: _modelNameById(inf.activeDecisionModelId) ??
                        'Auto Industrial Router',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          Text(
            '${s.t('local_models')} (${state.installedModels.length})',
            style: theme.textTheme.large.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          if (state.installedModels.isEmpty)
            ShadCard(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Column(
                  children: [
                    Text(
                      'No local GGUF models downloaded yet.\nTap "Hugging Face GGUF" above to download LiquidAI LFM3-VL-2B (Q4_K_M + mmproj FP16) or pick an existing local .gguf file.',
                      style: theme.textTheme.muted,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    ShadButton.secondary(
                      size: ShadButtonSize.sm,
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => HfExplorerScreen(
                              appState: state,
                              initialRepoId: 'LiquidAI/LFM3-VL-2B-GGUF',
                            ),
                          ),
                        );
                      },
                      child: const Text('Get LiquidAI LFM3-VL-2B'),
                    ),
                  ],
                ),
              ),
            )
          else
            ...state.installedModels.map((m) {
              final isActive = inf.activeChatModelId == m.id ||
                  inf.activeEmbeddingModelId == m.id ||
                  inf.activeTtsModelId == m.id ||
                  inf.activeSttModelId == m.id ||
                  inf.activeDecisionModelId == m.id;
              return Card(
                color: theme.colorScheme.card,
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  title: Text(m.name,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${m.role.label} • ${m.quantization} • ${StorageStats.formatBytes(m.sizeBytes)}${m.supportsVision ? ' • Vision' : ''}',
                        style: const TextStyle(fontSize: 11),
                      ),
                      const SizedBox(height: 4),
                      GestureDetector(
                        onTap: () => _changeModelRoleDialog(m),
                        child: Text(
                          'Change role ▾',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppTheme.accentCyan,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isActive)
                        const ShadBadge(child: Text('Active'))
                      else
                        ShadButton.secondary(
                          size: ShadButtonSize.sm,
                          onPressed: () => state.activateLocalModel(m),
                          child: const Text('Load'),
                        ),
                      IconButton(
                        icon: const Icon(LucideIcons.trash2,
                            size: 16, color: Colors.redAccent),
                        onPressed: () => state.deleteInstalledModel(m),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ] else ...[
          // External OpenAI-Compatible Provider Config
          ShadCard(
            title: Text(s.t('external_providers')),
            description: const Text(
              'Connect Ollama, LM Studio, OpenAI, Groq, OpenRouter, or any /v1 OpenAI-compatible server.',
            ),
            child: Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ShadInput(
                    controller: _extUrlCtrl,
                    placeholder: const Text(
                        'Base URL (e.g. http://10.0.2.2:11434/v1)'),
                  ),
                  const SizedBox(height: 10),
                  ShadInput(
                    controller: _extKeyCtrl,
                    obscureText: true,
                    placeholder:
                        const Text('API Key (optional for local Ollama)'),
                  ),
                  const SizedBox(height: 10),
                  ShadInput(
                    controller: _extChatModelCtrl,
                    placeholder: const Text('Chat Model ID (e.g. qwen2.5:3b)'),
                  ),
                  const SizedBox(height: 10),
                  ShadInput(
                    controller: _extEmbedModelCtrl,
                    placeholder: const Text(
                        'Embedding Model ID (e.g. qwen3-embedding:0.6b)'),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: ShadButton.outline(
                          onPressed: _discovering
                              ? null
                              : () async {
                                  setState(() => _discovering = true);
                                  try {
                                    final cfg = ExternalProviderConfig(
                                      baseUrl: _extUrlCtrl.text.trim(),
                                      apiKey: _extKeyCtrl.text.trim(),
                                    );
                                    final models = await state.llmService
                                        .fetchExternalModels(cfg);
                                    if (mounted) {
                                      setState(
                                          () => _discoveredModels = models);
                                    }
                                  } catch (e) {
                                    if (mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                            content:
                                                Text('Discovery failed: $e')),
                                      );
                                    }
                                  } finally {
                                    if (mounted) {
                                      setState(() => _discovering = false);
                                    }
                                  }
                                },
                          child: Text(
                              _discovering ? 'Checking...' : 'Discover /models'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ShadButton(
                          onPressed: () async {
                            await state.updateInferenceSettings(
                              inf.copyWith(
                                activeProvider: ProviderType.openAiCompatible,
                                externalProvider: ExternalProviderConfig(
                                  baseUrl: _extUrlCtrl.text.trim(),
                                  apiKey: _extKeyCtrl.text.trim(),
                                  chatModel: _extChatModelCtrl.text.trim(),
                                  embeddingModel:
                                      _extEmbedModelCtrl.text.trim(),
                                ),
                              ),
                            );
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text(
                                        'External provider settings saved!')),
                              );
                            }
                          },
                          child: Text(s.t('save')),
                        ),
                      ),
                    ],
                  ),
                  if (_discoveredModels.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _discoveredModels.take(12).map((m) {
                        return ActionChip(
                          label: Text(m, style: const TextStyle(fontSize: 11)),
                          onPressed: () =>
                              setState(() => _extChatModelCtrl.text = m),
                        );
                      }).toList(),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  String? _modelNameById(String? id) {
    if (id == null) return null;
    return widget.appState.installedModels
        .where((m) => m.id == id)
        .firstOrNull
        ?.name;
  }

  Future<void> _changeModelRoleDialog(InstalledModel model) async {
    var picked = model.role;
    final res = await showDialog<ModelRole>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Assign Model Role'),
          content: DropdownButton<ModelRole>(
            value: picked,
            isExpanded: true,
            items: ModelRole.values
                .map((r) => DropdownMenuItem(value: r, child: Text(r.label)))
                .toList(),
            onChanged: (v) => setD(() => picked = v ?? picked),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ShadButton(
              size: ShadButtonSize.sm,
              onPressed: () => Navigator.pop(ctx, picked),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (res != null && res != model.role) {
      await widget.appState.updateInstalledModelRole(model, res);
    }
  }

  Future<void> _pickLocalModelWithRole() async {
    var selectedRole = ModelRole.vision;
    final role = await showDialog<ModelRole>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Select Model Role'),
          content: DropdownButton<ModelRole>(
            value: selectedRole,
            isExpanded: true,
            items: ModelRole.values
                .map((r) => DropdownMenuItem(value: r, child: Text(r.label)))
                .toList(),
            onChanged: (v) => setD(() => selectedRole = v ?? selectedRole),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ShadButton(
              size: ShadButtonSize.sm,
              onPressed: () => Navigator.pop(ctx, selectedRole),
              child: const Text('Pick GGUF File'),
            ),
          ],
        ),
      ),
    );
    if (role == null) return;
    final file = await FilePicker.pickFile(type: FileType.any);
    if (file == null || file.path == null) return;
    await widget.appState.registerLocalModelFile(
      filePath: file.path!,
      role: role,
    );
  }

  // ==================== TAB 3: BACKUP & DATA ====================

  Widget _buildBackupTab(BuildContext context) {
    final state = widget.appState;
    final s = state.strings;
    final stats = state.storageStats;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ShadCard(
          title: const Text('Portable .dokotrak Bundle'),
          description: const Text(
            'Export all catalogs, instruments, conversations, uploaded documents, and images into a single .dokotrak file.',
          ),
          child: Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Column(
              children: [
                ShadButton(
                  width: double.infinity,
                  leading: const Padding(
                    padding: EdgeInsets.only(right: 8),
                    child: Icon(LucideIcons.download, size: 16),
                  ),
                  onPressed: () async {
                    final opts = await showBackupExportOptionsDialog(context);
                    if (opts == null) return;
                    final file = await state.exportBackup(
                      includeMedia: opts.includeMedia,
                      targetMediaPathHint: opts.targetMediaPathHint,
                      targetModelsPathHint: opts.targetModelsPathHint,
                    );
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Exported: ${file.path}')),
                      );
                    }
                  },
                  child: Text(s.t('quick_backup')),
                ),
                const SizedBox(height: 10),
                ShadButton.outline(
                  width: double.infinity,
                  leading: const Padding(
                    padding: EdgeInsets.only(right: 8),
                    child: Icon(LucideIcons.upload, size: 16),
                  ),
                  onPressed: () async {
                    final file = await FilePicker.pickFile(type: FileType.any);
                    if (file == null || file.path == null) return;
                    final bundle = File(file.path!);
                    final manifest = await state.storageService
                        .inspectBackupManifest(bundle);
                    if (!context.mounted) return;
                    final opts = await showBackupImportOptionsDialog(
                      context,
                      currentMediaPath: state.storageService.mediaRootDir.path,
                      currentModelsPath: state.storageService.modelsDir.path,
                      manifest: manifest,
                    );
                    if (opts == null) return;
                    await state.restoreBackup(
                      bundle,
                      overrideMediaRootPath: opts.overrideMediaRootPath,
                      overrideModelsRootPath: opts.overrideModelsRootPath,
                    );
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Backup restored & all media/model paths refactored!',
                          ),
                        ),
                      );
                    }
                  },
                  child: Text(s.t('quick_restore')),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        ShadCard(
          title: Text(s.t('storage_used')),
          child: Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Column(
              children: [
                _StorageRow(
                    'Documents', StorageStats.formatBytes(stats.filesBytes)),
                _StorageRow(
                    'Images', StorageStats.formatBytes(stats.imagesBytes)),
                _StorageRow('Local Models',
                    StorageStats.formatBytes(stats.modelsBytes)),
                const Divider(),
                _StorageRow(
                    'Total', StorageStats.formatBytes(stats.totalBytes),
                    bold: true),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ==================== TAB 4: PREFERENCES ====================

  Widget _buildPrefsTab(BuildContext context) {
    final state = widget.appState;
    final s = state.strings;
    final inf = state.inferenceSettings;
    final theme = ShadTheme.of(context);

    final lic = state.licenseService.current;
    final expLabel = lic.isUnlimited
        ? (s.isFr ? 'Illimitée (Perpétuelle)' : 'Unlimited (Perpetual)')
        : (lic.expiresAtUtc != null
            ? '${lic.expiresAtUtc!.toIso8601String().split('T').first} (${lic.daysRemaining ?? 0}d left)'
            : 'N/A');

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // License Key Details & Update Card
        ShadCard(
          title: Row(
            children: [
              const Icon(LucideIcons.keyRound,
                  size: 16, color: AppTheme.accentCyan),
              const SizedBox(width: 8),
              Text(s.isFr ? 'Licence DokoTrak' : 'DokoTrak License'),
              const Spacer(),
              ShadBadge(
                child: Text(lic.isValid ? 'Active' : lic.status.name),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _StorageRow('Key', lic.maskedKey),
                _StorageRow('Serial', lic.serialHex),
                _StorageRow('Validity', expLabel, bold: true),
                const SizedBox(height: 10),
                ShadButton.outline(
                  width: double.infinity,
                  size: ShadButtonSize.sm,
                  leading: const Padding(
                    padding: EdgeInsets.only(right: 6),
                    child: Icon(LucideIcons.refreshCw, size: 14),
                  ),
                  onPressed: _showUpdateLicenseDialog,
                  child: Text(
                    s.isFr ? 'Mettre à jour la clé' : 'Update License Key',
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        ShadCard(
          title: Text('${s.t('theme')} & ${s.t('language')}'),
          child: Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Column(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(s.t('dark_mode')),
                  value: state.themeMode == ThemeMode.dark,
                  onChanged: (_) => state.toggleTheme(),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(s.t('language')),
                  trailing: ShadButton.outline(
                    size: ShadButtonSize.sm,
                    onPressed: state.toggleLanguage,
                    child: Text(state.language == 'fr'
                        ? 'Français (FR)'
                        : 'English (EN)'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Storage Locations (Data, Media, Models) — OS-agnostic & customisable
        ShadCard(
          title: Text(
            s.isFr
                ? 'Emplacements de stockage (Modèles, Médias & Données)'
                : 'Storage Locations (Models, Media & Data)',
          ),
          description: Text(
            StoragePathResolver.envRootPath != null
                ? 'Env ${StoragePathResolver.envRootVar} = ${StoragePathResolver.envRootPath}'
                : 'Customize where GGUF models, media (images & docs), and workspace data are stored. Paths are tokenized on .dokotrak export.',
          ),
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Column(
              children: [
                _buildStorageLocationRow(
                  label: 'AI Models Folder (GGUF & mmproj)',
                  currentPath: state.storageService.modelsDir.path,
                  isCustom: state.storagePaths.modelsRootPath.isNotEmpty,
                  onPick: () async {
                    final dir = await FilePicker.getDirectoryPath(
                      dialogTitle: 'Select AI Models Folder',
                    );
                    if (dir != null) {
                      await state.updateStoragePaths(
                        state.storagePaths.copyWith(modelsRootPath: dir),
                      );
                    }
                  },
                  onReset: () => state.updateStoragePaths(
                    state.storagePaths.copyWith(modelsRootPath: ''),
                  ),
                ),
                const SizedBox(height: 10),
                _buildStorageLocationRow(
                  label: 'Media Storage Folder (Images & Documents)',
                  currentPath: state.storageService.mediaRootDir.path,
                  isCustom: state.storagePaths.mediaRootPath.isNotEmpty,
                  onPick: () async {
                    final dir = await FilePicker.getDirectoryPath(
                      dialogTitle: 'Select Media Folder',
                    );
                    if (dir != null) {
                      await state.updateStoragePaths(
                        state.storagePaths.copyWith(mediaRootPath: dir),
                      );
                    }
                  },
                  onReset: () => state.updateStoragePaths(
                    state.storagePaths.copyWith(mediaRootPath: ''),
                  ),
                ),
                const SizedBox(height: 10),
                _buildStorageLocationRow(
                  label: 'Workspace Data Root Folder',
                  currentPath: state.storageService.rootDir.path,
                  isCustom: state.storagePaths.dataRootPath.isNotEmpty,
                  onPick: () async {
                    final dir = await FilePicker.getDirectoryPath(
                      dialogTitle: 'Select Data Root Folder',
                    );
                    if (dir != null) {
                      await state.updateStoragePaths(
                        state.storagePaths.copyWith(dataRootPath: dir),
                      );
                    }
                  },
                  onReset: () => state.updateStoragePaths(
                    state.storagePaths.copyWith(dataRootPath: ''),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        ShadCard(
          title: Text(s.t('inference_params')),
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 6 Dedicated Default Model Selectors
                Text(
                  s.isFr ? 'Modèles par défaut par rôle' : 'Default Models by Role',
                  style: theme.textTheme.small
                      .copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                _buildRoleDropdown(
                  label: 'Vector Embedding Model',
                  value: inf.activeEmbeddingModelId,
                  models: state.installedModels
                      .where((m) => m.role == ModelRole.embedding)
                      .toList(),
                  fallbackLabel: 'Built-in Hybrid Vector (Offline)',
                  onChanged: (id) => state.updateInferenceSettings(
                    id == null
                        ? inf.copyWith(clearEmbeddingModel: true)
                        : inf.copyWith(activeEmbeddingModelId: id),
                  ),
                ),
                _buildRoleDropdown(
                  label: 'LLM Text Model (Text Only)',
                  value: inf.activeTextModelId,
                  models: state.installedModels
                      .where((m) => m.role == ModelRole.text)
                      .toList(),
                  fallbackLabel: 'None selected',
                  onChanged: (id) async {
                    await state.updateInferenceSettings(
                      id == null
                          ? inf.copyWith(clearTextModel: true)
                          : inf.copyWith(
                              activeTextModelId: id,
                              activeChatModelId: id,
                            ),
                    );
                    if (id != null) {
                      final m = state.installedModels
                          .where((x) => x.id == id)
                          .firstOrNull;
                      if (m != null) await state.activateLocalModel(m);
                    }
                  },
                ),
                _buildRoleDropdown(
                  label: 'LLM Text + Image Model (Vision VL)',
                  value: inf.activeVisionModelId,
                  models: state.installedModels
                      .where((m) => m.role == ModelRole.vision || m.supportsVision)
                      .toList(),
                  fallbackLabel: 'None selected',
                  onChanged: (id) async {
                    await state.updateInferenceSettings(
                      id == null
                          ? inf.copyWith(clearVisionModel: true)
                          : inf.copyWith(
                              activeVisionModelId: id,
                              activeChatModelId: id,
                            ),
                    );
                    if (id != null) {
                      final m = state.installedModels
                          .where((x) => x.id == id)
                          .firstOrNull;
                      if (m != null) await state.activateLocalModel(m);
                    }
                  },
                ),
                _buildRoleDropdown(
                  label: 'STT (Speech-to-Text)',
                  value: inf.activeSttModelId,
                  models: state.installedModels
                      .where((m) => m.role == ModelRole.stt)
                      .toList(),
                  fallbackLabel: 'System On-Device STT',
                  onChanged: (id) => state.updateInferenceSettings(
                    id == null
                        ? inf.copyWith(clearSttModel: true)
                        : inf.copyWith(activeSttModelId: id),
                  ),
                ),
                _buildRoleDropdown(
                  label: 'TTS (Text-to-Speech)',
                  value: inf.activeTtsModelId,
                  models: state.installedModels
                      .where((m) => m.role == ModelRole.tts)
                      .toList(),
                  fallbackLabel: 'System On-Device TTS',
                  onChanged: (id) => state.updateInferenceSettings(
                    id == null
                        ? inf.copyWith(clearTtsModel: true)
                        : inf.copyWith(activeTtsModelId: id),
                  ),
                ),
                _buildRoleDropdown(
                  label: 'Decision / Routing Model (e.g. d1-omni-600M / Laya)',
                  value: inf.activeDecisionModelId,
                  models: [
                    ...state.installedModels
                        .where((m) => m.role == ModelRole.decision),
                    ...state.installedModels
                        .where((m) => m.role != ModelRole.decision),
                  ],
                  fallbackLabel: 'Auto Industrial Router (Built-in)',
                  onChanged: (id) => state.updateInferenceSettings(
                    id == null
                        ? inf.copyWith(clearDecisionModel: true)
                        : inf.copyWith(activeDecisionModelId: id),
                  ),
                ),
                const Divider(height: 24),

                // Unbounded Editable Context Window + Presets
                Text(
                  'Context Window (tokens — no 8K limit)',
                  style: theme.textTheme.small
                      .copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: ShadInput(
                        controller: _contextSizeCtrl,
                        keyboardType: TextInputType.number,
                        placeholder: const Text('e.g. 8192, 32768, 131072'),
                        onSubmitted: (val) {
                          final parsed = int.tryParse(val.trim());
                          if (parsed != null && parsed >= 512) {
                            state.updateInferenceSettings(
                              inf.copyWith(contextSize: parsed),
                            );
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    ShadButton.secondary(
                      size: ShadButtonSize.sm,
                      onPressed: () {
                        final parsed = int.tryParse(_contextSizeCtrl.text.trim());
                        if (parsed != null && parsed >= 512) {
                          state.updateInferenceSettings(
                            inf.copyWith(contextSize: parsed),
                          );
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                                content:
                                    Text('Context window set to $parsed tokens')),
                          );
                        }
                      },
                      child: const Text('Apply'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [4096, 8192, 16384, 32768, 65536, 131072].map((sz) {
                    final active = inf.contextSize == sz;
                    return GestureDetector(
                      onTap: () {
                        _contextSizeCtrl.text = '$sz';
                        state.updateInferenceSettings(
                          inf.copyWith(contextSize: sz),
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: active
                              ? AppTheme.primaryIndigo
                              : theme.colorScheme.secondary,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${sz ~/ 1024}K',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: active
                                ? Colors.white
                                : theme.colorScheme.foreground,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),

                // Auto-Compaction Toggle + Threshold %
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    s.isFr
                        ? 'Auto-Compaction du Contexte'
                        : 'Auto-Compaction of Context',
                    style: const TextStyle(fontSize: 14),
                  ),
                  subtitle: Text(
                    s.isFr
                        ? 'Résume automatiquement les anciens messages au seuil (${inf.compactionThresholdPercent}% ≈ ${(inf.contextSize * inf.compactionThresholdPercent ~/ 100)} tok)'
                        : 'Automatically summarizes older turns at ${inf.compactionThresholdPercent}% (≈ ${(inf.contextSize * inf.compactionThresholdPercent ~/ 100)} tok)',
                    style: const TextStyle(fontSize: 11),
                  ),
                  value: inf.autoCompactionEnabled,
                  onChanged: (v) => state.updateInferenceSettings(
                    inf.copyWith(autoCompactionEnabled: v),
                  ),
                ),
                if (inf.autoCompactionEnabled) ...[
                  Text(
                    'Compaction Threshold: ${inf.compactionThresholdPercent}%',
                    style: const TextStyle(fontSize: 12),
                  ),
                  Slider(
                    value: inf.compactionThresholdPercent.toDouble(),
                    min: 50,
                    max: 95,
                    divisions: 9,
                    onChanged: (v) => state.updateInferenceSettings(
                      inf.copyWith(compactionThresholdPercent: v.round()),
                    ),
                  ),
                ],
                const Divider(height: 20),

                Text('CPU Threads: ${inf.threads}'),
                Slider(
                  value: inf.threads.toDouble(),
                  min: 1,
                  max: 8,
                  divisions: 7,
                  onChanged: (v) => state.updateInferenceSettings(
                    inf.copyWith(threads: v.round()),
                  ),
                ),
                Text('GPU Layers (0 = CPU only, 99 = All): ${inf.gpuLayers}'),
                Slider(
                  value: inf.gpuLayers.toDouble().clamp(0, 99),
                  min: 0,
                  max: 99,
                  divisions: 33,
                  onChanged: (v) => state.updateInferenceSettings(
                    inf.copyWith(gpuLayers: v.round()),
                  ),
                ),
                const SizedBox(height: 8),

                // LlamaDart Runtime Parameters: Flash Attention, KV Cache, Batch, Mmap, Max Tokens
                Text(
                  'LlamaDart Runtime Parameters (llama.cpp)',
                  style: theme.textTheme.small
                      .copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Flash Attention',
                              style:
                                  theme.textTheme.muted.copyWith(fontSize: 11)),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.background,
                              borderRadius: BorderRadius.circular(10),
                              border:
                                  Border.all(color: theme.colorScheme.border),
                            ),
                            child: DropdownButton<String>(
                              value: inf.flashAttention,
                              isExpanded: true,
                              underline: const SizedBox.shrink(),
                              dropdownColor: theme.colorScheme.card,
                              style: theme.textTheme.small
                                  .copyWith(fontSize: 12),
                              items: const [
                                DropdownMenuItem(
                                    value: 'enabled', child: Text('Enabled')),
                                DropdownMenuItem(
                                    value: 'auto', child: Text('Auto')),
                                DropdownMenuItem(
                                    value: 'disabled', child: Text('Disabled')),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  state.updateInferenceSettings(
                                      inf.copyWith(flashAttention: v));
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('KV Cache Type',
                              style:
                                  theme.textTheme.muted.copyWith(fontSize: 11)),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.background,
                              borderRadius: BorderRadius.circular(10),
                              border:
                                  Border.all(color: theme.colorScheme.border),
                            ),
                            child: DropdownButton<String>(
                              value: inf.kvCacheType,
                              isExpanded: true,
                              underline: const SizedBox.shrink(),
                              dropdownColor: theme.colorScheme.card,
                              style: theme.textTheme.small
                                  .copyWith(fontSize: 12),
                              items: const [
                                DropdownMenuItem(
                                    value: 'q8_0', child: Text('Q8_0 (Fast)')),
                                DropdownMenuItem(
                                    value: 'q4_0',
                                    child: Text('Q4_0 (Low RAM)')),
                                DropdownMenuItem(
                                    value: 'f16', child: Text('F16 (Full)')),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  state.updateInferenceSettings(
                                      inf.copyWith(kvCacheType: v));
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text('Batch (n_batch): ${inf.batchSize}',
                          style: const TextStyle(fontSize: 12)),
                    ),
                    Wrap(
                      spacing: 4,
                      children: [256, 512, 1024, 2048].map((b) {
                        final active = inf.batchSize == b;
                        return GestureDetector(
                          onTap: () => state.updateInferenceSettings(
                            inf.copyWith(
                              batchSize: b,
                              microBatchSize: b ~/ 2,
                            ),
                          ),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: active
                                  ? AppTheme.primaryIndigo
                                  : theme.colorScheme.secondary,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '$b',
                              style: TextStyle(
                                fontSize: 10,
                                color: active
                                    ? Colors.white
                                    : theme.colorScheme.foreground,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Use Memory Mapping (mmap)',
                      style: TextStyle(fontSize: 13)),
                  value: inf.useMmap,
                  onChanged: (v) => state.updateInferenceSettings(
                    inf.copyWith(useMmap: v),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Enable Thinking Mode (<think>)',
                      style: TextStyle(fontSize: 13)),
                  subtitle: const Text(
                    'Off = faster direct answers on mobile CPU',
                    style: TextStyle(fontSize: 11),
                  ),
                  value: inf.enableThinking,
                  onChanged: (v) => state.updateInferenceSettings(
                    inf.copyWith(enableThinking: v),
                  ),
                ),
                Text(
                  'Reasoning Budget (tokens, 0 = unlimited)',
                  style: theme.textTheme.small
                      .copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: ShadInput(
                        controller: _reasoningBudgetCtrl,
                        keyboardType: TextInputType.number,
                        placeholder: const Text('e.g. 64, 128, 256, 512'),
                        onSubmitted: (val) {
                          final parsed = int.tryParse(val.trim());
                          if (parsed != null && parsed >= 0) {
                            state.updateInferenceSettings(
                              inf.copyWith(reasoningBudget: parsed),
                            );
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    ShadButton.secondary(
                      size: ShadButtonSize.sm,
                      onPressed: () {
                        final parsed =
                            int.tryParse(_reasoningBudgetCtrl.text.trim());
                        if (parsed != null && parsed >= 0) {
                          state.updateInferenceSettings(
                            inf.copyWith(reasoningBudget: parsed),
                          );
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                                content: Text(
                                    'Reasoning budget set to $parsed tokens')),
                          );
                        }
                      },
                      child: const Text('Apply'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text('Max Output Tokens: ${inf.maxTokens}'),
                Slider(
                  value: inf.maxTokens.toDouble().clamp(128, 2048),
                  min: 128,
                  max: 2048,
                  divisions: 15,
                  onChanged: (v) => state.updateInferenceSettings(
                    inf.copyWith(maxTokens: v.round()),
                  ),
                ),
                ShadButton.outline(
                  width: double.infinity,
                  size: ShadButtonSize.sm,
                  leading: const Padding(
                    padding: EdgeInsets.only(right: 6),
                    child: Icon(LucideIcons.refreshCw, size: 14),
                  ),
                  onPressed: state.activeLocalChatModel == null
                      ? null
                      : () async {
                          await state.reloadActiveChatModel();
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text(
                                      'Reloaded active model with new runtime params!')),
                            );
                          }
                        },
                  child: const Text('Reload Model with Runtime Params'),
                ),
                const Divider(height: 20),
                Text('Temperature: ${inf.temperature.toStringAsFixed(2)}'),
                Slider(
                  value: inf.temperature,
                  min: 0.0,
                  max: 1.0,
                  divisions: 20,
                  onChanged: (v) => state.updateInferenceSettings(
                    inf.copyWith(temperature: v),
                  ),
                ),
                Text('RAG Top-K Chunks: ${inf.ragTopK}'),
                Slider(
                  value: inf.ragTopK.toDouble(),
                  min: 2,
                  max: 12,
                  divisions: 10,
                  onChanged: (v) => state.updateInferenceSettings(
                    inf.copyWith(ragTopK: v.round()),
                  ),
                ),
                const Divider(height: 22),

                // Hugging Face Access Token (for private/gated models & faster downloads)
                Text(
                  s.isFr
                      ? 'Token Hugging Face (Optionnel — modèles privés & débit)'
                      : 'Hugging Face Access Token (Optional — private models & speed)',
                  style: theme.textTheme.small
                      .copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: ShadInput(
                        controller: _hfTokenCtrl,
                        obscureText: _obscureHfToken,
                        placeholder: const Text('hf_xxxxxxxxxxxxxxxxxxxx'),
                        trailing: GestureDetector(
                          onTap: () => setState(
                              () => _obscureHfToken = !_obscureHfToken),
                          child: Icon(
                            _obscureHfToken
                                ? LucideIcons.eye
                                : LucideIcons.eyeOff,
                            size: 15,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ShadButton.secondary(
                      size: ShadButtonSize.sm,
                      onPressed: () async {
                        await state.updateInferenceSettings(
                          inf.copyWith(
                              huggingFaceToken: _hfTokenCtrl.text.trim()),
                        );
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('Hugging Face token saved!')),
                          );
                        }
                      },
                      child: Text(s.t('save')),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  s.isFr
                      ? 'Prompt Système Personnalisé (IA Agent)'
                      : 'Custom System Prompt (AI Agent)',
                  style: theme.textTheme.small
                      .copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _systemPromptCtrl,
                  maxLines: 5,
                  style: const TextStyle(fontSize: 12),
                  decoration: InputDecoration(
                    hintText: s.isFr
                        ? 'Laissez vide pour utiliser le prompt industriel DokoTrak par défaut...'
                        : 'Leave empty to use default DokoTrak industrial prompt...',
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    ShadButton.outline(
                      size: ShadButtonSize.sm,
                      onPressed: () async {
                        _systemPromptCtrl.clear();
                        await state.updateInferenceSettings(
                          inf.copyWith(customSystemPrompt: ''),
                        );
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('Reset to default system prompt')),
                          );
                        }
                      },
                      child: const Text('Reset Default'),
                    ),
                    const Spacer(),
                    ShadButton(
                      size: ShadButtonSize.sm,
                      onPressed: () async {
                        await state.updateInferenceSettings(
                          inf.copyWith(
                              customSystemPrompt:
                                  _systemPromptCtrl.text.trim()),
                        );
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('Custom system prompt saved!')),
                          );
                        }
                      },
                      child: Text(s.t('save')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
  Widget _buildStorageLocationRow({
    required String label,
    required String currentPath,
    required bool isCustom,
    required VoidCallback onPick,
    required VoidCallback onReset,
  }) {
    final theme = ShadTheme.of(context);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.colorScheme.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.colorScheme.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                SelectableText(
                  currentPath,
                  style: TextStyle(
                    fontSize: 11,
                    fontFamily: 'monospace',
                    color: theme.colorScheme.mutedForeground,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (isCustom)
            IconButton(
              tooltip: 'Reset to default',
              icon: const Icon(LucideIcons.rotateCcw, size: 15),
              onPressed: onReset,
            ),
          ShadButton.outline(
            size: ShadButtonSize.sm,
            onPressed: onPick,
            leading: const Icon(LucideIcons.folderOpen, size: 13),
            child: const Text('Browse'),
          ),
        ],
      ),
    );
  }

  void _showUpdateLicenseDialog() {
    final ctrl = TextEditingController();
    final s = widget.appState.strings;
    String? err;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(s.isFr ? 'Mettre à jour la licence' : 'Update License Key'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ShadInput(
                controller: ctrl,
                placeholder: const Text('DKTK-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX'),
              ),
              if (err != null) ...[
                const SizedBox(height: 8),
                Text(err!,
                    style:
                        const TextStyle(color: Colors.redAccent, fontSize: 12)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(s.t('cancel')),
            ),
            ShadButton(
              size: ShadButtonSize.sm,
              onPressed: () async {
                final res =
                    await widget.appState.activateLicense(ctrl.text.trim());
                if (res.isValid) {
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('License updated successfully!')),
                    );
                  }
                } else {
                  setD(() => err = 'Invalid or expired key (${res.status.name}).');
                }
              },
              child: Text(s.t('save')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRoleDropdown({
    required String label,
    required String? value,
    required List<InstalledModel> models,
    required String fallbackLabel,
    required Future<void> Function(String? id) onChanged,
  }) {
    final theme = ShadTheme.of(context);
    final validValue =
        models.any((m) => m.id == value) ? value : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: theme.textTheme.muted.copyWith(fontSize: 11)),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: theme.colorScheme.background,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: theme.colorScheme.border),
            ),
            child: DropdownButton<String?>(
              value: validValue,
              isExpanded: true,
              underline: const SizedBox.shrink(),
              dropdownColor: theme.colorScheme.card,
              style: theme.textTheme.small,
              items: [
                DropdownMenuItem<String?>(
                  value: null,
                  child: Text(fallbackLabel,
                      style: theme.textTheme.muted.copyWith(fontSize: 12)),
                ),
                ...models.map(
                  (m) => DropdownMenuItem<String?>(
                    value: m.id,
                    child: Text(
                      '${m.name} (${m.quantization})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
              ],
              onChanged: (v) => onChanged(v),
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsFilterChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _SettingsFilterChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: active ? AppTheme.primaryIndigo : theme.colorScheme.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: active ? AppTheme.primaryIndigo : theme.colorScheme.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: active ? Colors.white : theme.colorScheme.foreground,
          ),
        ),
      ),
    );
  }
}

class _EditableImageThumb extends StatelessWidget {
  final String path;
  final String? badge;
  final VoidCallback onRemove;

  const _EditableImageThumb({
    required this.path,
    this.badge,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(right: 8),
      width: 80,
      height: 80,
      child: Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.file(
              File(path),
              width: 80,
              height: 80,
              fit: BoxFit.cover,
            ),
          ),
          if (badge != null)
            Positioned(
              left: 4,
              bottom: 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: AppTheme.primaryIndigo,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  badge!,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          Positioned(
            top: 2,
            right: 2,
            child: GestureDetector(
              onTap: onRemove,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(
                  color: Colors.black87,
                  shape: BoxShape.circle,
                ),
                child: const Icon(LucideIcons.x, size: 11, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoleSlotRow extends StatelessWidget {
  final String role;
  final String modelName;
  const _RoleSlotRow({required this.role, required this.modelName});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 130,
            child: Text(
              role,
              style: theme.textTheme.muted.copyWith(fontSize: 12),
            ),
          ),
          Expanded(
            child: Text(
              modelName,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _StorageRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;
  const _StorageRow(this.label, this.value, {this.bold = false});

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontWeight: bold ? FontWeight.bold : FontWeight.normal,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text(label, style: style),
          const Spacer(),
          Text(value, style: style),
        ],
      ),
    );
  }
}
