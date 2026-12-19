import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../bridge/azi_bridge.dart';
import '../theme/azi_studio_theme.dart';
import 'azi_studio_icons.dart';
import 'azi_studio_ui.dart';
import 'azi_svg_icons.dart';

double _lerp(double a, double b, double t) => a + (b - a) * t;

/// Apple-Music-inspired fullscreen Now Playing sheet with:
/// - True shared-element cover flight from mini-player [sourceArtRect]
/// - Spring pause/play cover scale bounce (0.88 <-> 1.0) & horizontal swipe skip with tilt
/// - Safe pull-down dismiss from the top drag handle (never interferes with lyrics scroll)
/// - Zero-idle-cost cover-derived [AziAmbientBackdrop] (crossfade on track change only)
/// - Isolated [ValueNotifier] playback bus so ticks ONLY rebuild scrubber, timers & active lyric line
/// - SyncLRC word-by-word karaoke with fixed word geometry and LinearGradient edge fade
class NowPlayingSheet extends StatefulWidget {
  const NowPlayingSheet({
    super.key,
    required this.bridge,
    required this.onClose,
    this.initialLyricsMode = false,
    this.sourceArtRect,
  });

  final AziBridgeController bridge;
  final VoidCallback onClose;
  final bool initialLyricsMode;
  final Rect? sourceArtRect;

  @override
  State<NowPlayingSheet> createState() => _NowPlayingSheetState();
}

