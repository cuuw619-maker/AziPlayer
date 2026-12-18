import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import '../bridge/azi_bridge.dart';
import '../screens/call_screen.dart';
import '../widgets/azi_svg_icons.dart';

class ChatRoomScreen extends StatefulWidget {
  const ChatRoomScreen({
    super.key,
    required this.bridge,
    required this.chatId,
    required this.peerUid,
    required this.peerDisplayName,
    this.peerNickname,
    this.peerVerified = false,
    this.peerIsAdmin = false,
    this.peerAvatarBytes,
  });

  final AziBridgeController bridge;
  final String chatId;
  final String peerUid;
  final String peerDisplayName;
  final String? peerNickname;
  final bool peerVerified;
  final bool peerIsAdmin;
  final Uint8List? peerAvatarBytes;

  @override
  State<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends State<ChatRoomScreen> {
  final TextEditingController _msgCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  String? _errorText;
  bool _sending = false;
  int _lastMsgCount = 0;

  @override
  void initState() {
    super.initState();
    widget.bridge.openChatRoom(
      chatId: widget.chatId,
      peerUid: widget.peerUid,
    );
  }

  @override
  void dispose() {
    widget.bridge.closeChatRoom();
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendText() async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() {
      _sending = true;
      _errorText = null;
    });
    _msgCtrl.clear();
    final err = await widget.bridge.sendChatTextMessage(
      chatId: widget.chatId,
      peerUid: widget.peerUid,
      text: text,
    );
    if (!mounted) return;
    setState(() {
      _sending = false;
      _errorText = err;
    });
  }

  Future<void> _pickAndSendVideo() async {
    setState(() => _errorText = null);
    final (status, msg) = await widget.bridge.pickAndSendChatVideo(
      chatId: widget.chatId,
      peerUid: widget.peerUid,
    );
    if (!mounted) return;
    if (status == 'error' && msg != null) {
      setState(() => _errorText = msg);
    }
  }

  Future<void> _toggleVoiceRecord() async {
    final state = widget.bridge.state;
    if (state.isRecordingVoice) {
      final err = await widget.bridge.stopAndSendVoiceMessage(
        chatId: widget.chatId,
        peerUid: widget.peerUid,
      );
      if (mounted && err != null) {
        setState(() => _errorText = err);
      }
    } else {
      final (status, msg) = await widget.bridge.startVoiceRecording();
      if (mounted && status != 'recording' && msg != null) {
        setState(() => _errorText = msg);
      }
    }
  }

  Future<void> _startVoiceCall() async {
    setState(() => _errorText = null);
    final (_, err) = await widget.bridge.startFriendCall(
      peerUid: widget.peerUid,
      peerDisplayName: widget.peerDisplayName,
      chatId: widget.chatId,
    );
    if (!mounted) return;
    if (err != null) {
      setState(() => _errorText = err);
      return;
    }
    await Navigator.of(context).push(
      AziSlidePageRoute<void>(
        builder: (_) => CallScreen(
          bridge: widget.bridge,
          initialPeerName: widget.peerDisplayName,
          initialPeerNickname: widget.peerNickname,
        ),
      ),
    );
  }

