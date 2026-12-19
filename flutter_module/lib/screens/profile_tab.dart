import 'package:flutter/widgets.dart';

import '../bridge/azi_bridge.dart';
import '../screens/user_profile_detail_screen.dart';
import '../theme/azi_studio_theme.dart';
import '../theme/azi_theme.dart';
import '../widgets/azi_logo.dart';
import '../widgets/azi_studio_icons.dart';
import '../widgets/azi_studio_ui.dart';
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
  final TextEditingController _editNameCtrl = TextEditingController();
  final TextEditingController _editBioCtrl = TextEditingController();
  final TextEditingController _shortNickReasonCtrl = TextEditingController();
  final TextEditingController _nickCtrl = TextEditingController();
  final TextEditingController _nickReasonCtrl = TextEditingController();
  final TextEditingController _rejectReasonCtrl = TextEditingController();

  List<PublicProfileModel> _searchResults = const [];
  bool _searchingUsers = false;
  bool _hasSearched = false;
  String? _actionFeedback;
  int _adminSectionIndex = 0;

  // In-tree overlays (pure WidgetsApp, zero Material dialogs/sheets)
  BadgeDetail? _inspectedBadge;
  bool _showEditProfile = false;
  bool _showShortNickSheet = false;
  String? _nicknameDialogKind; // 'primary' | 'extra'
  String? _rejectTitle;
  Future<void> Function(String reason)? _onRejectConfirmed;

  bool get _hasOverlay =>
      _inspectedBadge != null ||
      _showEditProfile ||
      _showShortNickSheet ||
      _nicknameDialogKind != null ||
      _rejectTitle != null;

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
    _editNameCtrl.dispose();
    _editBioCtrl.dispose();
    _shortNickReasonCtrl.dispose();
    _nickCtrl.dispose();
    _nickReasonCtrl.dispose();
    _rejectReasonCtrl.dispose();
    super.dispose();
  }

  void _closeTopOverlay() {
    setState(() {
      if (_rejectTitle != null) {
        _rejectTitle = null;
        _onRejectConfirmed = null;
      } else if (_inspectedBadge != null) {
        _inspectedBadge = null;
      } else if (_showEditProfile) {
        _showEditProfile = false;
      } else if (_showShortNickSheet) {
        _showShortNickSheet = false;
      } else if (_nicknameDialogKind != null) {
        _nicknameDialogKind = null;
      }
    });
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

  void _openEditProfileSheet(PublicProfileModel profile) {
    _editNameCtrl.text = profile.displayName;
    _editBioCtrl.text = profile.bio;
    setState(() => _showEditProfile = true);
  }

  Future<void> _submitEditProfile() async {
    setState(() => _showEditProfile = false);
    final err = await widget.bridge.updateProfileInfo(
      displayName: _editNameCtrl.text,
      bio: _editBioCtrl.text,
    );
    if (mounted) {
      setState(() => _actionFeedback = err ?? 'Профиль обновлён.');
    }
  }

  Future<void> _submitShortNickAccess() async {
    final reason = _shortNickReasonCtrl.text;
    _shortNickReasonCtrl.clear();
    setState(() => _showShortNickSheet = false);
    final err = await widget.bridge.submitShortNicknameAccessRequest(reason);
    if (mounted) {
      setState(() {
        _actionFeedback =
            err ?? 'Запрос на доступ к 3+ символам отправлен администратору.';
      });
    }
  }

  void _openNicknameSheet(String kind) {
    _nickCtrl.clear();
    _nickReasonCtrl.clear();
    setState(() => _nicknameDialogKind = kind);
  }

  Future<void> _submitNicknameRequest(String kind) async {
    final isAdmin = widget.state.isChiefAdmin;
    final isExtra = kind == 'extra';
    final nick = _nickCtrl.text;
    final reason = _nickReasonCtrl.text;
    setState(() => _nicknameDialogKind = null);

    final err = isAdmin
        ? await widget.bridge.claimAdminOwnNickname(
            nickname: nick,
            kind: kind,
          )
        : await widget.bridge.submitNicknameRequest(
            nickname: nick,
            kind: kind,
            reason: isExtra ? reason : null,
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

  void _openRejectPrompt({
    required String title,
    required Future<void> Function(String reason) onConfirm,
  }) {
    _rejectReasonCtrl.clear();
    setState(() {
      _rejectTitle = title;
      _onRejectConfirmed = onConfirm;
    });
  }

  Future<void> _confirmReject() async {
    final action = _onRejectConfirmed;
    final reason = _rejectReasonCtrl.text;
    setState(() {
      _rejectTitle = null;
      _onRejectConfirmed = null;
    });
    if (action != null) {
      await action(reason);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);
    final selectedPalette = AziAccentPalette.fromId(state.accentPalette);
    final profile = state.myProfile;
    final shortAllowed =
        state.isChiefAdmin || (profile?.shortNicknameAllowed ?? false);
    final extraCount = profile?.extraNicknames.length ?? 0;
    final extraLimitReached = !state.isChiefAdmin && extraCount >= 5;

    return PopScope(
      canPop: !_hasOverlay,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _hasOverlay) _closeTopOverlay();
      },
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          ListView(
            key: const PageStorageKey<String>('profile_tab_list'),
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 148),
            children: <Widget>[
              Row(
                children: <Widget>[
                  AziLogoMark(size: 28, primaryColor: colors.textPrimary),
                  const SizedBox(width: 10),
                  Text('Профиль', style: type.titleLg),
                  const Spacer(),
                  if (state.isGoogleUser)
                    AziIconButton(
                      icon: AziIconKind.sync,
                      semanticsLabel: 'Синхронизировать профиль',
                      onPressed: widget.bridge.retryProfileSync,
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
                AziPanel(
                  padding: const EdgeInsets.all(28),
                  borderRadius: 22,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        AziSpinner(size: 24, color: colors.accent),
                        const SizedBox(height: 12),
                        Text('Загрузка профиля...', style: type.body),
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
                  onEditProfileInfo: () => _openEditProfileSheet(profile),
                  onInspectBadge: (badge) =>
                      setState(() => _inspectedBadge = badge),
                ),

              if (_actionFeedback != null) ...<Widget>[
                const SizedBox(height: 12),
                Container(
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
                          _actionFeedback!,
                          style: type.body.copyWith(color: colors.textPrimary),
                        ),
                      ),
                      AziIconButton(
                        icon: AziIconKind.close,
                        iconSize: 17,
                        semanticsLabel: 'Скрыть',
                        onPressed: () => setState(() => _actionFeedback = null),
                      ),
                    ],
                  ),
                ),
              ],

              // Nickname Management & Two-Stage 3+ Access
              if (state.isGoogleUser && profile != null) ...<Widget>[
                const SizedBox(height: 18),
                _SectionContainer(
                  title: 'Никнеймы и заявки',
                  subtitle: shortAllowed
                      ? 'Длина: 3–16 символов · Доп. ники: $extraCount${state.isChiefAdmin ? '' : '/5'}'
                      : 'Длина: 4–12 символов · Доп. ники: $extraCount/5',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: <Widget>[
                          AziButton(
                            label: profile.primaryNickname == null
                                ? 'Выбрать основной'
                                : 'Сменить основной',
                            icon: AziIconKind.at,
                            variant: AziButtonVariant.primary,
                            compact: true,
                            onPressed: () => _openNicknameSheet('primary'),
                          ),
                          AziButton(
                            label: extraLimitReached
                                ? 'Лимит доп. ников (5/5)'
                                : 'Доп. никнейм',
                            icon: AziIconKind.plus,
                            variant: AziButtonVariant.secondary,
                            compact: true,
                            onPressed: extraLimitReached
                                ? null
                                : () => _openNicknameSheet('extra'),
                          ),
                          if (!shortAllowed)
                            AziButton(
                              label: 'Доступ к 3+ символам',
                              icon: AziIconKind.shortText,
                              variant: AziButtonVariant.ghost,
                              compact: true,
                              onPressed: () {
                                _shortNickReasonCtrl.clear();
                                setState(() => _showShortNickSheet = true);
                              },
                            ),
                        ],
                      ),
                      if (state.myShortNickAccessRequests.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 12),
                        ...state.myShortNickAccessRequests.map(
                          (req) => _ShortNickAccessCard(
                            request: req,
                            onCancel: req.status == 'pending'
                                ? () => widget.bridge
                                    .cancelShortNickAccessRequest(req.id)
                                : null,
                          ),
                        ),
                      ],
                      if (state.myNicknameRequests.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 10),
                        ...state.myNicknameRequests.map(
                          (req) => _NicknameRequestCard(
                            request: req,
                            onCancel: req.status == 'pending'
                                ? () =>
                                    widget.bridge.cancelNicknameRequest(req.id)
                                : null,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],

              // Chief Admin Moderation Panel
              if (state.isChiefAdmin) ...<Widget>[
                const SizedBox(height: 18),
                _SectionContainer(
                  title: 'Панель главного администратора',
                  subtitle: 'Очередь модерации (${state.totalAdminPendingCount})',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      AziSegmentedRail(
                        labels: const <String>[
                          'Доступ 3+',
                          'Никнеймы',
                          'Медиа',
                          'Эмодзи',
                          'Жалобы',
                        ],
                        badges: <int>[
                          state.adminPendingShortNickRequests.length,
                          state.adminPendingRequests.length,
                          state.adminPendingMedia.length,
                          state.adminPendingCustomEmojis.length,
                          state.adminMessageReports.length,
                        ],
                        selectedIndex: _adminSectionIndex,
                        onSelected: (idx) =>
                            setState(() => _adminSectionIndex = idx),
                      ),
                      const SizedBox(height: 12),
                      _buildAdminQueueBody(state, colors, type),
                    ],
                  ),
                ),
              ],

              // User Search
              if (state.isGoogleUser) ...<Widget>[
                const SizedBox(height: 18),
                _SectionContainer(
                  title: 'Поиск пользователей',
                  subtitle: 'Поиск по основному и дополнительным никнеймам',
                  child: Column(
                    children: <Widget>[
                      AziTextField(
                        controller: _userSearchCtrl,
                        placeholder: 'Введите @никнейм или имя',
                        leadingIcon: AziIconKind.search,
                        trailing: AziIconButton(
                          icon: AziIconKind.arrowRight,
                          iconSize: 18,
                          semanticsLabel: 'Искать',
                          onPressed: () =>
                              _runUserSearch(_userSearchCtrl.text),
                        ),
                        onSubmitted: _runUserSearch,
                        onChanged: (v) {
                          if (v.trim().isEmpty) _runUserSearch('');
                        },
                      ),
                      const SizedBox(height: 12),
                      if (_searchingUsers)
                        Padding(
                          padding: const EdgeInsets.all(14),
                          child: AziSpinner(size: 22, color: colors.accent),
                        )
                      else if (_hasSearched && _searchResults.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                            'Пользователи не найдены.',
                            style: type.body.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                        )
                      else
                        ..._searchResults.map(
                          (user) => Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: AziSpringPress(
                              scaleDown: 0.98,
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
                              child: Container(
                                constraints:
                                    const BoxConstraints(minHeight: 60),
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
                                      size: 42,
                                    ),
                                    const SizedBox(width: 12),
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
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: type.titleSm,
                                                ),
                                              ),
                                              AziProfileInlineIcons(
                                                verified: user.verified,
                                                isAdmin: user.isAdmin,
                                                badgeDetails: user.badgeDetails,
                                                iconSize: 15,
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            user.primaryNickname != null
                                                ? '@${user.primaryNickname}'
                                                : 'Без никнейма',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: type.caption.copyWith(
                                              color:
                                                  user.primaryNickname != null
                                                      ? colors.accent
                                                      : colors.textMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    AziIcon(
                                      AziIconKind.chevronRight,
                                      size: 18,
                                      color: colors.textMuted,
                                    ),
                                  ],
                                ),
                              ),
                            ),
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
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: _ModeChoiceButton(
                            label: 'Тёмная',
                            icon: AziIconKind.moon,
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
                            icon: AziIconKind.sun,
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
                            (palette) => AziChip(
                              label: palette.label,
                              selected: palette == selectedPalette,
                              onTap: () =>
                                  widget.bridge.setAccentPalette(palette.id),
                            ),
                          )
                          .toList(growable: false),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: AziButton(
                            label: 'Обновить треки',
                            icon: AziIconKind.refresh,
                            variant: AziButtonVariant.secondary,
                            compact: true,
                            onPressed: widget.bridge.refreshTracks,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: AziButton(
                            label: state.isGuest ? 'Сменить вход' : 'Выйти',
                            icon: AziIconKind.logout,
                            variant: AziButtonVariant.ghost,
                            compact: true,
                            onPressed: widget.bridge.signOut,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),

          // Overlay: Badge Inspector
          if (_inspectedBadge != null)
            Positioned.fill(
              child: AziModalFrame(
                title: _inspectedBadge!.title,
                onClose: () => setState(() => _inspectedBadge = null),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: colors.panelElevated,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: colors.hairlineStrong),
                          ),
                          alignment: Alignment.center,
                          child: AziBadgeGlyph(
                            iconKey: _inspectedBadge!.iconKey,
                            size: 28,
                            color: colors.accent,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _inspectedBadge!.description,
                            style: type.body.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    AziButton(
                      label: 'Понятно',
                      expanded: true,
                      onPressed: () => setState(() => _inspectedBadge = null),
                    ),
                  ],
                ),
              ),
            ),

          // Overlay: Edit Profile Sheet
          if (_showEditProfile)
            Positioned.fill(
              child: AziSheetFrame(
                title: 'Редактировать профиль',
                onClose: () => setState(() => _showEditProfile = false),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('Имя профиля', style: type.caption),
                    const SizedBox(height: 6),
                    AziTextField(
                      controller: _editNameCtrl,
                      placeholder: 'Ваше имя',
                      autofocus: true,
                    ),
                    const SizedBox(height: 12),
                    Text('О себе', style: type.caption),
                    const SizedBox(height: 6),
                    AziTextField(
                      controller: _editBioCtrl,
                      placeholder: 'Пара строк о вас',
                      minLines: 2,
                      maxLines: 4,
                    ),
                    const SizedBox(height: 16),
                    AziButton(
                      label: 'Сохранить',
                      expanded: true,
                      onPressed: _submitEditProfile,
                    ),
                  ],
                ),
              ),
            ),

          // Overlay: Short Nickname Access Sheet
          if (_showShortNickSheet)
            Positioned.fill(
              child: AziSheetFrame(
                title: 'Доступ к 3+ символьным никнеймам',
                subtitle: 'Этап 1 из 2',
                onClose: () => setState(() => _showShortNickSheet = false),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Сначала главный администратор одобряет сам доступ к коротким никнеймам (3–16 символов). После одобрения вы сможете подать заявку на нужный никнейм.',
                      style: type.body.copyWith(color: colors.textSecondary),
                    ),
                    const SizedBox(height: 12),
                    Text('Зачем вам доступ к 3+ символам?', style: type.caption),
                    const SizedBox(height: 6),
                    AziTextField(
                      controller: _shortNickReasonCtrl,
                      placeholder: 'Короткое пояснение',
                      minLines: 2,
                      maxLines: 4,
                      autofocus: true,
                    ),
                    const SizedBox(height: 16),
                    AziButton(
                      label: 'Запросить доступ',
                      expanded: true,
                      onPressed: _submitShortNickAccess,
                    ),
                  ],
                ),
              ),
            ),

          // Overlay: Nickname Request / Admin Claim Sheet
          if (_nicknameDialogKind != null)
            Positioned.fill(
              child: _buildNicknameSheet(
                kind: _nicknameDialogKind!,
                isAdmin: state.isChiefAdmin,
                shortAllowed: shortAllowed,
                colors: colors,
                type: type,
              ),
            ),

          // Overlay: Rejection Reason Modal
          if (_rejectTitle != null)
            Positioned.fill(
              child: AziModalFrame(
                title: _rejectTitle!,
                onClose: () => setState(() {
                  _rejectTitle = null;
                  _onRejectConfirmed = null;
                }),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('Обязательная причина отказа', style: type.caption),
                    const SizedBox(height: 6),
                    AziTextField(
                      controller: _rejectReasonCtrl,
                      placeholder: 'Укажите причину (до 300 символов)',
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
                            onPressed: () => setState(() {
                              _rejectTitle = null;
                              _onRejectConfirmed = null;
                            }),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: AziButton(
                            label: 'Отклонить',
                            variant: AziButtonVariant.danger,
                            onPressed: _confirmReject,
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
  }

  Widget _buildNicknameSheet({
    required String kind,
    required bool isAdmin,
    required bool shortAllowed,
    required AziStudioColors colors,
    required AziStudioTypography type,
  }) {
    final isExtra = kind == 'extra';
    final title = isAdmin
        ? (isExtra
            ? 'Добавить доп. никнейм (Админ)'
            : 'Закрепить основной никнейм (Админ)')
        : (isExtra ? 'Запрос доп. никнейма' : 'Запрос основного никнейма');

    return AziSheetFrame(
      title: title,
      onClose: () => setState(() => _nicknameDialogKind = null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            shortAllowed
                ? 'Доступ открыт: от 3 до 16 символов (A–Z, цифры, _).'
                : 'От 4 до 12 символов (A–Z, цифры, _). Для 3-символьных сначала запросите доступ.',
            style: type.body.copyWith(color: colors.textSecondary),
          ),
          const SizedBox(height: 12),
          Text('Никнейм', style: type.caption),
          const SizedBox(height: 6),
          AziTextField(
            controller: _nickCtrl,
            placeholder: 'username',
            leadingIcon: AziIconKind.at,
            autofocus: true,
          ),
          if (isExtra && !isAdmin) ...<Widget>[
            const SizedBox(height: 12),
            Text(
              'Причина запроса дополнительного никнейма',
              style: type.caption,
            ),
            const SizedBox(height: 6),
            AziTextField(
              controller: _nickReasonCtrl,
              placeholder: 'Зачем нужен доп. никнейм',
              minLines: 2,
              maxLines: 3,
            ),
          ],
          const SizedBox(height: 16),
          AziButton(
            label: isAdmin ? 'Закрепить сразу' : 'Отправить на модерацию',
            expanded: true,
            onPressed: () => _submitNicknameRequest(kind),
          ),
        ],
      ),
    );
  }

  Widget _buildAdminQueueBody(
    AziPlayerState state,
    AziStudioColors colors,
    AziStudioTypography type,
  ) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final thumbPx = (64 * dpr).round().clamp(64, 256);

    switch (_adminSectionIndex) {
      case 0:
        final list = state.adminPendingShortNickRequests;
        if (list.isEmpty) {
          return Text(
            'Нет запросов на доступ к 3+ символам.',
            style: type.body.copyWith(color: colors.textSecondary),
          );
        }
        return Column(
          children: list
              .map(
                (req) => _AdminCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '${req.requesterDisplayName} просит доступ к 3+ символам',
                        style: type.titleSm,
                      ),
                      const SizedBox(height: 4),
                      Text('Причина: ${req.reason}', style: type.body),
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: AziButton(
                              label: 'Одобрить доступ',
                              compact: true,
                              onPressed: () async {
                                final err = await widget.bridge
                                    .approveShortNickAccessRequest(req.id);
                                if (mounted && err != null) {
                                  setState(() => _actionFeedback = err);
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: AziButton(
                              label: 'Отклонить',
                              variant: AziButtonVariant.ghost,
                              compact: true,
                              onPressed: () => _openRejectPrompt(
                                title:
                                    'Отклонить доступ 3+ для ${req.requesterDisplayName}',
                                onConfirm: (reason) async {
                                  final err = await widget.bridge
                                      .rejectShortNickAccessRequest(
                                    req.id,
                                    reason,
                                  );
                                  if (mounted && err != null) {
                                    setState(() => _actionFeedback = err);
                                  }
                                },
                              ),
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
          return Text(
            'Нет ожидающих заявок на никнеймы.',
            style: type.body.copyWith(color: colors.textSecondary),
          );
        }
        return Column(
          children: list
              .map(
                (req) => _AdminCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              '@${req.requestedNickname}',
                              style: type.titleMd.copyWith(
                                color: colors.accent,
                              ),
                            ),
                          ),
                          Text(
                            req.kind == 'extra' ? 'Дополнительный' : 'Основной',
                            style: type.caption,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'От: ${req.requesterDisplayName}',
                        style: type.caption,
                      ),
                      if (req.requestReason.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 4),
                        Text('Причина: ${req.requestReason}', style: type.body),
                      ],
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: AziButton(
                              label: 'Одобрить',
                              compact: true,
                              onPressed: () async {
                                final err = await widget.bridge
                                    .approveNicknameRequest(req.id);
                                if (mounted && err != null) {
                                  setState(() => _actionFeedback = err);
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: AziButton(
                              label: 'Отклонить',
                              variant: AziButtonVariant.ghost,
                              compact: true,
                              onPressed: () => _openRejectPrompt(
                                title: 'Отклонить @${req.requestedNickname}',
                                onConfirm: (reason) async {
                                  final err = await widget.bridge
                                      .rejectNicknameRequest(req.id, reason);
                                  if (mounted) {
                                    setState(() => _actionFeedback =
                                        err ?? 'Заявка отклонена.');
                                  }
                                },
                              ),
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
          return Text(
            'Нет аватаров и баннеров на проверке.',
            style: type.body.copyWith(color: colors.textSecondary),
          );
        }
        return Column(
          children: list
              .map(
                (item) => _AdminCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(item.requesterDisplayName, style: type.titleSm),
                      const SizedBox(height: 8),
                      Row(
                        children: <Widget>[
                          if (item.hasAvatar && item.avatarBytes != null)
                            ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: Image.memory(
                                item.avatarBytes!,
                                width: 64,
                                height: 64,
                                fit: BoxFit.cover,
                                cacheWidth: thumbPx,
                                cacheHeight: thumbPx,
                                gaplessPlayback: true,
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
                                        cacheHeight: thumbPx,
                                        gaplessPlayback: true,
                                      ),
                                    )
                                  : Container(
                                      height: 64,
                                      decoration: BoxDecoration(
                                        color: colors.panel,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: colors.hairline,
                                        ),
                                      ),
                                      alignment: Alignment.center,
                                      child: Text(
                                        'Видео-баннер',
                                        style: type.caption,
                                      ),
                                    ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: AziButton(
                              label: 'Одобрить',
                              compact: true,
                              onPressed: () async {
                                final err = await widget.bridge
                                    .approvePendingProfileMedia(item.uid);
                                if (mounted && err != null) {
                                  setState(() => _actionFeedback = err);
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: AziButton(
                              label: 'Отклонить',
                              variant: AziButtonVariant.ghost,
                              compact: true,
                              onPressed: () => _openRejectPrompt(
                                title:
                                    'Отклонить медиа для ${item.requesterDisplayName}',
                                onConfirm: (reason) async {
                                  final err = await widget.bridge
                                      .rejectPendingProfileMedia(
                                    item.uid,
                                    reason,
                                  );
                                  if (mounted && err != null) {
                                    setState(() => _actionFeedback = err);
                                  }
                                },
                              ),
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
          return Text(
            'Нет кастомных эмодзи на проверке.',
            style: type.body.copyWith(color: colors.textSecondary),
          );
        }
        return Column(
          children: list
              .map(
                (em) => _AdminCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          AziReactionGlyph(
                            value: em.reactionToken,
                            customEmojis: <CustomEmojiItem>[em],
                            size: 40,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(em.title, style: type.titleSm),
                                Text(
                                  'От: ${em.creatorDisplayName} · ${em.mediaKind}',
                                  style: type.caption,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: AziButton(
                              label: 'Одобрить',
                              compact: true,
                              onPressed: () async {
                                final err = await widget.bridge
                                    .approveCustomEmoji(em.emojiId);
                                if (mounted && err != null) {
                                  setState(() => _actionFeedback = err);
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: AziButton(
                              label: 'Отклонить',
                              variant: AziButtonVariant.ghost,
                              compact: true,
                              onPressed: () => _openRejectPrompt(
                                title: 'Отклонить эмодзи «${em.title}»',
                                onConfirm: (reason) async {
                                  final err = await widget.bridge
                                      .rejectCustomEmoji(em.emojiId, reason);
                                  if (mounted && err != null) {
                                    setState(() => _actionFeedback = err);
                                  }
                                },
                              ),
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
          return Text(
            'Нет жалоб на сообщения.',
            style: type.body.copyWith(color: colors.textSecondary),
          );
        }
        return Column(
          children: list
              .map(
                (rep) => _AdminCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Жалоба (${rep.messageKind})',
                        style: type.titleSm.copyWith(color: colors.danger),
                      ),
                      const SizedBox(height: 4),
                      Text('Причина: ${rep.reason}', style: type.body),
                      if (rep.reportedContentPreview.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 4),
                        Text(
                          'Фрагмент: ${rep.reportedContentPreview}',
                          style: type.caption,
                        ),
                      ],
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: AziButton(
                              label: 'Меры приняты',
                              compact: true,
                              onPressed: () =>
                                  widget.bridge.resolveMessageReport(
                                reportId: rep.reportId,
                                status: 'reviewed',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: AziButton(
                              label: 'Отклонить',
                              variant: AziButtonVariant.ghost,
                              compact: true,
                              onPressed: () =>
                                  widget.bridge.resolveMessageReport(
                                reportId: rep.reportId,
                                status: 'dismissed',
                              ),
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

class _AdminCard extends StatelessWidget {
  const _AdminCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.panelElevated,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.hairline),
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
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);
    final statusLabel = switch (request.status) {
      'approved' => 'Доступ к 3+ одобрен',
      'rejected' => 'Доступ к 3+ отклонён',
      _ => 'Доступ 3+: на проверке',
    };
    final statusColor = switch (request.status) {
      'approved' => colors.success,
      'rejected' => colors.danger,
      _ => colors.accent,
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.panelElevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  statusLabel,
                  style: type.bodyMedium.copyWith(color: statusColor),
                ),
              ),
              if (onCancel != null)
                AziIconButton(
                  icon: AziIconKind.trash,
                  iconSize: 18,
                  semanticsLabel: 'Отменить запрос',
                  onPressed: onCancel,
                ),
            ],
          ),
          if (request.status == 'rejected' &&
              request.rejectionReason.isNotEmpty) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              'Причина отказа: ${request.rejectionReason}',
              style: type.caption.copyWith(color: colors.danger),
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
    final type = AziStudioTheme.typeOf(context);
    return AziPanel(
      padding: const EdgeInsets.all(16),
      borderRadius: 22,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(title, style: type.titleMd),
          if (subtitle != null) ...<Widget>[
            const SizedBox(height: 3),
            Text(subtitle!, style: type.caption),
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
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);
    return AziPanel(
      padding: const EdgeInsets.all(18),
      borderRadius: 22,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('Гостевой режим', style: type.titleMd),
          const SizedBox(height: 6),
          Text(
            'Войдите через Google, чтобы получить профиль с баннером, значками, никнеймами и поиском пользователей.',
            style: type.body.copyWith(color: colors.textSecondary),
          ),
          const SizedBox(height: 14),
          AziButton(
            label: 'Войти через Google',
            expanded: true,
            onPressed: bridge.signInWithGoogle,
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
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);
    return AziPanel(
      padding: const EdgeInsets.all(16),
      borderRadius: 20,
      borderColor: colors.danger.withValues(alpha: 0.55),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Ошибка инициализации профиля',
            style: type.titleMd.copyWith(color: colors.danger),
          ),
          const SizedBox(height: 6),
          Text(message, style: type.body),
          const SizedBox(height: 12),
          AziButton(
            label: 'Повторить синхронизацию',
            icon: AziIconKind.refresh,
            onPressed: onRetry,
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
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);

    final statusLabel = switch (request.status) {
      'approved' => 'Одобрено',
      'rejected' => 'Отклонено',
      _ => 'На модерации',
    };
    final statusColor = switch (request.status) {
      'approved' => colors.success,
      'rejected' => colors.danger,
      _ => colors.accent,
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.panelElevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                '@${request.requestedNickname}',
                style: type.titleSm,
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
                  style: type.caption.copyWith(color: statusColor),
                ),
              ),
              const Spacer(),
              if (onCancel != null)
                AziIconButton(
                  icon: AziIconKind.trash,
                  iconSize: 18,
                  semanticsLabel: 'Отменить заявку',
                  onPressed: onCancel,
                ),
            ],
          ),
          if (request.status == 'rejected' &&
              request.rejectionReason.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              'Причина отказа: ${request.rejectionReason}',
              style: type.caption.copyWith(color: colors.danger),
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
  final AziIconKind icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);
    return AziSpringPress(
      scaleDown: 0.95,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: AziSprings.smoothOut,
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
        decoration: BoxDecoration(
          color: selected
              ? colors.accent.withValues(alpha: colors.isDark ? 0.18 : 0.12)
              : colors.panelElevated,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? colors.accent : colors.hairline,
            width: 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            AziIcon(
              icon,
              size: 18,
              color: selected ? colors.accent : colors.textSecondary,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: type.bodyMedium.copyWith(
                color: selected ? colors.textPrimary : colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
