import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/ui/responsive.dart';
import '../../models/model_config.dart';
import '../../services/file_storage_service.dart';
import '../../state/app_state.dart';

class ProfileScreen extends StatelessWidget {
  final AppState appState;
  final VoidCallback onOpenSettings;

  const ProfileScreen({
    super.key,
    required this.appState,
    required this.onOpenSettings,
  });

  Future<void> _pickAvatar() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    final saved =
        await appState.storageService.saveManagedImage(File(picked.path));
    await appState.updateUserProfile(
      appState.userProfile.copyWith(avatarPath: saved.path),
    );
  }

  void _editProfileDialog(BuildContext context) {
    final nameCtrl = TextEditingController(text: appState.userProfile.name);
    final roleCtrl =
        TextEditingController(text: appState.userProfile.roleTitle);
    final orgCtrl =
        TextEditingController(text: appState.userProfile.organization);
    final s = appState.strings;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.t('edit_profile')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ShadInput(controller: nameCtrl, placeholder: const Text('Name')),
            const SizedBox(height: 10),
            ShadInput(controller: roleCtrl, placeholder: const Text('Role')),
            const SizedBox(height: 10),
            ShadInput(
              controller: orgCtrl,
              placeholder: const Text('Organization'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(s.t('cancel')),
          ),
          ShadButton(
            size: ShadButtonSize.sm,
            onPressed: () async {
              await appState.updateUserProfile(
                appState.userProfile.copyWith(
                  name: nameCtrl.text.trim(),
                  roleTitle: roleCtrl.text.trim(),
                  organization: orgCtrl.text.trim(),
                ),
              );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: Text(s.t('save')),
          ),
        ],
      ),
    );
  }

  Future<void> _quickBackup(BuildContext context) async {
    final out = await appState.exportBackup();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Backup saved: ${out.path}')),
      );
    }
  }

  Future<void> _quickRestore(BuildContext context) async {
    final file = await FilePicker.pickFile(type: FileType.any);
    if (file == null || file.path == null) return;
    await appState.restoreBackup(File(file.path!));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Workspace restored from .dokotrak!')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = appState.strings;
    final theme = ShadTheme.of(context);
    final prof = appState.userProfile;
    final inf = appState.inferenceSettings;
    final hasAvatar =
        prof.avatarPath != null && File(prof.avatarPath!).existsSync();

    final activeModelName = inf.activeProvider == ProviderType.openAiCompatible
        ? 'External: ${inf.externalProvider.chatModel}'
        : (appState.installedModels
                .where((m) => m.id == inf.activeChatModelId)
                .firstOrNull
                ?.name ??
            'Offline Retrieval (No GGUF loaded)');

    return ResponsiveCenter(
      maxWidth: 960,
      child: ListView(
        padding: Responsive.pagePadding(context),
        children: [
        // Profile Header Card
        ShadCard(
          child: Row(
            children: [
              GestureDetector(
                onTap: _pickAvatar,
                child: Stack(
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          colors: [AppTheme.primaryIndigo, AppTheme.accentCyan],
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: hasAvatar
                          ? Image.file(
                              File(prof.avatarPath!),
                              fit: BoxFit.cover,
                            )
                          : Center(
                              child: Text(
                                prof.name.isNotEmpty
                                    ? prof.name[0].toUpperCase()
                                    : 'E',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.card,
                          shape: BoxShape.circle,
                          border: Border.all(color: theme.colorScheme.border),
                        ),
                        child: const Icon(LucideIcons.camera, size: 11),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      prof.name,
                      style: theme.textTheme.h4
                          .copyWith(fontWeight: FontWeight.bold),
                    ),
                    Text(prof.roleTitle, style: theme.textTheme.muted),
                    Text(
                      prof.organization,
                      style: theme.textTheme.muted.copyWith(fontSize: 12),
                    ),
                  ],
                ),
              ),
              ShadIconButton.outline(
                icon: const Icon(LucideIcons.pencil, size: 16),
                onPressed: () => _editProfileDialog(context),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Workspace Stats Grid
        Text(
          s.t('workspace_stats'),
          style: theme.textTheme.large.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 10),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 2,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          childAspectRatio: 1.75,
          children: [
            _StatCard(
              icon: LucideIcons.folderTree,
              label: s.t('catalogs'),
              value: '${appState.catalogs.length}',
              color: AppTheme.primaryIndigo,
            ),
            _StatCard(
              icon: LucideIcons.gauge,
              label: s.t('instruments'),
              value: '${appState.instruments.length}',
              color: AppTheme.accentCyan,
            ),
            _StatCard(
              icon: LucideIcons.database,
              label: s.t('indexed_chunks'),
              value: '${appState.totalRagChunks}',
              color: AppTheme.accentEmerald,
            ),
            _StatCard(
              icon: LucideIcons.hardDrive,
              label: s.t('storage_used'),
              value: StorageStats.formatBytes(appState.storageStats.totalBytes),
              color: AppTheme.accentAmber,
            ),
          ],
        ),
        const SizedBox(height: 18),

        // Active AI Engine Card
        ShadCard(
          title: Row(
            children: [
              const Icon(LucideIcons.cpu,
                  size: 18, color: AppTheme.primaryIndigo),
              const SizedBox(width: 8),
              Text(s.t('active_models')),
            ],
          ),
          description: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(activeModelName),
          ),
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: ShadButton.outline(
              width: double.infinity,
              leading: const Padding(
                padding: EdgeInsets.only(right: 6),
                child: Icon(LucideIcons.settings2, size: 16),
              ),
              onPressed: onOpenSettings,
              child: Text(s.t('settings')),
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Quick Backup / Restore (safe leading icons, no Flexible inside ShadButton)
        Row(
          children: [
            Expanded(
              child: ShadButton.secondary(
                leading: const Padding(
                  padding: EdgeInsets.only(right: 6),
                  child: Icon(LucideIcons.download, size: 15),
                ),
                onPressed: () => _quickBackup(context),
                child: Text(s.isFr ? 'Sauvegarder' : 'Backup'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ShadButton.outline(
                leading: const Padding(
                  padding: EdgeInsets.only(right: 6),
                  child: Icon(LucideIcons.upload, size: 15),
                ),
                onPressed: () => _quickRestore(context),
                child: Text(s.isFr ? 'Restaurer' : 'Restore'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Conversations & Files quick summary
        ShadCard(
          title: Text(s.isFr ? 'Activité Locale' : 'Local Activity'),
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              children: [
                _InfoRow(
                  icon: LucideIcons.messageSquare,
                  label: s.t('conversations'),
                  value: '${appState.conversations.length}',
                ),
                const SizedBox(height: 6),
                _InfoRow(
                  icon: LucideIcons.fileText,
                  label: s.t('attached_files'),
                  value: '${appState.files.length}',
                ),
                const SizedBox(height: 6),
                _InfoRow(
                  icon: LucideIcons.cpu,
                  label: s.t('local_models'),
                  value: '${appState.installedModels.length}',
                ),
              ],
            ),
          ),
        ),
      ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Row(
      children: [
        Icon(icon, size: 15, color: theme.colorScheme.mutedForeground),
        const SizedBox(width: 8),
        Text(label, style: theme.textTheme.muted),
        const Spacer(),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.colorScheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.muted.copyWith(fontSize: 12),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          Text(
            value,
            style: theme.textTheme.h3.copyWith(fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}
