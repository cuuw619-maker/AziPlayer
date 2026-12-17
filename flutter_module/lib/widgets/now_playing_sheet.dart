import 'package:material_ui/material_ui.dart';
import '../bridge/azi_bridge.dart';
import '../widgets/azi_logo.dart';

class NowPlayingSheet extends StatefulWidget {
  const NowPlayingSheet({
    super.key,
    required this.bridge,
  });

  final AziBridgeController bridge;

  @override
  State<NowPlayingSheet> createState() => _NowPlayingSheetState();
}

class _NowPlayingSheetState extends State<NowPlayingSheet> {
  double? _dragValueMs;
  double _dismissOffset = 0.0;
  double _swipeDx = 0.0;
  int _slideDir = 1; // 1 = forward (next), -1 = backward (previous)

  void _triggerNext() {
    setState(() => _slideDir = 1);
    widget.bridge.skipNext();
  }

  void _triggerPrevious({bool forceTrack = false}) {
    setState(() => _slideDir = -1);
    widget.bridge.skipPrevious(forceTrack: forceTrack);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.bridge,
      builder: (context, _) {
        final state = widget.bridge.state;
        final track = state.currentTrack;
        final playback = state.playback;

        if (track == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            }
          });
          return const SizedBox.shrink();
        }

        final scheme = Theme.of(context).colorScheme;
        final textTheme = Theme.of(context).textTheme;
        final isFav = state.favoriteTrackKeys.contains(track.trackKey);

        final totalMs =
            (playback.durationMs > 0 ? playback.durationMs : track.durationMs)
                .clamp(1, 1 << 30);
        final currentMs = (_dragValueMs ?? playback.positionMs.toDouble())
            .clamp(0.0, totalMs.toDouble());

        final repeatIcon = playback.repeatMode == 1
            ? Icons.repeat_one_rounded
            : Icons.repeat_rounded;
        final repeatActive = playback.repeatMode != 0;

        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onVerticalDragUpdate: (details) {
            if (details.delta.dy > 0 || _dismissOffset > 0) {
              setState(() {
                _dismissOffset = (_dismissOffset + details.delta.dy)
                    .clamp(0.0, 320.0);
              });
            }
          },
          onVerticalDragEnd: (details) {
            final velocity = details.primaryVelocity ?? 0.0;
            if (_dismissOffset > 110 || velocity > 650) {
              Navigator.of(context).pop();
            } else if (_dismissOffset != 0) {
              setState(() => _dismissOffset = 0.0);
            }
          },
          child: AnimatedContainer(
            duration: _dismissOffset == 0
                ? const Duration(milliseconds: 220)
                : Duration.zero,
            curve: Curves.easeOutCubic,
            transform: Matrix4.translationValues(0, _dismissOffset, 0),
            child: Material(
              color: scheme.surfaceContainerLowest,
              child: SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                      child: Column(
                        children: [
                          // Drag handle + close + favorite button
                          Row(
                            children: [
                              AziSpringTap(
                                onTap: () => Navigator.of(context).pop(),
                                child: IconButton(
                                  onPressed: () => Navigator.of(context).pop(),
                                  tooltip: 'Свернуть',
                                  icon: const Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 30,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Center(
                                  child: Container(
                                    width: 38,
                                    height: 4,
                                    decoration: BoxDecoration(
                                      color: scheme.outline,
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  ),
                                ),
                              ),
                              AziSpringTap(
                                onTap: () => widget.bridge.toggleFavorite(
                                  track.trackKey,
                                ),
                                child: IconButton(
                                  onPressed: () => widget.bridge.toggleFavorite(
                                    track.trackKey,
                                  ),
                                  tooltip: isFav
                                      ? 'Убрать из избранного'
                                      : 'В избранное',
                                  icon: AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 200),
                                    transitionBuilder: (child, anim) =>
                                        ScaleTransition(
                                      scale: anim,
                                      child: child,
                                    ),
                                    child: Icon(
                                      isFav
                                          ? Icons.favorite_rounded
                                          : Icons.favorite_border_rounded,
                                      key: ValueKey<bool>(isFav),
                                      color: isFav
                                          ? scheme.primary
                                          : scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),

                          const Spacer(flex: 2),

                          // Swipeable Artwork + Track Metadata region
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onHorizontalDragUpdate: (details) {
                              setState(() {
                                _swipeDx = (_swipeDx + details.delta.dx)
                                    .clamp(-140.0, 140.0);
                              });
                            },
                            onHorizontalDragEnd: (details) {
                              final vx = details.primaryVelocity ?? 0.0;
                              final dx = _swipeDx;
                              setState(() => _swipeDx = 0.0);
                              if (dx < -60 || vx < -460) {
                                _triggerNext();
                              } else if (dx > 60 || vx > 460) {
                                _triggerPrevious(forceTrack: true);
                              }
                            },
                            child: AnimatedContainer(
                              duration: _swipeDx == 0
                                  ? const Duration(milliseconds: 240)
                                  : Duration.zero,
                              curve: Curves.easeOutCubic,
                              transform:
                                  Matrix4.translationValues(_swipeDx, 0, 0),
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 280),
                                switchInCurve: Curves.easeOutCubic,
                                switchOutCurve: Curves.easeInCubic,
                                transitionBuilder: (child, anim) {
                                  final slideTween = Tween<Offset>(
                                    begin: Offset(_slideDir * 0.22, 0),
                                    end: Offset.zero,
                                  );
                                  return FadeTransition(
                                    opacity: anim,
                                    child: SlideTransition(
                                      position: slideTween.animate(anim),
                                      child: child,
                                    ),
                                  );
                                },
                                child: Column(
                                  key: ValueKey<String>(track.trackKey),
                                  children: [
                                    LayoutBuilder(
                                      builder: (context, constraints) {
                                        final side =
                                            (constraints.maxWidth * 0.84)
                                                .clamp(210.0, 320.0);
                                        return AnimatedScale(
                                          scale: playback.isPlaying ? 1.0 : 0.93,
                                          duration:
                                              const Duration(milliseconds: 300),
                                          curve: Curves.easeOutCubic,
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(28),
                                              boxShadow: [
                                                BoxShadow(
                                                  color: Colors.black
                                                      .withValues(alpha: 0.28),
                                                  blurRadius: 30,
                                                  offset: const Offset(0, 14),
                                                ),
                                              ],
                                            ),
                                            child: ArtworkBox(
                                              bridge: widget.bridge,
                                              trackKey: track.trackKey,
                                              albumArtUri: track.albumArtUri,
                                              size: side,
                                              borderRadius: 28,
                                              isActive: playback.isPlaying,
                                              iconSize: 64,
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                    const SizedBox(height: 28),
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        track.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.headlineSmall,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        track.album.isNotEmpty
                                            ? '${track.artist} · ${track.album}'
                                            : track.artist,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.bodyLarge?.copyWith(
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),

                          const Spacer(flex: 2),

                          // Scrubber
                          Slider(
                            value: currentMs,
                            min: 0,
                            max: totalMs.toDouble(),
                            onChanged: (v) {
                              setState(() => _dragValueMs = v);
                            },
                            onChangeEnd: (v) {
                              setState(() => _dragValueMs = null);
                              widget.bridge.seekTo(v.round());
                            },
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  formatDurationMs(currentMs.round()),
                                  style: textTheme.labelMedium,
                                ),
                                Text(
                                  formatDurationMs(totalMs),
                                  style: textTheme.labelMedium,
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 16),

                          // Main transport controls with spring-expand + AnimatedIcon morph
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              AziSpringTap(
                                onTap: widget.bridge.toggleShuffle,
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  decoration: BoxDecoration(
                                    color: playback.shuffleEnabled
                                        ? scheme.primaryContainer
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: IconButton(
                                    onPressed: widget.bridge.toggleShuffle,
                                    tooltip: 'Перемешать',
                                    icon: Icon(
                                      Icons.shuffle_rounded,
                                      color: playback.shuffleEnabled
                                          ? scheme.primary
                                          : scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ),
                              AziSpringTap(
                                pressedScale: 1.16,
                                onTap: () => _triggerPrevious(forceTrack: false),
                                child: IconButton(
                                  onPressed: () =>
                                      _triggerPrevious(forceTrack: false),
                                  tooltip: 'Назад',
                                  iconSize: 34,
                                  icon: const Icon(Icons.skip_previous_rounded),
                                ),
                              ),
                              AziMorphPlayButton(
                                isPlaying: playback.isPlaying,
                                onTap: widget.bridge.togglePlayPause,
                              ),
                              AziSpringTap(
                                pressedScale: 1.16,
                                onTap: _triggerNext,
                                child: IconButton(
                                  onPressed: _triggerNext,
                                  tooltip: 'Вперёд',
                                  iconSize: 34,
                                  icon: const Icon(Icons.skip_next_rounded),
                                ),
                              ),
                              AziSpringTap(
                                onTap: widget.bridge.cycleRepeatMode,
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  decoration: BoxDecoration(
                                    color: repeatActive
                                        ? scheme.primaryContainer
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: IconButton(
                                    onPressed: widget.bridge.cycleRepeatMode,
                                    tooltip: 'Повтор',
                                    icon: Icon(
                                      repeatIcon,
                                      color: repeatActive
                                          ? scheme.primary
                                          : scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),

                          const Spacer(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
