import 'dart:typed_data';
import 'dart:ui' show lerpDouble;
import 'package:material_ui/material_ui.dart';
import '../bridge/azi_bridge.dart';
import '../widgets/azi_logo.dart';
import '../widgets/azi_svg_icons.dart';

/// Launches the seamless Shared-Element / Hero expansion from the exact bounds of
/// the mini-player container and its thumbnail artwork into the fullscreen player.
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
      transitionDuration: const Duration(milliseconds: 420),
      reverseTransitionDuration: const Duration(milliseconds: 340),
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

class _HeroExpandingPlayerHostState extends State<_HeroExpandingPlayerHost> {
  double? _dragSeekMs;
  double? _dragVolume;
  double _dismissDy = 0.0;
  double _swipeDx = 0.0;
  String? _paletteKey;
  ArtworkColorPalette _palette = ArtworkColorPalette.fallback;

  @override
  void initState() {
    super.initState();
    _loadPaletteIfNeeded();
    widget.bridge.addListener(_onBridgeChanged);
  }

  @override
  void dispose() {
    widget.bridge.removeListener(_onBridgeChanged);
    super.dispose();
  }

  void _onBridgeChanged() {
    _loadPaletteIfNeeded();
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
                    const SizedBox(height: 10),
                    Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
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
                          const Spacer(),
                          Text(
                            '${st.tracks.length}',
                            style: const TextStyle(color: Colors.white60),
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
    final heroArtHeight = (screen.height * 0.49).clamp(290.0, 440.0);

    final startBarRect = widget.initialBarRect ??
        Rect.fromLTWH(14, screen.height - 140, screen.width - 28, 66);
    final startArtRect = widget.initialArtRect ??
        Rect.fromLTWH(startBarRect.left + 10, startBarRect.top + 10, 46, 46);

    final fullContainerRect = Rect.fromLTWH(0, 0, screen.width, screen.height);
    final fullArtRect = Rect.fromLTWH(0, 0, screen.width, heroArtHeight);

    return AnimatedBuilder(
      animation: Listenable.merge([widget.routeAnimation, widget.bridge]),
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

        final rawT = Curves.easeOutCubic.transform(widget.routeAnimation.value);
        final dragFraction = (_dismissDy / (screen.height * 0.65)).clamp(0.0, 1.0);
        final t = (rawT * (1.0 - dragFraction)).clamp(0.0, 1.0);

        final currentContainer = Rect.lerp(startBarRect, fullContainerRect, t)!;
        final currentArt = Rect.lerp(startArtRect, fullArtRect, t)!;
        final containerRadius = lerpDouble(22.0, 0.0, t)!;
        final artRadius = lerpDouble(10.0, 0.0, t)!;
        final controlsOpacity = ((t - 0.34) / 0.66).clamp(0.0, 1.0);

        final topBg = Color(_palette.dominantArgb);
        final bottomBg = Color(_palette.deepBottomArgb);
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

        return Stack(
          children: [
            // Soft modal backdrop
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: 0.48 * t),
                ),
              ),
            ),

            // Morphing player shell from Mini-Player rect -> Fullscreen canvas
            Positioned.fromRect(
              rect: currentContainer,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onVerticalDragUpdate: (details) {
                  if (details.delta.dy > 0 || _dismissDy > 0) {
                    setState(() {
                      _dismissDy = (_dismissDy + details.delta.dy).clamp(0.0, 420.0);
                    });
                  }
                },
                onVerticalDragEnd: (details) {
                  final vy = details.primaryVelocity ?? 0.0;
                  if (_dismissDy > 110 || vy > 620) {
                    Navigator.of(context).pop();
                  } else {
                    setState(() => _dismissDy = 0.0);
                  }
                },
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
                            Color.lerp(
                              const Color(0xFF1A1C24),
                              topBg,
                              t,
                            )!,
                            Color.lerp(
                              const Color(0xFF121319),
                              bottomBg,
                              t,
                            )!,
                          ],
                        ),
                      ),
                      child: Stack(
                        children: [
                          // Screen controls aligned cleanly below the hero artwork
                          Opacity(
                            opacity: controlsOpacity,
                            child: IgnorePointer(
                              ignoring: controlsOpacity < 0.45,
                              child: Padding(
                                padding: EdgeInsets.fromLTRB(
                                  24,
                                  heroArtHeight - 8,
                                  24,
                                  padding.bottom + 14,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // Context / Album line with trailing chevron '>'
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

                                    // Title + Artist paired with translucent ★ and ••• pills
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
                                              final vx =
                                                  d.primaryVelocity ?? 0.0;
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
                                                      fontWeight:
                                                          FontWeight.w700,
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
                                                          .withValues(
                                                              alpha: 0.72),
                                                      fontSize: 18,
                                                      fontWeight:
                                                          FontWeight.w400,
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

                                    const Spacer(),

                                    // Slim continuous track scrubber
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
                                        activeTrackColor: Colors.white
                                            .withValues(alpha: 0.92),
                                        inactiveTrackColor: Colors.white
                                            .withValues(alpha: 0.22),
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

                                    // Elapsed — Codec/Quality — Remaining row
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                      ),
                                      child: Row(
                                        children: [
                                          Text(
                                            formatDurationMs(
                                              currentMs.round(),
                                            ),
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

                                    const Spacer(),

                                    // Clean vector SVG transport controls (<<  ▶/❚❚  >>)
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceEvenly,
                                      children: [
                                        AziSkipTransportButton(
                                          isNext: false,
                                          color: Colors.white,
                                          size: 42,
                                          tooltip: 'Предыдущий трек',
                                          onTap: () =>
                                              widget.bridge.skipPrevious(
                                            forceTrack: false,
                                          ),
                                        ),
                                        AziSpringTap(
                                          pressedScale: 0.90,
                                          onTap: widget.bridge.togglePlayPause,
                                          child: GestureDetector(
                                            behavior: HitTestBehavior.opaque,
                                            onTap:
                                                widget.bridge.togglePlayPause,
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

                                    const Spacer(),

                                    // Hardware Volume Slider row
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.volume_down_rounded,
                                          size: 18,
                                          color: Colors.white
                                              .withValues(alpha: 0.65),
                                        ),
                                        Expanded(
                                          child: SliderTheme(
                                            data: SliderTheme.of(context)
                                                .copyWith(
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
                                              onChangeEnd: (v) {
                                                setState(
                                                    () => _dragVolume = null);
                                              },
                                            ),
                                          ),
                                        ),
                                        Icon(
                                          Icons.volume_up_rounded,
                                          size: 18,
                                          color: Colors.white
                                              .withValues(alpha: 0.65),
                                        ),
                                      ],
                                    ),

                                    const SizedBox(height: 6),

                                    // Bottom 3 utility icons matching screenshot composition
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceAround,
                                      children: [
                                        IconButton(
                                          onPressed: () => _showTrackInfoSheet(
                                            track,
                                            playback,
                                          ),
                                          tooltip: 'Сведения о треке',
                                          icon: Icon(
                                            Icons.chat_bubble_outline_rounded,
                                            size: 22,
                                            color: Colors.white
                                                .withValues(alpha: 0.72),
                                          ),
                                        ),
                                        IconButton(
                                          onPressed: () =>
                                              _showModeSheet(playback),
                                          tooltip: 'Режим воспроизведения',
                                          icon: Icon(
                                            Icons.cast_rounded,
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
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Shared-Element Flying Album Artwork (interpolates Mini -> Top Full-Bleed Fade)
            Positioned.fromRect(
              rect: currentArt,
              child: IgnorePointer(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(artRadius),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _FullBleedArtworkImage(
                        bridge: widget.bridge,
                        track: track,
                        cachedBytes: artBytes,
                        topBg: topBg,
                      ),
                      // Smooth gradient dissolve along bottom edge when expanded
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: currentArt.height * 0.34,
                        child: Opacity(
                          opacity: t,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  topBg.withValues(alpha: 0.0),
                                  topBg.withValues(alpha: 0.85),
                                  topBg,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Subtle centered top drag handle matching screenshot
            Positioned(
              top: padding.top + 8,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Opacity(
                  opacity: controlsOpacity,
                  child: Center(
                    child: Container(
                      width: 38,
                      height: 4.5,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.36),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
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
      duration: const Duration(milliseconds: 260),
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
