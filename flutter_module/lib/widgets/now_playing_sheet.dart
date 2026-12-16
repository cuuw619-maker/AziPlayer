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
                      // Drag handle + close button
                      Row(
                        children: [
                          IconButton(
                            onPressed: () => Navigator.of(context).pop(),
                            tooltip: 'Свернуть',
                            icon: const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 30,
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
                          IconButton(
                            onPressed: () =>
                                widget.bridge.toggleFavorite(track.trackKey),
                            tooltip: isFav
                                ? 'Убрать из избранного'
                                : 'В избранное',
                            icon: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 180),
                              transitionBuilder: (child, anim) =>
                                  ScaleTransition(scale: anim, child: child),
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
                        ],
                      ),

                      const Spacer(flex: 2),

                      // Artwork with smooth scale on play/pause
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final side =
                              (constraints.maxWidth * 0.84).clamp(210.0, 320.0);
                          return AnimatedScale(
                            scale: playback.isPlaying ? 1.0 : 0.93,
                            duration: const Duration(milliseconds: 320),
                            curve: Curves.easeOutCubic,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(28),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.28),
                                    blurRadius: 30,
                                    offset: const Offset(0, 14),
                                  ),
                                ],
                              ),
                              child: ArtworkBox(
                                bridge: widget.bridge,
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

                      const Spacer(flex: 2),

                      // Title + Artist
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
                          track.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodyLarge?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),

                      const SizedBox(height: 18),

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

                      // Main transport controls
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          IconButton(
                            onPressed: widget.bridge.toggleShuffle,
                            tooltip: 'Перемешать',
                            icon: Icon(
                              Icons.shuffle_rounded,
                              color: playback.shuffleEnabled
                                  ? scheme.primary
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                          IconButton(
                            onPressed: widget.bridge.skipPrevious,
                            tooltip: 'Назад',
                            iconSize: 34,
                            icon: const Icon(Icons.skip_previous_rounded),
                          ),
                          Material(
                            color: scheme.primary,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                playback.isPlaying ? 24 : 36,
                              ),
                            ),
                            child: InkWell(
                              onTap: widget.bridge.togglePlayPause,
                              customBorder: const CircleBorder(),
                              child: SizedBox(
                                width: 72,
                                height: 72,
                                child: Center(
                                  child: AnimatedSwitcher(
                                    duration:
                                        const Duration(milliseconds: 180),
                                    child: Icon(
                                      playback.isPlaying
                                          ? Icons.pause_rounded
                                          : Icons.play_arrow_rounded,
                                      key: ValueKey<bool>(playback.isPlaying),
                                      size: 36,
                                      color: scheme.onPrimary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: widget.bridge.skipNext,
                            tooltip: 'Вперёд',
                            iconSize: 34,
                            icon: const Icon(Icons.skip_next_rounded),
                          ),
                          IconButton(
                            onPressed: widget.bridge.cycleRepeatMode,
                            tooltip: 'Повтор',
                            icon: Icon(
                              repeatIcon,
                              color: repeatActive
                                  ? scheme.primary
                                  : scheme.onSurfaceVariant,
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
