import 'package:flutter/widgets.dart';

import '../bridge/azi_bridge.dart';
import '../screens/call_screen.dart';
import '../screens/chat_room_screen.dart';
import '../theme/azi_studio_theme.dart';
import '../widgets/azi_studio_icons.dart';
import '../widgets/azi_studio_ui.dart';
import '../widgets/azi_svg_icons.dart';
import '../widgets/profile_banner_view.dart';

/// Pure WidgetsApp user profile detail & admin badge management screen.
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

  BadgeDetail? _inspectingBadge;
  bool _grantSheetOpen = false;
  final TextEditingController _badgeIdCtrl = TextEditingController();
  final TextEditingController _badgeTitleCtrl = TextEditingController();
  final TextEditingController _badgeDescCtrl = TextEditingController();
  String _selectedIcon = 'award';

  @override
  void initState() {
    super.initState();
    _profile = widget.initialSummary;
    _reload();
  }

  @override
  void dispose() {
    _badgeIdCtrl.dispose();
    _badgeTitleCtrl.dispose();
    _badgeDescCtrl.dispose();
    super.dispose();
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

  Future<void> _submitGrantBadge(PublicProfileModel target) async {
    if (_badgeIdCtrl.text.trim().isEmpty) return;
    setState(() {
      _grantSheetOpen = false;
      _busy = true;
      _statusMessage = null;
    });
    final err = await widget.bridge.grantBadge(
      targetUid: target.uid,
      badgeId: _badgeIdCtrl.text.trim(),
      title: _badgeTitleCtrl.text.trim(),
      description: _badgeDescCtrl.text.trim(),
      iconKey: _selectedIcon,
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
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);
    final state = widget.bridge.state;
    final p = _profile;
    final isMe = p != null && p.uid == state.currentUid;

    final catalog = p == null
        ? const <BadgeDetail>[]
        : state.badgeCatalog
            .where((b) => b.badgeId != 'admin' && !p.badges.contains(b.badgeId))
            .toList(growable: false);

    return PopScope(
      canPop: _inspectingBadge == null && !_grantSheetOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          setState(() {
            _inspectingBadge = null;
            _grantSheetOpen = false;
          });
        }
      },
      child: ColoredBox(
        color: colors.background,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            SafeArea(
              child: Column(
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                    child: Row(
                      children: <Widget>[
                        AziIconButton(
                          icon: AziIconKind.arrowLeft,
                          semanticsLabel: 'Назад',
                          onPressed: () {
                            if (Navigator.of(context).canPop()) {
                              Navigator.of(context).pop();
                            }
                          },
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            p?.displayName ?? 'Профиль',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: type.titleMd,
                          ),
                        ),
                        AziIconButton(
                          icon: AziIconKind.refresh,
                          semanticsLabel: 'Обновить',
                          onPressed: _loading ? null : _reload,
                        ),
                      ],
                    ),
                  ),
                  Container(height: 1, color: colors.hairline),
                  Expanded(
                    child: p == null && _loading
                        ? Center(
                            child: AziSpinner(size: 24, color: colors.accent),
                          )
                        : p == null
                            ? Center(
                                child: Text(
                                  'Профиль не найден.',
                                  style: type.body.copyWith(
                                    color: colors.textMuted,
                                  ),
                                ),
                              )
                            : ListView(
                                physics: const BouncingScrollPhysics(),
                                padding:
                                    const EdgeInsets.fromLTRB(16, 14, 16, 32),
                                children: <Widget>[
                                  ProfileHeaderCard(
                                    bridge: widget.bridge,
                                    profile: p,
                                    isOwnProfile: false,
                                    onInspectBadge: (badge) => setState(
                                      () => _inspectingBadge = badge,
                                    ),
                                  ),
                                  if (!isMe && state.isGoogleUser) ...<Widget>[
                                    const SizedBox(height: 12),
                                    Builder(
                                      builder: (_) {
                                        final existingChat = state.chats
                                            .where((c) => c.peerUid == p.uid)
                                            .firstOrNull;
                                        if (existingChat != null) {
                                          return Row(
                                            children: <Widget>[
                                              Expanded(
                                                child: AziButton(
                                                  label: 'Чат (E2EE)',
                                                  icon: AziIconKind.chat,
                                                  expanded: true,
                                                  onPressed: _busy
                                                      ? null
                                                      : () => _messageUser(p),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: AziButton(
                                                  label: 'Позвонить',
                                                  icon: AziIconKind.phone,
                                                  variant: AziButtonVariant
                                                      .secondary,
                                                  expanded: true,
                                                  onPressed: _busy
                                                      ? null
                                                      : () => _callUser(
                                                            p,
                                                            existingChat,
                                                          ),
                                                ),
                                              ),
                                            ],
                                          );
                                        }
                                        return AziButton(
                                          label: 'Написать в чат (E2EE)',
                                          icon: AziIconKind.chat,
                                          expanded: true,
                                          onPressed: _busy
                                              ? null
                                              : () => _messageUser(p),
                                        );
                                      },
                                    ),
                                  ],
                                  if (_statusMessage != null) ...<Widget>[
                                    const SizedBox(height: 12),
                                    AziPanel(
                                      color: colors.panelElevated,
                                      padding: const EdgeInsets.all(12),
                                      child: Text(
                                        _statusMessage!,
                                        style: type.bodyMedium,
                                      ),
                                    ),
                                  ],
                                  if (state.isChiefAdmin) ...<Widget>[
                                    const SizedBox(height: 18),
                                    AziPanel(
                                      padding: const EdgeInsets.all(16),
                                      borderRadius: 20,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: <Widget>[
                                          Text(
                                            'Администрирование аккаунта и значков',
                                            style: type.titleMd,
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            'Доступно только главному администратору',
                                            style: type.caption,
                                          ),
                                          const SizedBox(height: 12),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 6,
                                            ),
                                            decoration: BoxDecoration(
                                              color: colors.panelElevated,
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                              border: Border.all(
                                                color: colors.hairline,
                                              ),
                                            ),
                                            child: Row(
                                              children: <Widget>[
                                                const AziVerifiedCheckIcon(
                                                  size: 20,
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Text(
                                                    'Галочка верификации',
                                                    style: type.bodyMedium,
                                                  ),
                                                ),
                                                AziToggle(
                                                  value: p.verified,
                                                  semanticsLabel:
                                                      'Галочка верификации',
                                                  onChanged: (val) async {
                                                    if (_busy) return;
                                                    setState(
                                                      () => _busy = true,
                                                    );
                                                    final err = await widget
                                                        .bridge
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
                                              ],
                                            ),
                                          ),
                                          const SizedBox(height: 12),
                                          AziButton(
                                            label: 'Выдать значок',
                                            icon: AziIconKind.shieldPlus,
                                            expanded: true,
                                            onPressed: _busy
                                                ? null
                                                : () {
                                                    _badgeIdCtrl.clear();
                                                    _badgeTitleCtrl.clear();
                                                    _badgeDescCtrl.clear();
                                                    _selectedIcon = 'award';
                                                    setState(
                                                      () => _grantSheetOpen =
                                                          true,
                                                    );
                                                  },
                                          ),
                                          if (p
                                              .badgeDetails.isNotEmpty) ...<Widget>[
                                            const SizedBox(height: 14),
                                            Text(
                                              'Отзыв выданных значков',
                                              style: type.titleSm,
                                            ),
                                            const SizedBox(height: 8),
                                            ...p.badgeDetails.map(
                                              (badge) => Padding(
                                                padding: const EdgeInsets.only(
                                                  bottom: 8,
                                                ),
                                                child: Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 12,
                                                    vertical: 8,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: colors.panelElevated,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      14,
                                                    ),
                                                    border: Border.all(
                                                      color: colors.hairline,
                                                    ),
                                                  ),
                                                  child: Row(
                                                    children: <Widget>[
                                                      AziBadgeGlyph(
                                                        iconKey: badge.iconKey,
                                                        size: 18,
                                                        color: colors.accent,
                                                      ),
                                                      const SizedBox(width: 10),
                                                      Expanded(
                                                        child: Text(
                                                          badge.title,
                                                          style:
                                                              type.bodyMedium,
                                                        ),
                                                      ),
                                                      if (!(p.isAdmin &&
                                                          badge.badgeId ==
                                                              'admin'))
                                                        AziButton(
                                                          label: 'Отозвать',
                                                          variant:
                                                              AziButtonVariant
                                                                  .danger,
                                                          compact: true,
                                                          onPressed: _busy
                                                              ? null
                                                              : () =>
                                                                  _revokeBadge(
                                                                    p,
                                                                    badge
                                                                        .badgeId,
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
                ],
              ),
            ),
            if (_inspectingBadge != null)
              Positioned.fill(
                child: AziModalFrame(
                  title: _inspectingBadge!.title,
                  onClose: () => setState(() => _inspectingBadge = null),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      AziBadgeGlyph(
                        iconKey: _inspectingBadge!.iconKey,
                        size: 36,
                        color: colors.accent,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _inspectingBadge!.description,
                        textAlign: TextAlign.center,
                        style: type.body.copyWith(color: colors.textSecondary),
                      ),
                      if (_inspectingBadge!.grantedAtMs > 0) ...<Widget>[
                        const SizedBox(height: 8),
                        Text(
                          'Выдано: ${_formatDetailBadgeDate(_inspectingBadge!.grantedAtMs)}',
                          textAlign: TextAlign.center,
                          style: type.caption.copyWith(color: colors.textMuted),
                        ),
                      ],
                      const SizedBox(height: 18),
                      AziButton(
                        label: 'Закрыть',
                        expanded: true,
                        onPressed: () =>
                            setState(() => _inspectingBadge = null),
                      ),
                    ],
                  ),
                ),
              ),
            if (_grantSheetOpen && p != null)
              Positioned.fill(
                child: AziSheetFrame(
                  title: 'Выдать значок для ${p.displayName}',
                  onClose: () => setState(() => _grantSheetOpen = false),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (catalog.isNotEmpty) ...<Widget>[
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: catalog
                              .map(
                                (preset) => AziChip(
                                  label: preset.title,
                                  selected: _badgeIdCtrl.text == preset.badgeId,
                                  onTap: () {
                                    _badgeIdCtrl.text = preset.badgeId;
                                    _badgeTitleCtrl.text = preset.title;
                                    _badgeDescCtrl.text = preset.description;
                                    setState(
                                      () => _selectedIcon = preset.iconKey,
                                    );
                                  },
                                ),
                              )
                              .toList(growable: false),
                        ),
                        const SizedBox(height: 12),
                      ],
                      AziTextField(
                        controller: _badgeIdCtrl,
                        placeholder: 'ID значка (латиница, цифры, _)',
                      ),
                      const SizedBox(height: 8),
                      AziTextField(
                        controller: _badgeTitleCtrl,
                        placeholder: 'Название значка',
                      ),
                      const SizedBox(height: 8),
                      AziTextField(
                        controller: _badgeDescCtrl,
                        placeholder: 'Описание / причина выдачи',
                        maxLines: 2,
                      ),
                      const SizedBox(height: 14),
                      AziButton(
                        label: 'Выдать значок',
                        expanded: true,
                        onPressed: () => _submitGrantBadge(p),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

String _formatDetailBadgeDate(int millis) {
  final dt = DateTime.fromMillisecondsSinceEpoch(millis).toLocal();
  final d = dt.day.toString().padLeft(2, '0');
  final m = dt.month.toString().padLeft(2, '0');
  return '$d.$m.${dt.year}';
}
