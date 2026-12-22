import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/ui/responsive.dart';
import '../../models/domain_models.dart';
import '../../state/app_state.dart';
import '../settings/settings_screen.dart';
import 'instrument_detail_screen.dart';

class HomeScreen extends StatefulWidget {
  final AppState appState;
  const HomeScreen({super.key, required this.appState});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String? _selectedCatalogId;
  String _sortBy = 'newest'; // 'newest' | 'az' | 'za'
  bool _isGrid = true;
  bool _catalogsGrid = false;

  List<Instrument> _filteredInstruments() {
    final q = widget.appState.globalSearchQuery.trim().toLowerCase();
    var list = widget.appState.instruments.where((inst) {
      if (_selectedCatalogId != null && inst.catalogId != _selectedCatalogId) {
        return false;
      }
      if (q.isEmpty) return true;
      final fieldsText =
          inst.fields.entries.map((e) => '${e.key} ${e.value}').join(' ');
      final hay = '${inst.name} ${inst.description} $fieldsText'.toLowerCase();
      return hay.contains(q);
    }).toList();

    switch (_sortBy) {
      case 'az':
        list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        break;
      case 'za':
        list.sort((a, b) => b.name.toLowerCase().compareTo(a.name.toLowerCase()));
        break;
      default:
        list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.appState;
    final s = state.strings;
    final theme = ShadTheme.of(context);
    final catMap = {for (final c in state.catalogs) c.id: c.name};
    final filtered = _filteredInstruments();
    final featured = state.instruments.take(5).toList();

    return RefreshIndicator(
      onRefresh: state.refreshAllData,
      child: ResponsiveCenter(
        maxWidth: 1480,
        child: ListView(
          padding: Responsive.pagePadding(context),
          children: [
          // Quick AI Assistant Banner
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppTheme.primaryIndigo.withValues(alpha: 0.22),
                  AppTheme.accentCyan.withValues(alpha: 0.12),
                ],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AppTheme.primaryIndigo.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryIndigo,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    LucideIcons.sparkles,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.isFr
                            ? 'Assistant Industriel DokoTrak'
                            : 'DokoTrak Industrial AI',
                        style: theme.textTheme.large
                            .copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${state.instruments.length} ${s.t('instruments').toLowerCase()} • ${state.totalRagChunks} ${s.t('indexed_chunks').toLowerCase()}',
                        style: theme.textTheme.muted.copyWith(fontSize: 12),
                      ),
                    ],
                  ),
                ),
                ShadButton(
                  size: ShadButtonSize.sm,
                  onPressed: () => state.setTab(1),
                  child: Text(s.t('nav_chat')),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Catalog Filter Chips / Grid Toggle
          Row(
            children: [
              Text(
                s.t('catalogs'),
                style: theme.textTheme.large.copyWith(fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              ShadIconButton.ghost(
                icon: Icon(
                  _catalogsGrid ? LucideIcons.list : LucideIcons.layoutGrid,
                  size: 16,
                ),
                onPressed: () =>
                    setState(() => _catalogsGrid = !_catalogsGrid),
              ),
              TextButton.icon(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => SettingsScreen(
                        appState: state,
                        initialTab: 0,
                      ),
                    ),
                  );
                },
                icon: const Icon(LucideIcons.slidersHorizontal, size: 14),
                label: Text(s.t('edit'), style: const TextStyle(fontSize: 12)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_catalogsGrid)
            GridView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 260,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                mainAxisExtent: 46,
              ),
              children: [
                _CatalogChip(
                  label: '${s.t('all_catalogs')} (${state.instruments.length})',
                  selected: _selectedCatalogId == null,
                  onTap: () => setState(() => _selectedCatalogId = null),
                ),
                ...state.catalogs.map((cat) {
                  final count = state.instruments
                      .where((i) => i.catalogId == cat.id)
                      .length;
                  return _CatalogChip(
                    label: '${cat.name} ($count)',
                    selected: _selectedCatalogId == cat.id,
                    onTap: () => setState(() => _selectedCatalogId = cat.id),
                  );
                }),
              ],
            )
          else
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  _CatalogChip(
                    label: '${s.t('all_catalogs')} (${state.instruments.length})',
                    selected: _selectedCatalogId == null,
                    onTap: () => setState(() => _selectedCatalogId = null),
                  ),
                  ...state.catalogs.map((cat) {
                    final count = state.instruments
                        .where((i) => i.catalogId == cat.id)
                        .length;
                    return Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: _CatalogChip(
                        label: '${cat.name} ($count)',
                        selected: _selectedCatalogId == cat.id,
                        onTap: () => setState(() => _selectedCatalogId = cat.id),
                      ),
                    );
                  }),
                ],
              ),
            ),

          // Featured Carousel (hidden when searching)
          if (state.globalSearchQuery.isEmpty &&
              _selectedCatalogId == null &&
              featured.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              s.t('featured_instruments'),
              style: theme.textTheme.large.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 152,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: featured.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (context, idx) {
                  final inst = featured[idx];
                  return _FeaturedInstrumentCard(
                    instrument: inst,
                    catalogName: catMap[inst.catalogId] ?? '',
                    onTap: () => _openDetail(inst),
                  );
                },
              ),
            ),
          ],

          // Instruments Section Header + Sort & View Toggle
          const SizedBox(height: 20),
          Row(
            children: [
              Text(
                '${s.t('instruments')} (${filtered.length})',
                style: theme.textTheme.large.copyWith(fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              DropdownButton<String>(
                value: _sortBy,
                underline: const SizedBox.shrink(),
                style: theme.textTheme.small,
                dropdownColor: theme.colorScheme.card,
                items: [
                  DropdownMenuItem(value: 'newest', child: Text(s.t('sort_newest'))),
                  DropdownMenuItem(value: 'az', child: Text(s.t('sort_name_az'))),
                  DropdownMenuItem(value: 'za', child: Text(s.t('sort_name_za'))),
                ],
                onChanged: (v) => setState(() => _sortBy = v ?? 'newest'),
              ),
              const SizedBox(width: 4),
              ShadIconButton.ghost(
                icon: Icon(
                  _isGrid ? LucideIcons.list : LucideIcons.layoutGrid,
                  size: 18,
                ),
                onPressed: () => setState(() => _isGrid = !_isGrid),
              ),
            ],
          ),
          const SizedBox(height: 10),

          if (filtered.isEmpty)
            ShadCard(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Column(
                  children: [
                    Icon(
                      LucideIcons.packageSearch,
                      size: 40,
                      color: theme.colorScheme.mutedForeground,
                    ),
                    const SizedBox(height: 12),
                    Text(s.t('no_instruments'), style: theme.textTheme.large),
                    const SizedBox(height: 4),
                    Text(
                      s.t('no_instruments_desc'),
                      style: theme.textTheme.muted,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    ShadButton(
                      onPressed: () async {
                        await state.dbService.seedDemoIndustrialData();
                        await state.refreshAllData();
                        await state.reindexAllDocuments();
                      },
                      child: Text(s.t('load_demo_data')),
                    ),
                  ],
                ),
              ),
            )
          else if (_isGrid)
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate:
                  Responsive.instrumentGrid(context, cardHeight: 242),
              itemCount: filtered.length,
              itemBuilder: (context, idx) {
                final inst = filtered[idx];
                return _InstrumentGridCard(
                  instrument: inst,
                  catalogName: catMap[inst.catalogId] ?? '',
                  onTap: () => _openDetail(inst),
                );
              },
            )
          else
            Column(
              children: filtered
                  .map(
                    (inst) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _InstrumentListTile(
                        instrument: inst,
                        catalogName: catMap[inst.catalogId] ?? '',
                        onTap: () => _openDetail(inst),
                      ),
                    ),
                  )
                  .toList(),
            ),
        ],
      ),
      ),
    );
  }

  void _openDetail(Instrument inst) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => InstrumentDetailScreen(
          appState: widget.appState,
          instrumentId: inst.id,
        ),
      ),
    );
  }
}

