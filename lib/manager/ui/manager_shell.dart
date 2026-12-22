import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/ui/responsive.dart';
import '../../ui/widgets/dokotrak_logo.dart';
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

        final isDesktop = Responsive.isDesktop(context);
        final isTablet = Responsive.isTablet(context);
        final isMobile = Responsive.isMobile(context);

        return Scaffold(
          backgroundColor: theme.colorScheme.background,
          bottomNavigationBar: isMobile
              ? Container(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.card,
                    border: Border(
                      top: BorderSide(color: theme.colorScheme.border),
                    ),
                  ),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: SafeArea(
                    top: false,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _mobileNavBtn(
                          context,
                          0,
                          LucideIcons.layoutDashboard,
                          'Overview',
                        ),
                        _mobileNavBtn(
                          context,
                          1,
                          LucideIcons.briefcase,
                          'Workspaces',
                        ),
                        _mobileNavBtn(
                          context,
                          2,
                          LucideIcons.keyRound,
                          'Licenses',
                        ),
                        _mobileNavBtn(
                          context,
                          3,
                          LucideIcons.settings,
                          'Settings',
                        ),
                      ],
                    ),
                  ),
                )
              : null,
          body: Row(
            children: [
              // Desktop full sidebar (>=1024px) or Tablet compact icon rail (640-1023px)
              if (isDesktop || isTablet)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: isDesktop ? 244 : 76,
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
                        padding: EdgeInsets.fromLTRB(
                          isDesktop ? 16 : 12,
                          18,
                          isDesktop ? 16 : 12,
                          14,
                        ),
                        child: Row(
                          mainAxisAlignment: isDesktop
                              ? MainAxisAlignment.start
                              : MainAxisAlignment.center,
                          children: [
                            const DokoTrakLogo(
                              size: 38,
                              borderRadius: 10,
                              padding: 4,
                            ),
                            if (isDesktop) ...[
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
                                        color:
                                            theme.colorScheme.mutedForeground,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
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
                        compact: !isDesktop,
                      ),
                      _navItem(
                        context,
                        index: 1,
                        icon: LucideIcons.briefcase,
                        label: 'Workspaces',
                        badge: '${manager.workspaces.length}',
                        compact: !isDesktop,
                      ),
                      _navItem(
                        context,
                        index: 2,
                        icon: LucideIcons.keyRound,
                        label: 'Licenses',
                        badge: '${manager.activeLicensesCount}',
                        compact: !isDesktop,
                      ),
                      _navItem(
                        context,
                        index: 3,
                        icon: LucideIcons.settings,
                        label: 'Settings',
                        compact: !isDesktop,
                      ),

                      const Spacer(),
                      Divider(height: 1, color: theme.colorScheme.border),
                      Padding(
                        padding: EdgeInsets.all(isDesktop ? 14 : 10),
                        child: Column(
                          crossAxisAlignment: isDesktop
                              ? CrossAxisAlignment.start
                              : CrossAxisAlignment.center,
                          children: [
                            Wrap(
                              spacing: 4,
                              runSpacing: 4,
                              alignment: isDesktop
                                  ? WrapAlignment.start
                                  : WrapAlignment.center,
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
                            if (isDesktop) ...[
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

  Widget _mobileNavBtn(
    BuildContext context,
    int index,
    IconData icon,
    String label,
  ) {
    final active = manager.navIndex == index;
    final theme = ShadTheme.of(context);
    final color =
        active ? AppTheme.primaryIndigo : theme.colorScheme.mutedForeground;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => manager.setNavIndex(index),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _navItem(
    BuildContext context, {
    required int index,
    required IconData icon,
    required String label,
    String? badge,
    bool compact = false,
  }) {
    final active = manager.navIndex == index;
    final theme = ShadTheme.of(context);
    final content = Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 12,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: active
            ? AppTheme.primaryIndigo.withValues(alpha: 0.16)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
      ),
      child: compact
          ? Center(
              child: Icon(
                icon,
                size: 19,
                color: active
                    ? AppTheme.primaryIndigo
                    : theme.colorScheme.mutedForeground,
              ),
            )
          : Row(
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
    );
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10, vertical: 3),
      child: Tooltip(
        message: compact ? label : '',
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => manager.setNavIndex(index),
          child: content,
        ),
      ),
    );
  }
}
