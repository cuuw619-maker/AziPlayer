import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../bridge/azi_bridge.dart';
import '../services/azi_crash_shield.dart';
import '../theme/azi_studio_theme.dart';
import '../widgets/azi_studio_icons.dart';
import '../widgets/azi_studio_ui.dart';
import '../widgets/azi_svg_icons.dart';
import '../widgets/now_playing_sheet.dart';
import 'call_screen.dart';
import 'chat_tab.dart';
import 'plugins_tab.dart';
import 'profile_tab.dart';

/// Dark Studio 4-tab shell (`Песни`, `Чат`, `Плагины`, `Профиль`) built on pure WidgetsApp primitives.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, required this.bridge});

  final AziBridgeController bridge;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  int _tabIndex = 0; // 0=Песни, 1=Чат, 2=Плагины, 3=Профиль
  bool _playerOpen = false;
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

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);
    final state = widget.bridge.state;
    final currentTrack = state.currentTrack;
    final chatBadgeCount = state.incomingChatRequests.length;
    final adminBadgeCount = state.isChiefAdmin ? state.totalAdminPendingCount : 0;
    final safeMode = state.safeModeEnabled || AziCrashShield.instance.safeMode;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 80;
    final hasCallBanner = state.incomingCall != null || state.activeCall != null;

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
                          onTap: () => setState(() => _tabIndex = 2),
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
                                  style: type.caption.copyWith(color: colors.danger),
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
                        backgroundColor: colors.background,
                        children: <Widget>[
                          _StudioSongsTab(
                            bridge: widget.bridge,
                            state: state,
                            searchController: _searchController,
                            onOpenPlayer: () {
                              if (state.currentTrack != null) {
                                setState(() => _playerOpen = true);
                              }
                            },
                          ),
                          ChatTab(bridge: widget.bridge, state: state),
                          PluginsTab(bridge: widget.bridge),
                          ProfileTab(bridge: widget.bridge, state: state),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Floating Mini-Player + 4-tab Dark Studio Dock
          if (!keyboardOpen)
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
                              playback: state.playback,
                              onTap: () => setState(() => _playerOpen = true),
                            ),
                          ),
                        ),
                      RepaintBoundary(
                        child: AziDockNav(
                          selectedIndex: _tabIndex,
                          onSelected: (idx) {
                            if (_tabIndex == idx) return;
                            setState(() => _tabIndex = idx);
                          },
                          items: <AziDockTabItem>[
                            const AziDockTabItem(
                              icon: AziIconKind.music,
                              label: 'Песни',
                            ),
                            AziDockTabItem(
                              icon: AziIconKind.chat,
                              label: 'Чат',
                              badgeCount: chatBadgeCount,
                            ),
                            AziDockTabItem(
                              icon: AziIconKind.plugins,
                              label: 'Плагины',
                              badgeCount: safeMode ? 1 : 0,
                            ),
                            AziDockTabItem(
                              icon: AziIconKind.profile,
                              label: 'Профиль',
                              badgeCount: adminBadgeCount,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // Fullscreen Now Playing + SyncLRC Karaoke overlay with spring transition
          if (_playerOpen && currentTrack != null)
            Positioned.fill(
              child: NowPlayingSheet(
                bridge: widget.bridge,
                onClose: () {
                  if (mounted) setState(() => _playerOpen = false);
                },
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

class _StudioTabDeck extends StatelessWidget {
  const _StudioTabDeck({
    required this.activeIndex,
    required this.backgroundColor,
    required this.children,
  });

  final int activeIndex;
  final Color backgroundColor;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: backgroundColor,
      child: Stack(
        fit: StackFit.expand,
        children: List<Widget>.generate(children.length, (i) {
          final active = i == activeIndex;
          return Offstage(
            offstage: !active,
            child: TickerMode(
              enabled: active,
              child: ColoredBox(
                color: backgroundColor,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 210),
                  curve: AziSprings.smoothOut,
                  opacity: active ? 1.0 : 0.0,
                  child: children[i],
                ),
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
                    call.peerDisplayName.isNotEmpty ? call.peerDisplayName : 'Друг',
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
                icon: AziIconKind.close,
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
                icon: AziIconKind.close,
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
    required this.onOpenPlayer,
  });

  final AziBridgeController bridge;
  final AziPlayerState state;
  final TextEditingController searchController;
  final VoidCallback onOpenPlayer;

  static const List<String> _sortKeys = <String>['title', 'artist', 'duration'];

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);
    final sortIdx = _sortKeys.indexOf(state.sortOrder).clamp(0, 2);

    return CustomScrollView(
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
                                ? '${state.tracks.length} треков · Dark Studio'
                                : 'Требуется доступ к аудиофайлам',
                            style: type.caption,
                          ),
                        ],
                      ),
                    ),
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
                    'Избранное',
                    'По артисту',
                    'По длине',
                  ],
                  selectedIndex: state.favoritesOnly
                      ? 1
                      : sortIdx == 0
                          ? 0
                          : sortIdx + 1,
                  onSelected: (idx) {
                    if (idx == 0) {
                      if (state.favoritesOnly) bridge.toggleFavoritesFilter();
                      bridge.setSortOrder('title');
                    } else if (idx == 1) {
                      if (!state.favoritesOnly) bridge.toggleFavoritesFilter();
                    } else if (idx == 2) {
                      if (state.favoritesOnly) bridge.toggleFavoritesFilter();
                      bridge.setSortOrder('artist');
                    } else {
                      if (state.favoritesOnly) bridge.toggleFavoritesFilter();
                      bridge.setSortOrder('duration');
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
                      AziIcon(AziIconKind.music, size: 36, color: colors.accent),
                      const SizedBox(height: 12),
                      Text('Доступ к медиатеке', style: type.titleMd),
                      const SizedBox(height: 6),
                      Text(
                        'Разрешите чтение локальных аудиофайлов, чтобы Azi Player проиндексировал музыку через Rust.',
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
        else if (state.tracks.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 140),
                child: Text(
                  state.isLoadingTracks
                      ? 'Индексация треков в Rust…'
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
              itemCount: state.tracks.length,
              separatorBuilder: (_, __) => Padding(
                padding: const EdgeInsets.only(left: 72),
                child: Container(height: 1, color: colors.hairline),
              ),
              itemBuilder: (context, idx) {
                final track = state.tracks[idx];
                final active = state.currentTrack?.trackKey == track.trackKey;
                final isFav = state.favoriteTrackKeys.contains(track.trackKey);
                return _StudioTrackRow(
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
                  onToggleFavorite: () => bridge.toggleFavorite(track.trackKey),
                );
              },
            ),
          ),
      ],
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
      scaleDown: 0.985,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        decoration: BoxDecoration(
          color: isActive ? colors.panelElevated.withValues(alpha: 0.65) : null,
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
            AziIconButton(
              icon: isFavorite ? AziIconKind.heartFilled : AziIconKind.heart,
              iconSize: 17,
              visualSize: 34,
              color: isFavorite ? colors.accent : colors.textMuted,
              semanticsLabel: 'В избранное',
              onPressed: onToggleFavorite,
            ),
          ],
        ),
      ),
    );
  }
}

