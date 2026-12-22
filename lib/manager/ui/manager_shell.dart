import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../core/theme/app_theme.dart';
import '../services/manager_store_service.dart';
import '../state/manager_state.dart';
import 'licenses_view.dart';
import 'manager_settings_view.dart';
import 'overview_view.dart';
import 'workspace_editor_view.dart';
import 'workspaces_view.dart';

class ManagerShell extends StatelessWidget {
  final ManagerState manager;

  const ManagerShell({super.key, required this.manager});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: manager,
      builder: (context, _) {
        final theme = ShadTheme.of(context);

        // If admin entered a specific customer workspace, render the full
        // DokoTrak single-workspace UI with top admin bar!
        if (manager.activeWorkspace != null &&
            manager.activeWorkspaceState != null) {
          return Scaffold(
            backgroundColor: theme.colorScheme.background,
            body: WorkspaceEditorView(manager: manager),
          );
        }

        return Scaffold(
          backgroundColor: theme.colorScheme.background,
          body: Row(
            children: [
              // Desktop Left Sidebar
              Container(
                width: 244,
                decoration: BoxDecoration(
                  color: theme.colorScheme.card,
                  border: Border(
                    right: BorderSide(color: theme.colorScheme.border),
                  ),
                ),
                child: Column(
                  children: [
                    // Brand Header
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [
                                  AppTheme.primaryIndigo,
                                  AppTheme.accentCyan,
                                ],
                              ),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(LucideIcons.layers,
                                color: Colors.white, size: 19),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'DokoTrak',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                                Text(
                                  'Projects Manager',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: theme.colorScheme.mutedForeground,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: theme.colorScheme.border),
                    const SizedBox(height: 10),

                    // Sidebar Navigation Items
                    _navItem(
                      context,
                      index: 0,
                      icon: LucideIcons.layoutDashboard,
                      label: 'Overview',
                    ),
                    _navItem(
                      context,
                      index: 1,
                      icon: LucideIcons.briefcase,
                      label: 'Workspaces',
                      badge: '${manager.workspaces.length}',
                    ),
                    _navItem(
                      context,
                      index: 2,
                      icon: LucideIcons.keyRound,
                      label: 'Licenses',
                      badge: '${manager.activeLicensesCount}',
                    ),
                    _navItem(
                      context,
                      index: 3,
                      icon: LucideIcons.settings,
                      label: 'Settings',
                    ),

                    const Spacer(),
                    Divider(height: 1, color: theme.colorScheme.border),
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              IconButton(
                                tooltip: 'Toggle Theme',
                                icon: Icon(
                                  manager.themeMode == ThemeMode.dark
                                      ? LucideIcons.sun
                                      : LucideIcons.moon,
                                  size: 16,
                                ),
                                onPressed: manager.toggleTheme,
                              ),
                              ShadButton.outline(
                                size: ShadButtonSize.sm,
                                onPressed: manager.toggleLanguage,
                                child: Text(manager.language.toUpperCase()),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            ManagerStoreService.packageId,
                            style: TextStyle(
                              fontSize: 10,
                              fontFamily: 'monospace',
                              color: theme.colorScheme.mutedForeground,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Main Content Area
              Expanded(
                child: Stack(
                  children: [
                    IndexedStack(
                      index: manager.navIndex,
                      children: [
                        OverviewView(
                          manager: manager,
                          onCreateWorkspace: () => manager.setNavIndex(1),
                          onOpenLicenses: () => manager.setNavIndex(2),
                        ),
                        WorkspacesView(manager: manager),
                        LicensesView(manager: manager),
                        ManagerSettingsView(manager: manager),
                      ],
                    ),
                    if (manager.isOpeningWorkspace)
                      Container(
                        color: Colors.black54,
                        child: const Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircularProgressIndicator(),
                              SizedBox(height: 12),
                              Text(
                                'Opening isolated customer workspace...',
                                style: TextStyle(color: Colors.white),
                              ),
                            ],
                          ),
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

  Widget _navItem(
    BuildContext context, {
    required int index,
    required IconData icon,
    required String label,
    String? badge,
  }) {
    final active = manager.navIndex == index;
    final theme = ShadTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => manager.setNavIndex(index),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: active
                ? AppTheme.primaryIndigo.withValues(alpha: 0.16)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 17,
                color: active
                    ? AppTheme.primaryIndigo
                    : theme.colorScheme.mutedForeground,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    color: active
                        ? AppTheme.primaryIndigo
                        : theme.colorScheme.foreground,
                  ),
                ),
              ),
              if (badge != null)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.background,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    badge,
                    style: const TextStyle(fontSize: 10),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
