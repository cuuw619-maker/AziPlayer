import 'package:material_ui/material_ui.dart';
import '../bridge/azi_bridge.dart';
import '../screens/user_profile_detail_screen.dart';
import '../theme/azi_theme.dart';
import '../widgets/azi_logo.dart';
import '../widgets/azi_svg_icons.dart';
import '../widgets/profile_banner_view.dart';

class ProfileTab extends StatefulWidget {
  const ProfileTab({
    super.key,
    required this.bridge,
    required this.state,
  });

  final AziBridgeController bridge;
  final AziPlayerState state;

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  final TextEditingController _userSearchCtrl = TextEditingController();
  List<PublicProfileModel> _searchResults = const [];
  bool _searchingUsers = false;
  bool _hasSearched = false;
  String? _actionFeedback;
  int _adminSectionIndex = 0; // 0: short nick access, 1: nicks, 2: media, 3: emojis, 4: reports

  @override
  void initState() {
    super.initState();
    if (widget.state.isGoogleUser) {
      _runUserSearch('');
    }
  }

  @override
  void didUpdateWidget(covariant ProfileTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.state.isGoogleUser && widget.state.isGoogleUser) {
      _runUserSearch(_userSearchCtrl.text);
    }
  }

  @override
  void dispose() {
    _userSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _runUserSearch(String query) async {
    if (!widget.state.isGoogleUser) return;
    setState(() {
      _searchingUsers = true;
      _hasSearched = true;
    });
    final found = await widget.bridge.searchUsers(query);
    if (!mounted) return;
    setState(() {
      _searchResults = found;
      _searchingUsers = false;
    });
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
              child: const Text('Понятно'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showEditProfileDialog(PublicProfileModel profile) async {
    final nameCtrl = TextEditingController(text: profile.displayName);
    final bioCtrl = TextEditingController(text: profile.bio);
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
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
                  'Редактировать профиль',
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  maxLength: 64,
                  decoration: const InputDecoration(labelText: 'Имя профиля'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: bioCtrl,
                  maxLength: 240,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'О себе'),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.of(ctx).pop(true),
                    child: const Text('Сохранить'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (ok == true) {
      final err = await widget.bridge.updateProfileInfo(
        displayName: nameCtrl.text,
        bio: bioCtrl.text,
      );
      if (mounted) {
        setState(() => _actionFeedback = err ?? 'Профиль обновлён.');
      }
    }
  }

  Future<void> _showShortNickAccessDialog() async {
    final reasonCtrl = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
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
                  'Доступ к 3+ символьным никнеймам',
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  'Сначала главный администратор одобряет сам доступ к коротким никнеймам (3–16 символов). После одобрения вы сможете подать заявку на нужный никнейм.',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: reasonCtrl,
                  maxLength: 300,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Зачем вам доступ к 3+ символам?',
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.of(ctx).pop(true),
                    child: const Text('Запросить доступ'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (ok != true) return;
    final err = await widget.bridge.submitShortNicknameAccessRequest(
      reasonCtrl.text,
    );
    if (mounted) {
      setState(() {
        _actionFeedback =
            err ?? 'Запрос на доступ к 3+ символам отправлен администратору.';
      });
    }
  }

  Future<void> _showNicknameDialog({required String kind}) async {
    final isAdmin = widget.state.isChiefAdmin;
    final shortAllowed =
        isAdmin || (widget.state.myProfile?.shortNicknameAllowed ?? false);
    final nickCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    final isExtra = kind == 'extra';

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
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
                  isAdmin
                      ? (isExtra
                          ? 'Добавить доп. никнейм (Админ)'
                          : 'Закрепить основной никнейм (Админ)')
                      : (isExtra
                          ? 'Запрос доп. никнейма'
                          : 'Запрос основного никнейма'),
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  shortAllowed
                      ? 'Доступ открыт: от 3 до 16 символов (A–Z, цифры, _).'
                      : 'От 4 до 12 символов (A–Z, цифры, _). Для 3-символьных сначала запросите доступ.',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nickCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Никнейм',
                    prefixText: '@',
                  ),
                ),
                if (isExtra && !isAdmin) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: reasonCtrl,
                    maxLength: 300,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Причина запроса дополнительного никнейма',
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.of(ctx).pop(true),
                    child: Text(
                      isAdmin ? 'Закрепить сразу' : 'Отправить на модерацию',
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (ok != true) return;
    final err = isAdmin
        ? await widget.bridge.claimAdminOwnNickname(
            nickname: nickCtrl.text,
            kind: kind,
          )
        : await widget.bridge.submitNicknameRequest(
            nickname: nickCtrl.text,
            kind: kind,
            reason: isExtra ? reasonCtrl.text : null,
          );
    if (mounted) {
      setState(() {
        _actionFeedback = err ??
            (isAdmin
                ? 'Никнейм закреплён за вашим профилем.'
                : 'Заявка отправлена на проверку главному администратору.');
      });
    }
  }

  Future<String?> _askRejectionReason(String title) async {
    final reasonCtrl = TextEditingController();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: reasonCtrl,
          maxLength: 300,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Обязательная причина отказа',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Отклонить'),
          ),
        ],
      ),
    );
    if (confirm != true) return null;
    return reasonCtrl.text;
  }

  Future<void> _showRejectDialog(NicknameRequestItem req) async {
    final reason = await _askRejectionReason(
      'Отклонить @${req.requestedNickname}',
    );
    if (reason == null) return;
    final err = await widget.bridge.rejectNicknameRequest(req.id, reason);
    if (mounted) {
      setState(() => _actionFeedback = err ?? 'Заявка отклонена.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final selectedPalette = AziAccentPalette.fromId(state.accentPalette);
    final profile = state.myProfile;
    final shortAllowed =
        state.isChiefAdmin || (profile?.shortNicknameAllowed ?? false);
    final extraCount = profile?.extraNicknames.length ?? 0;
    final extraLimitReached = !state.isChiefAdmin && extraCount >= 5;

    return ListView(
      key: const PageStorageKey<String>('profile_tab_list'),
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Row(
          children: [
            AziLogoMark(size: 28, primaryColor: scheme.onSurface),
            const SizedBox(width: 10),
            Text('Профиль', style: textTheme.titleLarge),
            const Spacer(),
            if (state.isGoogleUser)
              IconButton(
                onPressed: widget.bridge.retryProfileSync,
                tooltip: 'Синхронизировать профиль',
                icon: const Icon(Icons.sync_rounded),
              ),
          ],
        ),
        const SizedBox(height: 12),

        // Google Profile / Guest / Error state
        if (!state.isGoogleUser)
          _GuestAccountCard(bridge: widget.bridge)
        else if (state.profileStatus == 'error')
          _ProfileErrorBanner(
            message: state.profileError ?? 'Не удалось загрузить профиль.',
            onRetry: widget.bridge.retryProfileSync,
          )
        else if (profile == null)
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: scheme.primary),
                  const SizedBox(height: 12),
                  Text('Загрузка профиля...', style: textTheme.bodyMedium),
                ],
              ),
            ),
          )
        else
          ProfileHeaderCard(
            bridge: widget.bridge,
            profile: profile,
            isOwnProfile: true,
            isProcessingMedia: state.isProcessingMedia,
            onPickAvatar: () async {
              final (status, msg) = await widget.bridge
                  .pickProfileMediaWithStatus(target: 'avatar');
              if (!mounted) return;
              if (status == 'pending_review') {
                setState(() => _actionFeedback =
                    'Аватар отправлен на проверку администратору.');
              } else if (status == 'success') {
                setState(() => _actionFeedback = 'Аватар обновлён.');
              } else if (msg != null) {
                setState(() => _actionFeedback = msg);
              }
            },
            onPickBanner: () async {
              final (status, msg) = await widget.bridge
                  .pickProfileMediaWithStatus(target: 'banner');
              if (!mounted) return;
              if (status == 'pending_review') {
                setState(() => _actionFeedback =
                    'Баннер отправлен на проверку администратору.');
              } else if (status == 'success') {
                setState(() => _actionFeedback = 'Баннер обновлён.');
              } else if (msg != null) {
                setState(() => _actionFeedback = msg);
              }
            },
            onClearBanner: widget.bridge.clearProfileBanner,
            onEditProfileInfo: () => _showEditProfileDialog(profile),
            onInspectBadge: _inspectBadge,
          ),

        if (_actionFeedback != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _actionFeedback!,
                    style: textTheme.bodyMedium?.copyWith(color: scheme.onSurface),
                  ),
                ),
                IconButton(
                  onPressed: () => setState(() => _actionFeedback = null),
                  tooltip: 'Скрыть',
                  icon: const Icon(Icons.close_rounded, size: 18),
                ),
              ],
            ),
          ),
        ],

        // Nickname Management & Two-Stage 3+ Access (Google Account)
        if (state.isGoogleUser && profile != null) ...[
          const SizedBox(height: 18),
          _SectionContainer(
            title: 'Никнеймы и заявки',
            subtitle: shortAllowed
                ? 'Длина: 3–16 символов · Доп. ники: $extraCount${state.isChiefAdmin ? '' : '/5'}'
                : 'Длина: 4–12 символов · Доп. ники: $extraCount/5',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: () => _showNicknameDialog(kind: 'primary'),
                      icon: const Icon(Icons.alternate_email_rounded, size: 18),
                      label: Text(
                        profile.primaryNickname == null
                            ? 'Выбрать основной'
                            : 'Сменить основной',
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: extraLimitReached
                          ? null
                          : () => _showNicknameDialog(kind: 'extra'),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: Text(
                        extraLimitReached
                            ? 'Лимит доп. ников (5/5)'
                            : 'Доп. никнейм',
                      ),
                    ),
                    if (!shortAllowed)
                      OutlinedButton.icon(
                        onPressed: _showShortNickAccessDialog,
                        icon: const Icon(Icons.short_text_rounded, size: 18),
                        label: const Text('Доступ к 3+ символам'),
                      ),
                  ],
                ),
                if (state.myShortNickAccessRequests.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  ...state.myShortNickAccessRequests.map(
                    (req) => _ShortNickAccessCard(
                      request: req,
                      onCancel: req.status == 'pending'
                          ? () => widget.bridge.cancelShortNickAccessRequest(
                                req.id,
                              )
                          : null,
                    ),
                  ),
                ],
                if (state.myNicknameRequests.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  ...state.myNicknameRequests.map(
                    (req) => _NicknameRequestCard(
                      request: req,
                      onCancel: req.status == 'pending'
                          ? () => widget.bridge.cancelNicknameRequest(req.id)
                          : null,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],

        // Chief Admin Moderation Panel (leonidleon582@gmail.com ONLY)
        if (state.isChiefAdmin) ...[
          const SizedBox(height: 18),
          _SectionContainer(
            title: 'Панель главного администратора',
            subtitle: 'Очередь модерации (${state.totalAdminPendingCount})',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _AdminQueueTabChip(
                        label: 'Доступ 3+',
                        count: state.adminPendingShortNickRequests.length,
                        selected: _adminSectionIndex == 0,
                        onTap: () => setState(() => _adminSectionIndex = 0),
                      ),
                      const SizedBox(width: 8),
                      _AdminQueueTabChip(
                        label: 'Никнеймы',
                        count: state.adminPendingRequests.length,
                        selected: _adminSectionIndex == 1,
                        onTap: () => setState(() => _adminSectionIndex = 1),
                      ),
                      const SizedBox(width: 8),
                      _AdminQueueTabChip(
                        label: 'Медиа',
                        count: state.adminPendingMedia.length,
                        selected: _adminSectionIndex == 2,
                        onTap: () => setState(() => _adminSectionIndex = 2),
                      ),
                      const SizedBox(width: 8),
                      _AdminQueueTabChip(
                        label: 'Эмодзи',
                        count: state.adminPendingCustomEmojis.length,
                        selected: _adminSectionIndex == 3,
                        onTap: () => setState(() => _adminSectionIndex = 3),
                      ),
                      const SizedBox(width: 8),
                      _AdminQueueTabChip(
                        label: 'Жалобы',
                        count: state.adminMessageReports.length,
                        selected: _adminSectionIndex == 4,
                        onTap: () => setState(() => _adminSectionIndex = 4),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _buildAdminQueueBody(state, scheme, textTheme),
              ],
            ),
          ),
        ],

        // User Search inside Profile Tab
        if (state.isGoogleUser) ...[
          const SizedBox(height: 18),
          _SectionContainer(
            title: 'Поиск пользователей',
            subtitle: 'Поиск по основному и дополнительным никнеймам',
            child: Column(
              children: [
                TextField(
                  controller: _userSearchCtrl,
                  textInputAction: TextInputAction.search,
                  onSubmitted: _runUserSearch,
                  onChanged: (v) {
                    if (v.trim().isEmpty) _runUserSearch('');
                  },
                  decoration: InputDecoration(
                    hintText: 'Введите @никнейм или имя',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: IconButton(
                      onPressed: () => _runUserSearch(_userSearchCtrl.text),
                      tooltip: 'Искать',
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
                const SizedBox(height: 12),
                if (_searchingUsers)
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: CircularProgressIndicator(color: scheme.primary),
                  )
                else if (_hasSearched && _searchResults.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'Пользователи не найдены.',
                      style: textTheme.bodyMedium,
                    ),
                  )
                else
                  ..._searchResults.map(
                    (user) => ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      leading: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: user.avatarBytes != null &&
                                user.avatarBytes!.isNotEmpty
                            ? Image.memory(
                                user.avatarBytes!,
                                fit: BoxFit.cover,
                              )
                            : Center(
                                child: Text(
                                  user.displayName.isNotEmpty
                                      ? user.displayName[0].toUpperCase()
                                      : 'U',
                                  style: textTheme.titleMedium,
                                ),
                              ),
                      ),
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
                            badgeDetails: user.badgeDetails,
                            iconSize: 16,
                          ),
                        ],
                      ),
                      subtitle: Text(
                        user.primaryNickname != null
                            ? '@${user.primaryNickname}'
                            : 'Без никнейма',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () {
                        Navigator.of(context).push(
                          AziSlidePageRoute<void>(
                            builder: (_) => UserProfileDetailScreen(
                              bridge: widget.bridge,
                              targetUid: user.uid,
                              initialSummary: user,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ],

        // Appearance, Colors & Account Controls
        const SizedBox(height: 18),
        _SectionContainer(
          title: 'Оформление и библиотека',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _ModeChoiceButton(
                      label: 'Тёмная',
                      icon: Icons.dark_mode_rounded,
                      selected: state.darkTheme,
                      onTap: () {
                        if (!state.darkTheme) widget.bridge.toggleTheme();
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _ModeChoiceButton(
                      label: 'Светлая',
                      icon: Icons.light_mode_rounded,
                      selected: !state.darkTheme,
                      onTap: () {
                        if (state.darkTheme) widget.bridge.toggleTheme();
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: AziAccentPalette.values
                    .map(
                      (palette) => ChoiceChip(
                        label: Text(palette.label),
                        selected: palette == selectedPalette,
                        onSelected: (_) =>
                            widget.bridge.setAccentPalette(palette.id),
                      ),
                    )
                    .toList(growable: false),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: widget.bridge.refreshTracks,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Обновить треки'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: widget.bridge.signOut,
                      icon: const Icon(Icons.logout_rounded, size: 18),
                      label: Text(state.isGuest ? 'Сменить вход' : 'Выйти'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAdminQueueBody(
    AziPlayerState state,
    ColorScheme scheme,
    TextTheme textTheme,
  ) {
    switch (_adminSectionIndex) {
      case 0:
        final list = state.adminPendingShortNickRequests;
        if (list.isEmpty) {
          return Text('Нет запросов на доступ к 3+ символам.', style: textTheme.bodyMedium);
        }
        return Column(
          children: list
              .map(
                (req) => _AdminCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${req.requesterDisplayName} просит доступ к 3+ символам',
                        style: textTheme.titleSmall,
                      ),
                      const SizedBox(height: 4),
                      Text('Причина: ${req.reason}', style: textTheme.bodyMedium),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton(
                              onPressed: () async {
                                final err = await widget.bridge
                                    .approveShortNickAccessRequest(req.id);
                                if (mounted && err != null) {
                                  setState(() => _actionFeedback = err);
                                }
                              },
                              child: const Text('Одобрить доступ'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () async {
                                final reason = await _askRejectionReason(
                                  'Отклонить доступ 3+ для ${req.requesterDisplayName}',
                                );
                                if (reason == null) return;
                                final err = await widget.bridge
                                    .rejectShortNickAccessRequest(
                                  req.id,
                                  reason,
                                );
                                if (mounted && err != null) {
                                  setState(() => _actionFeedback = err);
                                }
                              },
                              child: const Text('Отклонить'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              )
              .toList(growable: false),
        );
      case 1:
        final list = state.adminPendingRequests;
        if (list.isEmpty) {
          return Text('Нет ожидающих заявок на никнеймы.', style: textTheme.bodyMedium);
        }
        return Column(
          children: list
              .map(
                (req) => _AdminCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '@${req.requestedNickname}',
                              style: textTheme.titleMedium?.copyWith(
                                color: scheme.primary,
                              ),
                            ),
                          ),
                          Text(
                            req.kind == 'extra' ? 'Дополнительный' : 'Основной',
                            style: textTheme.labelMedium,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text('От: ${req.requesterDisplayName}', style: textTheme.bodySmall),
                      if (req.requestReason.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text('Причина: ${req.requestReason}', style: textTheme.bodyMedium),
                      ],
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton(
                              onPressed: () async {
                                final err = await widget.bridge
                                    .approveNicknameRequest(req.id);
                                if (mounted && err != null) {
                                  setState(() => _actionFeedback = err);
                                }
                              },
                              child: const Text('Одобрить'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => _showRejectDialog(req),
                              child: const Text('Отклонить'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              )
              .toList(growable: false),
        );
      case 2:
        final list = state.adminPendingMedia;
        if (list.isEmpty) {
          return Text('Нет аватаров и баннеров на проверке.', style: textTheme.bodyMedium);
        }
        return Column(
          children: list
              .map(
                (item) => _AdminCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.requesterDisplayName, style: textTheme.titleSmall),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          if (item.hasAvatar && item.avatarBytes != null)
                            ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: Image.memory(
                                item.avatarBytes!,
                                width: 64,
                                height: 64,
                                fit: BoxFit.cover,
                              ),
                            ),
                          if (item.hasAvatar && item.hasBanner)
                            const SizedBox(width: 10),
                          if (item.hasBanner)
                            Expanded(
                              child: item.bannerKind == 'image' &&
                                      item.bannerBytes != null
                                  ? ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: Image.memory(
                                        item.bannerBytes!,
                                        height: 64,
                                        fit: BoxFit.cover,
                                      ),
                                    )
                                  : Container(
                                      height: 64,
                                      decoration: BoxDecoration(
                                        color: scheme.surfaceContainer,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      alignment: Alignment.center,
                                      child: const Text('Видео-баннер'),
                                    ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton(
                              onPressed: () async {
                                final err = await widget.bridge
                                    .approvePendingProfileMedia(item.uid);
                                if (mounted && err != null) {
                                  setState(() => _actionFeedback = err);
                                }
                              },
                              child: const Text('Одобрить'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () async {
                                final reason = await _askRejectionReason(
                                  'Отклонить медиа для ${item.requesterDisplayName}',
                                );
                                if (reason == null) return;
                                final err = await widget.bridge
                                    .rejectPendingProfileMedia(
                                  item.uid,
                                  reason,
                                );
                                if (mounted && err != null) {
                                  setState(() => _actionFeedback = err);
                                }
                              },
                              child: const Text('Отклонить'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              )
              .toList(growable: false),
        );
      case 3:
        final list = state.adminPendingCustomEmojis;
        if (list.isEmpty) {
          return Text('Нет кастомных эмодзи на проверке.', style: textTheme.bodyMedium);
        }
        return Column(
          children: list
              .map(
                (em) => _AdminCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          AziReactionGlyph(
                            value: em.reactionToken,
                            customEmojis: [em],
                            size: 40,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(em.title, style: textTheme.titleSmall),
                                Text(
                                  'От: ${em.creatorDisplayName} · ${em.mediaKind}',
                                  style: textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton(
                              onPressed: () async {
                                final err = await widget.bridge
                                    .approveCustomEmoji(em.emojiId);
                                if (mounted && err != null) {
                                  setState(() => _actionFeedback = err);
                                }
                              },
                              child: const Text('Одобрить'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () async {
                                final reason = await _askRejectionReason(
                                  'Отклонить эмодзи «${em.title}»',
                                );
                                if (reason == null) return;
                                final err = await widget.bridge
                                    .rejectCustomEmoji(em.emojiId, reason);
                                if (mounted && err != null) {
                                  setState(() => _actionFeedback = err);
                                }
                              },
                              child: const Text('Отклонить'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              )
              .toList(growable: false),
        );
      default:
        final list = state.adminMessageReports;
        if (list.isEmpty) {
          return Text('Нет жалоб на сообщения.', style: textTheme.bodyMedium);
        }
        return Column(
          children: list
              .map(
                (rep) => _AdminCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Жалоба (${rep.messageKind})',
                        style: textTheme.titleSmall?.copyWith(color: scheme.error),
                      ),
                      const SizedBox(height: 4),
                      Text('Причина: ${rep.reason}', style: textTheme.bodyMedium),
                      if (rep.reportedContentPreview.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Фрагмент: ${rep.reportedContentPreview}',
                          style: textTheme.bodySmall,
                        ),
                      ],
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton(
                              onPressed: () => widget.bridge.resolveMessageReport(
                                reportId: rep.reportId,
                                status: 'reviewed',
                              ),
                              child: const Text('Меры приняты'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => widget.bridge.resolveMessageReport(
                                reportId: rep.reportId,
                                status: 'dismissed',
                              ),
                              child: const Text('Отклонить'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              )
              .toList(growable: false),
        );
    }
  }
}

class _AdminQueueTabChip extends StatelessWidget {
  const _AdminQueueTabChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(count > 0 ? '$label ($count)' : label),
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }
}

class _AdminCard extends StatelessWidget {
  const _AdminCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
      ),
      child: child,
    );
  }
}

class _ShortNickAccessCard extends StatelessWidget {
  const _ShortNickAccessCard({
    required this.request,
    this.onCancel,
  });

  final ShortNickAccessRequestItem request;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final statusLabel = switch (request.status) {
      'approved' => 'Доступ к 3+ одобрен',
      'rejected' => 'Доступ к 3+ отклонён',
      _ => 'Доступ 3+: на проверке',
    };
    final statusColor = switch (request.status) {
      'approved' => const Color(0xFF72CFA6),
      'rejected' => scheme.error,
      _ => scheme.primary,
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  statusLabel,
                  style: textTheme.labelLarge?.copyWith(color: statusColor),
                ),
              ),
              if (onCancel != null)
                IconButton(
                  onPressed: onCancel,
                  tooltip: 'Отменить запрос',
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                ),
            ],
          ),
          if (request.status == 'rejected' &&
              request.rejectionReason.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Причина отказа: ${request.rejectionReason}',
              style: textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
          ],
        ],
      ),
    );
  }
}

class _SectionContainer extends StatelessWidget {
  const _SectionContainer({
    required this.title,
    this.subtitle,
    required this.child,
  });

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: scheme.outlineVariant, width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: textTheme.titleMedium),
          if (subtitle != null) ...[
            const SizedBox(height: 3),
            Text(subtitle!, style: textTheme.bodySmall),
          ],
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _GuestAccountCard extends StatelessWidget {
  const _GuestAccountCard({required this.bridge});
  final AziBridgeController bridge;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: scheme.outlineVariant, width: 0.9),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Гостевой режим', style: textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(
            'Войдите через Google, чтобы получить профиль с баннером, значками, никнеймами и поиском пользователей.',
            style: textTheme.bodyMedium,
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: bridge.signInWithGoogle,
              child: const Text('Войти через Google'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileErrorBanner extends StatelessWidget {
  const _ProfileErrorBanner({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.error.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Ошибка инициализации профиля',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: scheme.error,
                ),
          ),
          const SizedBox(height: 6),
          Text(message, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Повторить синхронизацию'),
          ),
        ],
      ),
    );
  }
}

class _NicknameRequestCard extends StatelessWidget {
  const _NicknameRequestCard({
    required this.request,
    this.onCancel,
  });

  final NicknameRequestItem request;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    final statusLabel = switch (request.status) {
      'approved' => 'Одобрено',
      'rejected' => 'Отклонено',
      _ => 'На модерации',
    };
    final statusColor = switch (request.status) {
      'approved' => const Color(0xFF72CFA6),
      'rejected' => scheme.error,
      _ => scheme.primary,
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '@${request.requestedNickname}',
                style: textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  statusLabel,
                  style: textTheme.labelSmall?.copyWith(color: statusColor),
                ),
              ),
              const Spacer(),
              if (onCancel != null)
                IconButton(
                  onPressed: onCancel,
                  tooltip: 'Отменить заявку',
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                ),
            ],
          ),
          if (request.status == 'rejected' &&
              request.rejectionReason.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Причина отказа: ${request.rejectionReason}',
              style: textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
          ],
        ],
      ),
    );
  }
}

class _ModeChoiceButton extends StatelessWidget {
  const _ModeChoiceButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: selected ? scheme.primaryContainer : scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: selected ? scheme.primary : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: selected
                          ? scheme.onPrimaryContainer
                          : scheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
