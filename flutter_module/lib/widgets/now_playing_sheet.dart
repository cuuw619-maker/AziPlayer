import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show lerpDouble;
import 'package:material_ui/material_ui.dart';
import '../bridge/azi_bridge.dart';
import '../widgets/azi_logo.dart';
import '../widgets/azi_svg_icons.dart';

/// Launches the seamless Shared-Element / Hero expansion from the exact bounds of
/// the mini-player container and its thumbnail artwork into the fullscreen player.
/// Dismisses ONLY via the explicit Collapse button or system Back (no vertical swipe dismiss).
Future<void> openFullscreenHeroPlayer({
  required BuildContext context,
  required AziBridgeController bridge,
  required GlobalKey miniPlayerKey,
  required GlobalKey miniArtworkKey,
}) {
  Rect? captureRect(GlobalKey key) {
    final render = key.currentContext?.findRenderObject();
    if (render is RenderBox && render.hasSize) {
      final topLeft = render.localToGlobal(Offset.zero);
      return topLeft & render.size;
    }
    return null;
  }

  final initialBarRect = captureRect(miniPlayerKey);
  final initialArtRect = captureRect(miniArtworkKey);

  return Navigator.of(context).push<void>(
    PageRouteBuilder<void>(
      opaque: false,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 400),
      reverseTransitionDuration: const Duration(milliseconds: 320),
      pageBuilder: (routeContext, animation, secondaryAnimation) {
        return _HeroExpandingPlayerHost(
          bridge: bridge,
          routeAnimation: animation,
          initialBarRect: initialBarRect,
          initialArtRect: initialArtRect,
        );
      },
    ),
  );
}

class _HeroExpandingPlayerHost extends StatefulWidget {
  const _HeroExpandingPlayerHost({
    required this.bridge,
    required this.routeAnimation,
    required this.initialBarRect,
    required this.initialArtRect,
  });

  final AziBridgeController bridge;
  final Animation<double> routeAnimation;
  final Rect? initialBarRect;
  final Rect? initialArtRect;

  @override
  State<_HeroExpandingPlayerHost> createState() =>
      _HeroExpandingPlayerHostState();
}

