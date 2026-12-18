import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../bridge/azi_bridge.dart';
import '../theme/azi_studio_theme.dart';
import 'azi_studio_icons.dart';
import 'azi_studio_ui.dart';

/// Fullscreen Dark Studio Now Playing screen with:
/// - Spring-physics expansion from mini-player bounds (explicit collapse only)
/// - Live GLSL fragment shader backdrop driven by cover art palette & plugins
/// - 60/120fps position interpolation Ticker
/// - Redesigned fullscreen SyncLRC karaoke with fixed word geometry (zero jitter)
class NowPlayingSheet extends StatefulWidget {
  const NowPlayingSheet({
    super.key,
    required this.bridge,
    required this.onClose,
    this.initialLyricsMode = false,
  });

  final AziBridgeController bridge;
  final VoidCallback onClose;
  final bool initialLyricsMode;

  @override
  State<NowPlayingSheet> createState() => _NowPlayingSheetState();
}

class _NowPlayingSheetState extends State<NowPlayingSheet>
    with TickerProviderStateMixin {
  late final AnimationController _enterCtrl;
  late final AnimationController _lyricsCtrl;
  late final Ticker _clockTicker;

  bool _showLyrics = false;
  bool _isDraggingSeek = false;
  double _dragSeekFraction = 0.0;

  // 60/120fps interpolated position
  int _lastBridgePosMs = 0;
  DateTime _lastPosTimestamp = DateTime.now();
  double _displayPosMs = 0.0;

  // Track artwork & palette
  String? _loadedTrackKey;
  Uint8List? _artBytes;
  ArtworkColorPalette _palette = ArtworkColorPalette.fallback;

  // Lyrics state
  SyncLrcLyrics? _lyrics;
  bool _loadingLyrics = false;
  int _activeLineIndex = -1;
  final ScrollController _lyricsScrollCtrl = ScrollController();
  final Map<int, GlobalKey> _lineKeys = <int, GlobalKey>{};

  // Horizontal swipe track skip
  double _artDragDx = 0.0;

  // Karaoke edge fade GLSL shader
  static ui.FragmentProgram? _fadeProgram;
  static bool _fadeAttempted = false;
  ui.FragmentShader? _fadeShader;

  @override
  void initState() {
    super.initState();
    _showLyrics = widget.initialLyricsMode;
    _enterCtrl = AnimationController.unbounded(vsync: this, value: 0.0);
    _lyricsCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
      value: _showLyrics ? 1.0 : 0.0,
    );
    _enterCtrl.animateWith(
      SpringSimulation(AziSprings.sheetExpand, 0.0, 1.0, 0.2),
    );
    _initFadeShader();
    _syncFromBridge(initial: true);
    widget.bridge.addListener(_onBridgeUpdate);
    _clockTicker = createTicker(_onFrame)..start();
  }

  Future<void> _initFadeShader() async {
    try {
      if (!_fadeAttempted) {
        _fadeAttempted = true;
        _fadeProgram =
            await ui.FragmentProgram.fromAsset('shaders/karaoke_fade.frag');
      }
      if (_fadeProgram != null && mounted) {
        setState(() {
          _fadeShader = _fadeProgram!.fragmentShader();
        });
      }
    } catch (_) {
      // Fallback LinearGradient ShaderMask handles host VM tests cleanly.
    }
  }

  @override
  void dispose() {
    widget.bridge.removeListener(_onBridgeUpdate);
    _clockTicker.dispose();
    _enterCtrl.dispose();
    _lyricsCtrl.dispose();
    _lyricsScrollCtrl.dispose();
    _fadeShader?.dispose();
    super.dispose();
  }

  void _onBridgeUpdate() {
    _syncFromBridge(initial: false);
    if (mounted) setState(() {});
  }

  void _syncFromBridge({required bool initial}) {
    final state = widget.bridge.state;
    final pb = state.playback;
    final track = state.currentTrack;

    // Reset interpolator when native snapshot updates
    if (initial ||
        pb.positionMs != _lastBridgePosMs ||
        track?.trackKey != _loadedTrackKey) {
      _lastBridgePosMs = pb.positionMs;
      _displayPosMs = pb.positionMs.toDouble();
      _lastPosTimestamp = DateTime.now();
    }

    if (track != null && track.trackKey != _loadedTrackKey) {
      _loadedTrackKey = track.trackKey;
      _loadTrackAssets(track);
    }
  }

  Future<void> _loadTrackAssets(AudioTrackItem track) async {
    final art = await widget.bridge.loadAlbumArt(track.trackKey, track.albumArtUri);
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
      _activeLineIndex = -1;
      _lineKeys.clear();
    });
    final loaded = await widget.bridge.fetchTrackLyrics(track);
    if (!mounted || _loadedTrackKey != track.trackKey) return;
    setState(() {
      _lyrics = loaded;
      _loadingLyrics = false;
    });
  }

  void _onFrame(Duration elapsed) {
    final state = widget.bridge.state;
    final pb = state.playback;
    final track = state.currentTrack;
    if (track == null || !mounted) return;

    final int dur = math.max<int>(
      pb.durationMs > 0 ? pb.durationMs : track.durationMs,
      1,
    );
    if (pb.isPlaying && !_isDraggingSeek) {
      final deltaMs = DateTime.now().difference(_lastPosTimestamp).inMilliseconds;
      final next = (_lastBridgePosMs + deltaMs).clamp(0, dur).toDouble();
      if ((next - _displayPosMs).abs() >= 12.0) {
        _displayPosMs = next;
        _updateActiveLyricLine(next.toInt());
        setState(() {});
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
    if (found != _activeLineIndex && found >= 0) {
      _activeLineIndex = found;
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
      alignment: 0.38,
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
      }
    } else {
      _lyricsCtrl.animateTo(0.0, curve: AziSprings.smoothOut);
    }
  }

  void _collapse() {
    HapticFeedback.selectionClick();
    _enterCtrl
        .animateWith(
          SpringSimulation(AziSprings.sheetExpand, _enterCtrl.value, 0.0, -1.2),
        )
        .whenComplete(widget.onClose);
  }

  List<Color> _shaderColors(AziStudioColors colors) {
    final dom = Color(_palette.dominantArgb);
    final acc = Color(_palette.accentArgb);
    final deep = Color(_palette.deepBottomArgb);
    return <Color>[
      Color.lerp(dom, colors.accentGlow, 0.25) ?? dom,
      Color.lerp(acc, dom, 0.45) ?? acc,
      Color.lerp(deep, colors.background, 0.35) ?? deep,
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
    final posMs = _isDraggingSeek
        ? (_dragSeekFraction * durMs).round()
        : _displayPosMs.round().clamp(0, durMs);
    final progress = (posMs / durMs).clamp(0.0, 1.0);
    final isFav = state.favoriteTrackKeys.contains(track.trackKey);
    final shaderCfg = state.shaderOverrides;
    final pseudoEnergy = pb.isPlaying
        ? (0.34 + 0.22 * math.sin(posMs / 460.0).abs())
        : 0.08;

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
      child: AnimatedBuilder(
        animation: _enterCtrl,
        builder: (context, child) {
          final t = _enterCtrl.value.clamp(0.0, 1.04);
          final dy = (1.0 - t) * 140.0;
          final scale = 0.94 + 0.06 * t.clamp(0.0, 1.0);
          return Opacity(
            opacity: t.clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(0, dy),
              child: Transform.scale(
                scale: scale,
                alignment: Alignment.bottomCenter,
                child: child,
              ),
            ),
          );
        },
        child: AziShaderBackdrop(
          colors: _shaderColors(colors),
          isPlaying: pb.isPlaying,
          isDark: colors.isDark,
          energy: pseudoEnergy,
          glowIntensity: shaderCfg.glowIntensity,
          speedMultiplier: shaderCfg.speedMultiplier,
          vignetteStrength: shaderCfg.vignetteStrength,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Column(
                children: <Widget>[
                  // Top studio bar: explicit collapse button (never swipe-dismiss)
                  Row(
                    children: <Widget>[
                      AziIconButton(
                        icon: AziIconKind.chevronDown,
                        semanticsLabel: 'Свернуть плеер',
                        backgroundColor: colors.panel.withValues(alpha: 0.45),
                        borderColor: colors.hairline,
                        onPressed: _collapse,
                      ),
                      Expanded(
                        child: Column(
                          children: <Widget>[
                            Text(
                              _showLyrics ? 'КАРАОКЕ · SYNCLRC' : 'СЕЙЧАС ИГРАЕТ',
                              style: type.caption.copyWith(
                                letterSpacing: 1.4,
                                fontSize: 10.5,
                                color: colors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              track.album.isNotEmpty ? track.album : 'Azi Studio',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: type.caption.copyWith(color: colors.textPrimary),
                            ),
                          ],
                        ),
                      ),
                      AziIconButton(
                        icon: AziIconKind.lyrics,
                        semanticsLabel: _showLyrics ? 'Скрыть текст' : 'Текст песни',
                        color: _showLyrics ? colors.accent : colors.textPrimary,
                        backgroundColor: _showLyrics
                            ? colors.accent.withValues(alpha: 0.16)
                            : colors.panel.withValues(alpha: 0.45),
                        borderColor: _showLyrics
                            ? colors.accent.withValues(alpha: 0.4)
                            : colors.hairline,
                        onPressed: _toggleLyrics,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Center stage: seamless animated transition between artwork & fullscreen karaoke
                  Expanded(
                    child: AnimatedBuilder(
                      animation: _lyricsCtrl,
                      builder: (context, _) {
                        final lp = _lyricsCtrl.value;
                        if (lp < 0.02) {
                          return _buildArtworkStage(track, colors, type);
                        }
                        if (lp > 0.98) {
                          return _buildKaraokeStage(track, posMs, colors, type);
                        }
                        return Stack(
                          fit: StackFit.expand,
                          children: <Widget>[
                            Opacity(
                              opacity: (1.0 - lp).clamp(0.0, 1.0),
                              child: Transform.scale(
                                scale: 1.0 - lp * 0.08,
                                child: _buildArtworkStage(track, colors, type),
                              ),
                            ),
                            Opacity(
                              opacity: lp.clamp(0.0, 1.0),
                              child: Transform.translate(
                                offset: Offset(0, (1.0 - lp) * 28.0),
                                child: _buildKaraokeStage(track, posMs, colors, type),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Bottom player deck (RepaintBoundary isolated)
                  RepaintBoundary(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (!_showLyrics) ...<Widget>[
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      track.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: type.titleLg,
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      track.artist,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: type.body.copyWith(
                                        color: colors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              AziIconButton(
                                icon: isFav
                                    ? AziIconKind.heartFilled
                                    : AziIconKind.heart,
                                semanticsLabel: 'В избранное',
                                color: isFav ? colors.accent : colors.textSecondary,
                                onPressed: () =>
                                    widget.bridge.toggleFavorite(track.trackKey),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                        ],
                        AziScrubber(
                          value: progress,
                          activeColor: colors.accent,
                          trackColor: colors.hairlineStrong,
                          onChanged: (v) {
                            setState(() {
                              _isDraggingSeek = true;
                              _dragSeekFraction = v;
                            });
                          },
                          onChangeEnd: (v) {
                            final targetMs = (v * durMs).round();
                            setState(() {
                              _isDraggingSeek = false;
                              _lastBridgePosMs = targetMs;
                              _displayPosMs = targetMs.toDouble();
                              _lastPosTimestamp = DateTime.now();
                            });
                            widget.bridge.seekTo(targetMs);
                          },
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: <Widget>[
                              Text(formatDurationMs(posMs), style: type.monoTimer),
                              Text(track.qualityLabel, style: type.caption.copyWith(fontSize: 10.5)),
                              Text(
                                formatRemainingMs(posMs, durMs),
                                style: type.monoTimer,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            AziIconButton(
                              icon: AziIconKind.shuffle,
                              semanticsLabel: 'Перемешать',
                              color: pb.shuffleEnabled
                                  ? colors.accent
                                  : colors.textMuted,
                              onPressed: () => widget.bridge.toggleShuffle(),
                            ),
                            AziIconButton(
                              icon: AziIconKind.prev,
                              iconSize: 24,
                              semanticsLabel: 'Предыдущий трек',
                              onPressed: () => widget.bridge.skipPrevious(),
                            ),
                            AziSpringPress(
                              onTap: () => widget.bridge.togglePlayPause(),
                              child: Container(
                                width: 68,
                                height: 68,
                                decoration: BoxDecoration(
                                  color: colors.accent,
                                  borderRadius: BorderRadius.circular(22),
                                  boxShadow: <BoxShadow>[
                                    BoxShadow(
                                      color: colors.accent.withValues(alpha: 0.32),
                                      blurRadius: 24,
                                      offset: const Offset(0, 6),
                                    ),
                                  ],
                                ),
                                alignment: Alignment.center,
                                child: AziIcon(
                                  pb.isPlaying
                                      ? AziIconKind.pause
                                      : AziIconKind.play,
                                  size: 28,
                                  color: colors.onAccent,
                                ),
                              ),
                            ),
                            AziIconButton(
                              icon: AziIconKind.next,
                              iconSize: 24,
                              semanticsLabel: 'Следующий трек',
                              onPressed: () => widget.bridge.skipNext(),
                            ),
                            AziIconButton(
                              icon: pb.repeatMode == 1
                                  ? AziIconKind.repeatOne
                                  : AziIconKind.repeat,
                              semanticsLabel: 'Повтор',
                              color: pb.repeatMode > 0
                                  ? colors.accent
                                  : colors.textMuted,
                              onPressed: () => widget.bridge.cycleRepeatMode(),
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
        ),
      ),
    );
  }

  Widget _buildArtworkStage(
    AudioTrackItem track,
    AziStudioColors colors,
    AziStudioTypography type,
  ) {
    final isPlaying = widget.bridge.state.playback.isPlaying;
    return Center(
      child: GestureDetector(
        onHorizontalDragUpdate: (d) {
          setState(() {
            _artDragDx = (_artDragDx + d.delta.dx).clamp(-120.0, 120.0);
          });
        },
        onHorizontalDragEnd: (_) {
          if (_artDragDx < -56) {
            widget.bridge.skipNext();
          } else if (_artDragDx > 56) {
            widget.bridge.skipPrevious();
          }
          setState(() => _artDragDx = 0.0);
        },
        child: AnimatedScale(
          scale: isPlaying ? 1.0 : 0.92,
          duration: const Duration(milliseconds: 380),
          curve: AziSprings.smoothOut,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: AziSprings.smoothOut,
            transform: Matrix4.translationValues(_artDragDx * 0.45, 0, 0),
            constraints: const BoxConstraints(maxWidth: 340, maxHeight: 340),
            child: AspectRatio(
              aspectRatio: 1.0,
              child: Container(
                decoration: BoxDecoration(
                  color: colors.panelElevated,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: colors.hairlineStrong),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: Color(_palette.dominantArgb).withValues(alpha: 0.45),
                      blurRadius: 46,
                      spreadRadius: -6,
                      offset: const Offset(0, 16),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: _artBytes != null && _artBytes!.isNotEmpty
                    ? Image.memory(
                        _artBytes!,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                        errorBuilder: (_, __, ___) => _artworkFallback(colors),
                      )
                    : _artworkFallback(colors),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _artworkFallback(AziStudioColors colors) {
    return Center(
      child: AziIcon(
        AziIconKind.music,
        size: 64,
        color: colors.textMuted,
      ),
    );
  }

  Widget _buildKaraokeStage(
    AudioTrackItem track,
    int posMs,
    AziStudioColors colors,
    AziStudioTypography type,
  ) {
    return Column(
      children: <Widget>[
        // Compact header strip showing miniature cover + title smoothly above karaoke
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
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: _artBytes != null && _artBytes!.isNotEmpty
                      ? Image.memory(_artBytes!, fit: BoxFit.cover)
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
              const SizedBox(width: 10),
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
        const SizedBox(height: 10),
        Expanded(
          child: _loadingLyrics
              ? Center(
                  child: Text(
                    'Загрузка SyncLRC…',
                    style: type.body.copyWith(color: colors.textSecondary),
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
                        final fs = _fadeShader;
                        if (fs != null) {
                          fs
                            ..setFloat(0, bounds.width)
                            ..setFloat(1, bounds.height)
                            ..setFloat(2, 0.14)
                            ..setFloat(3, 0.18);
                          return fs;
                        }
                        return const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: <double>[0.0, 0.14, 0.82, 1.0],
                          colors: <Color>[
                            Color(0x00FFFFFF),
                            Color(0xFFFFFFFF),
                            Color(0xFFFFFFFF),
                            Color(0x00FFFFFF),
                          ],
                        ).createShader(bounds);
                      },
                      child: ListView.builder(
                        controller: _lyricsScrollCtrl,
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.symmetric(vertical: 84),
                        itemCount: _lyrics!.lines.length,
                        itemBuilder: (context, idx) {
                          final LyricLine line = _lyrics!.lines[idx];
                          final isPlain = _lyrics!.mode == 'plain';
                          final isActive = !isPlain && idx == _activeLineIndex;
                          final isPast = !isPlain &&
                              _activeLineIndex >= 0 &&
                              idx < _activeLineIndex;
                          final key = _lineKeys.putIfAbsent(idx, GlobalKey.new);

                          return GestureDetector(
                            key: key,
                            behavior: HitTestBehavior.opaque,
                            onTap: isPlain
                                ? null
                                : () {
                                    HapticFeedback.selectionClick();
                                    widget.bridge.seekTo(line.startMs);
                                    _lastBridgePosMs = line.startMs;
                                    _displayPosMs = line.startMs.toDouble();
                                    _lastPosTimestamp = DateTime.now();
                                    setState(() => _activeLineIndex = idx);
                                  },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 11,
                                horizontal: 6,
                              ),
                              child: RepaintBoundary(
                                child: AnimatedOpacity(
                                  duration: const Duration(milliseconds: 260),
                                  curve: AziSprings.smoothOut,
                                  opacity: isPlain
                                      ? 0.90
                                      : isActive
                                          ? 1.0
                                          : isPast
                                              ? 0.42
                                              : 0.34,
                                  child: _FixedGeometryKaraokeLine(
                                    line: line,
                                    posMs: posMs,
                                    isActive: isActive,
                                    isPast: isPast,
                                    isPlain: isPlain,
                                    colors: colors,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
        ),
      ],
    );
  }
}

/// Renders a SyncLRC line with STRICTLY FIXED word geometry.
/// Unlike the previous AnimatedContainer padding/border approach, words NEVER
/// shift width or jump lines during karaoke progression — only a smooth
/// horizontal ShaderMask fill and tiny vertical lift animate at 60/120fps.
class _FixedGeometryKaraokeLine extends StatelessWidget {
  const _FixedGeometryKaraokeLine({
    required this.line,
    required this.posMs,
    required this.isActive,
    required this.isPast,
    required this.isPlain,
    required this.colors,
  });

  final LyricLine line;
  final int posMs;
  final bool isActive;
  final bool isPast;
  final bool isPlain;
  final AziStudioColors colors;

  @override
  Widget build(BuildContext context) {
    final baseStyle = TextStyle(
      fontFamily: 'PlusJakartaSans',
      fontSize: isPlain ? 20 : 25,
      height: 1.28,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.45,
      color: colors.textPrimary,
    );

    if (isPlain || line.words.isEmpty) {
      return Text(
        line.text,
        style: baseStyle.copyWith(
          color: isActive ? colors.accent : colors.textPrimary,
        ),
      );
    }

    return Wrap(
      spacing: 7,
      runSpacing: 4,
      children: line.words.map<Widget>((LyricWord word) {
        final int dur = math.max<int>(word.endMs - word.startMs, 1);
        final double progress = isPast
            ? 1.0
            : isActive
                ? ((posMs - word.startMs) / dur).clamp(0.0, 1.0)
                : 0.0;
        final bool isCurrentWord =
            isActive && posMs >= word.startMs && posMs <= word.endMs;
        final double liftY = isCurrentWord ? -2.0 : 0.0;

        return Transform.translate(
          offset: Offset(0, liftY),
          child: ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: (bounds) {
              if (progress <= 0.0) {
                return LinearGradient(
                  colors: <Color>[colors.textPrimary, colors.textPrimary],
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
