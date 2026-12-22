import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../models/model_config.dart';
import '../../state/app_state.dart';
import '../settings/hf_explorer_screen.dart';

class GetStartedScreen extends StatefulWidget {
  final AppState appState;
  const GetStartedScreen({super.key, required this.appState});

  @override
  State<GetStartedScreen> createState() => _GetStartedScreenState();
}

class _GetStartedScreenState extends State<GetStartedScreen> {
  int _step = 0;
  bool _restoring = false;
  bool _loadDemo = true;
  String? _statusMsg;

  Future<void> _pickAndRestoreBackup() async {
    final file = await FilePicker.pickFile(type: FileType.any);
    if (file == null || file.path == null) return;
    setState(() {
      _restoring = true;
      _statusMsg = null;
    });
    try {
      await widget.appState.restoreBackup(File(file.path!));
      setState(() {
        _loadDemo = false;
        _statusMsg = widget.appState.strings.isFr
            ? 'Sauvegarde restaurée avec succès !'
            : 'Backup restored successfully!';
      });
    } catch (e) {
      setState(() => _statusMsg = 'Restore failed: $e');
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  Future<void> _pickLocalGguf(ModelRole role) async {
    final file = await FilePicker.pickFile(type: FileType.any);
    if (file == null || file.path == null) return;
    final path = file.path!;
    await widget.appState.registerLocalModelFile(filePath: path, role: role);
    if (mounted) {
      setState(() => _statusMsg = 'Registered local model: ${path.split(RegExp(r'[/\\]')).last}');
    }
  }

  Future<void> _openHfExplorer({String? initialRepo}) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => HfExplorerScreen(
          appState: widget.appState,
          initialRepoId: initialRepo,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.appState.strings;
    final theme = ShadTheme.of(context);

    return Scaffold(
      backgroundColor: theme.colorScheme.background,
      body: SafeArea(
        child: Column(
          children: [
            // Top bar with language & theme switchers
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppTheme.primaryIndigo, AppTheme.accentCyan],
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(LucideIcons.cpu, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    s.t('app_name'),
                    style: theme.textTheme.h4.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const Spacer(),
                  ShadButton.ghost(
                    size: ShadButtonSize.sm,
                    onPressed: widget.appState.toggleLanguage,
                    child: Text(widget.appState.language.toUpperCase()),
                  ),
                  ShadIconButton.ghost(
                    icon: Icon(
                      widget.appState.themeMode == ThemeMode.dark
                          ? LucideIcons.sun
                          : LucideIcons.moon,
                      size: 18,
                    ),
                    onPressed: widget.appState.toggleTheme,
                  ),
                ],
              ),
            ),

            // Progress indicator
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                children: List.generate(3, (i) {
                  final active = i <= _step;
                  return Expanded(
                    child: Container(
                      height: 4,
                      margin: EdgeInsets.only(right: i < 2 ? 8 : 0),
                      decoration: BoxDecoration(
                        color: active
                            ? AppTheme.primaryIndigo
                            : theme.colorScheme.border,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  );
                }),
              ),
            ),

            // Step content
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: switch (_step) {
                  0 => _buildWelcomeStep(context),
                  1 => _buildModelsStep(context),
                  _ => _buildFinishStep(context),
                },
              ),
            ),

            if (_statusMsg != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
                child: Text(
                  _statusMsg!,
                  style: TextStyle(color: AppTheme.accentEmerald, fontSize: 13),
                ),
              ),

            // Bottom navigation buttons
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: Row(
                children: [
                  if (_step > 0)
                    ShadButton.outline(
                      onPressed: () => setState(() => _step--),
                      child: Text(s.t('back')),
                    )
                  else
                    ShadButton.ghost(
                      onPressed: () =>
                          widget.appState.completeOnboarding(loadDemo: true),
                      child: Text(s.t('skip_step')),
                    ),
                  const Spacer(),
                  if (_step < 2)
                    ShadButton(
                      onPressed: () => setState(() => _step++),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(s.t('next')),
                          const SizedBox(width: 6),
                          const Icon(LucideIcons.arrowRight, size: 16),
                        ],
                      ),
                    )
                  else
                    ShadButton(
                      onPressed: () => widget.appState
                          .completeOnboarding(loadDemo: _loadDemo),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(LucideIcons.rocket, size: 16),
                          const SizedBox(width: 8),
                          Text(s.t('finish_setup')),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWelcomeStep(BuildContext context) {
    final s = widget.appState.strings;
    final theme = ShadTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Center(
          child: Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppTheme.primaryIndigo.withValues(alpha: 0.25),
                  AppTheme.accentCyan.withValues(alpha: 0.2),
                ],
              ),
              border: Border.all(
                color: AppTheme.primaryIndigo.withValues(alpha: 0.5),
                width: 1.5,
              ),
            ),
            child: const Icon(
              LucideIcons.sparkles,
              size: 40,
              color: AppTheme.accentCyan,
            ),
          ),
        ),
        const SizedBox(height: 24),
        Center(
          child: Text(
            s.t('welcome_title'),
            style: theme.textTheme.h2.copyWith(fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: Text(
            s.t('welcome_desc'),
            style: theme.textTheme.muted,
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 28),

        // Feature pills
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: const [
            ShadBadge.secondary(child: Text('ToStore Vector DB')),
            ShadBadge.secondary(child: Text('LlamaDart GGUF')),
            ShadBadge.secondary(child: Text('Vision + RAG')),
            ShadBadge.secondary(child: Text('100% Offline')),
          ],
        ),
        const SizedBox(height: 28),

        // Restore optional backup card
        ShadCard(
          title: Row(
            children: [
              const Icon(LucideIcons.archiveRestore,
                  size: 18, color: AppTheme.primaryIndigo),
              const SizedBox(width: 8),
              Expanded(child: Text(s.t('restore_backup_title'))),
            ],
          ),
          description: Text(s.t('restore_backup_desc')),
          child: Padding(
            padding: const EdgeInsets.only(top: 14),
            child: ShadButton.outline(
              width: double.infinity,
              onPressed: _restoring ? null : _pickAndRestoreBackup,
              child: _restoring
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(LucideIcons.folderUp, size: 16),
                        const SizedBox(width: 8),
                        Text(s.t('pick_backup_btn')),
                      ],
                    ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildModelsStep(BuildContext context) {
    final s = widget.appState.strings;
    final theme = ShadTheme.of(context);
    final installed = widget.appState.installedModels;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          s.t('models_setup_title'),
          style: theme.textTheme.h3.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 6),
        Text(s.t('models_setup_desc'), style: theme.textTheme.muted),
        const SizedBox(height: 20),

        // 1. Recommended Primary LLM: VL (Text + Image + mmproj) OR Text-Only
        ShadCard(
          title: Row(
            children: [
              const Icon(LucideIcons.eye, size: 18, color: AppTheme.accentCyan),
              const SizedBox(width: 8),
              Expanded(child: Text(s.t('default_vl_title'))),
              const ShadBadge(child: Text('VL Default')),
            ],
          ),
          description: Text(s.t('default_vl_desc')),
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: ShadButton(
                        leading: const Padding(
                          padding: EdgeInsets.only(right: 6),
                          child: Icon(LucideIcons.download, size: 15),
                        ),
                        onPressed: () => _openHfExplorer(
                          initialRepo: 'LiquidAI/LFM3-VL-2B-GGUF',
                        ),
                        child: Text(s.t('download_now')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ShadButton.outline(
                        leading: const Padding(
                          padding: EdgeInsets.only(right: 6),
                          child: Icon(LucideIcons.fileText, size: 15),
                        ),
                        onPressed: () => _openHfExplorer(
                          initialRepo: 'Qwen/Qwen2.5-1.5B-Instruct-GGUF',
                        ),
                        child: const Text('Text Only (1.5B)'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // 2. Recommended Orchestrator / Decision Model (d1-omni-600M)
        ShadCard(
          title: Row(
            children: [
              const Icon(LucideIcons.gitBranch,
                  size: 18, color: AppTheme.primaryIndigo),
              const SizedBox(width: 8),
              const Expanded(child: Text('Orchestrator: LiquidAI d1-omni-600M')),
              const ShadBadge.secondary(child: Text('Router')),
            ],
          ),
          description: Text(
            s.isFr
                ? 'Route automatiquement les discussions simples vs questions instruments & RAG. Vous pouvez aussi le configurer plus tard dans Paramètres.'
                : 'Automatically routes casual talk vs instrument/RAG queries. You can also configure or download this later in Settings.',
          ),
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              children: [
                Expanded(
                  child: ShadButton.secondary(
                    leading: const Padding(
                      padding: EdgeInsets.only(right: 6),
                      child: Icon(LucideIcons.download, size: 15),
                    ),
                    onPressed: () => _openHfExplorer(
                      initialRepo: 'LiquidAI/d1-omni-600M-GGUF',
                    ),
                    child: Text(s.t('download_now')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ShadButton.outline(
                    leading: const Padding(
                      padding: EdgeInsets.only(right: 6),
                      child: Icon(LucideIcons.globe, size: 15),
                    ),
                    onPressed: () => _openHfExplorer(),
                    child: const Text('All HF Models'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Quick local GGUF file pickers by role
        ShadCard(
          title: Text(s.t('pick_local_model')),
          description: Text(
            widget.appState.strings.isFr
                ? 'Sélectionnez un fichier .gguf déjà présent sur votre appareil.'
                : 'Already downloaded GGUF files on this device? Pick them directly.',
          ),
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ShadButton.secondary(
                  size: ShadButtonSize.sm,
                  onPressed: () => _pickLocalGguf(ModelRole.vision),
                  child: const Text('+ Text + Image (VL)'),
                ),
                ShadButton.secondary(
                  size: ShadButtonSize.sm,
                  onPressed: () => _pickLocalGguf(ModelRole.text),
                  child: const Text('+ Text Only'),
                ),
                ShadButton.secondary(
                  size: ShadButtonSize.sm,
                  onPressed: () => _pickLocalGguf(ModelRole.embedding),
                  child: const Text('+ Embedding'),
                ),
                ShadButton.secondary(
                  size: ShadButtonSize.sm,
                  onPressed: () => _pickLocalGguf(ModelRole.decision),
                  child: const Text('+ Decision'),
                ),
              ],
            ),
          ),
        ),

        if (installed.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            '${installed.length} model(s) ready',
            style: theme.textTheme.small.copyWith(color: AppTheme.accentEmerald),
          ),
          const SizedBox(height: 6),
          ...installed.map(
            (m) => ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(LucideIcons.checkCircle2,
                  color: AppTheme.accentEmerald, size: 18),
              title: Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text('${m.role.label} • ${m.quantization}'),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildFinishStep(BuildContext context) {
    final s = widget.appState.strings;
    final theme = ShadTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          s.isFr ? 'Prêt à démarrer' : 'Ready to Launch',
          style: theme.textTheme.h3.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Text(
          s.isFr
              ? 'Choisissez comment initialiser votre base locale ToStore.'
              : 'Choose how to initialize your local ToStore workspace.',
          style: theme.textTheme.muted,
        ),
        const SizedBox(height: 20),
        GestureDetector(
          onTap: () => setState(() => _loadDemo = true),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: theme.colorScheme.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: _loadDemo
                    ? AppTheme.primaryIndigo
                    : theme.colorScheme.border,
                width: _loadDemo ? 2 : 1,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  LucideIcons.database,
                  color: _loadDemo
                      ? AppTheme.primaryIndigo
                      : theme.colorScheme.mutedForeground,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.t('load_demo_data'), style: theme.textTheme.large),
                      const SizedBox(height: 4),
                      Text(s.t('load_demo_desc'), style: theme.textTheme.muted),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        GestureDetector(
          onTap: () => setState(() => _loadDemo = false),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: theme.colorScheme.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: !_loadDemo
                    ? AppTheme.primaryIndigo
                    : theme.colorScheme.border,
                width: !_loadDemo ? 2 : 1,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  LucideIcons.folderPlus,
                  color: !_loadDemo
                      ? AppTheme.primaryIndigo
                      : theme.colorScheme.mutedForeground,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(s.t('start_empty'), style: theme.textTheme.large),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
