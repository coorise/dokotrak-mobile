import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../core/security/license_codec.dart';
import '../../state/app_state.dart';
import '../widgets/dokotrak_logo.dart';

class LicenseActivationScreen extends StatefulWidget {
  final AppState appState;
  const LicenseActivationScreen({super.key, required this.appState});

  @override
  State<LicenseActivationScreen> createState() =>
      _LicenseActivationScreenState();
}

class _LicenseActivationScreenState extends State<LicenseActivationScreen> {
  final TextEditingController _keyCtrl = TextEditingController();
  bool _submitting = false;
  String? _errorText;

  @override
  void dispose() {
    _keyCtrl.dispose();
    super.dispose();
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null && data!.text!.trim().isNotEmpty) {
      setState(() {
        _keyCtrl.text = data.text!.trim();
        _errorText = null;
      });
    }
  }

  Future<void> _activate() async {
    final key = _keyCtrl.text.trim();
    if (key.isEmpty) {
      setState(() => _errorText = 'Please enter your activation code.');
      return;
    }
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    final res = await widget.appState.activateLicense(key);
    if (!mounted) return;
    setState(() {
      _submitting = false;
      if (!res.isValid) {
        _errorText = switch (res.status) {
          LicenseStatus.expired =>
            'This license key expired on ${res.expiresAtUtc?.toIso8601String().split('T').first ?? ''}. Please enter a new key.',
          LicenseStatus.invalidSignature =>
            'Invalid license signature. Please verify the key provided by IAUTEC.',
          _ =>
            'Invalid key format. Expected: DKTK-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX',
        };
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.appState;
    final s = state.strings;
    final theme = ShadTheme.of(context);
    final current = state.licenseService.current;
    final wasExpired = current.status == LicenseStatus.expired;

    return Scaffold(
      backgroundColor: theme.colorScheme.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Top language/theme bar
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    ShadButton.ghost(
                      size: ShadButtonSize.sm,
                      onPressed: state.toggleLanguage,
                      child: Text(state.language.toUpperCase()),
                    ),
                    ShadIconButton.ghost(
                      icon: Icon(
                        state.themeMode == ThemeMode.dark
                            ? LucideIcons.sun
                            : LucideIcons.moon,
                        size: 18,
                      ),
                      onPressed: state.toggleTheme,
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                const DokoTrakLogo(size: 78, borderRadius: 20, padding: 8),
                const SizedBox(height: 20),
                Text(
                  s.isFr ? 'Activation DokoTrak' : 'DokoTrak Activation',
                  style:
                      theme.textTheme.h2.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  s.isFr
                      ? 'Entrez votre clé de licence IAUTEC pour déverrouiller l\'application locale.'
                      : 'Enter your IAUTEC license activation code to unlock the local workspace.',
                  style: theme.textTheme.muted,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),

                if (wasExpired)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.redAccent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.redAccent.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(LucideIcons.alertTriangle,
                            size: 18, color: Colors.redAccent),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            s.isFr
                                ? 'Votre licence précédente a expiré le ${current.expiresAtUtc?.toIso8601String().split('T').first ?? ''}. Veuillez saisir une nouvelle clé.'
                                : 'Your previous license expired on ${current.expiresAtUtc?.toIso8601String().split('T').first ?? ''}. Please enter a new activation code.',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),

                ShadCard(
                  title: Text(
                    s.isFr ? 'Clé de licence' : 'License Key',
                  ),
                  description: const Text(
                    'DKTK-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX',
                  ),
                  child: Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: ShadInput(
                                controller: _keyCtrl,
                                placeholder: const Text('DKTK-....'),
                                onSubmitted: (_) => _activate(),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ShadIconButton.outline(
                              icon: const Icon(LucideIcons.clipboardPaste,
                                  size: 16),
                              onPressed: _pasteFromClipboard,
                            ),
                          ],
                        ),
                        if (_errorText != null) ...[
                          const SizedBox(height: 10),
                          Text(
                            _errorText!,
                            style: const TextStyle(
                              color: Colors.redAccent,
                              fontSize: 12,
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        ShadButton(
                          width: double.infinity,
                          leading: const Padding(
                            padding: EdgeInsets.only(right: 6),
                            child: Icon(LucideIcons.shieldCheck, size: 16),
                          ),
                          onPressed: _submitting ? null : _activate,
                          child: Text(
                            s.isFr ? 'Activer la licence' : 'Activate License',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'com.iautec.dokotrak • Offline Cryptographic License',
                  style: theme.textTheme.muted.copyWith(fontSize: 11),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
