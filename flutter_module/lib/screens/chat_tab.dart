import 'package:flutter/widgets.dart';

import '../bridge/azi_bridge.dart';
import '../screens/call_screen.dart';
import '../screens/chat_room_screen.dart';
import '../theme/azi_studio_theme.dart';
import '../widgets/azi_logo.dart';
import '../widgets/azi_studio_icons.dart';
import '../widgets/azi_studio_ui.dart';
import '../widgets/azi_svg_icons.dart';

/// Pure WidgetsApp E2EE Messenger tab (zero material_ui, zero Material Icons).
class ChatTab extends StatefulWidget {
  const ChatTab({
    super.key,
    required this.bridge,
    required this.state,
  });

  final AziBridgeController bridge;
  final AziPlayerState state;

  @override
  State<ChatTab> createState() => _ChatTabState();
}

class _ChatTabState extends State<ChatTab> {
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _emojiTitleCtrl = TextEditingController();
  List<PublicProfileModel> _searchResults = const <PublicProfileModel>[];
  bool _searching = false;
  bool _hasSearched = false;
  bool _emojiSheetOpen = false;
  String? _feedback;

  @override
  void initState() {
    super.initState();
    AziOverlayCoordinator.instance.addListener(_onCoordinatorDismiss);
  }

  @override
  void dispose() {
    AziOverlayCoordinator.instance.removeListener(_onCoordinatorDismiss);
    _searchCtrl.dispose();
    _emojiTitleCtrl.dispose();
    super.dispose();
  }

  void _onCoordinatorDismiss() {
    if (!mounted || !_emojiSheetOpen) return;
    setState(() => _emojiSheetOpen = false);
  }

  Future<void> _searchFriends(String query) async {
    final trimmed = query.trim();
    final clean = trimmed.replaceFirst(RegExp(r'^@+'), '');
    if (!widget.state.isGoogleUser || clean.length < 2) {
      setState(() {
        _searchResults = const <PublicProfileModel>[];
        _hasSearched = false;
      });
      return;
    }
    setState(() {
      _searching = true;
      _hasSearched = true;
    });
    final list = await widget.bridge.searchUsers(trimmed);
    if (!mounted) return;
    setState(() {
      _searchResults = list
          .where((u) => u.uid != widget.state.currentUid)
          .toList(growable: false);
      _searching = false;
    });
  }