class _StudioMiniPlayer extends StatelessWidget {
  const _StudioMiniPlayer({
    required this.bridge,
    required this.track,
    required this.playback,
    required this.onTap,
  });

  final AziBridgeController bridge;
  final AudioTrackItem track;
  final PlaybackState playback;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);
    final durMs = math.max(
      playback.durationMs > 0 ? playback.durationMs : track.durationMs,
      1,
    );
    final progress = (playback.positionMs / durMs).clamp(0.0, 1.0);

    return AziSpringPress(
      scaleDown: 0.98,
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
          child: Container(
            decoration: BoxDecoration(
              color: colors.panelElevated.withValues(alpha: colors.isDark ? 0.88 : 0.94),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: colors.hairlineStrong),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
                  child: Row(
                    children: <Widget>[
                      _TrackThumb(
                        bridge: bridge,
                        track: track,
                        size: 44,
                        radius: 10,
                        highlight: false,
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
                      AziIconButton(
                        icon: playback.isPlaying
                            ? AziIconKind.pause
                            : AziIconKind.play,
                        iconSize: 20,
                        semanticsLabel:
                            playback.isPlaying ? 'Пауза' : 'Воспроизвести',
                        color: colors.textPrimary,
                        onPressed: bridge.togglePlayPause,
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
                // Live hairline progress indicator along the bottom edge
                SizedBox(
                  height: 2,
                  width: double.infinity,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: progress,
                      child: ColoredBox(color: colors.accent),
                    ),
                  ),
                ),
              ],
            ),
          ),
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
              errorBuilder: (_, __, ___) => Center(
                child: AziIcon(AziIconKind.music, size: 18, color: colors.textMuted),
              ),
            )
          : Center(
              child: AziIcon(AziIconKind.music, size: 18, color: colors.textMuted),
            ),
    );
  }
}