class _NowPlayingSheetState extends State<NowPlayingSheet>
    with TickerProviderStateMixin {
  late final AnimationController _enterCtrl;
  late final AnimationController _lyricsCtrl;
  late final AnimationController _coverBounceCtrl;
  late final AnimationController _swipeCtrl;
  late final Ticker _clockTicker;

  bool _showLyrics = false;
  bool _isDraggingSeek = false;
  double _dragSeekFraction = 0.0;
  double _sheetDragDy = 0.0;

  // High-frequency isolated playback bus (zero full-sheet setState per frame!)
  final ValueNotifier<double> _posMsNotifier = ValueNotifier<double>(0.0);
  final ValueNotifier<int> _activeLineNotifier = ValueNotifier<int>(-1);

  int _lastBridgePosMs = 0;
  DateTime _lastPosTimestamp = DateTime.now();

  // Track artwork & palette
  String? _loadedTrackKey;
  Uint8List? _artBytes;
  ArtworkColorPalette _palette = ArtworkColorPalette.fallback;

  // Lyrics state
  SyncLrcLyrics? _lyrics;
  bool _loadingLyrics = false;
  final ScrollController _lyricsScrollCtrl = ScrollController();
  final Map<int, GlobalKey> _lineKeys = <int, GlobalKey>{};

  // Used to detect play/pause changes and structural updates only
  bool _lastIsPlaying = false;
  bool _lastShuffle = false;
  int _lastRepeatMode = 0;
  bool _lastFav = false;
  String? _lastQuality;

  @override
  void initState() {
    super.initState();
    _showLyrics = widget.initialLyricsMode;
    final pb = widget.bridge.state.playback;
    _lastIsPlaying = pb.isPlaying;
    _lastShuffle = pb.shuffleEnabled;
    _lastRepeatMode = pb.repeatMode;

    _enterCtrl = AnimationController.unbounded(vsync: this, value: 0.0);
    _lyricsCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
      value: _showLyrics ? 1.0 : 0.0,
    );
    _coverBounceCtrl = AnimationController.unbounded(
      vsync: this,
      value: pb.isPlaying ? 1.0 : 0.88,
    );
    _swipeCtrl = AnimationController.unbounded(vsync: this, value: 0.0);

    _enterCtrl.animateWith(
      SpringSimulation(AziSprings.sheetExpand, 0.0, 1.0, 0.25),
    );

    _syncFromBridge(initial: true);
    widget.bridge.addListener(_onBridgeUpdate);
    widget.bridge.playbackNotifier.addListener(_onPlaybackNotifier);
    _clockTicker = createTicker(_onFrame);
    if (pb.isPlaying) {
      _clockTicker.start();
    }
  }

  @override
  void dispose() {
    widget.bridge.removeListener(_onBridgeUpdate);
    widget.bridge.playbackNotifier.removeListener(_onPlaybackNotifier);
    _clockTicker.dispose();
    _enterCtrl.dispose();
    _lyricsCtrl.dispose();
    _coverBounceCtrl.dispose();
    _swipeCtrl.dispose();
    _lyricsScrollCtrl.dispose();
    _posMsNotifier.dispose();
    _activeLineNotifier.dispose();
    super.dispose();
  }

  void _onPlaybackNotifier() {
    final pb = widget.bridge.playbackNotifier.value;
    final track = widget.bridge.state.currentTrack;
    if (pb.positionMs != _lastBridgePosMs ||
        track?.trackKey != _loadedTrackKey) {
      _lastBridgePosMs = pb.positionMs;
      _lastPosTimestamp = DateTime.now();
      if (!_isDraggingSeek) {
        _posMsNotifier.value = pb.positionMs.toDouble();
        _updateActiveLyricLine(pb.positionMs);
      }
    }
    if (pb.isPlaying != _lastIsPlaying) {
      _lastIsPlaying = pb.isPlaying;
      _coverBounceCtrl.animateWith(
        SpringSimulation(
          AziSprings.coverBounce,
          _coverBounceCtrl.value,
          pb.isPlaying ? 1.0 : 0.88,
          0.0,
        ),
      );
      if (pb.isPlaying) {
        if (!_clockTicker.isActive) _clockTicker.start();
      } else {
        if (_clockTicker.isActive) _clockTicker.stop();
      }
      if (mounted) setState(() {});
    }
    if (pb.shuffleEnabled != _lastShuffle || pb.repeatMode != _lastRepeatMode) {
      _lastShuffle = pb.shuffleEnabled;
      _lastRepeatMode = pb.repeatMode;
      if (mounted) setState(() {});
    }
  }

  void _onBridgeUpdate() {
    final st = widget.bridge.state;
    final track = st.currentTrack;
    final isFav = track != null && st.favoriteTrackKeys.contains(track.trackKey);
    final trackChanged = track?.trackKey != _loadedTrackKey;
    final metaChanged = isFav != _lastFav || track?.qualityLabel != _lastQuality;
    _lastFav = isFav;
    _lastQuality = track?.qualityLabel;

    _syncFromBridge(initial: false);
    if ((trackChanged || metaChanged) && mounted) {
      setState(() {});
    }
  }

  void _syncFromBridge({required bool initial}) {
    final state = widget.bridge.state;
    final pb = state.playback;
    final track = state.currentTrack;

    if (initial ||
        pb.positionMs != _lastBridgePosMs ||
        track?.trackKey != _loadedTrackKey) {
      _lastBridgePosMs = pb.positionMs;
      _lastPosTimestamp = DateTime.now();
      _posMsNotifier.value = pb.positionMs.toDouble();
    }

    if (track != null && track.trackKey != _loadedTrackKey) {
      _loadedTrackKey = track.trackKey;
      _lastFav = state.favoriteTrackKeys.contains(track.trackKey);
      _lastQuality = track.qualityLabel;
      _lyrics = null;
      _activeLineNotifier.value = -1;
      _lineKeys.clear();
      _loadTrackAssets(track);
    }
  }

  Future<void> _loadTrackAssets(AudioTrackItem track) async {
    final cached = widget.bridge.getCachedArt(track.trackKey, track.albumArtUri);
    if (cached != null && mounted && _loadedTrackKey == track.trackKey) {
      setState(() => _artBytes = cached);
    }
    final art =
        await widget.bridge.loadAlbumArt(track.trackKey, track.albumArtUri);
    final pal = await widget.bridge.loadAlbumArtPalette(
      track.trackKey,
      track.albumArtUri,
    );
    if (!mounted || _loadedTrackKey != track.trackKey) return;
    setState(() {
      _artBytes = art;
      _palette = pal;
    });

    if (_showLyrics) {
      _ensureLyricsLoaded(track);
    }
  }

  Future<void> _ensureLyricsLoaded(AudioTrackItem track) async {
    setState(() {
      _loadingLyrics = true;
      _lyrics = null;
      _activeLineNotifier.value = -1;
      _lineKeys.clear();
    });
    final loaded = await widget.bridge.fetchTrackLyrics(track);
    if (!mounted || _loadedTrackKey != track.trackKey) return;
    setState(() {
      _lyrics = loaded;
      _loadingLyrics = false;
    });
    _updateActiveLyricLine(_posMsNotifier.value.round());
  }

  void _onFrame(Duration elapsed) {
    final state = widget.bridge.state;
    final pb = state.playback;
    final track = state.currentTrack;
    if (track == null || !mounted || !pb.isPlaying || _isDraggingSeek) return;

    final int dur = math.max<int>(
      pb.durationMs > 0 ? pb.durationMs : track.durationMs,
      1,
    );
    final deltaMs = DateTime.now().difference(_lastPosTimestamp).inMilliseconds;
    final double next = (_lastBridgePosMs + deltaMs).clamp(0, dur).toDouble();
    final double minStep = _showLyrics ? 16.0 : 90.0;
    if ((next - _posMsNotifier.value).abs() >= minStep) {
      _posMsNotifier.value = next;
      if (_showLyrics) {
        _updateActiveLyricLine(next.toInt());
      }
    }
  }

  void _updateActiveLyricLine(int posMs) {
    final lines = _lyrics?.lines;
    if (lines == null || lines.isEmpty || _lyrics?.mode == 'plain') return;

    int found = -1;
    for (int i = 0; i < lines.length; i++) {
      if (posMs >= lines[i].startMs) {
        found = i;
      } else {
        break;
      }
    }
    if (found != _activeLineNotifier.value && found >= 0) {
      _activeLineNotifier.value = found;
      _scrollToLine(found);
    }
  }

  void _scrollToLine(int index) {
    if (!_showLyrics || !_lyricsScrollCtrl.hasClients) return;
    final key = _lineKeys[index];
    final ctx = key?.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.36,
      duration: const Duration(milliseconds: 420),
      curve: AziSprings.smoothOut,
    );
  }

  void _toggleLyrics() {
    HapticFeedback.selectionClick();
    setState(() => _showLyrics = !_showLyrics);
    if (_showLyrics) {
      _lyricsCtrl.animateTo(1.0, curve: AziSprings.smoothOut);
      final track = widget.bridge.state.currentTrack;
      if (track != null && _lyrics == null && !_loadingLyrics) {
        _ensureLyricsLoaded(track);
      } else {
        _updateActiveLyricLine(_posMsNotifier.value.round());
      }
    } else {
      _lyricsCtrl.animateTo(0.0, curve: AziSprings.smoothOut);
    }
  }

  void _collapse() {
    HapticFeedback.selectionClick();
    _enterCtrl
        .animateWith(
          SpringSimulation(AziSprings.sheetExpand, _enterCtrl.value, 0.0, -1.6),
        )
        .whenComplete(widget.onClose);
  }

  void _handleSwipeEnd(DragEndDetails details) {
    final dx = _swipeCtrl.value;
    final vx = details.velocity.pixelsPerSecond.dx;
    if (dx < -62 || vx < -520) {
      HapticFeedback.lightImpact();
      widget.bridge.skipNext();
      _swipeCtrl.value = 110;
      _swipeCtrl.animateWith(
        SpringSimulation(AziSprings.coverSwipe, 110, 0.0, -180),
      );
    } else if (dx > 62 || vx > 520) {
      HapticFeedback.lightImpact();
      widget.bridge.skipPrevious();
      _swipeCtrl.value = -110;
      _swipeCtrl.animateWith(
        SpringSimulation(AziSprings.coverSwipe, -110, 0.0, 180),
      );
    } else {
      _swipeCtrl.animateWith(
        SpringSimulation(AziSprings.coverSwipe, dx, 0.0, 0.0),
      );
    }
  }

  List<Color> _backdropColors(AziStudioColors colors) {
    final dom = Color(_palette.dominantArgb);
    final acc = Color(_palette.accentArgb);
    final deep = Color(_palette.deepBottomArgb);
    return <Color>[
      Color.lerp(dom, colors.accentGlow, 0.18) ?? dom,
      Color.lerp(acc, dom, 0.42) ?? acc,
      Color.lerp(deep, colors.background, 0.25) ?? deep,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);
    final state = widget.bridge.state;
    final track = state.currentTrack;
    if (track == null) return const SizedBox.shrink();

    final pb = state.playback;
    final int durMs = math.max<int>(
      pb.durationMs > 0 ? pb.durationMs : track.durationMs,
      1,
    );
    final isFav = state.favoriteTrackKeys.contains(track.trackKey);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final artCachePx = (360 * dpr).round().clamp(360, 1080);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          if (_showLyrics) {
            _toggleLyrics();
          } else {
            _collapse();
          }
        }
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final screenSize = Size(constraints.maxWidth, constraints.maxHeight);
          final safePad = MediaQuery.paddingOf(context);
          final maxArtSide = math.min(
            screenSize.width - 56,
            (screenSize.height - safePad.vertical - 310).clamp(180.0, 348.0),
          );
          final targetArtRect = Rect.fromCenter(
            center: Offset(
              screenSize.width * 0.5,
              safePad.top + 84 + maxArtSide * 0.5,
            ),
            width: maxArtSide,
            height: maxArtSide,
          );
          final sourceRect = widget.sourceArtRect;

          return AnimatedBuilder(
            animation: _enterCtrl,
            builder: (context, content) {
              final rawT = _enterCtrl.value;
              final t = rawT.clamp(0.0, 1.0);
              final dragFade = (1.0 - (_sheetDragDy / 360.0)).clamp(0.4, 1.0);
              final bgOpacity = (t * dragFade).clamp(0.0, 1.0);
              final showFlightArt = sourceRect != null && t < 0.99 && !_showLyrics;
              final flightRect = sourceRect != null
                  ? Rect.lerp(sourceRect, targetArtRect, rawT.clamp(0.0, 1.06))!
                  : targetArtRect;
              final flightRadius = _lerp(11.0, 26.0, t);

              return Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  Opacity(
                    opacity: bgOpacity,
                    child: Transform.translate(
                      offset: Offset(0, _sheetDragDy),
                      child: AziAmbientBackdrop(
                        colors: _backdropColors(colors),
                        isDark: colors.isDark,
                        glowIntensity: 0.92,
                        child: Opacity(
                          opacity: showFlightArt
                              ? ((t - 0.18) / 0.82).clamp(0.0, 1.0)
                              : 1.0,
                          child: content,
                        ),
                      ),
                    ),
                  ),
                  if (showFlightArt)
                    Positioned(
                      left: flightRect.left,
                      top: flightRect.top + _sheetDragDy,
                      width: flightRect.width,
                      height: flightRect.height,
                      child: IgnorePointer(
                        child: _ArtworkFrame(
                          bytes: _artBytes,
                          cachePx: artCachePx,
                          borderRadius: flightRadius,
                          shadowColor: Color(_palette.dominantArgb),
                          shadowStrength: 0.2 + 0.32 * t,
                          colors: colors,
                        ),
                      ),
                    ),
                ],
              );
            },
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 6, 24, 14),
                child: Column(
                  children: <Widget>[
                    // Top handle + explicit collapse bar (safe pull-down dismiss)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onVerticalDragUpdate: (d) {
                        if (d.delta.dy > 0 || _sheetDragDy > 0) {
                          setState(() {
                            _sheetDragDy =
                                (_sheetDragDy + d.delta.dy).clamp(0.0, 320.0);
                          });
                        }
                      },
                      onVerticalDragEnd: (d) {
                        if (_sheetDragDy > 95 ||
                            d.velocity.pixelsPerSecond.dy > 620) {
                          _collapse();
                        } else {
                          setState(() => _sheetDragDy = 0.0);
                        }
                      },
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Container(
                            width: 40,
                            height: 4.5,
                            margin: const EdgeInsets.only(bottom: 10, top: 4),
                            decoration: BoxDecoration(
                              color: colors.textPrimary.withValues(alpha: 0.26),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                          Row(
                            children: <Widget>[
                              AziIconButton(
                                icon: AziIconKind.chevronDown,
                                semanticsLabel: 'Свернуть плеер',
                                backgroundColor:
                                    colors.panel.withValues(alpha: 0.38),
                                borderColor: colors.hairline,
                                onPressed: _collapse,
                              ),
                              Expanded(
                                child: Column(
                                  children: <Widget>[
                                    Text(
                                      _showLyrics
                                          ? 'ТЕКСТ · SYNCLRC'
                                          : 'СЕЙЧАС ИГРАЕТ',
                                      style: type.caption.copyWith(
                                        letterSpacing: 1.4,
                                        fontSize: 10.5,
                                        color: colors.textSecondary,
                                      ),
                                    ),
                                    if (track.album.isNotEmpty) ...<Widget>[
                                      const SizedBox(height: 2),
                                      Text(
                                        track.album,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: type.caption.copyWith(
                                          color: colors.textPrimary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 48),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Center stage: Apple Music cover square <-> SyncLRC karaoke
                    Expanded(
                      child: AnimatedBuilder(
                        animation: _lyricsCtrl,
                        builder: (context, _) {
                          final lp = _lyricsCtrl.value;
                          if (lp < 0.02) {
                            return _buildArtworkStage(
                              colors: colors,
                              cachePx: artCachePx,
                            );
                          }
                          if (lp > 0.98) {
                            return _buildKaraokeStage(
                              track: track,
                              colors: colors,
                              type: type,
                            );
                          }
                          return Stack(
                            fit: StackFit.expand,
                            children: <Widget>[
                              Opacity(
                                opacity: (1.0 - lp).clamp(0.0, 1.0),
                                child: Transform.scale(
                                  scale: 1.0 - lp * 0.1,
                                  child: _buildArtworkStage(
                                    colors: colors,
                                    cachePx: artCachePx,
                                  ),
                                ),
                              ),
                              Opacity(
                                opacity: lp.clamp(0.0, 1.0),
                                child: Transform.translate(
                                  offset: Offset(0, (1.0 - lp) * 32.0),
                                  child: _buildKaraokeStage(
                                    track: track,
                                    colors: colors,
                                    type: type,
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),

                    const SizedBox(height: 14),

                    // Bottom Apple-Music-style player deck (RepaintBoundary isolated)
                    RepaintBoundary(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          if (!_showLyrics) ...<Widget>[
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        track.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: type.titleLg.copyWith(
                                          fontSize: 23,
                                          letterSpacing: -0.5,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        track.artist,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: type.bodyMedium.copyWith(
                                          fontSize: 16,
                                          color: colors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                AziPopHeartButton(
                                  isFavorite: isFav,
                                  size: 22,
                                  activeColor: colors.accent,
                                  inactiveColor: colors.textSecondary,
                                  backgroundColor:
                                      colors.panel.withValues(alpha: 0.44),
                                  onPressed: () =>
                                      widget.bridge.toggleFavorite(track.trackKey),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                          ],

                          // Isolated scrubber & tabular timers
                          ValueListenableBuilder<double>(
                            valueListenable: _posMsNotifier,
                            builder: (context, posDouble, _) {
                              final posMs = _isDraggingSeek
                                  ? (_dragSeekFraction * durMs).round()
                                  : posDouble.round().clamp(0, durMs);
                              final progress = (posMs / durMs).clamp(0.0, 1.0);
                              return Column(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  AziScrubber(
                                    value: progress,
                                    activeColor: colors.textPrimary,
                                    trackColor: colors.textPrimary
                                        .withValues(alpha: 0.22),
                                    onChanged: (v) {
                                      setState(() {
                                        _isDraggingSeek = true;
                                        _dragSeekFraction = v;
                                      });
                                    },
                                    onChangeEnd: (v) {
                                      final targetMs = (v * durMs).round();
                                      _lastBridgePosMs = targetMs;
                                      _lastPosTimestamp = DateTime.now();
                                      _posMsNotifier.value = targetMs.toDouble();
                                      _updateActiveLyricLine(targetMs);
                                      setState(() => _isDraggingSeek = false);
                                      widget.bridge.seekTo(targetMs);
                                    },
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 2,
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: <Widget>[
                                        Text(
                                          formatDurationMs(posMs),
                                          style: type.monoTimer,
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: colors.textPrimary
                                                .withValues(alpha: 0.10),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            border: Border.all(
                                              color: colors.hairline,
                                            ),
                                          ),
                                          child: Text(
                                            track.qualityLabel,
                                            style: type.caption.copyWith(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w600,
                                              letterSpacing: 0.4,
                                              color: colors.textSecondary,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          formatRemainingMs(posMs, durMs),
                                          style: type.monoTimer,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),

                          const SizedBox(height: 16),

                          // Big Apple-Music transport row with morphing Play/Pause & spring skip kick
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: <Widget>[
                              AziSkipTransportButton(
                                isNext: false,
                                size: 40,
                                color: colors.textPrimary,
                                tooltip: 'Предыдущий трек',
                                onTap: widget.bridge.skipPrevious,
                              ),
                              AziSpringPress(
                                scaleDown: 0.88,
                                onTap: widget.bridge.togglePlayPause,
                                child: SizedBox(
                                  width: 78,
                                  height: 78,
                                  child: Center(
                                    child: AziPlayPauseVectorIcon(
                                      isPlaying: pb.isPlaying,
                                      color: colors.textPrimary,
                                      size: 56,
                                    ),
                                  ),
                                ),
                              ),
                              AziSkipTransportButton(
                                isNext: true,
                                size: 40,
                                color: colors.textPrimary,
                                tooltip: 'Следующий трек',
                                onTap: widget.bridge.skipNext,
                              ),
                            ],
                          ),

                          const SizedBox(height: 10),

                          // Bottom utility strip: Shuffle · SyncLRC Lyrics · Repeat
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: <Widget>[
                              AziIconButton(
                                icon: AziIconKind.shuffle,
                                semanticsLabel: 'Перемешать',
                                color: pb.shuffleEnabled
                                    ? colors.accent
                                    : colors.textSecondary,
                                backgroundColor: pb.shuffleEnabled
                                    ? colors.accent.withValues(alpha: 0.16)
                                    : null,
                                onPressed: widget.bridge.toggleShuffle,
                              ),
                              AziIconButton(
                                icon: _showLyrics
                                    ? AziIconKind.lyricsFilled
                                    : AziIconKind.lyrics,
                                semanticsLabel: _showLyrics
                                    ? 'Скрыть текст'
                                    : 'Текст песни',
                                color: _showLyrics
                                    ? colors.accent
                                    : colors.textSecondary,
                                backgroundColor: _showLyrics
                                    ? colors.accent.withValues(alpha: 0.18)
                                    : null,
                                borderColor: _showLyrics
                                    ? colors.accent.withValues(alpha: 0.4)
                                    : null,
                                onPressed: _toggleLyrics,
                              ),
                              AziIconButton(
                                icon: pb.repeatMode == 1
                                    ? AziIconKind.repeatOne
                                    : AziIconKind.repeat,
                                semanticsLabel: 'Повтор',
                                color: pb.repeatMode > 0
                                    ? colors.accent
                                    : colors.textSecondary,
                                backgroundColor: pb.repeatMode > 0
                                    ? colors.accent.withValues(alpha: 0.16)
                                    : null,
                                onPressed: widget.bridge.cycleRepeatMode,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildArtworkStage({
    required AziStudioColors colors,
    required int cachePx,
  }) {
    return Center(
      child: GestureDetector(
        onHorizontalDragUpdate: (d) {
          _swipeCtrl.value = (_swipeCtrl.value + d.delta.dx).clamp(-160.0, 160.0);
        },
        onHorizontalDragEnd: _handleSwipeEnd,
        child: AnimatedBuilder(
          animation: Listenable.merge(<Listenable>[_coverBounceCtrl, _swipeCtrl]),
          builder: (context, child) {
            final bounceScale = _coverBounceCtrl.value.clamp(0.80, 1.06);
            final dx = _swipeCtrl.value;
            final angle = (dx / 160.0) * 0.06;
            return Transform.translate(
              offset: Offset(dx * 0.65, 0),
              child: Transform.rotate(
                angle: angle,
                child: Transform.scale(
                  scale: bounceScale,
                  child: child,
                ),
              ),
            );
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 348, maxHeight: 348),
            child: AspectRatio(
              aspectRatio: 1.0,
              child: _ArtworkFrame(
                bytes: _artBytes,
                cachePx: cachePx,
                borderRadius: 26,
                shadowColor: Color(_palette.dominantArgb),
                shadowStrength: widget.bridge.state.playback.isPlaying
                    ? 0.54
                    : 0.28,
                colors: colors,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildKaraokeStage({
    required AudioTrackItem track,
    required AziStudioColors colors,
    required AziStudioTypography type,
  }) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final miniPx = (42 * dpr).round().clamp(64, 160);

    return Column(
      children: <Widget>[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: colors.panel.withValues(alpha: 0.42),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.hairline),
          ),
          child: Row(
            children: <Widget>[
              ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: SizedBox(
                  width: 42,
                  height: 42,
                  child: _artBytes != null && _artBytes!.isNotEmpty
                      ? Image.memory(
                          _artBytes!,
                          fit: BoxFit.cover,
                          cacheWidth: miniPx,
                          cacheHeight: miniPx,
                        )
                      : ColoredBox(
                          color: colors.panelElevated,
                          child: Center(
                            child: AziIcon(
                              AziIconKind.music,
                              size: 18,
                              color: colors.textMuted,
                            ),
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type.titleSm,
                    ),
                    Text(
                      track.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type.caption,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: _loadingLyrics
              ? Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      AziSpinner(size: 18, color: colors.accent),
                      const SizedBox(width: 10),
                      Text(
                        'Загрузка SyncLRC…',
                        style: type.body.copyWith(color: colors.textSecondary),
                      ),
                    ],
                  ),
                )
              : (_lyrics == null || _lyrics!.lines.isEmpty)
                  ? Center(
                      child: Text(
                        'Текст для этого трека не найден.',
                        style: type.body.copyWith(color: colors.textMuted),
                      ),
                    )
                  : ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: (bounds) {
                        return const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: <double>[0.0, 0.14, 0.84, 1.0],
                          colors: <Color>[
                            Color(0x00FFFFFF),
                            Color(0xFFFFFFFF),
                            Color(0xFFFFFFFF),
                            Color(0x00FFFFFF),
                          ],
                        ).createShader(bounds);
                      },
                      child: ValueListenableBuilder<int>(
                        valueListenable: _activeLineNotifier,
                        builder: (context, activeIdx, _) {
                          final lyrics = _lyrics!;
                          final isPlain = lyrics.mode == 'plain';
                          return ListView.builder(
                            controller: _lyricsScrollCtrl,
                            physics: const BouncingScrollPhysics(),
                            padding: const EdgeInsets.symmetric(vertical: 84),
                            itemCount: lyrics.lines.length,
                            itemBuilder: (context, idx) {
                              final LyricLine line = lyrics.lines[idx];
                              final isActive = !isPlain && idx == activeIdx;
                              final isPast = !isPlain &&
                                  activeIdx >= 0 &&
                                  idx < activeIdx;
                              final key =
                                  _lineKeys.putIfAbsent(idx, GlobalKey.new);

                              return GestureDetector(
                                key: key,
                                behavior: HitTestBehavior.opaque,
                                onTap: isPlain
                                    ? null
                                    : () {
                                        HapticFeedback.selectionClick();
                                        _lastBridgePosMs = line.startMs;
                                        _lastPosTimestamp = DateTime.now();
                                        _posMsNotifier.value =
                                            line.startMs.toDouble();
                                        _activeLineNotifier.value = idx;
                                        _scrollToLine(idx);
                                        widget.bridge.seekTo(line.startMs);
                                      },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 11,
                                    horizontal: 6,
                                  ),
                                  child: isActive
                                      ? RepaintBoundary(
                                          child: ValueListenableBuilder<double>(
                                            valueListenable: _posMsNotifier,
                                            builder: (context, posDouble, _) {
                                              return _FixedGeometryActiveKaraokeLine(
                                                line: line,
                                                posMs: posDouble.round(),
                                                colors: colors,
                                              );
                                            },
                                          ),
                                        )
                                      : Text(
                                          line.text,
                                          style: TextStyle(
                                            fontFamily: 'PlusJakartaSans',
                                            fontSize: isPlain ? 20 : 25,
                                            height: 1.28,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: -0.45,
                                            color: colors.textPrimary
                                                .withValues(
                                              alpha: isPlain
                                                  ? 0.90
                                                  : isPast
                                                      ? 0.42
                                                      : 0.34,
                                            ),
                                          ),
                                        ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
        ),
      ],
    );
  }
}

class _ArtworkFrame extends StatelessWidget {
  const _ArtworkFrame({
    required this.bytes,
    required this.cachePx,
    required this.borderRadius,
    required this.shadowColor,
    required this.shadowStrength,
    required this.colors,
  });

  final Uint8List? bytes;
  final int cachePx;
  final double borderRadius;
  final Color shadowColor;
  final double shadowStrength;
  final AziStudioColors colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: colors.panelElevated,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: colors.glassBorder, width: 1),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: shadowColor.withValues(alpha: shadowStrength.clamp(0.0, 0.7)),
            blurRadius: 48,
            spreadRadius: -8,
            offset: const Offset(0, 18),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: bytes != null && bytes!.isNotEmpty
          ? Image.memory(
              bytes!,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              cacheWidth: cachePx,
              cacheHeight: cachePx,
              errorBuilder: (_, __, ___) => Center(
                child: AziIcon(
                  AziIconKind.music,
                  size: 64,
                  color: colors.textMuted,
                ),
              ),
            )
          : Center(
              child: AziIcon(
                AziIconKind.music,
                size: 64,
                color: colors.textMuted,
              ),
            ),
    );
  }
}

/// Active SyncLRC line with strictly fixed word geometry (zero line jitter).
/// Only the single active line uses per-word ShaderMask fill at 60/120fps.
class _FixedGeometryActiveKaraokeLine extends StatelessWidget {
  const _FixedGeometryActiveKaraokeLine({
    required this.line,
    required this.posMs,
    required this.colors,
  });

  final LyricLine line;
  final int posMs;
  final AziStudioColors colors;

  @override
  Widget build(BuildContext context) {
    final baseStyle = TextStyle(
      fontFamily: 'PlusJakartaSans',
      fontSize: 25,
      height: 1.28,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.45,
      color: colors.textPrimary,
    );

    if (line.words.isEmpty) {
      return Text(
        line.text,
        style: baseStyle.copyWith(color: colors.accent),
      );
    }

    return Wrap(
      spacing: 7,
      runSpacing: 4,
      children: line.words.map<Widget>((LyricWord word) {
        final int dur = math.max<int>(word.endMs - word.startMs, 1);
        final double progress = ((posMs - word.startMs) / dur).clamp(0.0, 1.0);
        final bool isCurrentWord =
            posMs >= word.startMs && posMs <= word.endMs;
        final double liftY = isCurrentWord ? -2.0 : 0.0;

        return Transform.translate(
          offset: Offset(0, liftY),
          child: ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: (bounds) {
              if (progress <= 0.0) {
                return LinearGradient(
                  colors: <Color>[
                    colors.textPrimary.withValues(alpha: 0.56),
                    colors.textPrimary.withValues(alpha: 0.56),
                  ],
                ).createShader(bounds);
              }
              if (progress >= 1.0) {
                return LinearGradient(
                  colors: <Color>[colors.accent, colors.accent],
                ).createShader(bounds);
              }
              final p = progress.clamp(0.02, 0.98);
              return LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                stops: <double>[
                  (p - 0.06).clamp(0.0, 1.0),
                  (p + 0.06).clamp(0.0, 1.0),
                ],
                colors: <Color>[
                  colors.accent,
                  colors.textPrimary.withValues(alpha: 0.55),
                ],
              ).createShader(bounds);
            },
            child: Text(word.text, style: baseStyle),
          ),
        );
      }).toList(growable: false),
    );
  }
}
