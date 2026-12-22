import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/document_parser.dart';
import '../../models/domain_models.dart';
import '../../models/model_config.dart';
import '../../state/app_state.dart';
import '../home/instrument_detail_screen.dart';

class ChatScreen extends StatefulWidget {
  final AppState appState;
  const ChatScreen({super.key, required this.appState});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  final ImagePicker _imagePicker = ImagePicker();

  final List<String> _pendingImages = [];
  bool _isListening = false;
  bool? _sessionReasoningOverride;

  bool get _reasoningEnabled =>
      _sessionReasoningOverride ??
      widget.appState.inferenceSettings.enableThinking;

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send([String? overrideText]) async {
    final text = (overrideText ?? _inputCtrl.text).trim();
    if (text.isEmpty || widget.appState.isGenerating) return;

    final imgs = List<String>.from(_pendingImages);
    _inputCtrl.clear();
    setState(() => _pendingImages.clear());
    _scrollToBottom();

    await widget.appState.sendChatMessage(
      text: text,
      mode: 'auto',
      imagePaths: imgs,
      reasoningEnabled: _reasoningEnabled,
    );
    _scrollToBottom();
  }

  Future<void> _pickImage() async {
    if (!widget.appState.activeChatSupportsVision) return;
    final picked = await _imagePicker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    final saved = await widget.appState.storageService
        .saveManagedImage(File(picked.path));
    setState(() => _pendingImages.add(saved.path));
  }

  /// Vision-aware attachment picker:
  /// - If active model supports images: allows docs + image extensions.
  /// - If active model is text-only: ONLY allows document extensions (pdf, docx, txt, md, csv, json).
  /// Documents are embedded specifically for the current chat session.
  Future<void> _attachFileForSession() async {
    final supportsVision = widget.appState.activeChatSupportsVision;
    final allowedExts = [
      'pdf',
      'docx',
      'txt',
      'md',
      'csv',
      'json',
      if (supportsVision) ...['png', 'jpg', 'jpeg', 'webp'],
    ];

    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: allowedExts,
    );
    if (file == null || file.path == null) return;

    final ext = file.name.split('.').last.toLowerCase();
    final isImg = ['png', 'jpg', 'jpeg', 'webp'].contains(ext);

    if (isImg) {
      if (!supportsVision) return;
      final saved = await widget.appState.storageService
          .saveManagedImage(File(file.path!));
      setState(() => _pendingImages.add(saved.path));
      return;
    }

