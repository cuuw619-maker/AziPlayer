import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../bridge/azi_bridge.dart';
import '../services/azi_crash_shield.dart';
import '../theme/azi_studio_theme.dart';
import '../widgets/azi_studio_icons.dart';
import '../widgets/azi_studio_ui.dart';
import '../widgets/azi_svg_icons.dart';
import '../widgets/now_playing_sheet.dart';
import '../widgets/online_music_sheet.dart';
import 'call_screen.dart';
import 'chat_tab.dart';
import 'profile_tab.dart';
import 'settings_tab.dart';

/// Pure WidgetsApp 4-tab shell (`Песни`, `Чат`, `Профиль`, `Настройки`) with:
/// - Spring-driven sliding dock capsule & outline↔filled SF-Symbol-inspired icons
/// - Directed horizontal slide tab switching (zero AnimatedOpacity saveLayer)
/// - Shared-element cover flight rect handoff to NowPlayingSheet
/// - Isolated playback-position updates (zero full-list rebuilds per tick)
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, required this.bridge});

  final AziBridgeController bridge;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  int _tabIndex = 0; // 0=Песни, 1=Чат, 2=Профиль, 3=Настройки
  int _smartCollection = 0; // 0=Все, 1=Недавние, 2=Любимые, 3=Редкие
  int _lastDirection = 1;
  bool _playerOpen = false;
  bool _onlineOpen = false;
  Rect? _launchArtRect;
  final GlobalKey _miniArtKey = GlobalKey();
  final AziScrollVelocityTracker _songsVelocityTracker =
      AziScrollVelocityTracker();
  late final TextEditingController _searchController;
  int _lastCelebratedNonce = 0;
  BadgeDetail? _celebratingBadge;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: widget.bridge.state.searchQuery,
    );
    _lastCelebratedNonce = widget.bridge.state.unlockedBadgeNonce;
    widget.bridge.addListener(_checkBadgeCelebration);
  }

  @override
  void dispose() {
    widget.bridge.removeListener(_checkBadgeCelebration);
    _searchController.dispose();
    super.dispose();
  }

  void _checkBadgeCelebration() {
    final st = widget.bridge.state;
    if (st.lastUnlockedBadgeId != null &&
        st.unlockedBadgeNonce != _lastCelebratedNonce) {
      _lastCelebratedNonce = st.unlockedBadgeNonce;
      final badge = st.badgeCatalog.firstWhere(
        (b) => b.badgeId == st.lastUnlockedBadgeId,
        orElse: () => BadgeDetail(
          badgeId: st.lastUnlockedBadgeId!,
          title: 'Новый значок',
          description: 'Достижение открыто и закреплено в вашем профиле.',
          iconKey: st.lastUnlockedBadgeId == 'listener_100'
              ? 'headphones_100'
              : 'award',
        ),
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() => _celebratingBadge = badge);
      });
    }
  }

  Rect? _captureMiniArtRect() {
    final ctx = _miniArtKey.currentContext;
    if (ctx == null) return null;
    final renderBox = ctx.findRenderObject();
    if (renderBox is! RenderBox || !renderBox.hasSize) return null;
    final origin = renderBox.localToGlobal(Offset.zero);
    return origin & renderBox.size;
  }

  void _openPlayer() {
    if (widget.bridge.state.currentTrack == null) return;
    AziOverlayCoordinator.instance.dismissSecondaryMenus();
    setState(() {
      _launchArtRect = _captureMiniArtRect();
      _playerOpen = true;
    });
  }

  void _selectTab(int idx) {
    if (_tabIndex == idx) return;
    AziOverlayCoordinator.instance.dismissSecondaryMenus();
    setState(() {
      _lastDirection = idx > _tabIndex ? 1 : -1;
      _tabIndex = idx;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);
    final state = widget.bridge.state;
    final currentTrack = state.currentTrack;
    final chatBadgeCount = state.incomingChatRequests.length;
    final adminBadgeCount =
        state.isChiefAdmin ? state.totalAdminPendingCount : 0;
    final safeMode = state.safeModeEnabled || AziCrashShield.instance.safeMode;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 80;
    final hasCallBanner =
        state.incomingCall != null || state.activeCall != null;

    return ColoredBox(
      color: colors.background,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  children: <Widget>[
                    if (safeMode)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                        child: AziPanel(
                          color: colors.dangerSurface,
                          borderColor: colors.danger.withValues(alpha: 0.4),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          onTap: () => _selectTab(3),
                          child: Row(
                            children: <Widget>[
                              AziIcon(
                                AziIconKind.shield,
                                size: 17,
                                color: colors.danger,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Безопасный режим: плагины отключены',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style:
                                      type.caption.copyWith(color: colors.danger),
                                ),
                              ),
                              AziIcon(
                                AziIconKind.chevronRight,
                                size: 16,
                                color: colors.danger,
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (hasCallBanner)
                      _StudioCallBanner(
                        bridge: widget.bridge,
                        state: state,
                        onOpenCallScreen: () {
                          if (!mounted) return;
                          final call = state.activeCall ?? state.incomingCall;
                          Navigator.of(context).push(
                            AziSlidePageRoute<void>(
                              builder: (_) => CallScreen(
                                bridge: widget.bridge,
                                initialPeerName: call?.peerDisplayName,
                                initialPeerNickname: call?.peerNickname,
                              ),
                            ),
                          );
                        },
                      ),
                    Expanded(
                      child: _StudioTabDeck(
                        activeIndex: _tabIndex,
                        direction: _lastDirection,
                        backgroundColor: colors.background,
                        children: <Widget>[
                          _StudioSongsTab(
                            bridge: widget.bridge,
                            state: state,
                            searchController: _searchController,
                            smartCollection: _smartCollection,
                            velocityTracker: _songsVelocityTracker,
                            onSelectSmartCollection: (idx) =>
                                setState(() => _smartCollection = idx),
                            onOpenPlayer: _openPlayer,
                            onOpenOnline: () =>
                                setState(() => _onlineOpen = true),
                          ),
                          ChatTab(bridge: widget.bridge, state: state),
                          ProfileTab(bridge: widget.bridge, state: state),
                          SettingsTab(bridge: widget.bridge, state: state),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Floating Mini-Player + 4-tab frosted dock (hidden while fullscreen player is open)
          if (!keyboardOpen && !_playerOpen)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (currentTrack != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                          child: RepaintBoundary(
                            child: _StudioMiniPlayer(
                              bridge: widget.bridge,
                              track: currentTrack,
                              artKey: _miniArtKey,
                              onTap: _openPlayer,
                            ),
                          ),
                        ),
                      AziDockNav(
                        selectedIndex: _tabIndex,
                        onSelected: _selectTab,
                        items: <AziDockTabItem>[
                          const AziDockTabItem(
                            icon: AziIconKind.music,
                            activeIcon: AziIconKind.musicFilled,
                            label: 'Песни',
                          ),
                          AziDockTabItem(
                            icon: AziIconKind.chat,
                            activeIcon: AziIconKind.chatFilled,
                            label: 'Чат',
                            badgeCount: chatBadgeCount,
                          ),
                          AziDockTabItem(
                            icon: AziIconKind.profile,
                            activeIcon: AziIconKind.profileFilled,
                            label: 'Профиль',
                            badgeCount: adminBadgeCount,
                          ),
                          AziDockTabItem(
                            icon: AziIconKind.settings,
                            activeIcon: AziIconKind.settingsFilled,
                            label: 'Настройки',
                            badgeCount: safeMode ? 1 : 0,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // Fullscreen Apple-Music-style Now Playing + SyncLRC Karaoke overlay
          if (_playerOpen && currentTrack != null)
            Positioned.fill(
              child: NowPlayingSheet(
                bridge: widget.bridge,
                sourceArtRect: _launchArtRect,
                onClose: () {
                  if (mounted) {
                    setState(() {
                      _playerOpen = false;
                      _launchArtRect = null;
                    });
                  }
                },
              ),
            ),

          if (_onlineOpen)
            Positioned.fill(
              child: OnlineMusicSheet(
                bridge: widget.bridge,
                state: state,
                onClose: () => setState(() => _onlineOpen = false),
              ),
            ),

          // Badge celebration modal
          if (_celebratingBadge != null)
            Positioned.fill(
              child: AziModalFrame(
                title: _celebratingBadge!.title,
                subtitle: 'Новое достижение Azi Player',
                onClose: () {
                  widget.bridge.ackUnlockedBadge();
                  setState(() => _celebratingBadge = null);
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: colors.accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: colors.accent.withValues(alpha: 0.35),
                        ),
                      ),
                      alignment: Alignment.center,
                      child: AziBadgeGlyph(
                        iconKey: _celebratingBadge!.iconKey,
                        size: 30,
                        color: colors.accent,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      _celebratingBadge!.description,
                      textAlign: TextAlign.center,
                      style: type.body.copyWith(color: colors.textSecondary),
                    ),
                    const SizedBox(height: 18),
                    AziButton(
                      label: 'Отлично',
                      expanded: true,
                      onPressed: () {
                        widget.bridge.ackUnlockedBadge();
                        setState(() => _celebratingBadge = null);
                      },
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

/// Directed horizontal spring slide tab deck (zero offscreen AnimatedOpacity saveLayer).
class _StudioTabDeck extends StatefulWidget {
  const _StudioTabDeck({
    required this.activeIndex,
    required this.direction,
    required this.backgroundColor,
    required this.children,
  });

  final int activeIndex;
  final int direction;
  final Color backgroundColor;
  final List<Widget> children;

  @override
  State<_StudioTabDeck> createState() => _StudioTabDeckState();
}

class _StudioTabDeckState extends State<_StudioTabDeck>
    with SingleTickerProviderStateMixin {
  late final AnimationController _slideCtrl;

  @override
  void initState() {
    super.initState();
    _slideCtrl = AnimationController.unbounded(vsync: this, value: 0.0);
  }

  @override
  void didUpdateWidget(covariant _StudioTabDeck oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeIndex != widget.activeIndex) {
      final startOffset = widget.direction >= 0 ? 28.0 : -28.0;
      _slideCtrl.value = startOffset;
      _slideCtrl.animateWith(
        SpringSimulation(AziSprings.tabSlide, startOffset, 0.0, 0.0),
      );
    }
  }

  @override
  void dispose() {
    _slideCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: widget.backgroundColor,
      child: Stack(
        fit: StackFit.expand,
        children: List<Widget>.generate(widget.children.length, (i) {
          final active = i == widget.activeIndex;
          return Offstage(
            offstage: !active,
            child: TickerMode(
              enabled: active,
              child: RepaintBoundary(
                child: active
                    ? AnimatedBuilder(
                        animation: _slideCtrl,
                        builder: (context, child) {
                          return Transform.translate(
                            offset: Offset(_slideCtrl.value, 0),
                            child: child,
                          );
                        },
                        child: widget.children[i],
                      )
                    : widget.children[i],
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _StudioCallBanner extends StatelessWidget {
  const _StudioCallBanner({
    required this.bridge,
    required this.state,
    required this.onOpenCallScreen,
  });

  final AziBridgeController bridge;
  final AziPlayerState state;
  final VoidCallback onOpenCallScreen;

  String _formatSecs(int secs) {
    final m = secs ~/ 60;
    final s = secs % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);
    final incoming = state.incomingCall;
    final active = state.activeCall;
    final isRingingIncoming =
        incoming != null && (active == null || !active.isActive);
    final call = isRingingIncoming ? incoming : active;
    if (call == null) return const SizedBox.shrink();

    final subtitle = isRingingIncoming
        ? 'Входящий звонок (E2EE)'
        : active?.isActive == true
            ? 'Звонок · ${_formatSecs(state.callDurationSec)}'
            : 'Вызов друга…';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: AziPanel(
        color: colors.panelElevated,
        borderColor: colors.accent.withValues(alpha: 0.4),
        glowColor: colors.accentGlow,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        onTap: onOpenCallScreen,
        child: Row(
          children: <Widget>[
            AziIcon(AziIconKind.phone, size: 19, color: colors.accent),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    call.peerDisplayName.isNotEmpty
                        ? call.peerDisplayName
                        : 'Друг',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: type.titleSm,
                  ),
                  Text(subtitle, style: type.caption),
                ],
              ),
            ),
            if (isRingingIncoming) ...<Widget>[
              AziIconButton(
                icon: AziIconKind.callEnd,
                semanticsLabel: 'Отклонить',
                color: colors.danger,
                onPressed: () =>
                    bridge.declineIncomingCall(callId: incoming.callId),
              ),
              AziIconButton(
                icon: AziIconKind.phone,
                semanticsLabel: 'Принять',
                color: colors.success,
                onPressed: () async {
                  final (_, err) = await bridge.acceptIncomingCall(
                    callId: incoming.callId,
                  );
                  if (err == null) onOpenCallScreen();
                },
              ),
            ] else
              AziIconButton(
                icon: AziIconKind.callEnd,
                semanticsLabel: 'Завершить звонок',
                color: colors.danger,
                onPressed: () => bridge.endActiveCall(callId: call.callId),
              ),
          ],
        ),
      ),
    );
  }
}

class _StudioSongsTab extends StatelessWidget {
  const _StudioSongsTab({
    required this.bridge,
    required this.state,
    required this.searchController,
    required this.smartCollection,
    required this.velocityTracker,
    required this.onSelectSmartCollection,
    required this.onOpenPlayer,
    required this.onOpenOnline,
  });

  final AziBridgeController bridge;
  final AziPlayerState state;
  final TextEditingController searchController;
  final int smartCollection;
  final AziScrollVelocityTracker velocityTracker;
  final ValueChanged<int> onSelectSmartCollection;
  final VoidCallback onOpenPlayer;
  final VoidCallback onOpenOnline;

  List<AudioTrackItem> _applySmartCollection(List<AudioTrackItem> source) {
    if (smartCollection == 0) return source;
    if (smartCollection == 2) {
      return source
          .where((t) => state.favoriteTrackKeys.contains(t.trackKey))
          .toList(growable: false);
    }
    final stats = state.trackStats;
    if (smartCollection == 1) {
      final played = source
          .where((t) => (stats[t.trackKey]?.lastPlayedMs ?? 0) > 0)
          .toList(growable: true);
      played.sort(
        (a, b) => (stats[b.trackKey]?.lastPlayedMs ?? 0)
            .compareTo(stats[a.trackKey]?.lastPlayedMs ?? 0),
      );
      return played;
    }
    // 3 = Редкие (least played first)
    final rare = List<AudioTrackItem>.from(source);
    rare.sort((a, b) {
      final ca = stats[a.trackKey]?.playCount ?? 0;
      final cb = stats[b.trackKey]?.playCount ?? 0;
      if (ca != cb) return ca.compareTo(cb);
      return a.title.compareTo(b.title);
    });
    return rare;
  }

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);
    final displayedTracks = _applySmartCollection(state.tracks);

    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        velocityTracker.record(notification);
        return false;
      },
      child: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: <Widget>[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text('Песни', style: type.display),
                          const SizedBox(height: 2),
                          Text(
                            state.hasAudioPermission
                                ? '${state.tracks.length} треков'
                                : 'Нужен доступ к музыке',
                            style: type.caption,
                          ),
                        ],
                      ),
                    ),
                    AziIconButton(
                      icon: AziIconKind.headphones,
                      semanticsLabel: 'Онлайн музыка и Spotify',
                      backgroundColor: colors.panelElevated,
                      borderColor: colors.hairline,
                      onPressed: onOpenOnline,
                    ),
                    const SizedBox(width: 8),
                    AziIconButton(
                      icon: colors.isDark ? AziIconKind.sun : AziIconKind.moon,
                      semanticsLabel: 'Переключить тему',
                      backgroundColor: colors.panelElevated,
                      borderColor: colors.hairline,
                      onPressed: () => bridge.toggleTheme(),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                AziTextField(
                  controller: searchController,
                  placeholder: 'Поиск треков, артистов, альбомов…',
                  leadingIcon: AziIconKind.search,
                  onChanged: bridge.setSearchQuery,
                  trailing: searchController.text.isNotEmpty
                      ? GestureDetector(
                          onTap: () {
                            searchController.clear();
                            bridge.setSearchQuery('');
                          },
                          child: AziIcon(
                            AziIconKind.close,
                            size: 16,
                            color: colors.textMuted,
                          ),
                        )
                      : null,
                ),
                const SizedBox(height: 12),
                AziSegmentedRail(
                  labels: const <String>[
                    'Все',
                    'Недавние',
                    'Любимые',
                    'Редкие',
                  ],
                  selectedIndex: smartCollection,
                  onSelected: (idx) {
                    if (idx == 2 && !state.favoritesOnly) {
                      onSelectSmartCollection(idx);
                    } else {
                      if (state.favoritesOnly) bridge.toggleFavoritesFilter();
                      onSelectSmartCollection(idx);
                    }
                  },
                ),
              ],
            ),
          ),
        ),
        if (!state.hasAudioPermission)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 160),
              child: Center(
                child: AziPanel(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      AziIcon(
                        AziIconKind.music,
                        size: 36,
                        color: colors.accent,
                      ),
                      const SizedBox(height: 12),
                      Text('Доступ к медиатеке', style: type.titleMd),
                      const SizedBox(height: 6),
                      Text(
                        'Разрешите доступ к аудиофайлам на устройстве, чтобы собрать вашу библиотеку.',
                        textAlign: TextAlign.center,
                        style: type.body.copyWith(color: colors.textSecondary),
                      ),
                      const SizedBox(height: 16),
                      AziButton(
                        label: 'Разрешить доступ',
                        expanded: true,
                        onPressed: bridge.requestAudioPermission,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          )
        else if (displayedTracks.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 140),
                child: Text(
                  state.isLoadingTracks
                      ? 'Обновляем библиотеку…'
                      : smartCollection == 1
                          ? 'Здесь появятся недавно прослушанные треки'
                          : smartCollection == 2
                              ? 'Добавьте треки в любимые сердечком'
                              : 'Треки не найдены',
                  style: type.body.copyWith(color: colors.textMuted),
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 178),
            sliver: SliverList.separated(
              itemCount: displayedTracks.length,
              separatorBuilder: (_, __) => Padding(
                padding: const EdgeInsets.only(left: 72),
                child: Container(height: 1, color: colors.hairline),
              ),
              itemBuilder: (context, idx) {
                final track = displayedTracks[idx];
                final active = state.currentTrack?.trackKey == track.trackKey;
                final isFav = state.favoriteTrackKeys.contains(track.trackKey);
                return AziVelocityReveal(
                  key: ValueKey<String>(track.trackKey),
                  index: idx,
                  velocity: velocityTracker.velocity,
                  child: _StudioTrackRow(
                    bridge: bridge,
                    track: track,
                    isActive: active,
                    isFavorite: isFav,
                    onTap: () {
                      if (active) {
                        onOpenPlayer();
                      } else {
                        bridge.playTrack(track.trackKey);
                      }
                    },
                    onToggleFavorite: () =>
                        bridge.toggleFavorite(track.trackKey),
                  ),
                );
              },
            ),
          ),
      ],
      ),
    );
  }
}

class _StudioTrackRow extends StatelessWidget {
  const _StudioTrackRow({
    required this.bridge,
    required this.track,
    required this.isActive,
    required this.isFavorite,
    required this.onTap,
    required this.onToggleFavorite,
  });

  final AziBridgeController bridge;
  final AudioTrackItem track;
  final bool isActive;
  final bool isFavorite;
  final VoidCallback onTap;
  final VoidCallback onToggleFavorite;

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);

    return AziSpringPress(
      scaleDown: 0.982,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        decoration: BoxDecoration(
          color: isActive
              ? colors.accent.withValues(alpha: colors.isDark ? 0.10 : 0.08)
              : null,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: <Widget>[
            _TrackThumb(
              bridge: bridge,
              track: track,
              size: 48,
              radius: 11,
              highlight: isActive,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: type.titleSm.copyWith(
                      color: isActive ? colors.accent : colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    track.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: type.caption,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(track.durationLabel, style: type.monoTimer),
            AziPopHeartButton(
              isFavorite: isFavorite,
              size: 17,
              activeColor: colors.accent,
              inactiveColor: colors.textMuted,
              onPressed: onToggleFavorite,
            ),
          ],
        ),
      ),
    );
  }
}

/// Frosted-surface mini-player with zero BackdropFilter blur and isolated
/// playback-progress notifier (never rebuilds the library list on ticks).
class _StudioMiniPlayer extends StatelessWidget {
  const _StudioMiniPlayer({
    required this.bridge,
    required this.track,
    required this.artKey,
    required this.onTap,
  });

  final AziBridgeController bridge;
  final AudioTrackItem track;
  final GlobalKey artKey;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);

    return AziSpringPress(
      scaleDown: 0.975,
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[colors.glassTop, colors.glassBottom],
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: colors.glassBorder, width: 1),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: const Color(0xFF000000)
                  .withValues(alpha: colors.isDark ? 0.36 : 0.08),
              blurRadius: 20,
              offset: const Offset(0, 8),
              spreadRadius: -4,
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
              child: Row(
                children: <Widget>[
                  SizedBox(
                    key: artKey,
                    child: _TrackThumb(
                      bridge: bridge,
                      track: track,
                      size: 46,
                      radius: 11,
                      highlight: false,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          track.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: type.titleSm,
                        ),
                        const SizedBox(height: 1),
                        Text(
                          track.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: type.caption,
                        ),
                      ],
                    ),
                  ),
                  ValueListenableBuilder<bool>(
                    valueListenable: bridge.isPlayingNotifier,
                    builder: (context, isPlaying, _) {
                      return AziIconButton(
                        icon: isPlaying ? AziIconKind.pause : AziIconKind.play,
                        iconSize: 20,
                        semanticsLabel: isPlaying ? 'Пауза' : 'Воспроизвести',
                        color: colors.textPrimary,
                        onPressed: bridge.togglePlayPause,
                      );
                    },
                  ),
                  AziIconButton(
                    icon: AziIconKind.next,
                    iconSize: 19,
                    semanticsLabel: 'Следующий трек',
                    color: colors.textPrimary,
                    onPressed: bridge.skipNext,
                  ),
                ],
              ),
            ),
            ValueListenableBuilder<PlaybackState>(
              valueListenable: bridge.playbackNotifier,
              builder: (context, pb, _) {
                final durMs = math.max<int>(
                  pb.durationMs > 0 ? pb.durationMs : track.durationMs,
                  1,
                );
                final progress = (pb.positionMs / durMs).clamp(0.0, 1.0);
                return SizedBox(
                  height: 2.5,
                  width: double.infinity,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: progress,
                      child: ColoredBox(color: colors.accent),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _TrackThumb extends StatefulWidget {
  const _TrackThumb({
    required this.bridge,
    required this.track,
    required this.size,
    required this.radius,
    required this.highlight,
  });

  final AziBridgeController bridge;
  final AudioTrackItem track;
  final double size;
  final double radius;
  final bool highlight;

  @override
  State<_TrackThumb> createState() => _TrackThumbState();
}

class _TrackThumbState extends State<_TrackThumb> {
  Uint8List? _bytes;
  String? _loadedKey;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _TrackThumb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.track.trackKey != widget.track.trackKey) {
      _load();
    }
  }

  Future<void> _load() async {
    final key = widget.track.trackKey;
    _loadedKey = key;
    final cached = widget.bridge.getCachedArt(key, widget.track.albumArtUri);
    if (cached != null) {
      if (mounted) setState(() => _bytes = cached);
      return;
    }
    final data = await widget.bridge.loadAlbumArt(key, widget.track.albumArtUri);
    if (!mounted || _loadedKey != key) return;
    setState(() => _bytes = data);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final px = (widget.size * dpr).round().clamp(64, 320);

    return Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        color: colors.panelElevated,
        borderRadius: BorderRadius.circular(widget.radius),
        border: Border.all(
          color: widget.highlight
              ? colors.accent.withValues(alpha: 0.6)
              : colors.hairline,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: _bytes != null && _bytes!.isNotEmpty
          ? Image.memory(
              _bytes!,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              cacheWidth: px,
              cacheHeight: px,
              errorBuilder: (_, __, ___) => Center(
                child:
                    AziIcon(AziIconKind.music, size: 18, color: colors.textMuted),
              ),
            )
          : Center(
              child:
                  AziIcon(AziIconKind.music, size: 18, color: colors.textMuted),
            ),
    );
  }
}