  Future<void> _sendRequestToUser(PublicProfileModel target) async {
    final (chatId, err) = await widget.bridge.sendChatRequest(target.uid);
    if (!mounted) return;
    if (err != null) {
      setState(() => _feedback = err);
      return;
    }
    final existing = widget.bridge.state.chats
        .where((c) => c.chatId == chatId || c.peerUid == target.uid)
        .firstOrNull;
    if (existing != null) {
      Navigator.of(context).push(
        AziSlidePageRoute<void>(
          builder: (_) => ChatRoomScreen(
            bridge: widget.bridge,
            chatId: existing.chatId,
            peerUid: existing.peerUid,
            peerDisplayName: existing.peerDisplayName,
            peerNickname: existing.peerNickname,
            peerVerified: existing.peerVerified,
            peerIsAdmin: existing.peerIsAdmin,
            peerAvatarBytes: existing.peerAvatarBytes,
          ),
        ),
      );
      return;
    }
    setState(() {
      _feedback =
          'Заявка в защищённый чат отправлена для ${target.displayName}.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 180),
          children: <Widget>[
            Row(
              children: <Widget>[
                AziLogoMark(size: 28, primaryColor: colors.textPrimary),
                const SizedBox(width: 10),
                Text('Чат', style: type.display),
                const SizedBox(width: 8),
                const AziE2eeLockIcon(size: 18),
                const Spacer(),
                if (state.isGoogleUser)
                  AziIconButton(
                    icon: AziIconKind.reactionAdd,
                    semanticsLabel: 'Кастомные эмодзи',
                    backgroundColor: colors.panelElevated,
                    borderColor: colors.hairline,
                    onPressed: () {
                      _emojiTitleCtrl.clear();
                      setState(() => _emojiSheetOpen = true);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 14),
            if (!state.isGoogleUser)
              AziPanel(
                padding: const EdgeInsets.all(20),
                borderRadius: 22,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('Защищённый мессенджер', style: type.titleMd),
                    const SizedBox(height: 6),
                    Text(
                      'Войдите через Google, чтобы искать друзей по @никнейму и отправлять защищённые сообщения, голосовые и видео.',
                      style: type.body.copyWith(color: colors.textSecondary),
                    ),
                    const SizedBox(height: 16),
                    AziButton(
                      label: 'Войти через Google',
                      icon: AziIconKind.profileFilled,
                      expanded: true,
                      onPressed: widget.bridge.signInWithGoogle,
                    ),
                  ],
                ),
              )
            else ...<Widget>[
              AziPanel(
                padding: const EdgeInsets.all(14),
                borderRadius: 20,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Найти собеседника по @никнейму',
                      style: type.titleSm,
                    ),
                    const SizedBox(height: 10),
                    AziTextField(
                      controller: _searchCtrl,
                      placeholder: 'Введите @никнейм или имя друга',
                      leadingIcon: AziIconKind.search,
                      onSubmitted: _searchFriends,
                      onChanged: (v) {
                        if (v.trim().isEmpty) _searchFriends('');
                      },
                      trailing: AziIconButton(
                        icon: AziIconKind.arrowRight,
                        semanticsLabel: 'Найти',
                        visualSize: 34,
                        iconSize: 18,
                        onPressed: () => _searchFriends(_searchCtrl.text),
                      ),
                    ),
                    if (_searching)
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Center(
                          child: AziSpinner(size: 20, color: colors.accent),
                        ),
                      )
                    else if (_hasSearched && _searchResults.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          'Пользователь не найден.',
                          style: type.caption,
                        ),
                      )
                    else if (_searchResults.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 10),
                      ..._searchResults.map(
                        (user) => Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: colors.panelElevated,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: colors.hairline),
                            ),
                            child: Row(
                              children: <Widget>[
                                AziAvatar(
                                  name: user.displayName,
                                  bytes: user.avatarBytes,
                                  size: 38,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Row(
                                        children: <Widget>[
                                          Flexible(
                                            child: Text(
                                              user.displayName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: type.bodyMedium,
                                            ),
                                          ),
                                          AziProfileInlineIcons(
                                            verified: user.verified,
                                            isAdmin: user.isAdmin,
                                            iconSize: 15,
                                          ),
                                        ],
                                      ),
                                      Text(
                                        user.primaryNickname != null
                                            ? '@${user.primaryNickname}'
                                            : 'Без никнейма',
                                        style: type.caption,
                                      ),
                                    ],
                                  ),
                                ),
                                AziButton(
                                  label: 'Написать',
                                  variant: AziButtonVariant.secondary,
                                  compact: true,
                                  onPressed: () => _sendRequestToUser(user),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (_feedback != null) ...<Widget>[
                const SizedBox(height: 12),
                AziPanel(
                  color: colors.panelElevated,
                  padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          _feedback!,
                          style: type.caption.copyWith(
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                      AziIconButton(
                        icon: AziIconKind.close,
                        iconSize: 16,
                        semanticsLabel: 'Скрыть',
                        onPressed: () => setState(() => _feedback = null),
                      ),
                    ],
                  ),
                ),
              ],
              if (state.incomingChatRequests.isNotEmpty) ...<Widget>[
                const SizedBox(height: 18),
                Text(
                  'Входящие заявки в чат (${state.incomingChatRequests.length})',
                  style: type.titleMd,
                ),
                const SizedBox(height: 8),
                ...state.incomingChatRequests.map(
                  (req) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: AziPanel(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(req.fromDisplayName, style: type.titleSm),
                                if (req.fromNickname.isNotEmpty)
                                  Text(
                                    '@${req.fromNickname}',
                                    style: type.caption.copyWith(
                                      color: colors.accent,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          AziButton(
                            label: 'Принять',
                            compact: true,
                            onPressed: () async {
                              final (chatId, err) =
                                  await widget.bridge.acceptChatRequest(req.id);
                              if (!mounted) return;
                              if (err != null) {
                                setState(() => _feedback = err);
                              } else if (chatId != null) {
                                Navigator.of(context).push(
                                  AziSlidePageRoute<void>(
                                    builder: (_) => ChatRoomScreen(
                                      bridge: widget.bridge,
                                      chatId: chatId,
                                      peerUid: req.fromUid,
                                      peerDisplayName: req.fromDisplayName,
                                      peerNickname: req.fromNickname.isNotEmpty
                                          ? req.fromNickname
                                          : null,
                                    ),
                                  ),
                                );
                              }
                            },
                          ),
                          AziIconButton(
                            icon: AziIconKind.close,
                            semanticsLabel: 'Отклонить',
                            color: colors.textMuted,
                            onPressed: () =>
                                widget.bridge.rejectChatRequest(req.id),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              if (state.outgoingChatRequests.isNotEmpty) ...<Widget>[
                const SizedBox(height: 14),
                Text(
                  'Исходящие заявки (${state.outgoingChatRequests.length})',
                  style: type.caption.copyWith(color: colors.textSecondary),
                ),
                const SizedBox(height: 6),
                ...state.outgoingChatRequests.map(
                  (req) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: AziPanel(
                      color: colors.panelSubtle,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              '${req.toDisplayName}${req.toNickname.isNotEmpty ? ' (@${req.toNickname})' : ''}',
                              style: type.bodyMedium,
                            ),
                          ),
                          Text('Ожидает ответа', style: type.caption),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                children: <Widget>[
                  Text('Диалоги', style: type.titleMd),
                  const SizedBox(width: 8),
                  Text(
                    state.chatKeysReady
                        ? 'Шифрование активно'
                        : 'Инициализация...',
                    style: type.caption,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (state.chats.isEmpty)
                AziPanel(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    'Пока нет открытых чатов. Найдите друга по @никнейму выше и отправьте заявку.',
                    style: type.body.copyWith(color: colors.textSecondary),
                  ),
                )
              else
                ...state.chats.map((chat) {
                  final previewLabel = switch (chat.lastMessageKind) {
                    'voice' => 'Голосовое сообщение',
                    'video' => 'Видеосообщение',
                    'text' => 'Зашифрованное сообщение',
                    _ => 'Нажмите, чтобы открыть чат',
                  };
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: AziPanel(
                      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
                      onTap: () {
                        Navigator.of(context).push(
                          AziSlidePageRoute<void>(
                            builder: (_) => ChatRoomScreen(
                              bridge: widget.bridge,
                              chatId: chat.chatId,
                              peerUid: chat.peerUid,
                              peerDisplayName: chat.peerDisplayName,
                              peerNickname: chat.peerNickname,
                              peerVerified: chat.peerVerified,
                              peerIsAdmin: chat.peerIsAdmin,
                              peerAvatarBytes: chat.peerAvatarBytes,
                            ),
                          ),
                        );
                      },
                      child: Row(
                        children: <Widget>[
                          AziAvatar(
                            name: chat.peerDisplayName,
                            bytes: chat.peerAvatarBytes,
                            size: 46,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Row(
                                  children: <Widget>[
                                    Flexible(
                                      child: Text(
                                        chat.peerDisplayName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: type.titleSm,
                                      ),
                                    ),
                                    AziProfileInlineIcons(
                                      verified: chat.peerVerified,
                                      isAdmin: chat.peerIsAdmin,
                                      iconSize: 16,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  chat.peerNickname != null
                                      ? '@${chat.peerNickname} · $previewLabel'
                                      : previewLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: type.caption,
                                ),
                              ],
                            ),
                          ),
                          AziIconButton(
                            icon: AziIconKind.phone,
                            semanticsLabel: 'Позвонить другу',
                            color: colors.accent,
                            onPressed: () async {
                              final (_, err) =
                                  await widget.bridge.startFriendCall(
                                peerUid: chat.peerUid,
                                peerDisplayName: chat.peerDisplayName,
                                chatId: chat.chatId,
                              );
                              if (!mounted) return;
                              if (err != null) {
                                setState(() => _feedback = err);
                              } else {
                                await Navigator.of(context).push(
                                  AziSlidePageRoute<void>(
                                    builder: (_) => CallScreen(
                                      bridge: widget.bridge,
                                      initialPeerName: chat.peerDisplayName,
                                      initialPeerNickname: chat.peerNickname,
                                    ),
                                  ),
                                );
                              }
                            },
                          ),
                          AziIcon(
                            AziIconKind.chevronRight,
                            size: 18,
                            color: colors.textMuted,
                          ),
                        ],
                      ),
                    ),
                  );
                }),
            ],
          ],
        ),
        if (_emojiSheetOpen)
          Positioned.fill(
            child: AziSheetFrame(
              title: 'Кастомные эмодзи',
              subtitle: 'Фото, GIF или короткое видео до 3.5с (бесплатно)',
              onClose: () => setState(() => _emojiSheetOpen = false),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'Новое эмодзи сразу появится в вашей коллекции.',
                    style: type.caption.copyWith(color: colors.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  AziTextField(
                    controller: _emojiTitleCtrl,
                    placeholder: 'Название эмодзи (например: Котик)',
                    leadingIcon: AziIconKind.emoji,
                  ),
                  const SizedBox(height: 12),
                  AziButton(
                    label: widget.bridge.state.isProcessingMedia
                        ? 'Обработка…'
                        : 'Выбрать фото, GIF или видео',
                    icon: AziIconKind.reactionAdd,
                    expanded: true,
                    onPressed: widget.bridge.state.isProcessingMedia
                        ? null
                        : () async {
                            final title = _emojiTitleCtrl.text.trim();
                            if (title.isEmpty) {
                              setState(() {
                                _feedback = 'Введите название для эмодзи.';
                                _emojiSheetOpen = false;
                              });
                              return;
                            }
                            final (status, msg) = await widget.bridge
                                .pickAndSubmitCustomEmoji(title);
                            if (!mounted) return;
                            setState(() {
                              _emojiSheetOpen = false;
                              _feedback =
                                  (status == 'pending_review' ||
                                          status == 'success')
                                      ? 'Эмодзи добавлено.'
                                      : (msg ?? 'Выбор отменён.');
                            });
                          },
                  ),
                  if (widget.bridge.state.myCustomEmojis.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 16),
                    Text('Мои заявки на эмодзи', style: type.titleSm),
                    const SizedBox(height: 8),
                    ...widget.bridge.state.myCustomEmojis.map(
                      (em) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: colors.panelElevated,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: colors.hairline),
                          ),
                          child: Row(
                            children: <Widget>[
                              AziReactionGlyph(
                                value: em.reactionToken,
                                customEmojis: <CustomEmojiItem>[em],
                                size: 32,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(em.title, style: type.bodyMedium),
                                    Text(
                                      em.status == 'approved'
                                          ? 'Одобрено'
                                          : (em.status == 'rejected'
                                              ? 'Отклонено: ${em.rejectionReason}'
                                              : 'На проверке администратора'),
                                      style: type.caption.copyWith(
                                        color: em.status == 'rejected'
                                            ? colors.danger
                                            : colors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}
