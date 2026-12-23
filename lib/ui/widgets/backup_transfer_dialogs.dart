import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../core/utils/storage_path_resolver.dart';

class BackupExportOptions {
  final bool includeMedia;
  final String targetMediaPathHint;
  final String targetModelsPathHint;

  const BackupExportOptions({
    this.includeMedia = true,
    this.targetMediaPathHint = '',
    this.targetModelsPathHint = '',
  });
}

class BackupImportOptions {
  final String overrideMediaRootPath;
  final String overrideModelsRootPath;

  const BackupImportOptions({
    this.overrideMediaRootPath = '',
    this.overrideModelsRootPath = '',
  });
}

/// Shows a dialog before exporting a `.dokotrak` bundle so the admin/user can:
/// 1. Choose whether to embed media (images & docs) inside the ZIP or ship folders separately.
/// 2. Optionally record target mobile/device media & models path hints in `manifest.json`.
Future<BackupExportOptions?> showBackupExportOptionsDialog(
  BuildContext context, {
  String defaultMediaHint = '/storage/emulated/0/DokoTrak/media',
  String defaultModelsHint = '/storage/emulated/0/DokoTrak/models',
}) async {
  var includeMedia = true;
  final mediaHintCtrl = TextEditingController(text: defaultMediaHint);
  final modelsHintCtrl = TextEditingController(text: defaultModelsHint);

  return showDialog<BackupExportOptions>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AlertDialog(
        title: const Text('Export .dokotrak Bundle Options'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'All database file, image, and model paths are automatically exported as OS-agnostic tokens (\${DOKOTRAK_MEDIA_PATH}, \${DOKOTRAK_MODELS_PATH}) so they restore seamlessly across Windows, Android, macOS, and iOS.',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: includeMedia,
                  onChanged: (v) => setDialogState(() => includeMedia = v),
                  title: const Text(
                    'Embed Media (Images & Docs) in .dokotrak ZIP',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    includeMedia
                        ? 'Single self-contained .dokotrak file (recommended).'
                        : 'Lightweight DB-only .dokotrak — ship your media/ & models/ folders separately.',
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Target Device Media Folder Hint (Optional)',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                ShadInput(
                  controller: mediaHintCtrl,
                  placeholder: const Text('/storage/emulated/0/DokoTrak/media'),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Target Device Models Folder Hint (Optional)',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                ShadInput(
                  controller: modelsHintCtrl,
                  placeholder: const Text('/storage/emulated/0/DokoTrak/models'),
                ),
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
            onPressed: () => Navigator.pop(
              ctx,
              BackupExportOptions(
                includeMedia: includeMedia,
                targetMediaPathHint: mediaHintCtrl.text.trim(),
                targetModelsPathHint: modelsHintCtrl.text.trim(),
              ),
            ),
            leading: const Icon(LucideIcons.download, size: 14),
            child: const Text('Export Bundle'),
          ),
        ],
      ),
    ),
  );
}

/// Shows a dialog before restoring a `.dokotrak` bundle so the user can point to
/// where shipped media & GGUF models live on this device (refactoring all DB paths).
Future<BackupImportOptions?> showBackupImportOptionsDialog(
  BuildContext context, {
  required String currentMediaPath,
  required String currentModelsPath,
  Map<String, dynamic> manifest = const {},
}) async {
  final hintMedia = '${manifest['targetMediaPathHint'] ?? ''}';
  final hintModels = '${manifest['targetModelsPathHint'] ?? ''}';
  final includesMedia = manifest['includesMedia'] != false;

  final mediaCtrl = TextEditingController(
    text: currentMediaPath.isNotEmpty ? currentMediaPath : hintMedia,
  );
  final modelsCtrl = TextEditingController(
    text: currentModelsPath.isNotEmpty ? currentModelsPath : hintModels,
  );

  return showDialog<BackupImportOptions>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AlertDialog(
        title: const Text('Restore .dokotrak — Storage Locations'),
        content: SizedBox(
          width: 500,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  includesMedia
                      ? 'This bundle includes embedded media. Choose where media & models should be mapped on this device (all instrument, document, and model paths will be refactored automatically).'
                      : 'This is a lightweight DB-only bundle (media shipped separately). Select the local Media & Models folders where you placed the shipped files.',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
                if (StoragePathResolver.envRootPath != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Detected ${StoragePathResolver.envRootVar}: ${StoragePathResolver.envRootPath}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontFamily: 'monospace',
                      color: Colors.cyanAccent,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                const Text(
                  'Media Folder (Images & Attached Documents)',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: ShadInput(
                        controller: mediaCtrl,
                        placeholder: const Text('Default app media directory'),
                      ),
                    ),
                    const SizedBox(width: 6),
                    ShadButton.outline(
                      size: ShadButtonSize.sm,
                      onPressed: () async {
                        final dir = await FilePicker.getDirectoryPath(
                          dialogTitle: 'Select Media Folder',
                        );
                        if (dir != null) {
                          setDialogState(() => mediaCtrl.text = dir);
                        }
                      },
                      child: const Icon(LucideIcons.folderOpen, size: 14),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'AI Models Folder (GGUF & mmproj)',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: ShadInput(
                        controller: modelsCtrl,
                        placeholder: const Text('Default app models directory'),
                      ),
                    ),
                    const SizedBox(width: 6),
                    ShadButton.outline(
                      size: ShadButtonSize.sm,
                      onPressed: () async {
                        final dir = await FilePicker.getDirectoryPath(
                          dialogTitle: 'Select Models Folder',
                        );
                        if (dir != null) {
                          setDialogState(() => modelsCtrl.text = dir);
                        }
                      },
                      child: const Icon(LucideIcons.folderOpen, size: 14),
                    ),
                  ],
                ),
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
            onPressed: () => Navigator.pop(
              ctx,
              BackupImportOptions(
                overrideMediaRootPath: mediaCtrl.text.trim(),
                overrideModelsRootPath: modelsCtrl.text.trim(),
              ),
            ),
            leading: const Icon(LucideIcons.rotateCcw, size: 14),
            child: const Text('Restore & Refactor Paths'),
          ),
        ],
      ),
    ),
  );
}
