import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../models/model_config.dart';
import '../../services/file_storage_service.dart';
import '../../state/app_state.dart';

class HfExplorerScreen extends StatefulWidget {
  final AppState appState;
  final String? initialRepoId;

  const HfExplorerScreen({
    super.key,
    required this.appState,
    this.initialRepoId,
  });

  @override
  State<HfExplorerScreen> createState() => _HfExplorerScreenState();
}

class _HfExplorerScreenState extends State<HfExplorerScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String? _selectedPipeline = 'image-text-to-text';
  String _sortBy = 'trendingScore'; // 'trendingScore' | 'lastModified' | 'downloads'
  String _maxParamFilter = '3B'; // 'all' | '1B' | '3B' | '7B'
  bool _loading = false;
  List<HfModelInfo> _remoteModels = [];

  @override
  void initState() {
    super.initState();
    _search();
    if (widget.initialRepoId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _openRepoFilesSheet(
          CuratedModels.defaults.firstWhere(
            (m) => m.repoId == widget.initialRepoId,
            orElse: () => HfModelInfo(
              repoId: widget.initialRepoId!,
              author: widget.initialRepoId!.split('/').first,
              name: widget.initialRepoId!.split('/').last,
              pipelineTag: 'image-text-to-text',
            ),
          ),
        );
      });
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    setState(() => _loading = true);
    final res = await widget.appState.hfService.searchModels(
      query: _searchCtrl.text.trim(),
      pipelineTag: _selectedPipeline,
      sort: _sortBy,
      maxParamFilter: _maxParamFilter,
      hfToken: widget.appState.inferenceSettings.huggingFaceToken,
      limit: 30,
    );
    if (mounted) {
      setState(() {
        _remoteModels = res;
        _loading = false;
      });
    }
  }

  Future<void> _openRepoFilesSheet(HfModelInfo model) async {
    final theme = ShadTheme.of(context);
    showModalBottomSheet(
      context: context,
      backgroundColor: theme.colorScheme.card,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _RepoFilesSheet(
        appState: widget.appState,
        model: model,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final s = widget.appState.strings;

    return AnimatedBuilder(
      animation: widget.appState,
      builder: (context, _) {
        final downloads = widget.appState.activeDownloads.values.toList();

        return Scaffold(
          backgroundColor: theme.colorScheme.background,
          appBar: AppBar(
            backgroundColor: theme.colorScheme.card,
            title:
                Text(s.t('hf_explorer'), style: const TextStyle(fontSize: 16)),
          ),
          body: Column(
            children: [
              // Search + Pipeline filter bar
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: ShadInput(
                            controller: _searchCtrl,
                            placeholder: const Text(
                                'Search GGUF (e.g. LFM3, Qwen3, SmolLM)...'),
                            onSubmitted: (_) => _search(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ShadButton(
                          size: ShadButtonSize.sm,
                          onPressed: _search,
                          child: const Icon(LucideIcons.search, size: 16),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _FilterChip(
                            label: 'Vision (VL)',
                            active: _selectedPipeline == 'image-text-to-text',
                            onTap: () {
                              setState(() =>
                                  _selectedPipeline = 'image-text-to-text');
                              _search();
                            },
                          ),
                          const SizedBox(width: 8),
                          _FilterChip(
                            label: 'Text LLM',
                            active: _selectedPipeline == 'text-generation',
                            onTap: () {
                              setState(
                                  () => _selectedPipeline = 'text-generation');
                              _search();
                            },
                          ),
                          const SizedBox(width: 8),
                          _FilterChip(
                            label: 'Embedding',
                            active: _selectedPipeline == 'feature-extraction',
                            onTap: () {
                              setState(() =>
                                  _selectedPipeline = 'feature-extraction');
                              _search();
                            },
                          ),
                          const SizedBox(width: 8),
                          _FilterChip(
                            label: 'STT',
                            active: _selectedPipeline ==
                                'automatic-speech-recognition',
                            onTap: () {
                              setState(() => _selectedPipeline =
                                  'automatic-speech-recognition');
                              _search();
                            },
                          ),
                          const SizedBox(width: 8),
                          _FilterChip(
                            label: 'TTS',
                            active: _selectedPipeline == 'text-to-speech',
                            onTap: () {
                              setState(
                                  () => _selectedPipeline = 'text-to-speech');
                              _search();
                            },
                          ),
                          const SizedBox(width: 8),
                          _FilterChip(
                            label: 'Decision',
                            active: _selectedPipeline == 'text-classification',
                            onTap: () {
                              setState(() =>
                                  _selectedPipeline = 'text-classification');
                              _search();
                            },
                          ),
                          const SizedBox(width: 8),
                          _FilterChip(
                            label: 'All GGUF',
                            active: _selectedPipeline == null,
                            onTap: () {
                              setState(() => _selectedPipeline = null);
                              _search();
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    // Sort by Date / Trending / Downloads + Parameter Size Filter
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.card,
                              borderRadius: BorderRadius.circular(10),
                              border:
                                  Border.all(color: theme.colorScheme.border),
                            ),
                            child: DropdownButton<String>(
                              value: _sortBy,
                              isExpanded: true,
                              underline: const SizedBox.shrink(),
                              dropdownColor: theme.colorScheme.card,
                              style: theme.textTheme.small
                                  .copyWith(fontSize: 11),
                              items: const [
                                DropdownMenuItem(
                                    value: 'trendingScore',
                                    child: Text('Sort: Trending')),
                                DropdownMenuItem(
                                    value: 'lastModified',
                                    child: Text('Sort: Newest (Date)')),
                                DropdownMenuItem(
                                    value: 'downloads',
                                    child: Text('Sort: Most Downloads')),
                              ],
                              onChanged: (v) {
                                if (v == null) return;
                                setState(() => _sortBy = v);
                                _search();
                              },
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.card,
                              borderRadius: BorderRadius.circular(10),
                              border:
                                  Border.all(color: theme.colorScheme.border),
                            ),
                            child: DropdownButton<String>(
                              value: _maxParamFilter,
                              isExpanded: true,
                              underline: const SizedBox.shrink(),
                              dropdownColor: theme.colorScheme.card,
                              style: theme.textTheme.small
                                  .copyWith(fontSize: 11),
                              items: const [
                                DropdownMenuItem(
                                    value: '1B', child: Text('Params: ≤ 1B')),
                                DropdownMenuItem(
                                    value: '3B', child: Text('Params: ≤ 3B')),
                                DropdownMenuItem(
                                    value: '7B', child: Text('Params: ≤ 7B')),
                                DropdownMenuItem(
                                    value: 'all', child: Text('Params: Any')),
                              ],
                              onChanged: (v) {
                                if (v == null) return;
                                setState(() => _maxParamFilter = v);
                                _search();
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Live Active Downloads Banner
              if (downloads.isNotEmpty)
                Container(
                  margin:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryIndigo.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppTheme.primaryIndigo.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    children: downloads.map((d) {
                      final hasErr = d.error != null && d.error!.isNotEmpty;
                      final recStr = StorageStats.formatBytes(d.receivedBytes);
                      final totStr = d.totalBytes > 0
                          ? StorageStats.formatBytes(d.totalBytes)
                          : '...';
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    d.fileName,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 4),
                                  if (hasErr)
                                    Text(
                                      'Error: ${d.error}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: Colors.redAccent,
                                      ),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    )
                                  else ...[
                                    LinearProgressIndicator(
                                      value: d.totalBytes > 0
                                          ? d.fraction
                                          : null,
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      d.isCompleted
                                          ? 'Completed ($totStr)'
                                          : '$recStr / $totStr (${(d.fraction * 100).round()}%) • ${d.formattedSpeed}${d.formattedEta.isNotEmpty ? ' • ${d.formattedEta}' : ''}',
                                      style: theme.textTheme.muted
                                          .copyWith(fontSize: 10),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 4),
                            if (d.isCompleted)
                              const Icon(
                                LucideIcons.checkCircle2,
                                size: 18,
                                color: AppTheme.accentEmerald,
                              )
                            else ...[
                              IconButton(
                                tooltip: d.isPaused || hasErr
                                    ? 'Resume'
                                    : 'Pause',
                                icon: Icon(
                                  d.isPaused || hasErr
                                      ? LucideIcons.play
                                      : LucideIcons.pause,
                                  size: 16,
                                  color: AppTheme.accentCyan,
                                ),
                                onPressed: () {
                                  if (d.isPaused || hasErr) {
                                    widget.appState.resumeDownload(d.id);
                                  } else {
                                    widget.appState.pauseDownload(d.id);
                                  }
                                },
                              ),
                              IconButton(
                                tooltip: 'Cancel',
                                icon: const Icon(LucideIcons.x,
                                    size: 16, color: Colors.redAccent),
                                onPressed: () =>
                                    widget.appState.cancelDownload(d.id),
                              ),
                            ],
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),

              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                  children: [
                    Text(
                      'Recommended Small Models',
                      style: theme.textTheme.large
                          .copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    ...CuratedModels.defaults.map(
                      (m) => _ModelTile(
                        model: m,
                        onTap: () => _openRepoFilesSheet(m),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Text(
                          'Hugging Face Hub Trending GGUF',
                          style: theme.textTheme.large
                              .copyWith(fontWeight: FontWeight.w600),
                        ),
                        const Spacer(),
                        if (_loading)
                          const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (!_loading && _remoteModels.isEmpty)
                      Text(
                        'No remote results (check internet connection or try another search).',
                        style: theme.textTheme.muted,
                      )
                    else
                      ..._remoteModels.map(
                        (m) => _ModelTile(
                          model: m,
                          onTap: () => _openRepoFilesSheet(m),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _FilterChip({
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
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? AppTheme.primaryIndigo : theme.colorScheme.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: active ? AppTheme.primaryIndigo : theme.colorScheme.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: active ? Colors.white : theme.colorScheme.foreground,
          ),
        ),
      ),
    );
  }
}

class _ModelTile extends StatelessWidget {
  final HfModelInfo model;
  final VoidCallback onTap;

  const _ModelTile({required this.model, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: theme.colorScheme.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: model.isRecommended
                ? AppTheme.primaryIndigo.withValues(alpha: 0.45)
                : theme.colorScheme.border,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    model.repoId,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
                if (model.isVision)
                  const ShadBadge(child: Text('VL Vision'))
                else
                  ShadBadge.secondary(child: Text(model.suggestedRole.label)),
              ],
            ),
            if (model.description != null) ...[
              const SizedBox(height: 6),
              Text(
                model.description!,
                style: theme.textTheme.muted.copyWith(fontSize: 12),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  model.pipelineTag,
                  style: theme.textTheme.muted.copyWith(fontSize: 11),
                ),
                const Spacer(),
                if (model.downloads > 0)
                  Text(
                    '↓ ${model.downloads}',
                    style: theme.textTheme.muted.copyWith(fontSize: 11),
                  ),
                const SizedBox(width: 8),
                const Icon(LucideIcons.chevronRight, size: 15),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RepoFilesSheet extends StatefulWidget {
  final AppState appState;
  final HfModelInfo model;

  const _RepoFilesSheet({required this.appState, required this.model});

  @override
  State<_RepoFilesSheet> createState() => _RepoFilesSheetState();
}

class _RepoFilesSheetState extends State<_RepoFilesSheet> {
  bool _loading = true;
  List<HfModelFile> _files = [];
  HfModelFile? _selectedWeight;
  HfModelFile? _selectedMmproj;
  late ModelRole _role;

  @override
  void initState() {
    super.initState();
    _role = widget.model.suggestedRole;
    _fetchFiles();
  }

  Future<void> _fetchFiles() async {
    final files = await widget.appState.hfService.listGgufFiles(
      widget.model.repoId,
      hfToken: widget.appState.inferenceSettings.huggingFaceToken,
    );
    final rec = widget.appState.hfService.pickRecommendedFiles(files);
    if (mounted) {
      setState(() {
        _files = files;
        _selectedWeight = rec.weights;
        _selectedMmproj = rec.mmproj;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final weights = _files.where((f) => !f.isMmproj).toList();
    final mmprojs = _files.where((f) => f.isMmproj).toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      expand: false,
      builder: (_, ctrl) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.model.repoId,
              style: theme.textTheme.h4.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                const Text('Assign Role: ', style: TextStyle(fontSize: 12)),
                const SizedBox(width: 8),
                DropdownButton<ModelRole>(
                  value: _role,
                  dropdownColor: theme.colorScheme.card,
                  underline: const SizedBox.shrink(),
                  items: ModelRole.values
                      .map((r) => DropdownMenuItem(value: r, child: Text(r.label)))
                      .toList(),
                  onChanged: (v) => setState(() => _role = v ?? _role),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_loading)
              const Expanded(child: Center(child: CircularProgressIndicator()))
            else if (_files.isEmpty)
              const Expanded(
                child: Center(
                  child: Text('No .gguf files found in this repository.'),
                ),
              )
            else
              Expanded(
                child: ListView(
                  controller: ctrl,
                  children: [
                    Text(
                      'Model Weights (GGUF)',
                      style: theme.textTheme.small
                          .copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    ...weights.map(
                      (f) => RadioListTile<HfModelFile>(
                        dense: true,
                        value: f,
                        groupValue: _selectedWeight,
                        onChanged: (v) => setState(() => _selectedWeight = v),
                        title: Text(f.fileName, style: const TextStyle(fontSize: 12)),
                        subtitle: Text(f.formattedSize,
                            style: const TextStyle(fontSize: 11)),
                      ),
                    ),
                    if (mmprojs.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Vision Projector (mmproj — enables Image input)',
                        style: theme.textTheme.small.copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppTheme.accentCyan,
                        ),
                      ),
                      const SizedBox(height: 6),
                      ...mmprojs.map(
                        (f) => RadioListTile<HfModelFile?>(
                          dense: true,
                          value: f,
                          groupValue: _selectedMmproj,
                          onChanged: (v) => setState(() => _selectedMmproj = v),
                          title: Text(f.fileName,
                              style: const TextStyle(fontSize: 12)),
                          subtitle: Text(f.formattedSize,
                              style: const TextStyle(fontSize: 11)),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: 10),
            ShadButton(
              width: double.infinity,
              onPressed: _selectedWeight == null
                  ? null
                  : () {
                      final w = _selectedWeight!;
                      final mm = _selectedMmproj;
                      Navigator.pop(context);
                      widget.appState.downloadFromHuggingFace(
                        repoId: widget.model.repoId,
                        weightFile: w,
                        mmprojFile: mm,
                        role: _role,
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Downloading ${w.fileName}...'),
                        ),
                      );
                    },
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(LucideIcons.download, size: 16),
                  const SizedBox(width: 8),
                  Text(
                    _selectedMmproj != null
                        ? 'Download Model + mmproj'
                        : 'Download GGUF',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