class _CatalogChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _CatalogChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppTheme.primaryIndigo : theme.colorScheme.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? AppTheme.primaryIndigo : theme.colorScheme.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : theme.colorScheme.foreground,
          ),
        ),
      ),
    );
  }
}

class _FeaturedInstrumentCard extends StatelessWidget {
  final Instrument instrument;
  final String catalogName;
  final VoidCallback onTap;

  const _FeaturedInstrumentCard({
    required this.instrument,
    required this.catalogName,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final addr = instrument.fields['ADRESS'] ?? instrument.fields['Adress'] ?? '';

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 225,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: theme.colorScheme.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: theme.colorScheme.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryIndigo.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    LucideIcons.gauge,
                    size: 16,
                    color: AppTheme.primaryIndigo,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    catalogName,
                    style: theme.textTheme.muted.copyWith(fontSize: 11),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              instrument.name,
              style: theme.textTheme.large.copyWith(fontWeight: FontWeight.bold),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Expanded(
              child: Text(
                instrument.description,
                style: theme.textTheme.muted.copyWith(fontSize: 12),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Row(
              children: [
                if (addr.isNotEmpty)
                  ShadBadge.secondary(child: Text(addr)),
                const Spacer(),
                if (instrument.indexedAt != null)
                  const Icon(
                    LucideIcons.checkCircle2,
                    size: 14,
                    color: AppTheme.accentEmerald,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _InstrumentGridCard extends StatelessWidget {
  final Instrument instrument;
  final String catalogName;
  final VoidCallback onTap;

  const _InstrumentGridCard({
    required this.instrument,
    required this.catalogName,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final addr = instrument.fields['ADRESS'] ?? instrument.fields['DEVICE'] ?? '';
    final hasBanner = instrument.bannerImagePath != null &&
        File(instrument.bannerImagePath!).existsSync();

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: theme.colorScheme.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 68,
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppTheme.primaryIndigo.withValues(alpha: 0.2),
                    AppTheme.accentCyan.withValues(alpha: 0.08),
                  ],
                ),
              ),
              child: hasBanner
                  ? Image.file(
                      File(instrument.bannerImagePath!),
                      fit: BoxFit.cover,
                    )
                  : Center(
                      child: Icon(
                        LucideIcons.cpu,
                        size: 28,
                        color: AppTheme.primaryIndigo.withValues(alpha: 0.8),
                      ),
                    ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      instrument.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      catalogName,
                      style: theme.textTheme.muted.copyWith(fontSize: 11),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Expanded(
                      child: Text(
                        instrument.description,
                        style: theme.textTheme.muted.copyWith(fontSize: 11),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Row(
                      children: [
                        if (addr.isNotEmpty)
                          Expanded(
                            child: Text(
                              addr,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.accentCyan,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        if (instrument.fileIds.isNotEmpty)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(LucideIcons.paperclip, size: 11),
                              const SizedBox(width: 2),
                              Text(
                                '${instrument.fileIds.length}',
                                style: const TextStyle(fontSize: 10),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InstrumentListTile extends StatelessWidget {
  final Instrument instrument;
  final String catalogName;
  final VoidCallback onTap;

  const _InstrumentListTile({
    required this.instrument,
    required this.catalogName,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: theme.colorScheme.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: theme.colorScheme.border),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppTheme.primaryIndigo.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                LucideIcons.gauge,
                color: AppTheme.primaryIndigo,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    instrument.name,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    '$catalogName • ${instrument.fields['ADRESS'] ?? instrument.description}',
                    style: theme.textTheme.muted.copyWith(fontSize: 12),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const Icon(LucideIcons.chevronRight, size: 18),
          ],
        ),
      ),
    );
  }
}
