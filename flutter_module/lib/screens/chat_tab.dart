import 'package:material_ui/material_ui.dart';
import '../bridge/azi_bridge.dart';
import '../screens/call_screen.dart';
import '../screens/chat_room_screen.dart';
import '../widgets/azi_logo.dart';
import '../widgets/azi_svg_icons.dart';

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
  List<PublicProfileModel> _searchResults = const [];
  bool _searching = false;
  bool _hasSearched = false;
  String? _feedback;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _searchFriends(String query) async {
    final trimmed = query.trim();
    if (!widget.state.isGoogleUser || trimmed.isEmpty) {
      setState(() {
        _searchResults = const [];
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
    // Check if an active chat thread already exists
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

  Future<void> _openCustomEmojiStudio() async {
    final titleCtrl = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final st = widget.bridge.state;
            final scheme = Theme.of(ctx).colorScheme;
            final textTheme = Theme.of(ctx).textTheme;
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  18,
                  18,
                  18,
                  MediaQuery.viewInsetsOf(ctx).bottom + 20,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Кастомные эмодзи (бесплатно)',
                      style: textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Загрузите фото, GIF или короткое видео (до 3.5с). После одобрения администратором эмодзи появится у всех в чате.',
                      style: textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: titleCtrl,
                      maxLength: 32,
                      decoration: const InputDecoration(
                        labelText: 'Название эмодзи (например: Котик)',
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: st.isProcessingMedia
                            ? null
                            : () async {
                                final title = titleCtrl.text.trim();
                                if (title.isEmpty) {
                                  setState(
                                    () => _feedback =
                                        'Введите название для эмодзи.',
                                  );
                                  return;
                                }
                                final (status, msg) = await widget.bridge
                                    .pickAndSubmitCustomEmoji(title);
                                if (!mounted) return;
                                Navigator.of(ctx).pop();
                                setState(() {
                                  _feedback = status == 'pending_review'
                                      ? 'Эмодзи отправлено на одобрение администратору.'
                                      : (msg ?? 'Выбор отменён.');
                                });
                              },
                        icon: const Icon(Icons.add_reaction_outlined),
                        label: const Text('Выбрать фото, GIF или видео'),
                      ),
                    ),
                    if (st.myCustomEmojis.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text('Мои заявки на эмодзи', style: textTheme.labelLarge),
                      const SizedBox(height: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 200),
                        child: ListView(
                          shrinkWrap: true,
                          children: st.myCustomEmojis
                              .map(
                                (em) => ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: AziReactionGlyph(
                                    value: em.reactionToken,
                                    customEmojis: [em],
                                    size: 32,
                                  ),
                                  title: Text(em.title),
                                  subtitle: Text(
                                    em.status == 'approved'
                                        ? 'Одобрено'
                                        : (em.status == 'rejected'
                                            ? 'Отклонено: ${em.rejectionReason}'
                                            : 'На проверке администратора'),
                                    style: TextStyle(
                                      color: em.status == 'rejected'
                                          ? scheme.error
                                          : scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              )
                              .toList(growable: false),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Row(
          children: [
            AziLogoMark(size: 28, primaryColor: scheme.onSurface),
            const SizedBox(width: 10),
            Text('Чат', style: textTheme.titleLarge),
            const SizedBox(width: 8),
            const AziE2eeLockIcon(size: 18),
            const Spacer(),
            if (state.isGoogleUser)
              IconButton(
                onPressed: _openCustomEmojiStudio,
                tooltip: 'Кастомные эмодзи',
                icon: const Icon(Icons.add_reaction_outlined),
              ),
          ],
        ),
        const SizedBox(height: 12),

        if (!state.isGoogleUser) ...[
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: scheme.outlineVariant, width: 0.9),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Защищённый мессенджер', style: textTheme.titleMedium),
                const SizedBox(height: 6),
                Text(
                  'Войдите через Google, чтобы искать друзей по @никнейму, обмениваться голосовыми и видеосообщениями со сквозным шифрованием Rust.',
                  style: textTheme.bodyMedium,
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: widget.bridge.signInWithGoogle,
                    child: const Text('Войти через Google'),
                  ),
                ),
              ],
            ),
          ),
        ] else ...[
          // Find friend by @nickname
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: scheme.outlineVariant, width: 0.8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Найти собеседника по @никнейму', style: textTheme.titleSmall),
                const SizedBox(height: 8),
                TextField(
                  controller: _searchCtrl,
                  textInputAction: TextInputAction.search,
                  onSubmitted: _searchFriends,
                  onChanged: (v) {
                    if (v.trim().isEmpty) _searchFriends('');
                  },
                  decoration: InputDecoration(
                    hintText: 'Введите @никнейм или имя друга',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: IconButton(
                      onPressed: () => _searchFriends(_searchCtrl.text),
                      tooltip: 'Найти',
                      icon: const Icon(Icons.arrow_forward_rounded),
                    ),
                    filled: true,
                    fillColor: scheme.surfaceContainerHigh,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                if (_searching)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_hasSearched && _searchResults.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      'Пользователь не найден.',
                      style: textTheme.bodySmall,
                    ),
                  )
                else if (_searchResults.isNotEmpty)
                  ..._searchResults.map(
                    (user) => ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 2),
                      title: Row(
                        children: [
                          Flexible(
                            child: Text(
                              user.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          AziProfileInlineIcons(
                            verified: user.verified,
                            isAdmin: user.isAdmin,
                            iconSize: 16,
                          ),
                        ],
                      ),
                      subtitle: Text(
                        user.primaryNickname != null
                            ? '@${user.primaryNickname}'
                            : 'Без никнейма',
                      ),
                      trailing: FilledButton.tonal(
                        onPressed: () => _sendRequestToUser(user),
                        child: const Text('Написать'),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          if (_feedback != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(child: Text(_feedback!, style: textTheme.bodySmall)),
                  IconButton(
                    onPressed: () => setState(() => _feedback = null),
                    tooltip: 'Скрыть',
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
                ],
              ),
            ),
          ],

          // Incoming chat requests
          if (state.incomingChatRequests.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'Входящие заявки в чат (${state.incomingChatRequests.length})',
              style: textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            ...state.incomingChatRequests.map(
              (req) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: scheme.outlineVariant, width: 0.8),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            req.fromDisplayName,
                            style: textTheme.titleSmall,
                          ),
                          if (req.fromNickname.isNotEmpty)
                            Text(
                              '@${req.fromNickname}',
                              style: textTheme.bodySmall?.copyWith(
                                color: scheme.primary,
                              ),
                            ),
                        ],
                      ),
                    ),
                    FilledButton(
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
                      child: const Text('Принять'),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      onPressed: () =>
                          widget.bridge.rejectChatRequest(req.id),
                      tooltip: 'Отклонить',
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
            ),
          ],

          // Outgoing pending requests
          if (state.outgoingChatRequests.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'Исходящие заявки (${state.outgoingChatRequests.length})',
              style: textTheme.labelLarge,
            ),
            const SizedBox(height: 6),
            ...state.outgoingChatRequests.map(
              (req) => Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${req.toDisplayName}${req.toNickname.isNotEmpty ? ' (@${req.toNickname})' : ''}',
                        style: textTheme.bodyMedium,
                      ),
                    ),
                    Text('Ожидает ответа', style: textTheme.labelSmall),
                  ],
                ),
              ),
            ),
          ],

          // Active E2EE Chats
          const SizedBox(height: 18),
          Row(
            children: [
              Text('Диалоги', style: textTheme.titleMedium),
              const SizedBox(width: 8),
              Text(
                state.chatKeysReady ? 'Ядро Rust активно' : 'Инициализация...',
                style: textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (state.chats.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: scheme.surfaceContainer,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Text(
                'Пока нет открытых чатов. Найдите друга по @никнейму выше и отправьте заявку.',
                style: textTheme.bodyMedium,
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
                child: Material(
                  color: scheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(18),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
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
                    leading: Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: chat.peerAvatarBytes != null &&
                              chat.peerAvatarBytes!.isNotEmpty
                          ? Image.memory(
                              chat.peerAvatarBytes!,
                              fit: BoxFit.cover,
                              gaplessPlayback: true,
                            )
                          : Center(
                              child: Text(
                                chat.peerDisplayName.isNotEmpty
                                    ? chat.peerDisplayName[0].toUpperCase()
                                    : 'U',
                                style: textTheme.titleMedium,
                              ),
                            ),
                    ),
                    title: Row(
                      children: [
                        Flexible(
                          child: Text(
                            chat.peerDisplayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        AziProfileInlineIcons(
                          verified: chat.peerVerified,
                          isAdmin: chat.peerIsAdmin,
                          iconSize: 16,
                        ),
                      ],
                    ),
                    subtitle: Text(
                      chat.peerNickname != null
                          ? '@${chat.peerNickname} · $previewLabel'
                          : previewLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Позвонить другу (E2EE)',
                          icon: Icon(Icons.call_rounded, color: scheme.primary),
                          onPressed: () async {
                            final (_, err) = await widget.bridge.startFriendCall(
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
                        const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                  ),
                ),
              );
            }),
        ],
      ],
    );
  }
}
