import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/ui/responsive.dart';
import '../../core/utils/storage_path_resolver.dart';
import '../services/manager_store_service.dart';
import '../state/manager_state.dart';

class ManagerSettingsView extends StatefulWidget {
  final ManagerState manager;

  const ManagerSettingsView({super.key, required this.manager});

  @override
  State<ManagerSettingsView> createState() => _ManagerSettingsViewState();
}

class _ManagerSettingsViewState extends State<ManagerSettingsView> {
  bool _busy = false;

  Future<void> _exportSuite() async {
    setState(() => _busy = true);
    try {
      final out = await widget.manager.exportGlobalWorkspacesSuite();
      final bytes = await out.readAsBytes();
      final savedUri = await FilePicker.saveFile(
        dialogTitle: 'Export Global Workspaces Suite (.workspaces.dokotrak)',
        fileName: 'dokotrak_all.workspaces.dokotrak',
        bytes: bytes,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Exported global suite: ${savedUri?.toFilePath() ?? out.path}',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Export failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importSuite() async {
    final picked = await FilePicker.pickFile(type: FileType.any);
    if (picked == null || picked.path == null) return;
    setState(() => _busy = true);
    try {
      await widget.manager.importGlobalWorkspacesSuite(File(picked.path!));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Restored ${widget.manager.workspaces.length} workspaces & ${widget.manager.licenses.length} license records.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Import failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.manager;
    final theme = ShadTheme.of(context);

    return ResponsiveCenter(
      maxWidth: 1120,
      child: ListView(
        padding: Responsive.pagePadding(context),
        children: [
        const Text(
          'Global Manager Settings',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        Text(
          'Configure global DokoTrak Projects Manager behavior and export/import the entire multi-workspace archive (.workspaces.dokotrak).',
          style: TextStyle(
            fontSize: 13,
            color: theme.colorScheme.mutedForeground,
          ),
        ),
        const SizedBox(height: 20),

        // Global Backup / Restore Card
        ShadCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(LucideIcons.archive,
                      size: 18, color: AppTheme.primaryIndigo),
                  const SizedBox(width: 8),
                  const Text(
                    'Global Workspaces Backup & Restore (.workspaces.dokotrak)',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Packages all ${m.workspaces.length} customer workspaces (databases, uploaded docs, images, preferences) plus all ${m.licenses.length} issued license records into one portable .workspaces.dokotrak file (GGUF models are excluded to keep backups lightweight).',
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.mutedForeground,
                ),
              ),
              const SizedBox(height: 14),
              if (_busy) ...[
                const LinearProgressIndicator(),
                const SizedBox(height: 12),
              ],
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  ShadButton(
                    onPressed: _busy ? null : _exportSuite,
                    leading: const Icon(LucideIcons.download, size: 15),
                    child: const Text('Export .workspaces.dokotrak'),
                  ),
                  ShadButton.outline(
                    onPressed: _busy ? null : _importSuite,
                    leading: const Icon(LucideIcons.upload, size: 15),
                    child: const Text('Restore .workspaces.dokotrak'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Shared GGUF Models & Appearance
        ShadCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Workspace Runtime & Appearance',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: m.useSharedModelsCache,
                onChanged: (v) => m.setUseSharedModelsCache(v),
                title: const Text('Share Local GGUF Models Cache Across Workspaces'),
                subtitle: Text(
                  'Active Models Folder: ${m.effectiveSharedModelsPath}',
                  style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
                ),
              ),
              const SizedBox(height: 8),
              _pathPickerRow(
                context,
                label: 'Global Shared AI Models Directory (GGUF & mmproj)',
                path: m.effectiveSharedModelsPath,
                isCustom: m.globalStoragePaths.modelsRootPath.isNotEmpty,
                onPick: () async {
                  final dir = await FilePicker.getDirectoryPath(
                    dialogTitle: 'Select Global AI Models Directory',
                  );
                  if (dir != null) {
                    await m.updateGlobalStoragePaths(
                      m.globalStoragePaths.copyWith(modelsRootPath: dir),
                    );
                  }
                },
                onReset: () => m.updateGlobalStoragePaths(
                  m.globalStoragePaths.copyWith(modelsRootPath: ''),
                ),
              ),
              const SizedBox(height: 8),
              _pathPickerRow(
                context,
                label: 'Default Media Storage Directory (Images & Docs)',
                path: m.globalStoragePaths.mediaRootPath.isNotEmpty
                    ? m.globalStoragePaths.mediaRootPath
                    : '${m.store.workspacesDir.path}${Platform.pathSeparator}<workspace>${Platform.pathSeparator}data',
                isCustom: m.globalStoragePaths.mediaRootPath.isNotEmpty,
                onPick: () async {
                  final dir = await FilePicker.getDirectoryPath(
                    dialogTitle: 'Select Default Media Directory',
                  );
                  if (dir != null) {
                    await m.updateGlobalStoragePaths(
                      m.globalStoragePaths.copyWith(mediaRootPath: dir),
                    );
                  }
                },
                onReset: () => m.updateGlobalStoragePaths(
                  m.globalStoragePaths.copyWith(mediaRootPath: ''),
                ),
              ),
              const SizedBox(height: 8),
              _pathPickerRow(
                context,
                label: 'Default Data Root Directory (DOKOTRAK_ROOT_PATH)',
                path: m.globalStoragePaths.dataRootPath.isNotEmpty
                    ? m.globalStoragePaths.dataRootPath
                    : (StoragePathResolver.envRootPath ?? m.store.rootDir.path),
                isCustom: m.globalStoragePaths.dataRootPath.isNotEmpty,
                onPick: () async {
                  final dir = await FilePicker.getDirectoryPath(
                    dialogTitle: 'Select Default Data Root Directory',
                  );
                  if (dir != null) {
                    await m.updateGlobalStoragePaths(
                      m.globalStoragePaths.copyWith(dataRootPath: dir),
                    );
                  }
                },
                onReset: () => m.updateGlobalStoragePaths(
                  m.globalStoragePaths.copyWith(dataRootPath: ''),
                ),
              ),
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Appearance Theme'),
                subtitle: Text(m.themeMode == ThemeMode.dark ? 'Dark' : 'Light'),
                trailing: ShadButton.outline(
                  size: ShadButtonSize.sm,
                  onPressed: m.toggleTheme,
                  leading: Icon(
                    m.themeMode == ThemeMode.dark
                        ? LucideIcons.sun
                        : LucideIcons.moon,
                    size: 14,
                  ),
                  child: Text(m.themeMode == ThemeMode.dark
                      ? 'Switch to Light'
                      : 'Switch to Dark'),
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Interface Language'),
                subtitle: Text(m.language.toUpperCase()),
                trailing: ShadButton.outline(
                  size: ShadButtonSize.sm,
                  onPressed: m.toggleLanguage,
                  child: Text('Toggle (${m.language == 'en' ? 'FR' : 'EN'})'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Identity Card
        ShadCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Application Identity',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              _infoRow('Application', ManagerStoreService.appName),
              _infoRow('Package ID', ManagerStoreService.packageId),
              _infoRow('Manager Data Root', m.store.rootDir.path),
              _infoRow('Single-Workspace Format', '.dokotrak (Customer Ship Bundle)'),
              _infoRow('Global Suite Format', '.workspaces.dokotrak (Admin Backup)'),
            ],
          ),
        ),
      ],
      ),
    );
  }

  Widget _pathPickerRow(
    BuildContext context, {
    required String label,
    required String path,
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
                  path,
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

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 190,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
            ),
          ),
        ],
      ),
    );
  }
}