class _HeroExpandingPlayerHostState extends State<_HeroExpandingPlayerHost>
    with SingleTickerProviderStateMixin {
  double? _dragSeekMs;
  double? _dragVolume;
  double _swipeDx = 0.0;
  String? _paletteKey;
  ArtworkColorPalette _palette = ArtworkColorPalette.fallback;

  bool _showLyrics = false;
  bool _loadingLyrics = false;
  String? _lyricsTrackKey;
  SyncLrcLyrics? _lyricsData;
  late final AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    );
    if (widget.bridge.state.playback.isPlaying) {
      _pulseCtrl.repeat(reverse: true);
    }
    _loadPaletteIfNeeded();
    widget.bridge.addListener(_onBridgeChanged);
  }

  @override
  void dispose() {
    widget.bridge.removeListener(_onBridgeChanged);
    _pulseCtrl.dispose();
    super.dispose();
  }

  void _onBridgeChanged() {
    final isPlaying = widget.bridge.state.playback.isPlaying;
    if (isPlaying && !_pulseCtrl.isAnimating) {
      _pulseCtrl.repeat(reverse: true);
    } else if (!isPlaying && _pulseCtrl.isAnimating) {
      _pulseCtrl.stop();
    }
    _loadPaletteIfNeeded();
    if (_showLyrics) {
      final currentKey = widget.bridge.state.currentTrack?.trackKey;
      if (currentKey != null && currentKey != _lyricsTrackKey) {
        _loadLyricsForCurrentTrack();
      }
    }
  }

  void _loadPaletteIfNeeded() {
    final track = widget.bridge.state.currentTrack;
    if (track == null) return;
    if (_paletteKey == track.trackKey) return;
    _paletteKey = track.trackKey;
    widget.bridge
        .loadAlbumArtPalette(track.trackKey, track.albumArtUri)
        .then((pal) {
      if (!mounted || _paletteKey != track.trackKey) return;
      setState(() => _palette = pal);
    });
  }

  Future<void> _toggleLyrics() async {
    final next = !_showLyrics;
    setState(() => _showLyrics = next);
    if (next) {
      await _loadLyricsForCurrentTrack();
    }
  }

  Future<void> _loadLyricsForCurrentTrack({bool force = false}) async {
    final track = widget.bridge.state.currentTrack;
    if (track == null) return;
    if (!force && _lyricsTrackKey == track.trackKey && _lyricsData != null) {
      return;
    }
    setState(() {
      _lyricsTrackKey = track.trackKey;
      _loadingLyrics = true;
    });
    final res = await widget.bridge.fetchTrackLyrics(track);
    if (!mounted || _lyricsTrackKey != track.trackKey) return;
    setState(() {
      _lyricsData = res;
      _loadingLyrics = false;
    });
  }

  void _showTrackInfoSheet(AudioTrackItem track, PlaybackState playback) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF16181F),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Информация о треке',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 16),
                _MetaLine(label: 'Название', value: track.title),
                _MetaLine(label: 'Исполнитель', value: track.artist),
                if (track.album.isNotEmpty)
                  _MetaLine(label: 'Альбом', value: track.album),
                _MetaLine(label: 'Формат', value: track.qualityLabel),
                _MetaLine(label: 'Длительность', value: track.durationLabel),
                _MetaLine(
                  label: 'Зачёт для 100 прослушиваний',
                  value: playback.disqualifiedBySkip
                      ? 'Была перемотка вперёд (текущая попытка не пойдёт в зачёт)'
                      : 'Активно — прослушайте ≥95% без перемотки вперёд',
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showModeSheet(PlaybackState playback) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF16181F),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return AnimatedBuilder(
          animation: widget.bridge,
          builder: (_, __) {
            final pb = widget.bridge.state.playback;
            final repeatLabel = switch (pb.repeatMode) {
              1 => 'Повтор текущего трека',
              2 => 'Повтор очереди',
              _ => 'Повтор выключен',
            };
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ListTile(
                      leading: Icon(
                        Icons.shuffle_rounded,
                        color: pb.shuffleEnabled
                            ? Colors.white
                            : Colors.white54,
                      ),
                      title: const Text(
                        'Перемешивание очереди',
                        style: TextStyle(color: Colors.white),
                      ),
                      trailing: Switch(
                        value: pb.shuffleEnabled,
                        onChanged: (_) => widget.bridge.toggleShuffle(),
                      ),
                      onTap: widget.bridge.toggleShuffle,
                    ),
                    ListTile(
                      leading: Icon(
                        pb.repeatMode == 1
                            ? Icons.repeat_one_rounded
                            : Icons.repeat_rounded,
                        color:
                            pb.repeatMode != 0 ? Colors.white : Colors.white54,
                      ),
                      title: const Text(
                        'Режим повтора',
                        style: TextStyle(color: Colors.white),
                      ),
                      subtitle: Text(
                        repeatLabel,
                        style: const TextStyle(color: Colors.white60),
                      ),
                      onTap: widget.bridge.cycleRepeatMode,
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showQueueSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF14161D),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.62,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          expand: false,
          builder: (_, scrollController) {
            return AnimatedBuilder(
              animation: widget.bridge,
              builder: (_, __) {
                final st = widget.bridge.state;
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 12, 10),
                      child: Row(
                        children: [
                          const Text(
                            'Очередь воспроизведения',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${st.tracks.length}',
                            style: const TextStyle(color: Colors.white60),
                          ),
                          const Spacer(),
                          IconButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            tooltip: 'Закрыть очередь',
                            icon: const Icon(
                              Icons.close_rounded,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        controller: scrollController,
                        itemCount: st.tracks.length,
                        itemBuilder: (_, index) {
                          final item = st.tracks[index];
                          final active =
                              item.trackKey == st.currentTrack?.trackKey;
                          return ListTile(
                            leading: ArtworkBox(
                              bridge: widget.bridge,
                              trackKey: item.trackKey,
                              albumArtUri: item.albumArtUri,
                              size: 44,
                              borderRadius: 10,
                              isActive: active,
                            ),
                            title: Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: active ? Colors.white : Colors.white70,
                                fontWeight:
                                    active ? FontWeight.w700 : FontWeight.w500,
                              ),
                            ),
                            subtitle: Text(
                              item.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white54),
                            ),
                            trailing: Text(
                              item.durationLabel,
                              style: const TextStyle(color: Colors.white54),
                            ),
                            onTap: () {
                              widget.bridge.playTrack(item.trackKey);
                            },
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    final availableHeight =
        math.max(360.0, screen.height - padding.top - padding.bottom);
    final maxArtForControls = (availableHeight - 348.0).clamp(180.0, 420.0);
    final heroArtHeight = math.min(
      (screen.height * 0.44).clamp(200.0, 420.0),
      maxArtForControls,
    );

    final startBarRect = widget.initialBarRect ??
        Rect.fromLTWH(14, screen.height - 140, screen.width - 28, 66);
    final startArtRect = widget.initialArtRect ??
        Rect.fromLTWH(startBarRect.left + 10, startBarRect.top + 10, 46, 46);

    final fullContainerRect = Rect.fromLTWH(0, 0, screen.width, screen.height);
    final fullArtRect = Rect.fromLTWH(0, 0, screen.width, heroArtHeight);

    return AnimatedBuilder(
      animation: Listenable.merge([widget.routeAnimation, widget.bridge, _pulseCtrl]),
      builder: (context, _) {
        final state = widget.bridge.state;
        final track = state.currentTrack;
        if (track == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            }
          });
          return const SizedBox.shrink();
        }

        final t = Curves.easeOutCubic.transform(widget.routeAnimation.value).clamp(0.0, 1.0);

        final currentContainer = Rect.lerp(startBarRect, fullContainerRect, t)!;
        final currentArt = Rect.lerp(startArtRect, fullArtRect, t)!;
        final containerRadius = lerpDouble(22.0, 0.0, t)!;
        final artRadius = lerpDouble(10.0, 0.0, t)!;
        final controlsOpacity = ((t - 0.34) / 0.66).clamp(0.0, 1.0);

        final topBg = Color(_palette.dominantArgb);
        final bottomBg = Color(_palette.deepBottomArgb);
        final accentColor = Color(_palette.accentArgb);
        final playback = state.playback;
        final isFav = state.favoriteTrackKeys.contains(track.trackKey);
        final totalMs =
            (playback.durationMs > 0 ? playback.durationMs : track.durationMs)
                .clamp(1, 1 << 30);
        final currentMs = (_dragSeekMs ?? playback.positionMs.toDouble())
            .clamp(0.0, totalMs.toDouble());
        final currentVolume = (_dragVolume ?? state.volume).clamp(0.0, 1.0);

        final artBytes = widget.bridge.getCachedArt(
          track.trackKey,
          track.albumArtUri,
        );

        final artPulseScale = playback.isPlaying && !_showLyrics
            ? (1.0 + 0.022 * Curves.easeInOutSine.transform(_pulseCtrl.value) * t)
            : 1.0;

        return Stack(
          children: [
            // Soft modal backdrop
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: 0.56 * t),
                ),
              ),
            ),

            // Morphing player shell (no vertical swipe dismiss — closes ONLY via button or system Back)
            Positioned.fromRect(
              rect: currentContainer,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(containerRadius),
                child: Material(
                  color: Colors.transparent,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color.lerp(const Color(0xFF1A1C24), topBg, t)!,
                          Color.lerp(const Color(0xFF121319), bottomBg, t)!,
                        ],
                      ),
                    ),
                    child: Stack(
                      children: [
                        // Bottom controls area
                        Opacity(
                          opacity: controlsOpacity,
                          child: IgnorePointer(
                            ignoring: controlsOpacity < 0.45,
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                24,
                                heroArtHeight + 4,
                                24,
                                padding.bottom + 12,
                              ),
                              child: LayoutBuilder(
                                builder: (context, controlsBox) {
                                  return SingleChildScrollView(
                                    physics: const ClampingScrollPhysics(),
                                    child: ConstrainedBox(
                                      constraints: BoxConstraints(
                                        minHeight: controlsBox.maxHeight,
                                      ),
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                  GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () =>
                                        _showTrackInfoSheet(track, playback),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 4,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Flexible(
                                            child: Text(
                                              track.album.isNotEmpty
                                                  ? track.album
                                                  : 'Локальная медиатека',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: Colors.white
                                                    .withValues(alpha: 0.92),
                                                fontSize: 15,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          Icon(
                                            Icons.chevron_right_rounded,
                                            size: 18,
                                            color: Colors.white
                                                .withValues(alpha: 0.65),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),

                                  // Title + Artist + Favorite + More
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      Expanded(
                                        child: GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onHorizontalDragUpdate: (d) {
                                            setState(() {
                                              _swipeDx =
                                                  (_swipeDx + d.delta.dx)
                                                      .clamp(-120.0, 120.0);
                                            });
                                          },
                                          onHorizontalDragEnd: (d) {
                                            final vx = d.primaryVelocity ?? 0.0;
                                            final dx = _swipeDx;
                                            setState(() => _swipeDx = 0.0);
                                            if (dx < -55 || vx < -420) {
                                              widget.bridge.skipNext();
                                            } else if (dx > 55 || vx > 420) {
                                              widget.bridge.skipPrevious(
                                                forceTrack: true,
                                              );
                                            }
                                          },
                                          child: Transform.translate(
                                            offset: Offset(_swipeDx * 0.35, 0),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  track.title,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontFamily:
                                                        'PlusJakartaSans',
                                                    color: Colors.white,
                                                    fontSize: 22,
                                                    fontWeight: FontWeight.w700,
                                                    letterSpacing: -0.3,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  track.artist,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontFamily: 'Inter',
                                                    color: Colors.white
                                                        .withValues(alpha: 0.72),
                                                    fontSize: 18,
                                                    fontWeight: FontWeight.w400,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      _PlayerCirclePill(
                                        tooltip: isFav
                                            ? 'Убрать из избранного'
                                            : 'В избранное',
                                        onTap: () => widget.bridge
                                            .toggleFavorite(track.trackKey),
                                        child: AnimatedSwitcher(
                                          duration: const Duration(
                                            milliseconds: 220,
                                          ),
                                          transitionBuilder: (child, anim) =>
                                              ScaleTransition(
                                            scale: anim,
                                            child: child,
                                          ),
                                          child: Icon(
                                            isFav
                                                ? Icons.star_rounded
                                                : Icons.star_border_rounded,
                                            key: ValueKey<bool>(isFav),
                                            size: 20,
                                            color: isFav
                                                ? Colors.white
                                                : Colors.white
                                                    .withValues(alpha: 0.86),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      _PlayerCirclePill(
                                        tooltip: 'Действия с треком',
                                        onTap: () => _showTrackInfoSheet(
                                          track,
                                          playback,
                                        ),
                                        child: Icon(
                                          Icons.more_horiz_rounded,
                                          size: 20,
                                          color: Colors.white
                                              .withValues(alpha: 0.86),
                                        ),
                                      ),
                                    ],
                                  ),

                                  const SizedBox(height: 8),

                                  // Scrubber
                                  SliderTheme(
                                    data: SliderTheme.of(context).copyWith(
                                      trackHeight: 4.5,
                                      thumbShape: const RoundSliderThumbShape(
                                        enabledThumbRadius: 5.5,
                                      ),
                                      overlayShape:
                                          const RoundSliderOverlayShape(
                                        overlayRadius: 16,
                                      ),
                                      activeTrackColor:
                                          Colors.white.withValues(alpha: 0.92),
                                      inactiveTrackColor:
                                          Colors.white.withValues(alpha: 0.22),
                                      thumbColor: Colors.white,
                                    ),
                                    child: Slider(
                                      value: currentMs,
                                      min: 0,
                                      max: totalMs.toDouble(),
                                      onChanged: (v) =>
                                          setState(() => _dragSeekMs = v),
                                      onChangeEnd: (v) {
                                        setState(() => _dragSeekMs = null);
                                        widget.bridge.seekTo(v.round());
                                      },
                                    ),
                                  ),

                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                    ),
                                    child: Row(
                                      children: [
                                        Text(
                                          formatDurationMs(currentMs.round()),
                                          style: TextStyle(
                                            color: Colors.white
                                                .withValues(alpha: 0.65),
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                        Expanded(
                                          child: Center(
                                            child: Text(
                                              track.qualityLabel,
                                              style: TextStyle(
                                                color: Colors.white
                                                    .withValues(alpha: 0.68),
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ),
                                        Text(
                                          formatRemainingMs(
                                            currentMs.round(),
                                            totalMs,
                                          ),
                                          style: TextStyle(
                                            color: Colors.white
                                                .withValues(alpha: 0.65),
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),

                                  const SizedBox(height: 8),

                                  // Transport Controls
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceEvenly,
                                    children: [
                                      AziSkipTransportButton(
                                        isNext: false,
                                        color: Colors.white,
                                        size: 42,
                                        tooltip: 'Предыдущий трек',
                                        onTap: () => widget.bridge.skipPrevious(
                                          forceTrack: false,
                                        ),
                                      ),
                                      AziSpringTap(
                                        pressedScale: 0.90,
                                        onTap: widget.bridge.togglePlayPause,
                                        child: GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onTap: widget.bridge.togglePlayPause,
                                          child: SizedBox(
                                            width: 72,
                                            height: 64,
                                            child: Center(
                                              child: AziPlayPauseVectorIcon(
                                                isPlaying: playback.isPlaying,
                                                color: Colors.white,
                                                size: 46,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      AziSkipTransportButton(
                                        isNext: true,
                                        color: Colors.white,
                                        size: 42,
                                        tooltip: 'Следующий трек',
                                        onTap: widget.bridge.skipNext,
                                      ),
                                    ],
                                  ),

                                  const SizedBox(height: 8),

                                  // Volume row
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.volume_down_rounded,
                                        size: 18,
                                        color:
                                            Colors.white.withValues(alpha: 0.65),
                                      ),
                                      Expanded(
                                        child: SliderTheme(
                                          data: SliderTheme.of(context).copyWith(
                                            trackHeight: 4.5,
                                            thumbShape:
                                                const RoundSliderThumbShape(
                                              enabledThumbRadius: 6,
                                            ),
                                            overlayShape:
                                                const RoundSliderOverlayShape(
                                              overlayRadius: 14,
                                            ),
                                            activeTrackColor: Colors.white
                                                .withValues(alpha: 0.92),
                                            inactiveTrackColor: Colors.white
                                                .withValues(alpha: 0.22),
                                            thumbColor: Colors.white,
                                          ),
                                          child: Slider(
                                            value: currentVolume,
                                            min: 0.0,
                                            max: 1.0,
                                            onChanged: (v) {
                                              setState(() => _dragVolume = v);
                                              widget.bridge.setVolume(v);
                                            },
                                            onChangeEnd: (_) {
                                              setState(
                                                () => _dragVolume = null,
                                              );
                                            },
                                          ),
                                        ),
                                      ),
                                      Icon(
                                        Icons.volume_up_rounded,
                                        size: 18,
                                        color:
                                            Colors.white.withValues(alpha: 0.65),
                                      ),
                                    ],
                                  ),

                                  const SizedBox(height: 6),

                                  // Bottom action bar: SyncLRC Lyrics, Mode, Queue
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceAround,
                                    children: [
                                      IconButton(
                                        onPressed: _toggleLyrics,
                                        tooltip: _showLyrics
                                            ? 'Скрыть текст песни'
                                            : 'Текст песни (SyncLRC)',
                                        icon: AziLyricsVectorIcon(
                                          size: 24,
                                          color: _showLyrics
                                              ? accentColor
                                              : Colors.white
                                                  .withValues(alpha: 0.85),
                                          filled: _showLyrics,
                                        ),
                                      ),
                                      IconButton(
                                        onPressed: () =>
                                            _showModeSheet(playback),
                                        tooltip: 'Режим воспроизведения',
                                        icon: Icon(
                                          Icons.tune_rounded,
                                          size: 22,
                                          color: (playback.shuffleEnabled ||
                                                  playback.repeatMode != 0)
                                              ? Colors.white
                                              : Colors.white
                                                  .withValues(alpha: 0.72),
                                        ),
                                      ),
                                      IconButton(
                                        onPressed: _showQueueSheet,
                                        tooltip: 'Очередь',
                                        icon: Icon(
                                          Icons.format_list_bulleted_rounded,
                                          size: 24,
                                          color: Colors.white
                                              .withValues(alpha: 0.72),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
                  ),
                ),
              ),
            ),

            // Shared-Element Flying Album Artwork + Smooth Crossfade into SyncLRC Word Lyrics
            Positioned.fromRect(
              rect: currentArt,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(artRadius),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Artwork layer (breathes subtly while playing)
                    Transform.scale(
                      scale: artPulseScale,
                      child: _FullBleedArtworkImage(
                        bridge: widget.bridge,
                        track: track,
                        cachedBytes: artBytes,
                        topBg: topBg,
                      ),
                    ),

                    // Subtle top scrim for guaranteed legibility of Collapse & Lyrics buttons
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      height: padding.top + 64,
                      child: Opacity(
                        opacity: t,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.54),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Bottom dissolve gradient
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: currentArt.height * 0.34,
                      child: IgnorePointer(
                        child: Opacity(
                          opacity: t,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  topBg.withValues(alpha: 0.0),
                                  topBg.withValues(alpha: 0.86),
                                  topBg,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                    // SyncLRC Word-by-Word Lyrics Panel overlay
                    Positioned.fill(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 280),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        child: _showLyrics && controlsOpacity > 0.5
                            ? _SyncLrcOverlay(
                                key: ValueKey<String>(
                                  'lyrics_${track.trackKey}',
                                ),
                                topInset: padding.top + 64,
                                topBg: topBg,
                                accentColor: accentColor,
                                loading: _loadingLyrics,
                                lyrics: _lyricsData,
                                positionMs: playback.positionMs,
                                onSeekMs: widget.bridge.seekTo,
                                onRetry: () =>
                                    _loadLyricsForCurrentTrack(force: true),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Top Explicit Controls (Collapse Button + Live Equalizer + SyncLRC Button)
            Positioned(
              top: padding.top + 6,
              left: 12,
              right: 12,
              child: Opacity(
                opacity: controlsOpacity,
                child: IgnorePointer(
                  ignoring: controlsOpacity < 0.5,
                  child: Row(
                    children: [
                      _HeaderActionButton(
                        tooltip: 'Свернуть плеер',
                        onTap: () {
                          if (Navigator.of(context).canPop()) {
                            Navigator.of(context).pop();
                          }
                        },
                        child: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: Colors.white,
                          size: 28,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.34),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.14),
                                width: 0.8,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AziEqualizerWave(
                                  isPlaying: playback.isPlaying,
                                  color: accentColor,
                                  height: 14,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  _showLyrics ? 'SyncLRC' : 'Воспроизведение',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _HeaderActionButton(
                        tooltip:
                            _showLyrics ? 'Показать обложку' : 'Текст SyncLRC',
                        highlighted: _showLyrics,
                        onTap: _toggleLyrics,
                        child: AziLyricsVectorIcon(
                          size: 22,
                          color: _showLyrics ? accentColor : Colors.white,
                          filled: _showLyrics,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SyncLrcOverlay extends StatefulWidget {
  const _SyncLrcOverlay({
    super.key,
    required this.topInset,
    required this.topBg,
    required this.accentColor,
    required this.loading,
    required this.lyrics,
    required this.positionMs,
    required this.onSeekMs,
    required this.onRetry,
  });

  final double topInset;
  final Color topBg;
  final Color accentColor;
  final bool loading;
  final SyncLrcLyrics? lyrics;
  final int positionMs;
  final Future<void> Function(int ms) onSeekMs;
  final VoidCallback onRetry;

  @override
  State<_SyncLrcOverlay> createState() => _SyncLrcOverlayState();
}

class _SyncLrcOverlayState extends State<_SyncLrcOverlay> {
  final ScrollController _scrollCtrl = ScrollController();
  final Map<int, GlobalKey> _lineKeys = <int, GlobalKey>{};
  int _lastActiveLine = -1;
  DateTime? _manualScrollUntil;

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  int _findActiveLineIndex(List<LyricLine> lines, int posMs) {
    if (lines.isEmpty) return -1;
    int active = -1;
    for (int i = 0; i < lines.length; i++) {
      if (posMs >= lines[i].startMs) {
        active = i;
      } else {
        break;
      }
    }
    return active;
  }

  void _maybeAutoScroll(int activeIndex) {
    if (activeIndex < 0 || activeIndex == _lastActiveLine) return;
    _lastActiveLine = activeIndex;
    final pausedUntil = _manualScrollUntil;
    if (pausedUntil != null && DateTime.now().isBefore(pausedUntil)) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _lineKeys[activeIndex]?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.36,
          duration: const Duration(milliseconds: 360),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final lyr = widget.lyrics;
    final lines = lyr?.lines ?? const <LyricLine>[];
    final activeIdx = _findActiveLineIndex(lines, widget.positionMs);
    if (!widget.loading && lines.isNotEmpty) {
      _maybeAutoScroll(activeIdx);
    }

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            widget.topBg.withValues(alpha: 0.86),
            widget.topBg.withValues(alpha: 0.94),
            widget.topBg,
          ],
        ),
      ),
      padding: EdgeInsets.fromLTRB(20, widget.topInset, 20, 12),
      child: widget.loading
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2.5,
                  ),
                  SizedBox(height: 12),
                  Text(
                    'Поиск SyncLRC текста...',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            )
          : (lyr == null || !lyr.ok || lines.isEmpty)
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.lyrics_outlined,
                        size: 40,
                        color: Colors.white54,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        lyr?.error ?? 'Текст песни не найден в SyncLRC.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: widget.onRetry,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.35),
                          ),
                        ),
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('Повторить поиск'),
                      ),
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            lyr.mode == 'karaoke'
                                ? 'Пословная синхронизация SyncLRC'
                                : (lyr.mode == 'synced'
                                    ? 'Синхронный текст SyncLRC'
                                    : 'Текст SyncLRC'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: NotificationListener<UserScrollNotification>(
                        onNotification: (n) {
                          _manualScrollUntil =
                              DateTime.now().add(const Duration(seconds: 4));
                          return false;
                        },
                        child: ListView.builder(
                          controller: _scrollCtrl,
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.only(top: 8, bottom: 28),
                          itemCount: lines.length,
                          itemBuilder: (context, idx) {
                            final line = lines[idx];
                            final key = _lineKeys.putIfAbsent(
                              idx,
                              () => GlobalKey(),
                            );
                            final isActive = idx == activeIdx;
                            final isPast = activeIdx >= 0 && idx < activeIdx;

                            return GestureDetector(
                              key: key,
                              behavior: HitTestBehavior.opaque,
                              onTap: () => widget.onSeekMs(line.startMs),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 220),
                                curve: Curves.easeOutCubic,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 9,
                                  horizontal: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: isActive
                                      ? Colors.white.withValues(alpha: 0.08)
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: line.words.isNotEmpty
                                    ? Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        children: line.words.map((word) {
                                          return _WordLyricToken(
                                            word: word,
                                            positionMs: widget.positionMs,
                                            lineActive: isActive,
                                            linePast: isPast,
                                            accentColor: widget.accentColor,
                                          );
                                        }).toList(growable: false),
                                      )
                                    : Text(
                                        line.text,
                                        style: TextStyle(
                                          fontFamily: 'PlusJakartaSans',
                                          fontSize: isActive ? 22 : 18,
                                          height: 1.32,
                                          fontWeight: isActive
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          color: isActive
                                              ? Colors.white
                                              : (isPast
                                                  ? Colors.white
                                                      .withValues(alpha: 0.45)
                                                  : Colors.white
                                                      .withValues(alpha: 0.32)),
                                        ),
                                      ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}

/// Whole-word animated SyncLRC lyric token (smooth scale + vertical lift + highlight glow).
/// Animates strictly per whole word, never letter-by-letter.
class _WordLyricToken extends StatelessWidget {
  const _WordLyricToken({
    required this.word,
    required this.positionMs,
    required this.lineActive,
    required this.linePast,
    required this.accentColor,
  });

  final LyricWord word;
  final int positionMs;
  final bool lineActive;
  final bool linePast;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final dur = math.max(120, word.endMs - word.startMs);
    final rawProgress = (positionMs - word.startMs) / dur;
    final progress = rawProgress.clamp(0.0, 1.0);
    final isCurrentWord =
        lineActive && positionMs >= word.startMs && positionMs <= word.endMs;
    final isSungWord = linePast || (lineActive && positionMs > word.endMs);

    final Color textColor;
    if (isCurrentWord) {
      textColor = Color.lerp(
        Colors.white.withValues(alpha: 0.85),
        Colors.white,
        progress,
      )!;
    } else if (isSungWord) {
      textColor = lineActive
          ? Colors.white.withValues(alpha: 0.94)
          : Colors.white.withValues(alpha: 0.46);
    } else {
      textColor = lineActive
          ? Colors.white.withValues(alpha: 0.42)
          : Colors.white.withValues(alpha: 0.30);
    }

    final liftY = isCurrentWord ? (-2.2 * math.sin(progress * math.pi)) : 0.0;
    final scale = isCurrentWord ? (1.0 + 0.065 * progress) : 1.0;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 90),
      curve: Curves.easeOutCubic,
      transform: Matrix4.diagonal3Values(scale, scale, 1.0)
        ..setTranslationRaw(0.0, liftY, 0.0),
      transformAlignment: Alignment.center,
      padding: EdgeInsets.symmetric(
        horizontal: isCurrentWord ? 4 : 0,
        vertical: 1,
      ),
      decoration: isCurrentWord
          ? BoxDecoration(
              color: accentColor.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(8),
            )
          : null,
      child: Text(
        word.text,
        style: TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: lineActive ? 21 : 17.5,
          height: 1.32,
          fontWeight: (isCurrentWord || isSungWord && lineActive)
              ? FontWeight.w700
              : FontWeight.w600,
          color: textColor,
          shadows: isCurrentWord
              ? [
                  Shadow(
                    color: accentColor.withValues(alpha: 0.55),
                    blurRadius: 10,
                  ),
                ]
              : null,
        ),
      ),
    );
  }
}

class _HeaderActionButton extends StatelessWidget {
  const _HeaderActionButton({
    required this.onTap,
    required this.child,
    required this.tooltip,
    this.highlighted = false,
  });

  final VoidCallback onTap;
  final Widget child;
  final String tooltip;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: Material(
          color: highlighted
              ? Colors.white.withValues(alpha: 0.26)
              : Colors.black.withValues(alpha: 0.36),
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: 48,
              height: 48,
              child: Center(child: child),
            ),
          ),
        ),
      ),
    );
  }
}

class _FullBleedArtworkImage extends StatefulWidget {
  const _FullBleedArtworkImage({
    required this.bridge,
    required this.track,
    required this.cachedBytes,
    required this.topBg,
  });

  final AziBridgeController bridge;
  final AudioTrackItem track;
  final Uint8List? cachedBytes;
  final Color topBg;

  @override
  State<_FullBleedArtworkImage> createState() => _FullBleedArtworkImageState();
}

class _FullBleedArtworkImageState extends State<_FullBleedArtworkImage> {
  Uint8List? _bytes;
  String? _key;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant _FullBleedArtworkImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.track.trackKey != widget.track.trackKey) {
      _resolve();
    } else if (_bytes == null && widget.cachedBytes != null) {
      _bytes = widget.cachedBytes;
    }
  }

  void _resolve() {
    final k = widget.track.trackKey;
    _key = k;
    _bytes = widget.cachedBytes ??
        widget.bridge.getCachedArt(k, widget.track.albumArtUri);
    if (_bytes == null) {
      widget.bridge.loadAlbumArt(k, widget.track.albumArtUri).then((data) {
        if (!mounted || _key != k || data == null || data.isEmpty) return;
        setState(() => _bytes = data);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 280),
      child: bytes != null
          ? Image.memory(
              bytes,
              key: ValueKey<String>(widget.track.trackKey),
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              gaplessPlayback: true,
            )
          : DecoratedBox(
              key: const ValueKey<String>('no_art'),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    widget.topBg.withValues(alpha: 0.7),
                    widget.topBg,
                  ],
                ),
              ),
              child: const Center(
                child: Icon(
                  Icons.music_note_rounded,
                  size: 72,
                  color: Colors.white54,
                ),
              ),
            ),
    );
  }
}

class _PlayerCirclePill extends StatelessWidget {
  const _PlayerCirclePill({
    required this.onTap,
    required this.child,
    required this.tooltip,
  });

  final VoidCallback onTap;
  final Widget child;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _MetaLine extends StatelessWidget {
  const _MetaLine({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(color: Colors.white, fontSize: 15),
          ),
        ],
      ),
    );
  }
}
