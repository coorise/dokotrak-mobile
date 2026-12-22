import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../models/domain_models.dart';
import '../../state/app_state.dart';
import '../home/instrument_detail_screen.dart';

class SemanticSearchModal extends StatefulWidget {
  final AppState appState;
  const SemanticSearchModal({super.key, required this.appState});

  static Future<void> open(BuildContext context, AppState appState) {
    final theme = ShadTheme.of(context);
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: theme.colorScheme.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => SemanticSearchModal(appState: appState),
    );
  }

  @override
  State<SemanticSearchModal> createState() => _SemanticSearchModalState();
}

class _SemanticSearchModalState extends State<SemanticSearchModal> {
  late final TextEditingController _ctrl;
  bool _searchingSemantic = false;
  List<RagCitation> _semanticResults = [];
  bool _hasRunSemantic = false;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.appState.globalSearchQuery);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  List<Instrument> _autoSuggestions() {
    final q = _ctrl.text.trim().toLowerCase();
    if (q.isEmpty) return widget.appState.instruments.take(6).toList();
    return widget.appState.instruments.where((inst) {
      final fieldsText =
          inst.fields.entries.map((e) => '${e.key} ${e.value}').join(' ');
      final hay = '${inst.name} ${inst.description} $fieldsText'.toLowerCase();
      return hay.contains(q);
    }).take(8).toList();
  }

  Future<void> _runSemanticSearch() async {
    final q = _ctrl.text.trim();
    if (q.isEmpty) return;
    setState(() {
      _searchingSemantic = true;
      _hasRunSemantic = true;
    });
    final hits = await widget.appState.ragService.search(
      q,
      settings: widget.appState.inferenceSettings,
      topK: 8,
    );
    if (mounted) {
      setState(() {
        _semanticResults = hits;
        _searchingSemantic = false;
      });
    }
  }

  void _openInstrument(String instrumentId) {
    Navigator.of(context).pop();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => InstrumentDetailScreen(
          appState: widget.appState,
          instrumentId: instrumentId,
        ),
      ),
    );
  }

  void _applyFilterToHome() {
    widget.appState.setGlobalSearch(_ctrl.text.trim());
    widget.appState.setTab(0);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.appState;
    final s = state.strings;
    final theme = ShadTheme.of(context);
    final catMap = {for (final c in state.catalogs) c.id: c.name};
    final suggestions = _autoSuggestions();

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (_, scrollCtrl) => Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          14,
          16,
          MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.border,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),

            // Search input + Semantic Search action button
            Row(
              children: [
                Expanded(
                  child: ShadInput(
                    controller: _ctrl,
                    autofocus: true,
                    placeholder: Text(s.t('search_hint')),
                    leading: const Padding(
                      padding: EdgeInsets.only(right: 6),
                      child: Icon(LucideIcons.search, size: 16),
                    ),
                    trailing: _ctrl.text.isNotEmpty
                        ? GestureDetector(
                            onTap: () {
                              _ctrl.clear();
                              state.setGlobalSearch('');
                              setState(() {
                                _semanticResults = [];
                                _hasRunSemantic = false;
                              });
                            },
                            child: const Icon(LucideIcons.x, size: 15),
                          )
                        : null,
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _runSemanticSearch(),
                  ),
                ),
                const SizedBox(width: 8),
                ShadButton(
                  size: ShadButtonSize.sm,
                  onPressed: _searchingSemantic ? null : _runSemanticSearch,
                  child: _searchingSemantic
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(LucideIcons.sparkles, size: 16),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Action chips: Semantic Vector Search vs Filter Home
            Row(
              children: [
                ShadButton.secondary(
                  size: ShadButtonSize.sm,
                  leading: const Padding(
                    padding: EdgeInsets.only(right: 5),
                    child: Icon(LucideIcons.sparkles,
                        size: 13, color: AppTheme.accentCyan),
                  ),
                  onPressed: _runSemanticSearch,
                  child: Text(
                    s.isFr ? 'Recherche Sémantique' : 'Semantic Search',
                  ),
                ),
                const SizedBox(width: 8),
                ShadButton.outline(
                  size: ShadButtonSize.sm,
                  onPressed: _applyFilterToHome,
                  child: Text(
                    s.isFr ? 'Filtrer l\'accueil' : 'Filter Home',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            Expanded(
              child: ListView(
                controller: scrollCtrl,
                children: [
                  // Semantic Vector Search Results (if executed)
                  if (_hasRunSemantic) ...[
                    Row(
                      children: [
                        const Icon(LucideIcons.sparkles,
                            size: 14, color: AppTheme.accentCyan),
                        const SizedBox(width: 6),
                        Text(
                          s.isFr
                              ? 'Résultats Sémantiques (${_semanticResults.length})'
                              : 'Semantic Vector Results (${_semanticResults.length})',
                          style: theme.textTheme.small.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppTheme.accentCyan,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (_semanticResults.isEmpty && !_searchingSemantic)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Text(
                          s.isFr
                              ? 'Aucun résultat sémantique trouvé.'
                              : 'No semantic matches found.',
                          style: theme.textTheme.muted,
                        ),
                      )
                    else
                      ..._semanticResults.map((hit) {
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.background,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppTheme.primaryIndigo
                                  .withValues(alpha: 0.35),
                            ),
                          ),
                          child: ListTile(
                            dense: true,
                            leading: Icon(
                              hit.instrumentId != null
                                  ? LucideIcons.gauge
                                  : LucideIcons.fileText,
                              size: 18,
                              color: AppTheme.accentCyan,
                            ),
                            title: Text(
                              hit.sourceName,
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text(
                              hit.snippet,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11),
                            ),
                            trailing: const Icon(LucideIcons.arrowUpRight,
                                size: 15),
                            onTap: hit.instrumentId != null
                                ? () => _openInstrument(hit.instrumentId!)
                                : null,
                          ),
                        );
                      }),
                    const Divider(height: 22),
                  ],

                  // Instant Auto-Suggestions List
                  Text(
                    s.isFr
                        ? 'Suggestions rapides (${suggestions.length})'
                        : 'Auto-Suggestions (${suggestions.length})',
                    style: theme.textTheme.small.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.mutedForeground,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (suggestions.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        s.isFr
                            ? 'Aucun nom correspondant — essayez la Recherche Sémantique !'
                            : 'No exact name match — try Semantic Search above!',
                        style: theme.textTheme.muted,
                      ),
                    )
                  else
                    ...suggestions.map((inst) {
                      final addr = inst.fields['ADRESS'] ?? '';
                      return ListTile(
                        dense: true,
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 6),
                        leading: Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color:
                                AppTheme.primaryIndigo.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(
                            LucideIcons.gauge,
                            size: 15,
                            color: AppTheme.primaryIndigo,
                          ),
                        ),
                        title: Text(
                          inst.name,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '${catMap[inst.catalogId] ?? ''}${addr.isNotEmpty ? ' • $addr' : ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: const Icon(LucideIcons.chevronRight, size: 16),
                        onTap: () => _openInstrument(inst.id),
                      );
                    }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
