import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/ui/responsive.dart';
import '../../state/app_state.dart';
import '../chat/chat_screen.dart';
import '../home/home_screen.dart';
import '../profile/profile_screen.dart';
import '../settings/settings_screen.dart';
import '../widgets/dokotrak_logo.dart';
import 'semantic_search_modal.dart';

class MainShell extends StatefulWidget {
  final AppState appState;
  const MainShell({super.key, required this.appState});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SettingsScreen(appState: widget.appState),
      ),
    );
  }

  void _openSearchModal() {
    SemanticSearchModal.open(context, widget.appState);
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.appState;
    final s = state.strings;
    final theme = ShadTheme.of(context);
    final isDark = state.themeMode == ThemeMode.dark;
    final hasQuery = state.globalSearchQuery.isNotEmpty;

    return Scaffold(
      backgroundColor: theme.colorScheme.background,
      body: SafeArea(
        child: Column(
          children: [
            // TOP NAVBAR: Brand Logo + App Name on Left | Search Trigger | Theme | Language | Settings
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: Responsive.isMobile(context) ? 12 : 20,
                vertical: 10,
              ),
              decoration: BoxDecoration(
                color: theme.colorScheme.card,
                border: Border(
                  bottom: BorderSide(color: theme.colorScheme.border),
                ),
              ),
              child: Row(
                children: [
                  // App Logo & Name on the left
                  GestureDetector(
                    onTap: () => state.setTab(0),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const DokoTrakLogo(size: 32, borderRadius: 9, padding: 3),
                        const SizedBox(width: 8),
                        Text(
                          s.t('app_name'),
                          style: theme.textTheme.large.copyWith(
                            fontWeight: FontWeight.bold,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),

                  // Clickable Search Bar Pill -> Opens Semantic Search Modal
                  Expanded(
                    child: InkWell(
                      onTap: _openSearchModal,
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        height: 36,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.background,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: hasQuery
                                ? AppTheme.primaryIndigo
                                : theme.colorScheme.border,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              LucideIcons.search,
                              size: 14,
                              color: hasQuery
                                  ? AppTheme.primaryIndigo
                                  : theme.colorScheme.mutedForeground,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                hasQuery
                                    ? state.globalSearchQuery
                                    : (s.isFr ? 'Rechercher...' : 'Search...'),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: hasQuery
                                      ? theme.colorScheme.foreground
                                      : theme.colorScheme.mutedForeground,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (hasQuery)
                              GestureDetector(
                                onTap: () => state.setGlobalSearch(''),
                                child: Icon(
                                  LucideIcons.x,
                                  size: 14,
                                  color: theme.colorScheme.mutedForeground,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),

                  // Theme Day/Night Switcher
                  ShadIconButton.ghost(
                    icon: Icon(
                      isDark ? LucideIcons.sun : LucideIcons.moon,
                      size: 17,
                      color: isDark
                          ? AppTheme.accentAmber
                          : AppTheme.primaryIndigo,
                    ),
                    onPressed: state.toggleTheme,
                  ),

                  // Language i18n Switcher
                  InkWell(
                    onTap: state.toggleLanguage,
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.secondary,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: theme.colorScheme.border),
                      ),
                      child: Text(
                        state.language.toUpperCase(),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.foreground,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 2),

                  // Settings Button
                  ShadIconButton.ghost(
                    icon: Icon(
                      LucideIcons.settings,
                      size: 17,
                      color: theme.colorScheme.foreground,
                    ),
                    onPressed: _openSettings,
                  ),
                ],
              ),
            ),

            // Active Download / Indexing slim status banner
            if (state.isIndexing ||
                state.isLoadingModel ||
                state.activeDownloads.values.any((d) => !d.isCompleted))
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                color: AppTheme.primaryIndigo.withValues(alpha: 0.14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (state.isIndexing || state.isLoadingModel)
                      Row(
                        children: [
                          const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              state.isLoadingModel
                                  ? (state.modelStatusMessage ??
                                      'Loading model...')
                                  : 'Indexing documents for RAG (${(state.indexingProgress * 100).round()}%)...',
                              style: const TextStyle(fontSize: 12),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ...state.activeDownloads.values
                        .where((d) => !d.isCompleted)
                        .map(
                          (d) => Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${d.fileName} • ${(d.fraction * 100).round()}% • ${d.formattedSpeed}',
                                        style: const TextStyle(fontSize: 11),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    GestureDetector(
                                      onTap: () => d.isPaused
                                          ? state.resumeDownload(d.id)
                                          : state.pauseDownload(d.id),
                                      child: Icon(
                                        d.isPaused
                                            ? LucideIcons.play
                                            : LucideIcons.pause,
                                        size: 14,
                                        color: AppTheme.accentCyan,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                LinearProgressIndicator(
                                  value: d.totalBytes > 0 ? d.fraction : null,
                                  minHeight: 3,
                                ),
                              ],
                            ),
                          ),
                        ),
                  ],
                ),
              ),

            // MAIN TAB BODY (NavigationRail on desktop >=880px, BottomBar on mobile/tablet)
            Expanded(
              child: Row(
                children: [
                  if (Responsive.width(context) >= 880)
                    Container(
                      width: 78,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.card,
                        border: Border(
                          right: BorderSide(color: theme.colorScheme.border),
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Column(
                        children: [
                          _RailNavItem(
                            icon: LucideIcons.home,
                            label: s.t('nav_home'),
                            active: state.currentTabIndex == 0,
                            onTap: () => state.setTab(0),
                          ),
                          const SizedBox(height: 8),
                          _RailNavItem(
                            icon: LucideIcons.messageSquare,
                            label: s.t('nav_chat'),
                            active: state.currentTabIndex == 1,
                            onTap: () => state.setTab(1),
                          ),
                          const SizedBox(height: 8),
                          _RailNavItem(
                            icon: LucideIcons.user,
                            label: s.t('nav_profile'),
                            active: state.currentTabIndex == 2,
                            onTap: () => state.setTab(2),
                          ),
                        ],
                      ),
                    ),
                  Expanded(
                    child: IndexedStack(
                      index: state.currentTabIndex,
                      children: [
                        HomeScreen(appState: state),
                        ChatScreen(appState: state),
                        ProfileScreen(
                          appState: state,
                          onOpenSettings: _openSettings,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),

      // BOTTOM NAVIGATION BAR on mobile/compact screens (<880px)
      bottomNavigationBar: Responsive.width(context) >= 880
          ? null
          : Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.card,
                border:
                    Border(top: BorderSide(color: theme.colorScheme.border)),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: SafeArea(
                top: false,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _NavItem(
                      icon: LucideIcons.home,
                      label: s.t('nav_home'),
                      active: state.currentTabIndex == 0,
                      onTap: () => state.setTab(0),
                    ),
                    _NavItem(
                      icon: LucideIcons.messageSquare,
                      label: s.t('nav_chat'),
                      active: state.currentTabIndex == 1,
                      onTap: () => state.setTab(1),
                    ),
                    _NavItem(
                      icon: LucideIcons.user,
                      label: s.t('nav_profile'),
                      active: state.currentTabIndex == 2,
                      onTap: () => state.setTab(2),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _RailNavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _RailNavItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final color = active
        ? AppTheme.primaryIndigo
        : theme.colorScheme.mutedForeground;
    return Tooltip(
      message: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 60,
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: active
                ? AppTheme.primaryIndigo.withValues(alpha: 0.14)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final color = active
        ? AppTheme.primaryIndigo
        : theme.colorScheme.mutedForeground;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        decoration: BoxDecoration(
          color: active
              ? AppTheme.primaryIndigo.withValues(alpha: 0.14)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20, color: color),
            if (active) ...[
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
