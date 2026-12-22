import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'core/theme/app_theme.dart';
import 'manager/services/manager_store_service.dart';
import 'manager/state/manager_state.dart';
import 'manager/ui/manager_shell.dart';

/// Standalone entrypoint for **DokoTrak Projects Manager**
/// (`com.iautec.dokotrak.manager`) — Desktop multi-workspace & license admin.
///
/// Run on Windows / macOS / Linux:
///   flutter run -d windows -t lib/main_manager.dart
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final manager = ManagerState();
  await manager.init();
  runApp(DokoTrakManagerApp(manager: manager));
}

class DokoTrakManagerApp extends StatelessWidget {
  final ManagerState manager;

  const DokoTrakManagerApp({super.key, required this.manager});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: manager,
      builder: (context, _) {
        return ShadApp(
          title: ManagerStoreService.appName,
          debugShowCheckedModeBanner: false,
          themeMode: manager.themeMode,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          home: ManagerShell(manager: manager),
        );
      },
    );
  }
}
