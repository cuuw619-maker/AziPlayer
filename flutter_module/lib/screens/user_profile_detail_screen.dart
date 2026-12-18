import 'package:material_ui/material_ui.dart';
import '../bridge/azi_bridge.dart';
import '../screens/call_screen.dart';
import '../screens/chat_room_screen.dart';
import '../widgets/azi_svg_icons.dart';
import '../widgets/profile_banner_view.dart';

class UserProfileDetailScreen extends StatefulWidget {
  const UserProfileDetailScreen({
    super.key,
    required this.bridge,
    required this.targetUid,
    this.initialSummary,
  });

  final AziBridgeController bridge;
  final String targetUid;
  final PublicProfileModel? initialSummary;

  @override
  State<UserProfileDetailScreen> createState() =>
      _UserProfileDetailScreenState();
}

class _UserProfileDetailScreenState extends State<UserProfileDetailScreen> {
  PublicProfileModel? _profile;
  bool _loading = true;
  bool _busy = false;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _profile = widget.initialSummary;
    _reload();
  }

  Future<void> _reload() async {
    setState(() => _loading = true);
    final detail = await widget.bridge.getUserProfileDetail(widget.targetUid);
    if (!mounted) return;
    setState(() {
      if (detail != null) _profile = detail;
      _loading = false;
    });
  }

  Future<void> _messageUser(PublicProfileModel p) async {
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    final (chatId, err) = await widget.bridge.sendChatRequest(p.uid);
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) {
      setState(() => _statusMessage = err);
      return;
    }
    final existing = widget.bridge.state.chats
        .where((c) => c.chatId == chatId || c.peerUid == p.uid)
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
    setState(() => _statusMessage = 'Заявка в защищённый чат отправлена.');
  }

  Future<void> _callUser(PublicProfileModel p, ChatThreadItem chat) async {
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    final (_, err) = await widget.bridge.startFriendCall(
      peerUid: p.uid,
      peerDisplayName: p.displayName,
      chatId: chat.chatId,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) {
      setState(() => _statusMessage = err);
      return;
    }
    await Navigator.of(context).push(
      AziSlidePageRoute<void>(
        builder: (_) => CallScreen(
          bridge: widget.bridge,
          initialPeerName: p.displayName,
          initialPeerNickname: p.primaryNickname,
        ),
      ),
    );
  }

  void _inspectBadge(BadgeDetail badge) {
    showDialog<void>(
      context: context,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        return AlertDialog(
          title: Row(
            children: [
              AziBadgeGlyph(
                iconKey: badge.iconKey,
                size: 26,
                color: scheme.primary,
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(badge.title)),
            ],
          ),
          content: Text(badge.description),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Закрыть'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _grantPresetOrCustomBadge(PublicProfileModel target) async {
    final badgeIdCtrl = TextEditingController();
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String selectedIcon = 'award';

    final catalog = widget.bridge.state.badgeCatalog
        .where((b) => b.badgeId != 'admin' && !target.badges.contains(b.badgeId))
        .toList(growable: false);

    final confirm = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  20,
                  20,
                  MediaQuery.viewInsetsOf(ctx).bottom + 20,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Выдать значок для ${target.displayName}',
                      style: Theme.of(ctx).textTheme.titleMedium,
                    ),
                    if (catalog.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: catalog
                            .map(
                              (preset) => ActionChip(
                                label: Text(preset.title),
                                onPressed: () {
                                  badgeIdCtrl.text = preset.badgeId;
                                  titleCtrl.text = preset.title;
                                  descCtrl.text = preset.description;
                                  setSheetState(
                                    () => selectedIcon = preset.iconKey,
                                  );
                                },
                              ),
                            )
                            .toList(growable: false),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: badgeIdCtrl,
                      decoration: const InputDecoration(
                        labelText: 'ID значка (латиница, цифры, _)',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Название значка',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: descCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Описание / причина выдачи',
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () => Navigator.of(ctx).pop(true),
                        child: const Text('Выдать значок'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (confirm != true || badgeIdCtrl.text.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    final err = await widget.bridge.grantBadge(
      targetUid: target.uid,
      badgeId: badgeIdCtrl.text.trim(),
      title: titleCtrl.text.trim(),
      description: descCtrl.text.trim(),
      iconKey: selectedIcon,
    );
    await _reload();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _statusMessage = err ?? 'Значок выдан пользователю.';
    });
  }

  Future<void> _revokeBadge(PublicProfileModel target, String badgeId) async {
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    final err = await widget.bridge.revokeBadge(
      targetUid: target.uid,
      badgeId: badgeId,
    );
    await _reload();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _statusMessage = err ?? 'Значок отозван.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final state = widget.bridge.state;
    final p = _profile;
    final isMe = p != null && p.uid == state.currentUid;

    return Scaffold(
      appBar: AppBar(
        title: Text(p?.displayName ?? 'Профиль'),
        actions: [
          IconButton(
            onPressed: _loading ? null : _reload,
            tooltip: 'Обновить',
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: p == null && _loading
            ? Center(child: CircularProgressIndicator(color: scheme.primary))
            : p == null
                ? const Center(child: Text('Профиль не найден.'))
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                    children: [
                      ProfileHeaderCard(
                        bridge: widget.bridge,
                        profile: p,
                        isOwnProfile: false,
                        onInspectBadge: _inspectBadge,
                      ),
                      if (!isMe && state.isGoogleUser) ...[
                        const SizedBox(height: 12),
                        Builder(
                          builder: (_) {
                            final existingChat = state.chats
                                .where((c) => c.peerUid == p.uid)
                                .firstOrNull;
                            if (existingChat != null) {
                              return Row(
                                children: [
                                  Expanded(
                                    child: FilledButton.icon(
                                      onPressed: _busy
                                          ? null
                                          : () => _messageUser(p),
                                      icon: const Icon(
                                        Icons.chat_bubble_outline_rounded,
                                      ),
                                      label: const Text('Чат (E2EE)'),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: FilledButton.tonalIcon(
                                      onPressed: _busy
                                          ? null
                                          : () => _callUser(p, existingChat),
                                      icon: const Icon(Icons.call_rounded),
                                      label: const Text('Позвонить'),
                                    ),
                                  ),
                                ],
                              );
                            }
                            return SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                onPressed:
                                    _busy ? null : () => _messageUser(p),
                                icon: const Icon(
                                  Icons.chat_bubble_outline_rounded,
                                ),
                                label: const Text('Написать в чат (E2EE)'),
                              ),
                            );
                          },
                        ),
                      ],
                      if (_statusMessage != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            _statusMessage!,
                            style: textTheme.bodyMedium,
                          ),
                        ),
                      ],
                      if (state.isChiefAdmin) ...[
                        const SizedBox(height: 18),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainer,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: scheme.outlineVariant,
                              width: 0.9,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Администрирование аккаунта и значков',
                                style: textTheme.titleMedium,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Доступно только главному администратору',
                                style: textTheme.bodySmall,
                              ),
                              const SizedBox(height: 8),
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                secondary: const AziVerifiedCheckIcon(size: 22),
                                title: const Text('Галочка верификации'),
                                value: p.verified,
                                onChanged: _busy
                                    ? null
                                    : (val) async {
                                        setState(() => _busy = true);
                                        final err = await widget.bridge
                                            .setUserVerified(
                                          targetUid: p.uid,
                                          verified: val,
                                        );
                                        await _reload();
                                        if (!mounted) return;
                                        setState(() {
                                          _busy = false;
                                          _statusMessage = err ??
                                              (val
                                                  ? 'Аккаунт верифицирован.'
                                                  : 'Верификация снята.');
                                        });
                                      },
                              ),
                              const SizedBox(height: 8),
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton.icon(
                                  onPressed: _busy
                                      ? null
                                      : () => _grantPresetOrCustomBadge(p),
                                  icon: const Icon(Icons.add_moderator_outlined),
                                  label: const Text('Выдать значок'),
                                ),
                              ),
                              if (p.badgeDetails.isNotEmpty) ...[
                                const SizedBox(height: 14),
                                Text(
                                  'Отзыв выданных значков',
                                  style: textTheme.labelLarge,
                                ),
                                const SizedBox(height: 8),
                                ...p.badgeDetails.map(
                                  (badge) => Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: scheme.surfaceContainerHigh,
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: Row(
                                        children: [
                                          AziBadgeGlyph(
                                            iconKey: badge.iconKey,
                                            size: 18,
                                            color: scheme.primary,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              badge.title,
                                              style: textTheme.bodyMedium?.copyWith(
                                                color: scheme.onSurface,
                                              ),
                                            ),
                                          ),
                                          if (!(p.isAdmin &&
                                              badge.badgeId == 'admin'))
                                            TextButton(
                                              onPressed: _busy
                                                  ? null
                                                  : () => _revokeBadge(
                                                        p,
                                                        badge.badgeId,
                                                      ),
                                              child: Text(
                                                'Отозвать',
                                                style: TextStyle(
                                                  color: scheme.error,
                                                ),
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
                      ],
                    ],
                  ),
      ),
    );
  }
}
