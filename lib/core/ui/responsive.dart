import 'package:material_ui/material_ui.dart';

/// Shared responsive layout helpers for Mobile (<640), Tablet (640-1023),
/// Desktop (1024-1439), and Wide Desktop (>=1440).
class Responsive {
  static const double mobileMax = 640;
  static const double tabletMax = 1024;
  static const double wideDesktopMin = 1440;

  static double width(BuildContext context) => MediaQuery.sizeOf(context).width;

  static bool isMobile(BuildContext context) => width(context) < mobileMax;

  static bool isTablet(BuildContext context) {
    final w = width(context);
    return w >= mobileMax && w < tabletMax;
  }

  static bool isDesktop(BuildContext context) => width(context) >= tabletMax;

  static bool isWideDesktop(BuildContext context) =>
      width(context) >= wideDesktopMin;

  /// Adaptive page padding: compact on mobile, generous on tablet/desktop.
  static EdgeInsets pagePadding(BuildContext context) {
    final w = width(context);
    if (w >= wideDesktopMin) {
      return const EdgeInsets.symmetric(horizontal: 32, vertical: 22);
    }
    if (w >= tabletMax) {
      return const EdgeInsets.symmetric(horizontal: 24, vertical: 18);
    }
    if (w >= mobileMax) {
      return const EdgeInsets.symmetric(horizontal: 20, vertical: 16);
    }
    return const EdgeInsets.all(14);
  }

  /// Adaptive horizontal spacing between cards.
  static double gridSpacing(BuildContext context) =>
      isMobile(context) ? 10 : 14;

  /// Responsive grid delegate for Instrument cards (2 cols on mobile, 3 on tablet,
  /// 4 on desktop, 5+ on wide monitors) with consistent card height.
  static SliverGridDelegateWithMaxCrossAxisExtent instrumentGrid(
    BuildContext context, {
    double cardHeight = 236,
  }) {
    final w = width(context);
    final maxExtent = w < mobileMax ? 220.0 : (w < tabletMax ? 250.0 : 275.0);
    final gap = gridSpacing(context);
    return SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: maxExtent,
      crossAxisSpacing: gap,
      mainAxisSpacing: gap,
      mainAxisExtent: cardHeight,
    );
  }

  /// Responsive grid delegate for Catalog cards / chips.
  static SliverGridDelegateWithMaxCrossAxisExtent catalogGrid(
    BuildContext context, {
    double cardHeight = 124,
  }) {
    final w = width(context);
    final maxExtent = w < mobileMax ? 220.0 : 280.0;
    final gap = gridSpacing(context);
    return SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: maxExtent,
      crossAxisSpacing: gap,
      mainAxisSpacing: gap,
      mainAxisExtent: cardHeight,
    );
  }

  /// Responsive grid delegate for Customer Workspace cards in Projects Manager.
  static SliverGridDelegateWithMaxCrossAxisExtent workspaceGrid(
    BuildContext context,
  ) {
    final gap = gridSpacing(context);
    return SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: 380,
      crossAxisSpacing: gap,
      mainAxisSpacing: gap,
      mainAxisExtent: 248,
    );
  }

  /// Responsive grid delegate for Dashboard KPI cards.
  static SliverGridDelegateWithMaxCrossAxisExtent kpiGrid(
    BuildContext context,
  ) {
    final gap = gridSpacing(context);
    return SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: 320,
      crossAxisSpacing: gap,
      mainAxisSpacing: gap,
      mainAxisExtent: 108,
    );
  }
}

/// Centers content on wide screens while keeping full width on mobile/tablet.
class ResponsiveCenter extends StatelessWidget {
  final Widget child;
  final double maxWidth;

  const ResponsiveCenter({
    super.key,
    required this.child,
    this.maxWidth = 1440,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
