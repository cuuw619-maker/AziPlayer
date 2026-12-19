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
/// - Subtle breathing cover micro-pulse (no pause zoom-out) & horizontal swipe skip with tilt
/// - Safe pull-down dismiss from the top drag handle (never interferes with lyrics scroll)
/// - Cover-derived [AziAmbientBackdrop] with Rust WGSL + Impeller fragment shader fallback
/// - Isolated [ValueNotifier] playback bus so ticks ONLY rebuild scrubber, timers & active lyric line
/// - Multi-format SyncLRC karaoke with exact word/syllable pop glow & animated interlude dots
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
  late final AnimationController _coverPulseCtrl;
  late final AnimationController _swipeCtrl;
  late final Ticker _clockTicker;

  bool _showLyrics = false;
  bool _isDraggingSeek = false;
  bool _closing = false;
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
  double _lastSpeed = 1.0;
  double _lastPitch = 1.0;
  int _lastSleepSec = 0;
  bool _lastSleepEnd = false;
  String _lastShaderMode = 'auto';

  @override
  void initState() {
    super.initState();
    _showLyrics = widget.initialLyricsMode;
    final st = widget.bridge.state;
    final pb = st.playback;
    _lastIsPlaying = pb.isPlaying;
    _lastShuffle = pb.shuffleEnabled;
    _lastRepeatMode = pb.repeatMode;
    _lastSpeed = pb.playbackSpeed;
    _lastPitch = pb.playbackPitch;
    _lastSleepSec = st.sleepTimerRemainingSec;
    _lastSleepEnd = st.sleepTimerEndOfTrack;
    _lastShaderMode = st.shaderMode;

    _enterCtrl = AnimationController.unbounded(vsync: this, value: 0.0);
    _lyricsCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
      value: _showLyrics ? 1.0 : 0.0,
    );
    // Full-size cover with subtle breathing micro-pulse (no zoom-out on pause)
    _coverPulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3200),
    )..repeat(reverse: true);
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
    _coverPulseCtrl.dispose();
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
      if (pb.isPlaying) {
        if (!_clockTicker.isActive) _clockTicker.start();
      } else {
        if (_clockTicker.isActive) _clockTicker.stop();
      }
      if (mounted) setState(() {});
    }
    if (pb.shuffleEnabled != _lastShuffle ||
        pb.repeatMode != _lastRepeatMode ||
        pb.playbackSpeed != _lastSpeed ||
        pb.playbackPitch != _lastPitch) {
      _lastShuffle = pb.shuffleEnabled;
      _lastRepeatMode = pb.repeatMode;
      _lastSpeed = pb.playbackSpeed;
      _lastPitch = pb.playbackPitch;
      if (mounted) setState(() {});
    }
  }

  void _onBridgeUpdate() {
    final st = widget.bridge.state;
    final track = st.currentTrack;
    final isFav = track != null && st.favoriteTrackKeys.contains(track.trackKey);
    final trackChanged = track?.trackKey != _loadedTrackKey;
    final metaChanged = isFav != _lastFav ||
        st.sleepTimerRemainingSec != _lastSleepSec ||
        st.sleepTimerEndOfTrack != _lastSleepEnd ||
        st.shaderMode != _lastShaderMode;
    _lastFav = isFav;
    _lastSleepSec = st.sleepTimerRemainingSec;
    _lastSleepEnd = st.sleepTimerEndOfTrack;
    _lastShaderMode = st.shaderMode;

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

    widget.bridge.prefetchLyricsAround(track);
    if (_showLyrics) {
      _ensureLyricsLoaded(track);
    }
  }

  Future<void> _ensureLyricsLoaded(AudioTrackItem track) async {
    final instant = widget.bridge.peekCachedLyrics(track.trackKey);
    if (instant != null) {
      if (!mounted || _loadedTrackKey != track.trackKey) return;
      setState(() {
        _lyrics = instant;
        _loadingLyrics = false;
        _activeLineNotifier.value = -1;
        _lineKeys.clear();
      });
      _updateActiveLyricLine(_posMsNotifier.value.round());
      widget.bridge.prefetchLyricsAround(track);
      return;
    }

    setState(() {
      _loadingLyrics = true;
      _lyrics = null;
      _activeLineNotifier.value = -1;
      _lineKeys.clear();
    });
    widget.bridge.prefetchLyricsAround(track);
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
    final double speedMul = pb.playbackSpeed.clamp(0.5, 2.0);
    final double next =
        (_lastBridgePosMs + deltaMs * speedMul).clamp(0, dur).toDouble();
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
    if (_closing) return;
    _closing = true;
    HapticFeedback.selectionClick();
    _enterCtrl
        .animateTo(
          0.0,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeInCubic,
        )
        .whenComplete(() {
      if (mounted) widget.onClose();
    });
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
                        glowIntensity: state.shaderOverrides.glowIntensity
                            .clamp(0.45, 1.25),
                        shaderMode: state.shaderMode,
                        isPlaying: pb.isPlaying,
                        energy: pb.isPlaying ? 0.62 : 0.25,
                        wgslFrameCallback: widget.bridge.renderWgslGlowFrame,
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
                                        if (state.sleepTimerEndOfTrack ||
                                            state.sleepTimerRemainingSec > 0 ||
                                            (pb.playbackSpeed - 1.0).abs() >
                                                0.01)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 9,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: colors.accent.withValues(
                                                alpha: 0.16,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              border: Border.all(
                                                color: colors.accent.withValues(
                                                  alpha: 0.36,
                                                ),
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: <Widget>[
                                                if (state.sleepTimerEndOfTrack ||
                                                    state.sleepTimerRemainingSec >
                                                        0) ...<Widget>[
                                                  AziAnimatedIcon(
                                                    AziIconKind.timer,
                                                    size: 12,
                                                    color: colors.accent,
                                                    motion: AziIconMotion.pulse,
                                                    looping: true,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    state.sleepTimerEndOfTrack
                                                        ? 'До конца'
                                                        : formatDurationMs(
                                                            state.sleepTimerRemainingSec *
                                                                1000,
                                                          ),
                                                    style: type.caption.copyWith(
                                                      fontSize: 10,
                                                      fontWeight: FontWeight.w600,
                                                      color: colors.accent,
                                                    ),
                                                  ),
                                                ] else ...<Widget>[
                                                  AziIcon(
                                                    AziIconKind.speed,
                                                    size: 12,
                                                    color: colors.accent,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    '${pb.playbackSpeed.toStringAsFixed(2)}×',
                                                    style: type.caption.copyWith(
                                                      fontSize: 10,
                                                      fontWeight: FontWeight.w600,
                                                      color: colors.accent,
                                                    ),
                                                  ),
                                                ],
                                              ],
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

                          // Bottom utility strip with animated vector icons: Shuffle · SyncLRC Lyrics · Repeat
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: <Widget>[
                              _AnimatedUtilityIconBtn(
                                icon: AziIconKind.shuffle,
                                motion: AziIconMotion.tilt,
                                triggerKey: pb.shuffleEnabled,
                                active: pb.shuffleEnabled,
                                semanticsLabel: 'Перемешать',
                                onPressed: widget.bridge.toggleShuffle,
                              ),
                              _AnimatedUtilityIconBtn(
                                icon: _showLyrics
                                    ? AziIconKind.lyricsFilled
                                    : AziIconKind.lyrics,
                                motion: AziIconMotion.bounce,
                                triggerKey: _showLyrics,
                                active: _showLyrics,
                                semanticsLabel: _showLyrics
                                    ? 'Скрыть текст'
                                    : 'Текст песни',
                                onPressed: _toggleLyrics,
                              ),
                              _AnimatedUtilityIconBtn(
                                icon: pb.repeatMode == 1
                                    ? AziIconKind.repeatOne
                                    : AziIconKind.repeat,
                                motion: AziIconMotion.spin,
                                triggerKey: pb.repeatMode,
                                active: pb.repeatMode > 0,
                                semanticsLabel: 'Повтор',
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
    final isPlaying = widget.bridge.state.playback.isPlaying;
    return Center(
      child: GestureDetector(
        onHorizontalDragUpdate: (d) {
          _swipeCtrl.value = (_swipeCtrl.value + d.delta.dx).clamp(-160.0, 160.0);
        },
        onHorizontalDragEnd: _handleSwipeEnd,
        child: AnimatedBuilder(
          animation: Listenable.merge(<Listenable>[_coverPulseCtrl, _swipeCtrl]),
          builder: (context, child) {
            final wave = math.sin(_coverPulseCtrl.value * math.pi);
            // Full size always (never shrinks on pause); subtle breathing micro-pulse.
            final pulseScale = isPlaying ? 1.0 + wave * 0.014 : 1.0 + wave * 0.006;
            final dx = _swipeCtrl.value;
            final angle = (dx / 160.0) * 0.06;
            return Transform.translate(
              offset: Offset(dx * 0.65, 0),
              child: Transform.rotate(
                angle: angle,
                child: Transform.scale(
                  scale: pulseScale,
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
                shadowStrength: isPlaying ? 0.56 : 0.36,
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
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: RadialGradient(
                center: const Alignment(0.0, -0.14),
                radius: 0.92,
                colors: <Color>[
                  Color(_palette.dominantArgb).withValues(
                    alpha: colors.isDark ? 0.24 : 0.14,
                  ),
                  colors.accent.withValues(alpha: colors.isDark ? 0.10 : 0.05),
                  const Color(0x00000000),
                ],
                stops: const <double>[0.0, 0.48, 1.0],
              ),
            ),
            child: _loadingLyrics
                ? Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        AziSpinner(size: 20, color: colors.accent),
                        const SizedBox(width: 10),
                        Text(
                          'Ищем текст…',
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
                            stops: <double>[0.0, 0.13, 0.85, 1.0],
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
                            final hasIntroGap = !isPlain &&
                                lyrics.lines.isNotEmpty &&
                                lyrics.lines.first.startMs >= 2600;
                            final totalItems =
                                lyrics.lines.length + (hasIntroGap ? 1 : 0);

                            return ListView.builder(
                              controller: _lyricsScrollCtrl,
                              physics: const BouncingScrollPhysics(),
                              padding: const EdgeInsets.symmetric(
                                vertical: 82,
                                horizontal: 6,
                              ),
                              itemCount: totalItems,
                              itemBuilder: (context, rawIdx) {
                                if (hasIntroGap && rawIdx == 0) {
                                  return ValueListenableBuilder<double>(
                                    valueListenable: _posMsNotifier,
                                    builder: (context, posDouble, _) {
                                      final pos = posDouble.round();
                                      final firstStart =
                                          lyrics.lines.first.startMs;
                                      if (pos >= firstStart) {
                                        return const SizedBox.shrink();
                                      }
                                      return Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 14,
                                          horizontal: 10,
                                        ),
                                        child: _InterludeDots(
                                          progress: (pos /
                                                  math.max(firstStart, 1))
                                              .clamp(0.0, 1.0),
                                          color: colors.accent,
                                        ),
                                      );
                                    },
                                  );
                                }

                                final idx = hasIntroGap ? rawIdx - 1 : rawIdx;
                                final LyricLine line = lyrics.lines[idx];
                                final isActive = !isPlain && idx == activeIdx;
                                final isPast = !isPlain &&
                                    activeIdx >= 0 &&
                                    idx < activeIdx;
                                final nextStart = idx + 1 < lyrics.lines.length
                                    ? lyrics.lines[idx + 1].startMs
                                    : 0;
                                final gapMs =
                                    nextStart > line.endMs && line.endMs > 0
                                        ? nextStart - line.endMs
                                        : 0;
                                final hasInterludeAfter =
                                    !isPlain && gapMs >= 2600;
                                final key =
                                    _lineKeys.putIfAbsent(idx, GlobalKey.new);

                                return Column(
                                  key: key,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    GestureDetector(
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
                                      child: AnimatedContainer(
                                        duration:
                                            const Duration(milliseconds: 280),
                                        curve: Curves.easeOutCubic,
                                        margin: const EdgeInsets.symmetric(
                                          vertical: 4,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 10,
                                          horizontal: 10,
                                        ),
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(16),
                                          color: isActive
                                              ? colors.accent.withValues(
                                                  alpha: colors.isDark
                                                      ? 0.09
                                                      : 0.07,
                                                )
                                              : const Color(0x00000000),
                                          boxShadow: isActive
                                              ? <BoxShadow>[
                                                  BoxShadow(
                                                    color: Color(
                                                      _palette.dominantArgb,
                                                    ).withValues(
                                                      alpha: colors.isDark
                                                          ? 0.22
                                                          : 0.12,
                                                    ),
                                                    blurRadius: 28,
                                                    spreadRadius: -4,
                                                  ),
                                                ]
                                              : null,
                                        ),
                                        child: isActive
                                            ? RepaintBoundary(
                                                child: ValueListenableBuilder<
                                                    double>(
                                                  valueListenable:
                                                      _posMsNotifier,
                                                  builder: (context, posDouble,
                                                      _) {
                                                    return _DiagonalKaraokeLine(
                                                      line: line,
                                                      posMs: posDouble.round(),
                                                      colors: colors,
                                                    );
                                                  },
                                                ),
                                              )
                                            : AnimatedOpacity(
                                                duration: const Duration(
                                                  milliseconds: 280,
                                                ),
                                                opacity: isPlain
                                                    ? 0.90
                                                    : isPast
                                                        ? 0.42
                                                        : 0.34,
                                                child: Text(
                                                  line.text,
                                                  style: TextStyle(
                                                    fontFamily:
                                                        'PlusJakartaSans',
                                                    fontSize:
                                                        isPlain ? 20 : 24,
                                                    height: 1.28,
                                                    fontWeight: FontWeight.w700,
                                                    letterSpacing: -0.4,
                                                    color: colors.textPrimary,
                                                  ),
                                                ),
                                              ),
                                      ),
                                    ),
                                    if (hasInterludeAfter && isActive)
                                      ValueListenableBuilder<double>(
                                        valueListenable: _posMsNotifier,
                                        builder: (context, posDouble, _) {
                                          final pos = posDouble.round();
                                          if (pos < line.endMs ||
                                              pos >= nextStart) {
                                            return const SizedBox.shrink();
                                          }
                                          final p = ((pos - line.endMs) /
                                                  math.max(gapMs, 1))
                                              .clamp(0.0, 1.0);
                                          return Padding(
                                            padding: const EdgeInsets.fromLTRB(
                                              12,
                                              6,
                                              12,
                                              10,
                                            ),
                                            child: _InterludeDots(
                                              progress: p,
                                              color: colors.accent,
                                            ),
                                          );
                                        },
                                      ),
                                  ],
                                );
                              },
                            );
                          },
                        ),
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

/// Animated bottom utility icon button (>= 48x48dp target).
class _AnimatedUtilityIconBtn extends StatelessWidget {
  const _AnimatedUtilityIconBtn({
    required this.icon,
    required this.motion,
    required this.triggerKey,
    required this.active,
    required this.semanticsLabel,
    required this.onPressed,
  });

  final AziIconKind icon;
  final AziIconMotion motion;
  final Object triggerKey;
  final bool active;
  final String semanticsLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final fg = active ? colors.accent : colors.textSecondary;
    return Semantics(
      button: true,
      toggled: active,
      label: semanticsLabel,
      child: AziSpringPress(
        onTap: onPressed,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: active
                    ? colors.accent.withValues(alpha: 0.16)
                    : const Color(0x00000000),
                borderRadius: BorderRadius.circular(13),
                border: active
                    ? Border.all(
                        color: colors.accent.withValues(alpha: 0.36),
                        width: 1,
                      )
                    : null,
              ),
              alignment: Alignment.center,
              child: AziAnimatedIcon(
                icon,
                size: 20,
                color: fg,
                motion: motion,
                triggerKey: triggerKey,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Three pulsing animated dots displayed during long instrumental pauses / intros.
class _InterludeDots extends StatefulWidget {
  const _InterludeDots({
    required this.progress,
    required this.color,
  });

  final double progress;
  final Color color;

  @override
  State<_InterludeDots> createState() => _InterludeDotsState();
}

class _InterludeDotsState extends State<_InterludeDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _pulseCtrl,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List<Widget>.generate(3, (i) {
            final phase = (_pulseCtrl.value * math.pi * 2) - i * 0.85;
            final wave = (math.sin(phase) + 1.0) * 0.5;
            final threshold = i / 3.0;
            final lit = widget.progress >= threshold;
            final scale = 0.78 + wave * 0.38 + (lit ? 0.14 : 0.0);
            final alpha = (lit ? 0.85 : 0.34) + wave * 0.15;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Transform.translate(
                offset: Offset(0, -wave * 3.0),
                child: Transform.scale(
                  scale: scale,
                  child: Container(
                    width: 9.5,
                    height: 9.5,
                    decoration: BoxDecoration(
                      color: widget.color.withValues(alpha: alpha.clamp(0.2, 1.0)),
                      shape: BoxShape.circle,
                      boxShadow: lit
                          ? <BoxShadow>[
                              BoxShadow(
                                color: widget.color.withValues(alpha: 0.45),
                                blurRadius: 10,
                              ),
                            ]
                          : null,
                    ),
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}

/// Reusable diagonal highlight sweep (bottom-left -> top-right) for both
/// whole line-synced lyrics and individual words or glued syllables.
class _DiagonalSweepText extends StatelessWidget {
  const _DiagonalSweepText({
    required this.text,
    required this.style,
    required this.progress,
    required this.baseColor,
    required this.litColor,
    required this.glowColor,
  });

  final String text;
  final TextStyle style;
  final double progress;
  final Color baseColor;
  final Color litColor;
  final Color glowColor;

  @override
  Widget build(BuildContext context) {
    final p = progress.clamp(0.0, 1.0);
    final edgeStart = (p - 0.14).clamp(0.0, 1.0);
    final edgePeak = p.clamp(0.0, 1.0);
    final edgeEnd = (p + 0.16).clamp(0.0, 1.0);

    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) => LinearGradient(
        begin: Alignment.bottomLeft,
        end: Alignment.topRight,
        stops: <double>[0.0, edgeStart, edgePeak, edgeEnd, 1.0],
        colors: <Color>[
          litColor,
          litColor,
          glowColor,
          baseColor,
          baseColor,
        ],
      ).createShader(bounds),
      child: Text(
        text,
        style: style.copyWith(color: const Color(0xFFFFFFFF)),
      ),
    );
  }
}

/// Active karaoke line with smooth diagonal bottom-left -> top-right sweep.
/// - Line-synced mode (no word timings): sweeps the entire active line.
/// - Word/syllable mode: sweeps each word or intra-word syllable precisely as
///   it is sung, preserving glued syllables and tactile pop/lift feedback.
class _DiagonalKaraokeLine extends StatelessWidget {
  const _DiagonalKaraokeLine({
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
      height: 1.32,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.4,
      color: colors.textPrimary,
    );

    if (line.words.isEmpty) {
      final int dur = line.endMs > line.startMs
          ? (line.endMs - line.startMs)
          : 2600;
      final double lineProgress =
          ((posMs - line.startMs) / math.max(dur, 1)).clamp(0.0, 1.0);
      final double eased = Curves.easeOutCubic.transform(lineProgress);
      return _DiagonalSweepText(
        text: line.text,
        progress: eased,
        baseColor: colors.textPrimary.withValues(alpha: 0.42),
        litColor: colors.accent,
        glowColor: colors.textPrimary,
        style: baseStyle.copyWith(
          shadows: <Shadow>[
            Shadow(
              color: colors.accent.withValues(alpha: 0.22 + eased * 0.30),
              blurRadius: 12 + eased * 10,
            ),
          ],
        ),
      );
    }

    // Group contiguous syllables (spaceBefore == false) so they wrap together cleanly.
    final groups = <List<LyricWord>>[];
    for (final w in line.words) {
      if (groups.isEmpty || w.spaceBefore) {
        groups.add(<LyricWord>[w]);
      } else {
        groups.last.add(w);
      }
    }

    return Wrap(
      spacing: 7,
      runSpacing: 5,
      children: groups.map<Widget>((group) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: group.map<Widget>((LyricWord word) {
            final bool isActive = posMs >= word.startMs && posMs <= word.endMs;
            final bool isPast = posMs > word.endMs;
            final double targetScale = isActive ? 1.075 : 1.0;
            final double targetDy = isActive ? -2.4 : 0.0;
            final int dur = math.max(word.endMs - word.startMs, 1);
            final double wordProgress = isPast
                ? 1.0
                : isActive
                    ? ((posMs - word.startMs) / dur).clamp(0.0, 1.0)
                    : 0.0;

            final Widget rendered = isActive
                ? _DiagonalSweepText(
                    text: word.text,
                    progress: wordProgress,
                    baseColor: colors.textPrimary.withValues(alpha: 0.42),
                    litColor: colors.accent,
                    glowColor: colors.textPrimary,
                    style: baseStyle.copyWith(
                      shadows: <Shadow>[
                        Shadow(
                          color: colors.accent.withValues(alpha: 0.62),
                          blurRadius: 18,
                        ),
                        Shadow(
                          color: colors.textPrimary.withValues(alpha: 0.26),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                  )
                : AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 160),
                    curve: Curves.easeOutCubic,
                    style: baseStyle.copyWith(
                      color: isPast
                          ? colors.accent
                          : colors.textPrimary.withValues(alpha: 0.42),
                      shadows: isPast
                          ? <Shadow>[
                              Shadow(
                                color: colors.accent.withValues(alpha: 0.24),
                                blurRadius: 10,
                              ),
                            ]
                          : const <Shadow>[],
                    ),
                    child: Text(word.text),
                  );

            return TweenAnimationBuilder<double>(
              tween: Tween<double>(end: targetDy),
              duration: const Duration(milliseconds: 170),
              curve: Curves.easeOutBack,
              builder: (context, dy, child) => Transform.translate(
                offset: Offset(0, dy),
                child: child,
              ),
              child: AnimatedScale(
                scale: targetScale,
                duration: const Duration(milliseconds: 170),
                curve: Curves.easeOutBack,
                child: rendered,
              ),
            );
          }).toList(growable: false),
        );
      }).toList(growable: false),
    );
  }
}
