import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'core/theme/app_theme.dart';
import 'state/app_state.dart';
import 'ui/onboarding/get_started_screen.dart';
import 'ui/onboarding/license_activation_screen.dart';
import 'ui/shell/main_shell.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final appState = AppState();
  await appState.init();
  runApp(DokoTrakApp(appState: appState));
}

class DokoTrakApp extends StatelessWidget {
  final AppState appState;
  const DokoTrakApp({super.key, required this.appState});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: appState,
      builder: (context, _) {
        return ShadApp(
          debugShowCheckedModeBanner: false,
          title: 'DokoTrak',
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: appState.themeMode,
          home: !appState.isLicensed
              ? LicenseActivationScreen(appState: appState)
              : (appState.onboardingCompleted
                  ? MainShell(appState: appState)
                  : GetStartedScreen(appState: appState)),
        );
      },
    );
  }
}
