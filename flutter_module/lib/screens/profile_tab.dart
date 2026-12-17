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

  Future<void> _showNicknameDialog({required String kind}) async {
    final isAdmin = widget.state.isChiefAdmin;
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
                  'От 4 до 24 символов: латиница (A–Z), цифры и _.',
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
                    child: Text(isAdmin ? 'Закрепить сразу' : 'Отправить на модерацию'),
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

  Future<void> _showRejectDialog(NicknameRequestItem req) async {
    final reasonCtrl = TextEditingController();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Отклонить @${req.requestedNickname}'),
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
    if (confirm != true) return;
    final err = await widget.bridge.rejectNicknameRequest(
      req.id,
      reasonCtrl.text,
    );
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

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        // Top Header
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
        else if (state.myProfile == null)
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
            profile: state.myProfile!,
            isOwnProfile: true,
            isProcessingMedia: state.isProcessingMedia,
            onPickAvatar: () async {
              final err = await widget.bridge.pickProfileMedia(target: 'avatar');
              if (mounted && err != null) {
                setState(() => _actionFeedback = err);
              }
            },
            onPickBanner: () async {
              final err = await widget.bridge.pickProfileMedia(target: 'banner');
              if (mounted && err != null) {
                setState(() => _actionFeedback = err);
              }
            },
            onClearBanner: widget.bridge.clearProfileBanner,
            onEditProfileInfo: () => _showEditProfileDialog(state.myProfile!),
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

        // Nickname Management & Moderation Status (Google Account)
        if (state.isGoogleUser && state.myProfile != null) ...[
          const SizedBox(height: 18),
          _SectionContainer(
            title: 'Никнеймы и заявки',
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
                        state.myProfile!.primaryNickname == null
                            ? 'Выбрать основной никнейм'
                            : 'Сменить основной',
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _showNicknameDialog(kind: 'extra'),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Доп. никнейм'),
                    ),
                  ],
                ),
                if (state.myNicknameRequests.isNotEmpty) ...[
                  const SizedBox(height: 14),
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
            subtitle: 'Одобрение и отклонение никнеймов (${state.adminPendingRequests.length})',
            child: state.adminPendingRequests.isEmpty
                ? Text(
                    'Нет ожидающих заявок на никнеймы.',
                    style: textTheme.bodyMedium,
                  )
                : Column(
                    children: state.adminPendingRequests
                        .map(
                          (req) => Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(16),
                            ),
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
                                      req.kind == 'extra'
                                          ? 'Дополнительный'
                                          : 'Основной',
                                      style: textTheme.labelMedium,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'От: ${req.requesterDisplayName}',
                                  style: textTheme.bodySmall,
                                ),
                                if (req.requestReason.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    'Причина: ${req.requestReason}',
                                    style: textTheme.bodyMedium?.copyWith(
                                      color: scheme.onSurface,
                                    ),
                                  ),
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
                          if (user.isAdmin) ...[
                            const SizedBox(width: 6),
                            Icon(
                              Icons.verified_user_rounded,
                              size: 16,
                              color: scheme.primary,
                            ),
                          ],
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
                          MaterialPageRoute<void>(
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