  void _showSafetyNumberDialog(String fingerprint) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            AziE2eeLockIcon(size: 22),
            SizedBox(width: 10),
            Expanded(child: Text('Сквозное шифрование (Rust)')),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Сообщения, голосовые и видео шифруются на устройстве через ядро Rust (X25519 + HKDF-SHA256 + AES-256-GCM). Сервер и администратор не имеют доступа к переписке.',
            ),
            const SizedBox(height: 14),
            Text(
              'Код безопасности беседы:',
              style: Theme.of(ctx).textTheme.labelMedium,
            ),
            const SizedBox(height: 6),
            SelectableText(
              fingerprint.isNotEmpty ? fingerprint : 'Вычисляется...',
              style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                    letterSpacing: 1.4,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Понятно'),
          ),
        ],
      ),
    );
  }

  void _openVideoMessageDialog(ChatMessageItem msg) {
    if (msg.mediaB64.isEmpty) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => _ChatVideoPlayerDialog(
        bridge: widget.bridge,
        message: msg,
      ),
    );
  }

  void _showMessageLongPressMenu(ChatMessageItem msg, AziPlayerState state) {
    const standardEmojis = ['❤️', '🔥', '👍', '😂', '🎵', '😭'];
    final myUid = state.currentUid;
    final currentMyReaction = myUid != null ? msg.reactions[myUid] : null;
    final customEmojis = state.approvedCustomEmojis;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Реакция на сообщение',
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final emoji in standardEmojis)
                      _ReactionChoiceChip(
                        selected: currentMyReaction == emoji,
                        onTap: () {
                          Navigator.of(ctx).pop();
                          widget.bridge.toggleChatReaction(
                            chatId: widget.chatId,
                            messageId: msg.messageId,
                            reactionValue:
                                currentMyReaction == emoji ? null : emoji,
                          );
                        },
                        child: Text(emoji, style: const TextStyle(fontSize: 22)),
                      ),
                    for (final custom in customEmojis)
                      _ReactionChoiceChip(
                        selected: currentMyReaction == custom.reactionToken,
                        onTap: () {
                          Navigator.of(ctx).pop();
                          final tok = custom.reactionToken;
                          widget.bridge.toggleChatReaction(
                            chatId: widget.chatId,
                            messageId: msg.messageId,
                            reactionValue:
                                currentMyReaction == tok ? null : tok,
                          );
                        },
                        child: AziReactionGlyph(
                          value: custom.reactionToken,
                          customEmojis: customEmojis,
                          size: 24,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                const Divider(),
                ListTile(
                  leading: Icon(Icons.flag_outlined, color: scheme.error),
                  title: Text(
                    'Пожаловаться на сообщение',
                    style: TextStyle(color: scheme.error),
                  ),
                  subtitle: const Text(
                    'В целях модерации приложенный фрагмент и причина будут переданы главному администратору.',
                  ),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _showReportDialog(msg);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showReportDialog(ChatMessageItem msg) async {
    final reasonCtrl = TextEditingController();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Пожаловаться администратору'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Чат защищён сквозным шифрованием. При отправке жалобы расшифрованный фрагмент этого сообщения и ваша причина будут отправлены главному администратору.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              maxLength: 300,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Причина жалобы',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Отправить жалобу'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    final preview = switch (msg.kind) {
      'voice' => '[Голосовое сообщение ${formatDurationMs(msg.mediaDurationMs)}]',
      'video' => '[Видеосообщение ${formatDurationMs(msg.mediaDurationMs)}]',
      _ => msg.text,
    };
    final err = await widget.bridge.reportChatMessage(
      chatId: widget.chatId,
      messageId: msg.messageId,
      reportedUid: msg.senderUid,
      messageKind: msg.kind,
      disclosedContentPreview: preview,
      reason: reasonCtrl.text,
    );
    if (!mounted) return;
    setState(() {
      _errorText = err ?? 'Жалоба отправлена главному администратору.';
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.bridge,
      builder: (context, _) {
        final state = widget.bridge.state;
        final scheme = Theme.of(context).colorScheme;
        final textTheme = Theme.of(context).textTheme;
        final messages = state.activeChatMessages;

        if (messages.length != _lastMsgCount) {
          _lastMsgCount = messages.length;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (_scrollCtrl.hasClients) {
              _scrollCtrl.animateTo(
                _scrollCtrl.position.maxScrollExtent,
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
              );
            }
          });
        }

        final avatarBytes = widget.peerAvatarBytes;

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 0,
            title: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: avatarBytes != null && avatarBytes.isNotEmpty
                      ? Image.memory(
                          avatarBytes,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                        )
                      : Center(
                          child: Text(
                            widget.peerDisplayName.isNotEmpty
                                ? widget.peerDisplayName[0].toUpperCase()
                                : 'U',
                            style: textTheme.titleSmall,
                          ),
                        ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              widget.peerDisplayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.titleMedium,
                            ),
                          ),
                          AziProfileInlineIcons(
                            verified: widget.peerVerified,
                            isAdmin: widget.peerIsAdmin,
                            iconSize: 16,
                          ),
                        ],
                      ),
                      if (widget.peerNickname != null)
                        Text(
                          '@${widget.peerNickname}',
                          style: textTheme.labelSmall?.copyWith(
                            color: scheme.primary,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                onPressed: _startVoiceCall,
                tooltip: 'Позвонить другу (E2EE)',
                icon: const Icon(Icons.call_rounded),
              ),
              IconButton(
                onPressed: () =>
                    _showSafetyNumberDialog(state.activeChatFingerprint),
                tooltip: 'Проверка сквозного шифрования',
                icon: const AziE2eeLockIcon(size: 22),
              ),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                if (_errorText != null)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(_errorText!, style: textTheme.bodySmall),
                        ),
                        IconButton(
                          onPressed: () => setState(() => _errorText = null),
                          tooltip: 'Скрыть',
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                      ],
                    ),
                  ),

                // Decrypted E2EE Messages
                Expanded(
                  child: messages.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(28),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const AziE2eeLockIcon(size: 40),
                                const SizedBox(height: 12),
                                Text(
                                  'Защищённый чат готов',
                                  style: textTheme.titleMedium,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Отправляйте текст, голосовые или короткие видео. Зажмите сообщение для реакции или жалобы.',
                                  textAlign: TextAlign.center,
                                  style: textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.builder(
                          controller: _scrollCtrl,
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
                          itemCount: messages.length,
                          itemBuilder: (context, idx) {
                            final msg = messages[idx];
                            final isMine = msg.senderUid == state.currentUid;
                            return _EncryptedMessageBubble(
                              key: ValueKey<String>(msg.messageId),
                              bridge: widget.bridge,
                              state: state,
                              message: msg,
                              isMine: isMine,
                              onLongPress: () =>
                                  _showMessageLongPressMenu(msg, state),
                              onOpenVideo: () => _openVideoMessageDialog(msg),
                            );
                          },
                        ),
                ),

                // Voice Recording Bar / Composer
                Container(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainer,
                    border: Border(
                      top: BorderSide(color: scheme.outlineVariant, width: 0.7),
                    ),
                  ),
                  child: state.isRecordingVoice
                      ? Row(
                          children: [
                            IconButton(
                              onPressed: widget.bridge.cancelVoiceRecording,
                              tooltip: 'Отменить запись',
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                color: scheme.error,
                              ),
                            ),
                            const SizedBox(width: 6),
                            AziEqualizerWave(
                              isPlaying: true,
                              color: scheme.primary,
                              height: 18,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Запись ${formatDurationMs(state.recordingElapsedMs)}',
                                style: textTheme.titleSmall,
                              ),
                            ),
                            FilledButton.icon(
                              onPressed: _toggleVoiceRecord,
                              icon: const Icon(Icons.send_rounded, size: 18),
                              label: const Text('Отправить'),
                            ),
                          ],
                        )
                      : Row(
                          children: [
                            IconButton(
                              onPressed: state.isProcessingMedia
                                  ? null
                                  : _pickAndSendVideo,
                              tooltip: 'Отправить короткое видео (до 14 с)',
                              icon: state.isProcessingMedia
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.videocam_outlined),
                            ),
                            Expanded(
                              child: TextField(
                                controller: _msgCtrl,
                                minLines: 1,
                                maxLines: 4,
                                textInputAction: TextInputAction.send,
                                onSubmitted: (_) => _sendText(),
                                decoration: InputDecoration(
                                  hintText: 'Зашифрованное сообщение...',
                                  filled: true,
                                  fillColor: scheme.surfaceContainerHigh,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(20),
                                    borderSide: BorderSide.none,
                                  ),
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            IconButton(
                              onPressed: _toggleVoiceRecord,
                              tooltip: 'Голосовое сообщение',
                              icon: const Icon(Icons.mic_none_rounded),
                            ),
                            IconButton.filled(
                              onPressed: _sending ? null : _sendText,
                              tooltip: 'Отправить',
                              icon: const Icon(Icons.arrow_upward_rounded),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _EncryptedMessageBubble extends StatelessWidget {
  const _EncryptedMessageBubble({
    super.key,
    required this.bridge,
    required this.state,
    required this.message,
    required this.isMine,
    required this.onLongPress,
    required this.onOpenVideo,
  });

  final AziBridgeController bridge;
  final AziPlayerState state;
  final ChatMessageItem message;
  final bool isMine;
  final VoidCallback onLongPress;
  final VoidCallback onOpenVideo;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final isPlayingThisVoice =
        state.playingVoiceMessageId == message.messageId && state.isVoicePlaying;
    final isLoadedVoice = state.playingVoiceMessageId == message.messageId;
    final voiceDur = (isLoadedVoice && state.voicePlaybackDurMs > 0)
        ? state.voicePlaybackDurMs
        : (message.mediaDurationMs > 0 ? message.mediaDurationMs : 1);
    final voicePos = isLoadedVoice ? state.voicePlaybackPosMs : 0;

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 300),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            crossAxisAlignment:
                isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              GestureDetector(
                onLongPress: onLongPress,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: isMine
                        ? scheme.primaryContainer
                        : scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(18),
                      topRight: const Radius.circular(18),
                      bottomLeft: Radius.circular(isMine ? 18 : 6),
                      bottomRight: Radius.circular(isMine ? 6 : 18),
                    ),
                  ),
                  child: !message.decrypted
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.lock_clock_outlined,
                              size: 16,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                'Не удалось расшифровать сообщение на этом устройстве',
                                style: textTheme.bodySmall,
                              ),
                            ),
                          ],
                        )
                      : switch (message.kind) {
                          'voice' => Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  onPressed: () {
                                    if (isPlayingThisVoice) {
                                      bridge.stopChatVoiceMessage();
                                    } else {
                                      bridge.playChatVoiceMessage(
                                        messageId: message.messageId,
                                        mediaB64: message.mediaB64,
                                      );
                                    }
                                  },
                                  tooltip: isPlayingThisVoice
                                      ? 'Остановить голосовое'
                                      : 'Воспроизвести голосовое',
                                  icon: Icon(
                                    isPlayingThisVoice
                                        ? Icons.pause_circle_filled_rounded
                                        : Icons.play_circle_filled_rounded,
                                    size: 30,
                                    color: scheme.primary,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      LinearProgressIndicator(
                                        value: (voicePos / voiceDur)
                                            .clamp(0.0, 1.0),
                                        minHeight: 4,
                                        borderRadius: BorderRadius.circular(2),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        isPlayingThisVoice
                                            ? '${formatDurationMs(voicePos)} / ${formatDurationMs(voiceDur)}'
                                            : formatDurationMs(
                                                message.mediaDurationMs,
                                              ),
                                        style: textTheme.labelSmall,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          'video' => InkWell(
                              onTap: onOpenVideo,
                              borderRadius: BorderRadius.circular(12),
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 4),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: scheme.surface,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      alignment: Alignment.center,
                                      child: Icon(
                                        Icons.play_arrow_rounded,
                                        color: scheme.primary,
                                        size: 28,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Видеосообщение (E2EE)',
                                          style: textTheme.labelLarge,
                                        ),
                                        Text(
                                          formatDurationMs(
                                            message.mediaDurationMs,
                                          ),
                                          style: textTheme.labelSmall,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          _ => Text(
                              message.text,
                              style: textTheme.bodyMedium?.copyWith(
                                color: isMine
                                    ? scheme.onPrimaryContainer
                                    : scheme.onSurface,
                              ),
                            ),
                        },
                ),
              ),
              if (message.reactions.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: _aggregateReactions(message.reactions)
                        .entries
                        .map(
                          (entry) => Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainer,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: scheme.outlineVariant,
                                width: 0.7,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AziReactionGlyph(
                                  value: entry.key,
                                  customEmojis: state.approvedCustomEmojis,
                                  size: 16,
                                ),
                                if (entry.value > 1) ...[
                                  const SizedBox(width: 4),
                                  Text(
                                    '${entry.value}',
                                    style: textTheme.labelSmall,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        )
                        .toList(growable: false),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Map<String, int> _aggregateReactions(Map<String, String> byUid) {
    final counts = <String, int>{};
    for (final value in byUid.values) {
      counts[value] = (counts[value] ?? 0) + 1;
    }
    return counts;
  }
}

class _ReactionChoiceChip extends StatelessWidget {
  const _ReactionChoiceChip({
    required this.selected,
    required this.onTap,
    required this.child,
  });

  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: selected ? scheme.primaryContainer : scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          alignment: Alignment.center,
          child: child,
        ),
      ),
    );
  }
}

