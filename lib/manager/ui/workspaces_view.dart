import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/ui/responsive.dart';
import '../../ui/widgets/backup_transfer_dialogs.dart';
import '../models/manager_models.dart';
import '../state/manager_state.dart';

class WorkspacesView extends StatefulWidget {
  final ManagerState manager;

  const WorkspacesView({super.key, required this.manager});

  @override
  State<WorkspacesView> createState() => _WorkspacesViewState();
}

class _WorkspacesViewState extends State<WorkspacesView> {
  String _search = '';
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> showCreateWorkspaceDialog({CustomerWorkspace? editing}) async {
    final nameCtrl = TextEditingController(text: editing?.name ?? '');
    final custCtrl = TextEditingController(text: editing?.customerName ?? '');
    final descCtrl = TextEditingController(text: editing?.description ?? '');
    File? initialBundle;
    bool seedDemo = editing == null;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(editing == null
              ? 'Create Customer Workspace'
              : 'Edit Workspace Metadata'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Customer / Enterprise Name *',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  ShadInput(
                    controller: custCtrl,
                    placeholder: const Text('e.g. Sonatrach, TotalEnergies, IAUTEC'),
                  ),
                  const SizedBox(height: 12),
                  const Text('Workspace / Plant Name *',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  ShadInput(
                    controller: nameCtrl,
                    placeholder: const Text('e.g. Unit 14 Refinery Instrumentation'),
                  ),
                  const SizedBox(height: 12),
                  const Text('Description',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  ShadInput(
                    controller: descCtrl,
                    maxLines: 3,
                    placeholder: const Text('Scope, PLC systems, notes...'),
                  ),
                  if (editing == null) ...[
                    const SizedBox(height: 14),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: seedDemo && initialBundle == null,
                      onChanged: initialBundle != null
                          ? null
                          : (v) => setDialogState(() => seedDemo = v ?? false),
                      title: const Text('Pre-populate with sample industrial demo data',
                          style: TextStyle(fontSize: 12)),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        ShadButton.outline(
                          size: ShadButtonSize.sm,
                          onPressed: () async {
                            final picked =
                                await FilePicker.pickFile(type: FileType.any);
                            if (picked != null && picked.path != null) {
                              setDialogState(() {
                                initialBundle = File(picked.path!);
                                seedDemo = false;
                              });
                            }
                          },
                          leading:
                              const Icon(LucideIcons.folderInput, size: 14),
                          child: const Text('Import .dokotrak (Optional)'),
                        ),
                        if (initialBundle != null) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              initialBundle!.uri.pathSegments.last,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ShadButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty ||
                    custCtrl.text.trim().isEmpty) {
                  return;
                }
                Navigator.pop(ctx);
                if (editing == null) {
                  await widget.manager.createWorkspace(
                    name: nameCtrl.text,
                    customerName: custCtrl.text,
                    description: descCtrl.text,
                    initialBackupBundle: initialBundle,
                    seedDemoData: seedDemo,
                  );
                } else {
                  await widget.manager.updateWorkspaceMetadata(
                    editing.id,
                    name: nameCtrl.text,
                    customerName: custCtrl.text,
                    description: descCtrl.text,
                  );
                }
              },
              child: Text(editing == null ? 'Create Workspace' : 'Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _importNewWorkspaceFromBundle() async {
    final picked = await FilePicker.pickFile(type: FileType.any);
    if (picked == null || picked.path == null) return;
    final file = File(picked.path!);
    final baseName = picked.name
        .replaceAll('.dokotrak', '')
        .replaceAll('_', ' ');
    await widget.manager.createWorkspace(
      name: baseName.isEmpty ? 'Imported Workspace' : baseName,
      customerName: 'Imported Customer',
      description: 'Imported from ${picked.name}',
      initialBackupBundle: file,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Imported workspace from ${picked.name}')),
    );
  }

  Future<void> _exportWorkspace(CustomerWorkspace ws) async {
    final opts = await showBackupExportOptionsDialog(context);
    if (opts == null) return;
    final safeName =
        '${ws.customerName}_${ws.name}'.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final out = await widget.manager.exportWorkspaceBundle(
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
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Exported ready-to-ship bundle: ${savedUri?.toFilePath() ?? out.path}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final fmt = DateFormat('yyyy-MM-dd HH:mm');
    final q = _search.trim().toLowerCase();
    final filtered = widget.manager.workspaces.where((w) {
      if (q.isEmpty) return true;
      return '${w.customerName} ${w.name} ${w.description}'
          .toLowerCase()
          .contains(q);
    }).toList();

    return ResponsiveCenter(
      maxWidth: 1520,
      child: ListView(
        padding: Responsive.pagePadding(context),
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Customer Workspaces (${widget.manager.workspaces.length})',
                      style: const TextStyle(
                          fontSize: 22, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Each workspace is fully isolated (own ToStore DB, RAG index, docs & AI preferences) and exports as a portable .dokotrak file.',
                      style: TextStyle(
                        fontSize: 13,
                        color: theme.colorScheme.mutedForeground,
                      ),
                    ),
                  ],
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ShadButton.outline(
                    onPressed: _importNewWorkspaceFromBundle,
                    leading: const Icon(LucideIcons.folderInput, size: 15),
                    child: const Text('Import .dokotrak'),
                  ),
                  ShadButton(
                    onPressed: () => showCreateWorkspaceDialog(),
                    leading: const Icon(LucideIcons.folderPlus, size: 15),
                    child: const Text('New Workspace'),
                  ),
                ],
              ),
            ],
          ),
        const SizedBox(height: 16),

        ShadInput(
          controller: _searchCtrl,
          placeholder:
              const Text('Search workspaces by customer, plant, or notes...'),
          leading: const Padding(
            padding: EdgeInsets.only(right: 6),
            child: Icon(LucideIcons.search, size: 15),
          ),
          onChanged: (v) => setState(() => _search = v),
        ),
        const SizedBox(height: 18),

        if (filtered.isEmpty)
          ShadCard(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 42),
              child: Column(
                children: [
                  const Icon(LucideIcons.briefcase,
                      size: 38, color: AppTheme.primaryIndigo),
                  const SizedBox(height: 12),
                  const Text(
                    'No customer workspaces found',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Create a workspace or import a customer .dokotrak backup to configure catalogs, instruments, RAG, and AI models.',
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.mutedForeground,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  ShadButton(
                    onPressed: () => showCreateWorkspaceDialog(),
                    leading: const Icon(LucideIcons.plus, size: 15),
                    child: const Text('Create First Workspace'),
                  ),
                ],
              ),
            ),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: Responsive.workspaceGrid(context),
            itemCount: filtered.length,
            itemBuilder: (context, idx) {
              final ws = filtered[idx];
              return Container(
                    padding: const EdgeInsets.all(16),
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
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: AppTheme.primaryIndigo
                                    .withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                ws.customerName,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.primaryIndigo,
                                ),
                              ),
                            ),
                            const Spacer(),
                            IconButton(
                              tooltip: 'Edit metadata',
                              icon: const Icon(LucideIcons.pencil, size: 15),
                              onPressed: () =>
                                  showCreateWorkspaceDialog(editing: ws),
                            ),
                            IconButton(
                              tooltip: 'Delete workspace',
                              icon: const Icon(LucideIcons.trash2,
                                  size: 15, color: Colors.redAccent),
                              onPressed: () async {
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: const Text('Delete Workspace?'),
                                    content: Text(
                                      'Permanently delete "${ws.customerName} — ${ws.name}" and all its local DB/files?',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, false),
                                        child: const Text('Cancel'),
                                      ),
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, true),
                                        child: const Text('Delete',
                                            style: TextStyle(
                                                color: Colors.redAccent)),
                                      ),
                                    ],
                                  ),
                                );
                                if (ok == true) {
                                  await widget.manager.deleteWorkspace(ws.id);
                                }
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          ws.name,
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          ws.description.isEmpty
                              ? 'No description provided.'
                              : ws.description,
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.mutedForeground,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const Spacer(),
                        Wrap(
                          spacing: 10,
                          runSpacing: 4,
                          children: [
                            _statChip(LucideIcons.folderTree,
                                '${ws.catalogCount} catalogs'),
                            _statChip(LucideIcons.gauge,
                                '${ws.instrumentCount} instruments'),
                            _statChip(LucideIcons.fileText,
                                '${ws.fileCount} docs'),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          ws.lastExportedAt != null
                              ? 'Last exported: ${fmt.format(DateTime.fromMillisecondsSinceEpoch(ws.lastExportedAt!))}'
                              : 'Updated: ${fmt.format(DateTime.fromMillisecondsSinceEpoch(ws.updatedAt))}',
                          style: TextStyle(
                            fontSize: 10,
                            color: theme.colorScheme.mutedForeground,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: ShadButton(
                                size: ShadButtonSize.sm,
                                onPressed: () =>
                                    widget.manager.openWorkspace(ws),
                                leading: const Icon(LucideIcons.arrowRight,
                                    size: 14),
                                child: const Text('Enter Workspace'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ShadButton.outline(
                              size: ShadButtonSize.sm,
                              onPressed: () => _exportWorkspace(ws),
                              leading:
                                  const Icon(LucideIcons.download, size: 14),
                              child: const Text('Export'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
      ],
      ),
    );
  }

  Widget _statChip(IconData icon, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: AppTheme.accentCyan),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11)),
      ],
    );
  }
}
