import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../bridge/azi_bridge.dart';
import '../screens/call_screen.dart';
import '../theme/azi_studio_theme.dart';
import '../widgets/azi_studio_icons.dart';
import '../widgets/azi_studio_ui.dart';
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
  final TextEditingController _reportReasonCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  String? _errorText;
  bool _sending = false;
  int _lastMsgCount = 0;

  // In-tree overlays (pure WidgetsApp, zero Material dialogs/sheets)
  String? _safetyFingerprint;
  bool _copiedFingerprint = false;
  ChatMessageItem? _videoMessage;
  ChatMessageItem? _reactionTarget;
  ChatMessageItem? _reportTarget;

  bool get _hasOverlay =>
      _safetyFingerprint != null ||
      _videoMessage != null ||
      _reactionTarget != null ||
      _reportTarget != null;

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
    _reportReasonCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _closeTopOverlay() {
    setState(() {
      if (_reportTarget != null) {
        _reportTarget = null;
      } else if (_reactionTarget != null) {
        _reactionTarget = null;
      } else if (_videoMessage != null) {
        _videoMessage = null;
      } else if (_safetyFingerprint != null) {
        _safetyFingerprint = null;
      }
    });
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

  Future<void> _copySafetyFingerprint(String fingerprint) async {
    if (fingerprint.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: fingerprint));
    if (!mounted) return;
    setState(() => _copiedFingerprint = true);
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copiedFingerprint = false);
    });
  }

  Future<void> _submitReport(ChatMessageItem msg) async {
    final reason = _reportReasonCtrl.text;
    _reportReasonCtrl.clear();
    setState(() => _reportTarget = null);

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
      reason: reason,
    );
    if (!mounted) return;
    setState(() {
      _errorText = err ?? 'Жалоба отправлена главному администратору.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);

    return PopScope(
      canPop: !_hasOverlay,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _hasOverlay) _closeTopOverlay();
      },
      child: AnimatedBuilder(
        animation: widget.bridge,
        builder: (context, _) {
          final state = widget.bridge.state;
          final messages = state.activeChatMessages;

          if (messages.length != _lastMsgCount) {
            _lastMsgCount = messages.length;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (_scrollCtrl.hasClients) {
                _scrollCtrl.animateTo(
                  _scrollCtrl.position.maxScrollExtent,
                  duration: const Duration(milliseconds: 240),
                  curve: AziSprings.smoothOut,
                );
              }
            });
          }

          return ColoredBox(
            color: colors.background,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                SafeArea(
                  child: Column(
                    children: <Widget>[
                      // Top Studio Bar
                      Container(
                        padding: const EdgeInsets.fromLTRB(6, 6, 8, 8),
                        decoration: BoxDecoration(
                          color: colors.glassTop,
                          border: Border(
                            bottom: BorderSide(color: colors.hairline, width: 1),
                          ),
                        ),
                        child: Row(
                          children: <Widget>[
                            AziIconButton(
                              icon: AziIconKind.chevronLeft,
                              semanticsLabel: 'Назад',
                              onPressed: () => Navigator.of(context).maybePop(),
                            ),
                            AziAvatar(
                              name: widget.peerDisplayName,
                              bytes: widget.peerAvatarBytes,
                              size: 38,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Row(
                                    children: <Widget>[
                                      Flexible(
                                        child: Text(
                                          widget.peerDisplayName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: type.titleSm,
                                        ),
                                      ),
                                      AziProfileInlineIcons(
                                        verified: widget.peerVerified,
                                        isAdmin: widget.peerIsAdmin,
                                        iconSize: 15,
                                      ),
                                    ],
                                  ),
                                  if (widget.peerNickname != null)
                                    Text(
                                      '@${widget.peerNickname}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: type.caption.copyWith(
                                        color: colors.accent,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            AziIconButton(
                              icon: AziIconKind.phone,
                              semanticsLabel: 'Позвонить другу (E2EE)',
                              onPressed: _startVoiceCall,
                            ),
                            Semantics(
                              button: true,
                              label: 'Проверка сквозного шифрования',
                              child: AziSpringPress(
                                scaleDown: 0.9,
                                onTap: () => setState(() {
                                  _safetyFingerprint =
                                      state.activeChatFingerprint;
                                  _copiedFingerprint = false;
                                }),
                                child: const SizedBox(
                                  width: 48,
                                  height: 48,
                                  child: Center(
                                    child: AziE2eeLockIcon(size: 21),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      if (_errorText != null)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                          padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
                          decoration: BoxDecoration(
                            color: colors.panelElevated,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: colors.hairlineStrong),
                          ),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  _errorText!,
                                  style: type.caption.copyWith(
                                    color: colors.textPrimary,
                                  ),
                                ),
                              ),
                              AziIconButton(
                                icon: AziIconKind.close,
                                iconSize: 17,
                                semanticsLabel: 'Скрыть',
                                onPressed: () =>
                                    setState(() => _errorText = null),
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
                                    children: <Widget>[
                                      const AziE2eeLockIcon(size: 40),
                                      const SizedBox(height: 14),
                                      Text(
                                        'Защищённый чат готов',
                                        style: type.titleMd,
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        'Отправляйте текст, голосовые или короткие видео. Зажмите сообщение для реакции или жалобы.',
                                        textAlign: TextAlign.center,
                                        style: type.body.copyWith(
                                          color: colors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : ListView.builder(
                                controller: _scrollCtrl,
                                physics: const BouncingScrollPhysics(),
                                padding:
                                    const EdgeInsets.fromLTRB(12, 12, 12, 16),
                                itemCount: messages.length,
                                itemBuilder: (context, idx) {
                                  final msg = messages[idx];
                                  final isMine =
                                      msg.senderUid == state.currentUid;
                                  return RepaintBoundary(
                                    key: ValueKey<String>(msg.messageId),
                                    child: _EncryptedMessageBubble(
                                      bridge: widget.bridge,
                                      state: state,
                                      message: msg,
                                      isMine: isMine,
                                      onLongPress: () => setState(
                                        () => _reactionTarget = msg,
                                      ),
                                      onOpenVideo: () {
                                        if (msg.mediaB64.isNotEmpty) {
                                          setState(() => _videoMessage = msg);
                                        }
                                      },
                                    ),
                                  );
                                },
                              ),
                      ),

                      // Voice Recording Bar / Composer
                      Container(
                        padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
                        decoration: BoxDecoration(
                          color: colors.glassTop,
                          border: Border(
                            top: BorderSide(color: colors.hairline, width: 1),
                          ),
                        ),
                        child: state.isRecordingVoice
                            ? Row(
                                children: <Widget>[
                                  AziIconButton(
                                    icon: AziIconKind.trash,
                                    color: colors.danger,
                                    semanticsLabel: 'Отменить запись',
                                    onPressed:
                                        widget.bridge.cancelVoiceRecording,
                                  ),
                                  const SizedBox(width: 4),
                                  AziEqualizerWave(
                                    isPlaying: true,
                                    color: colors.accent,
                                    height: 18,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'Запись ${formatDurationMs(state.recordingElapsedMs)}',
                                      style: type.titleSm,
                                    ),
                                  ),
                                  AziButton(
                                    label: 'Отправить',
                                    icon: AziIconKind.send,
                                    compact: true,
                                    onPressed: _toggleVoiceRecord,
                                  ),
                                ],
                              )
                            : Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: <Widget>[
                                  state.isProcessingMedia
                                      ? const SizedBox(
                                          width: 48,
                                          height: 48,
                                          child: Center(
                                            child: AziSpinner(size: 20),
                                          ),
                                        )
                                      : AziIconButton(
                                          icon: AziIconKind.videocam,
                                          semanticsLabel:
                                              'Отправить короткое видео (до 14 с)',
                                          onPressed: _pickAndSendVideo,
                                        ),
                                  Expanded(
                                    child: AziTextField(
                                      controller: _msgCtrl,
                                      placeholder: 'Зашифрованное сообщение...',
                                      minLines: 1,
                                      maxLines: 4,
                                      onSubmitted: (_) => _sendText(),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  AziIconButton(
                                    icon: AziIconKind.mic,
                                    semanticsLabel: 'Голосовое сообщение',
                                    onPressed: _toggleVoiceRecord,
                                  ),
                                  AziIconButton(
                                    icon: AziIconKind.arrowUp,
                                    semanticsLabel: 'Отправить',
                                    backgroundColor: _sending
                                        ? colors.panelElevated
                                        : colors.accent,
                                    color: _sending
                                        ? colors.textMuted
                                        : colors.onAccent,
                                    visualSize: 40,
                                    borderRadius: 20,
                                    onPressed: _sending ? null : _sendText,
                                  ),
                                ],
                              ),
                      ),
                    ],
                  ),
                ),

                // Overlay: Safety Number Fingerprint
                if (_safetyFingerprint != null)
                  Positioned.fill(
                    child: AziModalFrame(
                      title: 'Сквозное шифрование (Rust)',
                      subtitle: 'X25519 + HKDF-SHA256 + AES-256-GCM',
                      onClose: () => setState(() => _safetyFingerprint = null),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Сообщения, голосовые и видео шифруются на устройстве через ядро Rust. Сервер и администратор не имеют доступа к переписке.',
                            style: type.body.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Код безопасности беседы:',
                            style: type.caption,
                          ),
                          const SizedBox(height: 6),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: colors.panelElevated,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: colors.hairlineStrong),
                            ),
                            child: Text(
                              _safetyFingerprint!.isNotEmpty
                                  ? _safetyFingerprint!
                                  : 'Вычисляется...',
                              style: type.titleSm.copyWith(
                                letterSpacing: 1.4,
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: <Widget>[
                              if (_safetyFingerprint!.isNotEmpty) ...<Widget>[
                                Expanded(
                                  child: AziButton(
                                    label: _copiedFingerprint
                                        ? 'Скопировано'
                                        : 'Копировать',
                                    icon: _copiedFingerprint
                                        ? AziIconKind.check
                                        : AziIconKind.copy,
                                    variant: AziButtonVariant.secondary,
                                    onPressed: () => _copySafetyFingerprint(
                                      _safetyFingerprint!,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                              ],
                              Expanded(
                                child: AziButton(
                                  label: 'Понятно',
                                  onPressed: () => setState(
                                    () => _safetyFingerprint = null,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),

                // Overlay: Video Player
                if (_videoMessage != null)
                  Positioned.fill(
                    child: _ChatVideoPlayerOverlay(
                      bridge: widget.bridge,
                      message: _videoMessage!,
                      onClose: () => setState(() => _videoMessage = null),
                    ),
                  ),

                // Overlay: Long-press Reactions & Report Sheet
                if (_reactionTarget != null)
                  Positioned.fill(
                    child: _ReactionSheetOverlay(
                      message: _reactionTarget!,
                      state: state,
                      onClose: () => setState(() => _reactionTarget = null),
                      onPickReaction: (token) {
                        final target = _reactionTarget!;
                        setState(() => _reactionTarget = null);
                        widget.bridge.toggleChatReaction(
                          chatId: widget.chatId,
                          messageId: target.messageId,
                          reactionValue: token,
                        );
                      },
                      onReport: () {
                        final target = _reactionTarget!;
                        _reportReasonCtrl.clear();
                        setState(() {
                          _reactionTarget = null;
                          _reportTarget = target;
                        });
                      },
                    ),
                  ),

                // Overlay: Report Message Dialog
                if (_reportTarget != null)
                  Positioned.fill(
                    child: AziModalFrame(
                      title: 'Пожаловаться администратору',
                      onClose: () => setState(() => _reportTarget = null),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Чат защищён сквозным шифрованием. При отправке жалобы расшифрованный фрагмент этого сообщения и ваша причина будут отправлены главному администратору.',
                            style: type.body.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text('Причина жалобы', style: type.caption),
                          const SizedBox(height: 6),
                          AziTextField(
                            controller: _reportReasonCtrl,
                            placeholder: 'Опишите причину (до 300 символов)',
                            minLines: 2,
                            maxLines: 4,
                            autofocus: true,
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: AziButton(
                                  label: 'Отмена',
                                  variant: AziButtonVariant.ghost,
                                  onPressed: () =>
                                      setState(() => _reportTarget = null),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: AziButton(
                                  label: 'Отправить жалобу',
                                  variant: AziButtonVariant.danger,
                                  onPressed: () =>
                                      _submitReport(_reportTarget!),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ReactionSheetOverlay extends StatelessWidget {
  const _ReactionSheetOverlay({
    required this.message,
    required this.state,
    required this.onClose,
    required this.onPickReaction,
    required this.onReport,
  });

  final ChatMessageItem message;
  final AziPlayerState state;
  final VoidCallback onClose;
  final ValueChanged<String?> onPickReaction;
  final VoidCallback onReport;

  @override
  Widget build(BuildContext context) {
    const standardEmojis = <String>['❤️', '🔥', '👍', '😂', '🎵', '😭'];
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);
    final myUid = state.currentUid;
    final currentMyReaction = myUid != null ? message.reactions[myUid] : null;
    final customEmojis = state.approvedCustomEmojis;

    return AziSheetFrame(
      title: 'Реакция на сообщение',
      onClose: onClose,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final emoji in standardEmojis)
                _ReactionChoiceChip(
                  selected: currentMyReaction == emoji,
                  onTap: () => onPickReaction(
                    currentMyReaction == emoji ? null : emoji,
                  ),
                  child: Text(emoji, style: const TextStyle(fontSize: 22)),
                ),
              for (final custom in customEmojis)
                _ReactionChoiceChip(
                  selected: currentMyReaction == custom.reactionToken,
                  onTap: () {
                    final tok = custom.reactionToken;
                    onPickReaction(currentMyReaction == tok ? null : tok);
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
          Container(height: 1, color: colors.hairline),
          const SizedBox(height: 12),
          AziSpringPress(
            onTap: onReport,
            child: Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 56),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: colors.dangerSurface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: colors.danger.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: <Widget>[
                  AziIcon(AziIconKind.flag, size: 20, color: colors.danger),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Пожаловаться на сообщение',
                          style: type.titleSm.copyWith(color: colors.danger),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'В целях модерации приложенный фрагмент и причина будут переданы главному администратору.',
                          style: type.caption.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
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

class _EncryptedMessageBubble extends StatelessWidget {
  const _EncryptedMessageBubble({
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
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);

    final isPlayingThisVoice =
        state.playingVoiceMessageId == message.messageId && state.isVoicePlaying;
    final isLoadedVoice = state.playingVoiceMessageId == message.messageId;
    final voiceDur = (isLoadedVoice && state.voicePlaybackDurMs > 0)
        ? state.voicePlaybackDurMs
        : (message.mediaDurationMs > 0 ? message.mediaDurationMs : 1);
    final voicePos = isLoadedVoice ? state.voicePlaybackPosMs : 0;

    final bubbleBg = isMine
        ? colors.accent.withValues(alpha: colors.isDark ? 0.19 : 0.14)
        : colors.panelElevated;
    final bubbleBorder = isMine
        ? colors.accent.withValues(alpha: colors.isDark ? 0.34 : 0.25)
        : colors.hairline;

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 304),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            crossAxisAlignment:
                isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: <Widget>[
              GestureDetector(
                onLongPress: onLongPress,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: bubbleBg,
                    border: Border.all(color: bubbleBorder, width: 1),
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
                          children: <Widget>[
                            AziIcon(
                              AziIconKind.lockClock,
                              size: 16,
                              color: colors.textMuted,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                'Не удалось расшифровать сообщение на этом устройстве',
                                style: type.caption,
                              ),
                            ),
                          ],
                        )
                      : switch (message.kind) {
                          'voice' => Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                AziIconButton(
                                  icon: isPlayingThisVoice
                                      ? AziIconKind.pauseCircle
                                      : AziIconKind.playCircle,
                                  iconSize: 30,
                                  color: colors.accent,
                                  semanticsLabel: isPlayingThisVoice
                                      ? 'Остановить голосовое'
                                      : 'Воспроизвести голосовое',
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
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      AziProgressBar(
                                        value: voicePos / voiceDur,
                                        height: 4,
                                        color: colors.accent,
                                      ),
                                      const SizedBox(height: 5),
                                      Text(
                                        isPlayingThisVoice
                                            ? '${formatDurationMs(voicePos)} / ${formatDurationMs(voiceDur)}'
                                            : formatDurationMs(
                                                message.mediaDurationMs,
                                              ),
                                        style: type.monoTimer.copyWith(
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          'video' => AziSpringPress(
                              scaleDown: 0.96,
                              onTap: onOpenVideo,
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 4),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: colors.panel,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: colors.hairlineStrong,
                                        ),
                                      ),
                                      alignment: Alignment.center,
                                      child: AziIcon(
                                        AziIconKind.play,
                                        size: 22,
                                        color: colors.accent,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Text(
                                          'Видеосообщение (E2EE)',
                                          style: type.bodyMedium,
                                        ),
                                        Text(
                                          formatDurationMs(
                                            message.mediaDurationMs,
                                          ),
                                          style: type.monoTimer.copyWith(
                                            fontSize: 11,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          _ => Text(
                              message.text,
                              style: type.body.copyWith(
                                color: colors.textPrimary,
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
                              color: colors.panel,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: colors.hairlineStrong,
                                width: 0.8,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                AziReactionGlyph(
                                  value: entry.key,
                                  customEmojis: state.approvedCustomEmojis,
                                  size: 16,
                                ),
                                if (entry.value > 1) ...<Widget>[
                                  const SizedBox(width: 4),
                                  Text(
                                    '${entry.value}',
                                    style: type.caption.copyWith(
                                      fontSize: 11,
                                      color: colors.textPrimary,
                                    ),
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
    final colors = AziStudioTheme.colorsOf(context);
    return AziSpringPress(
      scaleDown: 0.90,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? colors.accent.withValues(alpha: colors.isDark ? 0.22 : 0.14)
              : colors.panelElevated,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? colors.accent : colors.hairline,
            width: 1,
          ),
        ),
        alignment: Alignment.center,
        child: child,
      ),
    );
  }
}

class _ChatVideoPlayerOverlay extends StatefulWidget {
  const _ChatVideoPlayerOverlay({
    required this.bridge,
    required this.message,
    required this.onClose,
  });

  final AziBridgeController bridge;
  final ChatMessageItem message;
  final VoidCallback onClose;

  @override
  State<_ChatVideoPlayerOverlay> createState() =>
      _ChatVideoPlayerOverlayState();
}

class _ChatVideoPlayerOverlayState extends State<_ChatVideoPlayerOverlay> {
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
    final colors = AziStudioTheme.colorsOf(context);
    return AziModalFrame(
      title: 'Видеосообщение (E2EE)',
      onClose: widget.onClose,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Container(
              color: const Color(0xFF0A0B0F),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: _textureId >= 0
                    ? Texture(textureId: _textureId)
                    : Center(child: AziSpinner(color: colors.accent)),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              const AziE2eeLockIcon(size: 16),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Расшифровано локально через Rust',
                  style: AziStudioTheme.typeOf(context).caption,
                ),
              ),
              AziButton(
                label: 'Закрыть',
                variant: AziButtonVariant.secondary,
                compact: true,
                onPressed: widget.onClose,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