class _ChatVideoPlayerDialog extends StatefulWidget {
  const _ChatVideoPlayerDialog({
    required this.bridge,
    required this.message,
  });

  final AziBridgeController bridge;
  final ChatMessageItem message;

  @override
  State<_ChatVideoPlayerDialog> createState() => _ChatVideoPlayerDialogState();
}

class _ChatVideoPlayerDialogState extends State<_ChatVideoPlayerDialog> {
  int _textureId = -1;

  @override
  void initState() {
    super.initState();
    _initVideo();
  }

  Future<void> _initVideo() async {
    final texId = await widget.bridge.createChatMediaTexture(
      cacheKey: 'chat_video_${widget.message.messageId}',
      mediaB64: widget.message.mediaB64,
      muted: false,
      looping: true,
    );
    if (!mounted) {
      if (texId >= 0) widget.bridge.disposeVideoBannerTexture(texId);
      return;
    }
    setState(() => _textureId = texId);
  }

  @override
  void dispose() {
    if (_textureId >= 0) {
      widget.bridge.disposeVideoBannerTexture(_textureId);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF101218),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: _textureId >= 0
                ? Texture(textureId: _textureId)
                : const Center(child: CircularProgressIndicator()),
          ),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                const AziE2eeLockIcon(size: 16),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text(
                    'Видеосообщение (E2EE)',
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Закрыть'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
