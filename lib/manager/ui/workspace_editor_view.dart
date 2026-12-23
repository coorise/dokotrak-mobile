import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/ui/responsive.dart';
import '../../ui/shell/main_shell.dart';
import '../../ui/widgets/backup_transfer_dialogs.dart';
import '../state/manager_state.dart';

/// Displays the full DokoTrak single-workspace UI (`MainShell` — Home, AI Chat,
/// Profile, Settings with Catalogs/Instruments, Bulk Import, Models & RAG)
/// inside an isolated customer workspace, wrapped with a top Projects Manager
/// breadcrumb bar for instant Export/Import and returning to the Workspaces list.
class WorkspaceEditorView extends StatelessWidget {
  final ManagerState manager;

  const WorkspaceEditorView({super.key, required this.manager});

  @override
  Widget build(BuildContext context) {
    final ws = manager.activeWorkspace!;
    final appState = manager.activeWorkspaceState!;
    final theme = ShadTheme.of(context);

    return Column(
      children: [
        // Top Admin Workspace Breadcrumb Bar (responsive on mobile & desktop)
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: Responsive.isMobile(context) ? 10 : 16,
            vertical: 8,
          ),
          decoration: BoxDecoration(
            color: AppTheme.primaryIndigo.withValues(alpha: 0.14),
            border: Border(bottom: BorderSide(color: theme.colorScheme.border)),
          ),
          child: Row(
            children: [
              ShadButton.outline(
                size: ShadButtonSize.sm,
                onPressed: manager.exitWorkspace,
                leading: const Icon(LucideIcons.arrowLeft, size: 14),
                child: Text(Responsive.isMobile(context) ? 'Back' : 'Back to Workspaces'),
              ),
              const SizedBox(width: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppTheme.primaryIndigo,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  ws.customerName,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  ws.name,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ShadButton.outline(
                size: ShadButtonSize.sm,
                onPressed: () async {
                  final picked = await FilePicker.pickFile(type: FileType.any);
                  if (picked == null || picked.path == null) return;
                  final bundle = File(picked.path!);
                  final manifest = await appState.storageService
                      .inspectBackupManifest(bundle);
                  if (!context.mounted) return;
                  final opts = await showBackupImportOptionsDialog(
                    context,
                    currentMediaPath: appState.storageService.mediaRootDir.path,
                    currentModelsPath: appState.storageService.modelsDir.path,
                    manifest: manifest,
                  );
                  if (opts == null) return;
                  await manager.importBackupIntoActiveWorkspace(
                    bundle,
                    overrideMediaRootPath: opts.overrideMediaRootPath,
                    overrideModelsRootPath: opts.overrideModelsRootPath,
                  );
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Restored .dokotrak backup & refactored all media/model paths.',
                      ),
                    ),
                  );
                },
                leading: const Icon(LucideIcons.folderInput, size: 14),
                child: const Text('Import .dokotrak'),
              ),
              const SizedBox(width: 8),
              ShadButton(
                size: ShadButtonSize.sm,
                onPressed: () async {
                  final opts = await showBackupExportOptionsDialog(context);
                  if (opts == null) return;
                  final safeName = '${ws.customerName}_${ws.name}'
                      .replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
                  final out = await manager.exportWorkspaceBundle(
                    ws,
                    includeMedia: opts.includeMedia,
                    targetMediaPathHint: opts.targetMediaPathHint,
                    targetModelsPathHint: opts.targetModelsPathHint,
                  );
                  final bytes = await out.readAsBytes();
                  final savedUri = await FilePicker.saveFile(
                    dialogTitle: 'Export Customer Workspace (.dokotrak)',
                    fileName: '$safeName.dokotrak',
                    bytes: bytes,
                  );
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Ship-ready bundle exported: ${savedUri?.toFilePath() ?? out.path}',
                      ),
                    ),
                  );
                },
                leading: const Icon(LucideIcons.download, size: 14),
                child: const Text('Export .dokotrak'),
              ),
            ],
          ),
        ),

        // Full DokoTrak App UI scoped to this customer workspace
        Expanded(
          child: MainShell(appState: appState),
        ),
      ],
    );
  }
}