    final chunks = await widget.appState.attachSessionDocument(
      sourceFile: File(file.path!),
      originalName: file.name,
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Embedded "${file.name}" ($chunks chunks) for this chat session!',
          ),
        ),
      );
    }
  }

  Future<void> _toggleVoice() async {
    if (_isListening) {
      await widget.appState.llmService.stopListening();
      setState(() => _isListening = false);
      return;
    }

    final ok = await widget.appState.llmService.startListening(
      lang: widget.appState.language,
      onResult: (words) {
        if (!mounted) return;
        setState(() {
          _inputCtrl.text = words;
          _inputCtrl.selection =
              TextSelection.collapsed(offset: _inputCtrl.text.length);
        });
      },
    );
    if (mounted) {
      setState(() => _isListening = ok);
    }
  }

  void _openModelSelectorSheet() {
    final state = widget.appState;
    final theme = ShadTheme.of(context);
    final inf = state.inferenceSettings;
    final chatModels = state.installedModels
        .where((m) => m.role == ModelRole.text || m.role == ModelRole.vision)
        .toList();

    showModalBottomSheet(
      context: context,
      backgroundColor: theme.colorScheme.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              state.strings.isFr
                  ? 'Sélectionner le modèle de cette session'
                  : 'Select LLM Model for this Chat',
              style: theme.textTheme.h4.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            if (chatModels.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(
                  'No local GGUF chat models installed yet. Download one in Settings → AI Models.',
                  style: theme.textTheme.muted,
                ),
              )
            else
              ...chatModels.map((m) {
                final isSelected =
                    inf.activeProvider == ProviderType.localLlama &&
                        inf.activeChatModelId == m.id;
                return ListTile(
                  dense: true,
                  leading: Icon(
                    m.supportsVision ? LucideIcons.eye : LucideIcons.fileText,
                    size: 18,
                    color: isSelected ? AppTheme.primaryIndigo : null,
                  ),
                  title: Text(m.name,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    '${m.supportsVision ? 'Text + Image (VL)' : 'Text Only'} • ${m.quantization}',
                    style: const TextStyle(fontSize: 11),
                  ),
                  trailing: isSelected
                      ? const ShadBadge(child: Text('Active'))
                      : null,
                  onTap: () async {
                    Navigator.pop(ctx);
                    await state.activateLocalModel(m);
                    if (!state.activeChatSupportsVision && mounted) {
                      setState(() => _pendingImages.clear());
                    }
                  },
                );
              }),
            const Divider(),
            ListTile(
              dense: true,
              leading: Icon(
                LucideIcons.cloud,
                size: 18,
                color: inf.activeProvider == ProviderType.openAiCompatible
                    ? AppTheme.primaryIndigo
                    : null,
              ),
              title: Text('External: ${inf.externalProvider.chatModel}'),
              subtitle: Text(inf.externalProvider.baseUrl,
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: inf.activeProvider == ProviderType.openAiCompatible
                  ? const ShadBadge(child: Text('Active'))
                  : null,
              onTap: () async {
                Navigator.pop(ctx);
                await state.updateInferenceSettings(
                  inf.copyWith(activeProvider: ProviderType.openAiCompatible),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  void _openEditMessageDialog(ChatMessage msg) {
    final editCtrl = TextEditingController(text: msg.content);
    final s = widget.appState.strings;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.isFr ? 'Modifier le message' : 'Edit Message'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              s.isFr
                  ? 'Les messages suivants seront supprimés et le nouveau prompt sera envoyé.'
                  : 'Subsequent messages will be cleared and the edited prompt will be resent.',
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: editCtrl,
              maxLines: 4,
              autofocus: true,
              decoration: const InputDecoration(border: OutlineInputBorder()),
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
              final next = editCtrl.text.trim();
              if (next.isEmpty) return;
              Navigator.pop(ctx);
              await widget.appState.editAndResendMessage(
                targetMessage: msg,
                newText: next,
                mode: 'auto',
                reasoningEnabled: _reasoningEnabled,
              );
              _scrollToBottom();
            },
            child: Text(s.isFr ? 'Renvoyer' : 'Save & Resend'),
          ),
        ],
      ),
    );
  }

  void _openRenameConversationDialog(ChatConversation conv) {
    final ctrl = TextEditingController(text: conv.title);
    final s = widget.appState.strings;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.isFr ? 'Renommer la session' : 'Rename Session'),
        content: ShadInput(
          controller: ctrl,
          autofocus: true,
          placeholder: Text(s.isFr ? 'Titre de la session' : 'Session title'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(s.t('cancel')),
          ),
          ShadButton(
            size: ShadButtonSize.sm,
            onPressed: () async {
              await widget.appState.renameConversation(conv, ctrl.text);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: Text(s.t('save')),
          ),
        ],
      ),
    );
  }

  Future<void> _openCitation(RagCitation c) async {
    if (c.instrumentId != null) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => InstrumentDetailScreen(
            appState: widget.appState,
            instrumentId: c.instrumentId!,
          ),
        ),
      );
      return;
    }

    // Document / session file citation -> consult extracted content
    String content = c.snippet;
    if (c.fileId != null) {
      final stored = widget.appState.files
          .where((f) => f.id == c.fileId)
          .firstOrNull;
      if (stored != null) {
        final extracted = await DocumentParser.extractText(stored.localPath);
        if (extracted.trim().isNotEmpty) content = extracted;
      }
    }
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(c.sourceName, style: const TextStyle(fontSize: 15)),
        content: SizedBox(
          width: double.maxFinite,
          height: 360,
          child: SingleChildScrollView(
            child: SelectableText(
              content,
              style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(widget.appState.strings.t('close')),
          ),
        ],
      ),
    );
  }

  void _openConversationsSheet() {
    final state = widget.appState;
    final s = state.strings;
    final theme = ShadTheme.of(context);
    final pinned = state.conversations.where((c) => c.isPinned).toList();
    final others = state.conversations.where((c) => !c.isPinned).toList();

    showModalBottomSheet(
      context: context,
      backgroundColor: theme.colorScheme.card,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.65,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        expand: false,
        builder: (_, ctrl) => Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    s.t('conversations'),
                    style:
                        theme.textTheme.h4.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const Spacer(),
                  ShadButton(
                    size: ShadButtonSize.sm,
                    leading: const Padding(
                      padding: EdgeInsets.only(right: 4),
                      child: Icon(LucideIcons.plus, size: 14),
                    ),
                    onPressed: () async {
                      await state.createNewConversation(mode: 'auto');
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child: Text(s.t('new_chat')),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Expanded(
                child: ListView(
                  controller: ctrl,
                  children: [
                    if (pinned.isNotEmpty) ...[
                      Text(
                        s.t('pinned'),
                        style: theme.textTheme.muted.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      ...pinned.map((c) => _convTile(ctx, c)),
                      const SizedBox(height: 12),
                    ],
                    Text(
                      s.t('all_chats'),
                      style: theme.textTheme.muted.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (others.isEmpty && pinned.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Center(
                          child: Text('No conversations yet',
                              style: theme.textTheme.muted),
                        ),
                      )
                    else
                      ...others.map((c) => _convTile(ctx, c)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _convTile(BuildContext ctx, ChatConversation conv) {
    final state = widget.appState;
    final selected = state.activeConversationId == conv.id;
    return ListTile(
      dense: true,
      selected: selected,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      leading: Icon(
        conv.isPinned ? LucideIcons.pin : LucideIcons.messageSquare,
        size: 16,
        color: selected ? AppTheme.primaryIndigo : null,
      ),
      title: Text(conv.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Rename',
            icon: const Icon(LucideIcons.pencil, size: 14),
            onPressed: () {
              Navigator.pop(ctx);
              _openRenameConversationDialog(conv);
            },
          ),
          IconButton(
            tooltip: 'Pin',
            icon: Icon(
              LucideIcons.pin,
              size: 14,
              color: conv.isPinned ? AppTheme.accentAmber : null,
            ),
            onPressed: () async {
              await state.togglePinConversation(conv);
              if (ctx.mounted) Navigator.pop(ctx);
            },
          ),
          IconButton(
            tooltip: 'Delete',
            icon: const Icon(LucideIcons.trash2,
                size: 14, color: Colors.redAccent),
            onPressed: () async {
              await state.deleteConversation(conv.id);
              if (ctx.mounted) Navigator.pop(ctx);
            },
          ),
        ],
      ),
      onTap: () async {
        await state.selectConversation(conv.id);
        if (ctx.mounted) Navigator.pop(ctx);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.appState;
    final s = state.strings;
    final theme = ShadTheme.of(context);
    final inf = state.inferenceSettings;
    final messages = state.activeMessages;
    final supportsVision = state.activeChatSupportsVision;

    final isLocalReady =
        inf.activeProvider == ProviderType.localLlama &&
            state.llmService.isLocalChatLoaded;
    final isExternalReady =
        inf.activeProvider == ProviderType.openAiCompatible &&
            inf.externalProvider.baseUrl.isNotEmpty;
    final hasLlm = isLocalReady || isExternalReady;

    final currentModelLabel =
        inf.activeProvider == ProviderType.openAiCompatible
            ? inf.externalProvider.chatModel
            : (state.activeLocalChatModel?.name ?? 'Offline Retrieval');

    final usedTok = state.activeContextTokensUsed;
    final maxTok = inf.contextSize;
    final ratio = state.activeContextUsageRatio;
    final pct = (ratio * 100).round();
    final ctxColor = pct >= inf.compactionThresholdPercent
        ? Colors.redAccent
        : (pct >= 60 ? AppTheme.accentAmber : AppTheme.accentEmerald);

    final activeConv = state.conversations
        .where((c) => c.id == state.activeConversationId)
        .firstOrNull;
    final sessionTitle = activeConv?.title ??
        (s.isFr ? 'Nouvelle discussion' : 'New Chat');

    return Column(
      children: [
        // Chat Header: Conversations History | Editable Session Title | Blue '+' New Session Button
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: theme.colorScheme.card.withValues(alpha: 0.75),
            border: Border(bottom: BorderSide(color: theme.colorScheme.border)),
          ),
          child: Row(
            children: [
              ShadButton.outline(
                size: ShadButtonSize.sm,
                onPressed: _openConversationsSheet,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(LucideIcons.history, size: 13),
                    const SizedBox(width: 4),
                    Text('${state.conversations.length}',
                        style: const TextStyle(fontSize: 11)),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              // Clickable / Editable Session Title
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: activeConv != null
                      ? () => _openRenameConversationDialog(activeConv)
                      : null,
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            sessionTitle,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (activeConv != null) ...[
                          const SizedBox(width: 4),
                          Icon(
                            LucideIcons.pencil,
                            size: 12,
                            color: theme.colorScheme.mutedForeground,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Blue '+' Button for Creating a New Chat Session
              InkWell(
                onTap: () => state.createNewConversation(mode: 'auto'),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryIndigo,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    LucideIcons.plus,
                    size: 17,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),

        // Session Model Selector + Reasoning Toggle + Context Usage Bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: theme.colorScheme.background,
            border: Border(bottom: BorderSide(color: theme.colorScheme.border)),
          ),
          child: Row(
            children: [
              // Clickable Model Selector Pill
              InkWell(
                onTap: _openModelSelectorSheet,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.card,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: theme.colorScheme.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        supportsVision ? LucideIcons.eye : LucideIcons.cpu,
                        size: 12,
                        color: supportsVision
                            ? AppTheme.accentCyan
                            : AppTheme.primaryIndigo,
                      ),
                      const SizedBox(width: 5),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 105),
                        child: Text(
                          currentModelLabel,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 3),
                      const Icon(LucideIcons.chevronDown, size: 12),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),

              // Per-Session Reasoning On/Off Toggle Pill
              InkWell(
                onTap: () => setState(
                  () => _sessionReasoningOverride = !_reasoningEnabled,
                ),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                  decoration: BoxDecoration(
                    color: _reasoningEnabled
                        ? AppTheme.primaryIndigo.withValues(alpha: 0.2)
                        : theme.colorScheme.card,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _reasoningEnabled
                          ? AppTheme.primaryIndigo
                          : theme.colorScheme.border,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.brain,
                        size: 12,
                        color: _reasoningEnabled
                            ? AppTheme.accentCyan
                            : theme.colorScheme.mutedForeground,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _reasoningEnabled ? 'Think' : 'Fast',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: _reasoningEnabled
                              ? AppTheme.accentCyan
                              : theme.colorScheme.mutedForeground,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // Context Usage Meter
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          'Ctx $usedTok / $maxTok ($pct%)',
                          style: TextStyle(
                            fontSize: 10,
                            color: ctxColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (messages.length >= 4) ...[
                          const SizedBox(width: 6),
                          GestureDetector(
                            onTap: () => state.compactActiveConversationIfNeeded(
                              force: true,
                            ),
                            child: Icon(
                              LucideIcons.minimize2,
                              size: 12,
                              color: theme.colorScheme.mutedForeground,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 3,
                        backgroundColor: theme.colorScheme.border,
                        valueColor: AlwaysStoppedAnimation(ctxColor),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Session Attached Documents Strip (if any)
        if (state.currentSessionDocNames.isNotEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            color: AppTheme.accentEmerald.withValues(alpha: 0.1),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  const Icon(LucideIcons.fileCheck2,
                      size: 13, color: AppTheme.accentEmerald),
                  const SizedBox(width: 6),
                  ...state.currentSessionDocNames.map(
                    (name) => Container(
                      margin: const EdgeInsets.only(right: 6),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.card,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(name, style: const TextStyle(fontSize: 11)),
                    ),
                  ),
                ],
              ),
            ),
          ),

        // Model status notice when no LLM loaded
        if (!hasLlm)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            color: AppTheme.accentAmber.withValues(alpha: 0.12),
            child: Row(
              children: [
                const Icon(LucideIcons.info,
                    size: 14, color: AppTheme.accentAmber),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.t('no_model_warning'),
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              ],
            ),
          ),

        // Messages List or Welcome State
        Expanded(
          child: messages.isEmpty
              ? _buildWelcomeView(context)
              : ListView.builder(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.all(14),
                  itemCount: messages.length,
                  itemBuilder: (context, idx) => _MessageBubble(
                    message: messages[idx],
                    appState: state,
                    onEditUserMessage: messages[idx].role == 'user'
                        ? () => _openEditMessageDialog(messages[idx])
                        : null,
                    onTapCitation: _openCitation,
                  ),
                ),
        ),

        // Pending image previews (only when vision supported)
        if (_pendingImages.isNotEmpty)
          SizedBox(
            height: 64,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              scrollDirection: Axis.horizontal,
              itemCount: _pendingImages.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, idx) => Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.file(
                      File(_pendingImages[idx]),
                      width: 56,
                      height: 56,
                      fit: BoxFit.cover,
                    ),
                  ),
                  Positioned(
                    top: 0,
                    right: 0,
                    child: GestureDetector(
                      onTap: () =>
                          setState(() => _pendingImages.removeAt(idx)),
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: const BoxDecoration(
                          color: Colors.black87,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(LucideIcons.x,
                            size: 12, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

        // Voice listening indicator
        if (_isListening)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(LucideIcons.mic,
                    color: AppTheme.accentCyan, size: 16),
                const SizedBox(width: 8),
                Text(
                  '${s.t('voice_listening')} (${s.t('voice_tap_stop')})',
                  style: const TextStyle(
                    color: AppTheme.accentCyan,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),

        // Composer Bar (Vision-aware image button + session doc attach)
        Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
          decoration: BoxDecoration(
            color: theme.colorScheme.card,
            border: Border(top: BorderSide(color: theme.colorScheme.border)),
          ),
          child: Row(
            children: [
              if (supportsVision)
                ShadIconButton.ghost(
                  icon: const Icon(LucideIcons.imagePlus, size: 18),
                  onPressed: _pickImage,
                ),
              ShadIconButton.ghost(
                icon: const Icon(LucideIcons.paperclip, size: 18),
                onPressed: _attachFileForSession,
              ),
              Expanded(
                child: ShadInput(
                  controller: _inputCtrl,
                  placeholder: Text(
                    s.t('ask_anything'),
                    overflow: TextOverflow.ellipsis,
                  ),
                  onSubmitted: (_) => _send(),
                ),
              ),
              const SizedBox(width: 6),
              ShadIconButton.ghost(
                icon: Icon(
                  _isListening ? LucideIcons.micOff : LucideIcons.mic,
                  size: 18,
                  color: _isListening ? Colors.redAccent : null,
                ),
                onPressed: _toggleVoice,
              ),
              ShadIconButton(
                icon: state.isGenerating
                    ? const Icon(LucideIcons.square,
                        size: 15, color: Colors.white)
                    : const Icon(LucideIcons.sendHorizontal, size: 16),
                onPressed: state.isGenerating
                    ? () => state.stopGeneration()
                    : () => _send(),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildWelcomeView(BuildContext context) {
    final s = widget.appState.strings;
    final theme = ShadTheme.of(context);
    final prompts = s.isFr
        ? [
            'Quelle est l\'adresse API et la carte E/S de 14 PDT 0901A ?',
            'Quel instrument est connecté à %I10.0 ?',
            'Liste les vannes de sécurité (BDV) et leur position fail-safe.',
            'Résume les caractéristiques de 3 TT 512P.',
          ]
        : [
            'What is the PLC address and I/O card for 14 PDT 0901A?',
            'Which instrument is wired to Siemens address %I10.0?',
            'List all safety blowdown valves (BDV) and their fail-safe state.',
            'Summarize specifications for temperature transmitter 3 TT 512P.',
          ];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const SizedBox(height: 18),
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [
                  AppTheme.primaryIndigo.withValues(alpha: 0.3),
                  AppTheme.accentCyan.withValues(alpha: 0.25),
                ],
              ),
              border: Border.all(
                color: AppTheme.primaryIndigo.withValues(alpha: 0.5),
              ),
            ),
            child: const Icon(
              LucideIcons.bot,
              size: 34,
              color: AppTheme.accentCyan,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            s.t('welcome_chat'),
            style: theme.textTheme.h3.copyWith(fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            '${widget.appState.instruments.length} ${s.t('instruments').toLowerCase()} • ${widget.appState.totalRagChunks} ${s.t('indexed_chunks').toLowerCase()}',
            style: theme.textTheme.muted,
          ),
          const SizedBox(height: 24),
          ...prompts.map(
            (p) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                onTap: () => _send(p),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.card,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: theme.colorScheme.border),
                  ),
                  child: Row(
                    children: [
                      const Icon(LucideIcons.sparkles,
                          size: 16, color: AppTheme.primaryIndigo),
                      const SizedBox(width: 10),
                      Expanded(
                          child: Text(p, style: const TextStyle(fontSize: 13))),
                      Icon(LucideIcons.arrowUpRight,
                          size: 14, color: theme.colorScheme.mutedForeground),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatefulWidget {
  final ChatMessage message;
  final AppState appState;
  final VoidCallback? onEditUserMessage;
  final void Function(RagCitation citation)? onTapCitation;

  const _MessageBubble({
    required this.message,
    required this.appState,
    this.onEditUserMessage,
    this.onTapCitation,
  });

  @override
  State<_MessageBubble> createState() => _MessageBubbleState();
}

class _MessageBubbleState extends State<_MessageBubble> {
  bool _showThinking = false;

  String _formatElapsed(int ms) {
    if (ms <= 0) return '';
    if (ms < 1000) return '${ms}ms';
    return '${(ms / 1000).toStringAsFixed(1)}s';
  }

  @override
  Widget build(BuildContext context) {
    final msg = widget.message;
    final isUser = msg.role == 'user';
    final theme = ShadTheme.of(context);
    final s = widget.appState.strings;
    final tokens =
        msg.tokenCount > 0 ? msg.tokenCount : ChatMessage.estimateTokens(msg.content);
    final elapsedStr = _formatElapsed(msg.elapsedMs);

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.88,
        ),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isUser ? AppTheme.primaryIndigo : theme.colorScheme.card,
          borderRadius: BorderRadius.circular(16),
          border: isUser ? null : Border.all(color: theme.colorScheme.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Attached user images
            if (msg.imagePaths.isNotEmpty) ...[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: msg.imagePaths.map((p) {
                  final f = File(p);
                  if (!f.existsSync()) return const SizedBox.shrink();
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child:
                        Image.file(f, width: 140, height: 110, fit: BoxFit.cover),
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
            ],

            // Tool call pills (Assistant)
            if (!isUser && msg.toolCalls.isNotEmpty) ...[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: msg.toolCalls
                    .map(
                      (tc) => Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryIndigo.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(LucideIcons.wrench,
                                size: 11, color: AppTheme.accentCyan),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                '${tc.name}: ${tc.summary}',
                                style: const TextStyle(fontSize: 10),
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 8),
            ],

            // Collapsible Thinking block
            if (!isUser &&
                msg.thinking != null &&
                msg.thinking!.isNotEmpty) ...[
              GestureDetector(
                onTap: () => setState(() => _showThinking = !_showThinking),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _showThinking
                          ? LucideIcons.chevronDown
                          : LucideIcons.chevronRight,
                      size: 14,
                      color: theme.colorScheme.mutedForeground,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      s.t('thinking_process'),
                      style: theme.textTheme.muted.copyWith(fontSize: 12),
                    ),
                  ],
                ),
              ),
              if (_showThinking)
                Container(
                  margin: const EdgeInsets.only(top: 6, bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.muted,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    msg.thinking!,
                    style: theme.textTheme.muted.copyWith(fontSize: 12),
                  ),
                ),
            ],

            // Main Content
            if (isUser)
              Text(
                msg.content,
                style: const TextStyle(color: Colors.white, fontSize: 14),
              )
            else if (msg.content.isEmpty)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    (msg.thinking != null && msg.thinking!.isNotEmpty)
                        ? 'Thinking... (${ChatMessage.estimateTokens(msg.thinking!)} tok)'
                        : 'Generating...',
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              )
            else
              GptMarkdown(
                msg.content,
                style: TextStyle(
                  color: theme.colorScheme.foreground,
                  fontSize: 14,
                ),
              ),

            // Clickable Citations chips (Instrument -> Detail Page, File -> Preview Modal)
            if (!isUser && msg.citations.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: msg.citations.take(4).map((c) {
                  final isInstrument = c.instrumentId != null;
                  return InkWell(
                    onTap: () => widget.onTapCitation?.call(c),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.secondary,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isInstrument
                              ? AppTheme.primaryIndigo.withValues(alpha: 0.45)
                              : AppTheme.accentEmerald.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isInstrument
                                ? LucideIcons.gauge
                                : LucideIcons.fileText,
                            size: 11,
                            color: isInstrument
                                ? AppTheme.accentCyan
                                : AppTheme.accentEmerald,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            c.sourceName,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 3),
                          Icon(
                            LucideIcons.arrowUpRight,
                            size: 10,
                            color: theme.colorScheme.mutedForeground,
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],

            // Bottom Footer: Token Count & Elapsed Time Badge (Bottom-Left) + Actions (Bottom-Right)
            if (msg.content.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Bottom-Left Token + Elapsed Time Badge
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: isUser
                          ? Colors.white.withValues(alpha: 0.18)
                          : theme.colorScheme.secondary,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      elapsedStr.isNotEmpty
                          ? '$tokens tok • $elapsedStr'
                          : '$tokens tok',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: isUser
                            ? Colors.white.withValues(alpha: 0.9)
                            : theme.colorScheme.mutedForeground,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),

                  // User Edit button
                  if (isUser && widget.onEditUserMessage != null)
                    InkWell(
                      onTap: widget.onEditUserMessage,
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          LucideIcons.pencil,
                          size: 13,
                          color: Colors.white.withValues(alpha: 0.9),
                        ),
                      ),
                    ),

                  // Assistant Copy + TTS buttons
                  if (!isUser) ...[
                    InkWell(
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: msg.content));
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          LucideIcons.copy,
                          size: 14,
                          color: theme.colorScheme.mutedForeground,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    InkWell(
                      onTap: () {
                        if (widget.appState.llmService.isSpeaking) {
                          widget.appState.llmService.stopSpeaking();
                        } else {
                          widget.appState.llmService.speak(
                            msg.content,
                            lang: widget.appState.language,
                          );
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          LucideIcons.volume2,
                          size: 14,
                          color: theme.colorScheme.mutedForeground,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
