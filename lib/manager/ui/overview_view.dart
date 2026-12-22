import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/ui/responsive.dart';
import '../state/manager_state.dart';

class OverviewView extends StatelessWidget {
  final ManagerState manager;
  final VoidCallback onCreateWorkspace;
  final VoidCallback onOpenLicenses;

  const OverviewView({
    super.key,
    required this.manager,
    required this.onCreateWorkspace,
    required this.onOpenLicenses,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final fmt = DateFormat('yyyy-MM-dd HH:mm');

    return ResponsiveCenter(
      maxWidth: 1480,
      child: ListView(
        padding: Responsive.pagePadding(context),
        children: [
          // Header
          Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Overview Dashboard',
                      style:
                          TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Prepare customer workspaces, index industrial docs, test AI chat, and ship ready-to-import .dokotrak bundles + license keys.',
                      style: TextStyle(
                        fontSize: 13,
                        color: theme.colorScheme.mutedForeground,
                      ),
                    ),
                  ],
                ),
              ),
              ShadButton(
                onPressed: onCreateWorkspace,
                leading: const Icon(LucideIcons.folderPlus, size: 15),
                child: const Text('New Workspace'),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Responsive KPI Cards (1 -> 2 -> 3 -> 4 columns dynamically)
          GridView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: Responsive.kpiGrid(context),
            children: [
              _kpiCard(
                context,
                title: 'Customer Workspaces',
                value: '${manager.workspaces.length}',
                subtitle: '${manager.totalCatalogs} catalogs total',
                icon: LucideIcons.briefcase,
                accent: AppTheme.primaryIndigo,
              ),
              _kpiCard(
                context,
                title: 'Total Instruments',
                value: '${manager.totalInstruments}',
                subtitle: '${manager.totalFiles} attached documents',
                icon: LucideIcons.gauge,
                accent: AppTheme.accentCyan,
              ),
              _kpiCard(
                context,
                title: 'Active Licenses',
                value: '${manager.activeLicensesCount}',
                subtitle: '${manager.licenses.length} issued in registry',
                icon: LucideIcons.keyRound,
                accent: AppTheme.accentEmerald,
              ),
              _kpiCard(
                context,
                title: 'Shared Models Cache',
                value: manager.useSharedModelsCache ? 'Enabled' : 'Per-WS',
                subtitle: 'GGUF reuse across workspaces',
                icon: LucideIcons.cpu,
                accent: Colors.amberAccent,
              ),
            ],
          ),
        const SizedBox(height: 22),

        // Quick Actions Bar
        ShadCard(
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'Quick Actions:',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              ShadButton.outline(
                size: ShadButtonSize.sm,
                onPressed: onCreateWorkspace,
                leading: const Icon(LucideIcons.plus, size: 14),
                child: const Text('Create Customer Workspace'),
              ),
              ShadButton.outline(
                size: ShadButtonSize.sm,
                onPressed: onOpenLicenses,
                leading: const Icon(LucideIcons.keyRound, size: 14),
                child: const Text('Issue License Key'),
              ),
              ShadButton.outline(
                size: ShadButtonSize.sm,
                onPressed: () async {
                  final out = await manager.exportGlobalWorkspacesSuite();
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Exported suite: ${out.path}')),
                  );
                },
                leading: const Icon(LucideIcons.archive, size: 14),
                child: const Text('Export .workspaces.dokotrak'),
              ),
              ShadButton.outline(
                size: ShadButtonSize.sm,
                onPressed: () async {
                  final picked = await FilePicker.pickFile(type: FileType.any);
                  if (picked == null || picked.path == null) return;
                  await manager.importGlobalWorkspacesSuite(File(picked.path!));
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Restored global workspaces suite.'),
                    ),
                  );
                },
                leading: const Icon(LucideIcons.folderInput, size: 14),
                child: const Text('Import Suite'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),

        // Recent Workspaces + Recent Licenses
        LayoutBuilder(
          builder: (context, constraints) {
            final sideBySide = constraints.maxWidth > 860;
            final wsSection = _buildRecentWorkspaces(context, fmt);
            final licSection = _buildRecentLicenses(context, fmt);

            if (sideBySide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: wsSection),
                  const SizedBox(width: 16),
                  Expanded(flex: 2, child: licSection),
                ],
              );
            }
            return Column(
              children: [
                wsSection,
                const SizedBox(height: 16),
                licSection,
              ],
            );
          },
        ),
      ],
      ),
    );
  }

  Widget _kpiCard(
    BuildContext context, {
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color accent,
  }) {
    final theme = ShadTheme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.colorScheme.border),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: accent, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 11,
                    color: theme.colorScheme.mutedForeground,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    color: theme.colorScheme.mutedForeground,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentWorkspaces(BuildContext context, DateFormat fmt) {
    final theme = ShadTheme.of(context);
    final recent = manager.workspaces.take(5).toList();
    return ShadCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Recent Customer Workspaces',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              ShadButton.ghost(
                size: ShadButtonSize.sm,
                onPressed: () => manager.setNavIndex(1),
                child: const Text('View All →'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (recent.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  'No workspaces yet. Create your first customer workspace to start indexing catalogs & instruments.',
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.mutedForeground,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else
            ...recent.map((ws) => Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.background,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: theme.colorScheme.border),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color:
                              AppTheme.primaryIndigo.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(LucideIcons.building2,
                            size: 16, color: AppTheme.primaryIndigo),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${ws.customerName} — ${ws.name}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600, fontSize: 13),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '${ws.catalogCount} catalogs • ${ws.instrumentCount} instruments • ${ws.fileCount} docs • Updated ${fmt.format(DateTime.fromMillisecondsSinceEpoch(ws.updatedAt))}',
                              style: TextStyle(
                                fontSize: 11,
                                color: theme.colorScheme.mutedForeground,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      ShadButton(
                        size: ShadButtonSize.sm,
                        onPressed: () => manager.openWorkspace(ws),
                        child: const Text('Open'),
                      ),
                    ],
                  ),
                )),
        ],
      ),
    );
  }

  Widget _buildRecentLicenses(BuildContext context, DateFormat fmt) {
    final theme = ShadTheme.of(context);
    final recent = manager.licenses.take(5).toList();
    return ShadCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Recent License Keys',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              ShadButton.ghost(
                size: ShadButtonSize.sm,
                onPressed: onOpenLicenses,
                child: const Text('Manage →'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (recent.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  'No licenses issued yet.',
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.mutedForeground,
                  ),
                ),
              ),
            )
          else
            ...recent.map((lic) => Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.background,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: theme.colorScheme.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              lic.customerName.isEmpty
                                  ? 'Unnamed Customer'
                                  : lic.customerName,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600, fontSize: 12),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          _statusBadge(lic.effectiveStatus),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        lic.key,
                        style: const TextStyle(
                            fontFamily: 'monospace', fontSize: 11),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        lic.isPerpetual
                            ? 'Perpetual'
                            : 'Expires: ${lic.expiresAtMs != null ? fmt.format(DateTime.fromMillisecondsSinceEpoch(lic.expiresAtMs!, isUtc: true)) : '-'} UTC',
                        style: TextStyle(
                          fontSize: 10,
                          color: theme.colorScheme.mutedForeground,
                        ),
                      ),
                    ],
                  ),
                )),
        ],
      ),
    );
  }

  Widget _statusBadge(String status) {
    final color = status == 'active'
        ? AppTheme.accentEmerald
        : (status == 'revoked' ? Colors.redAccent : Colors.orangeAccent);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        status.toUpperCase(),
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
