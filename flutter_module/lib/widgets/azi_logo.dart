import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import '../bridge/azi_bridge.dart';

class AziLogoMark extends StatelessWidget {
  const AziLogoMark({
    super.key,
    this.size = 44,
    this.primaryColor,
  });

  final double size;
  final Color? primaryColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _AziLogoPainter(
          strokeColor: primaryColor ?? scheme.onSurface,
        ),
      ),
    );
  }
}

class _AziLogoPainter extends CustomPainter {
  const _AziLogoPainter({
    required this.strokeColor,
  });

  final Color strokeColor;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 48.0;
    canvas.save();
    canvas.scale(scale, scale);

    final arcPaint = Paint()
      ..color = strokeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.butt;

    final arcPath = Path()
      ..moveTo(24, 5)
      ..arcToPoint(
        const Offset(7.6, 33.5),
        radius: const Radius.circular(19),
        largeArc: true,
        clockwise: true,
      );
    canvas.drawPath(arcPath, arcPaint);

    final fillPaint = Paint()
      ..color = strokeColor
      ..style = PaintingStyle.fill;

    final chevronPath = Path()
      ..moveTo(24, 11)
      ..lineTo(35.5, 35)
      ..lineTo(30.8, 35)
      ..lineTo(24, 20.4)
      ..lineTo(17.2, 35)
      ..lineTo(12.5, 35)
      ..close();
    canvas.drawPath(chevronPath, fillPaint);

    canvas.drawRect(const Rect.fromLTWH(18.2, 26.8, 11.6, 3.0), fillPaint);

    final playPath = Path()
      ..moveTo(21.8, 31.2)
      ..lineTo(27.6, 34.4)
      ..lineTo(21.8, 37.6)
      ..close();
    canvas.drawPath(playPath, fillPaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AziLogoPainter oldDelegate) {
    return oldDelegate.strokeColor != strokeColor;
  }
}

class ArtworkBox extends StatefulWidget {
  const ArtworkBox({
    super.key,
    required this.bridge,
    required this.trackKey,
    required this.albumArtUri,
    required this.size,
    required this.borderRadius,
    this.isActive = false,
    this.iconSize = 24,
  });

  final AziBridgeController bridge;
  final String trackKey;
  final String? albumArtUri;
  final double size;
  final double borderRadius;
  final bool isActive;
  final double iconSize;

  @override
  State<ArtworkBox> createState() => _ArtworkBoxState();
}

class _ArtworkBoxState extends State<ArtworkBox> {
  Uint8List? _bytes;
  String? _loadedKey;

  @override
  void initState() {
    super.initState();
    _resolveArt();
  }

  @override
  void didUpdateWidget(covariant ArtworkBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trackKey != widget.trackKey ||
        oldWidget.albumArtUri != widget.albumArtUri) {
      _resolveArt();
    }
  }

  void _resolveArt() {
    final key = widget.trackKey.isNotEmpty
        ? widget.trackKey
        : (widget.albumArtUri ?? '');
    if (key.isEmpty) {
      _loadedKey = null;
      _bytes = null;
      return;
    }
    final cached = widget.bridge.getCachedArt(
      widget.trackKey,
      widget.albumArtUri,
    );
    if (cached != null) {
      _loadedKey = key;
      _bytes = cached;
      return;
    }
    _loadedKey = key;
    _bytes = null;
    widget.bridge.loadAlbumArt(widget.trackKey, widget.albumArtUri).then((data) {
      if (!mounted || _loadedKey != key) return;
      if (data != null && data.isNotEmpty) {
        setState(() => _bytes = data);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bytes = _bytes;

    return Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        color: widget.isActive
            ? scheme.primaryContainer
            : scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(widget.borderRadius),
      ),
      clipBehavior: Clip.antiAlias,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        switchInCurve: Curves.easeOutCubic,
        child: bytes != null
            ? Image.memory(
                bytes,
                key: ValueKey<String>(widget.trackKey),
                width: widget.size,
                height: widget.size,
                fit: BoxFit.cover,
                gaplessPlayback: true,
              )
            : Icon(
                widget.isActive
                    ? Icons.graphic_eq_rounded
                    : Icons.music_note_rounded,
                key: ValueKey<bool>(widget.isActive),
                size: widget.iconSize,
                color: widget.isActive
                    ? scheme.primary
                    : scheme.onSurfaceVariant,
              ),
      ),
    );
  }
}

/// Tactile button wrapper that smoothly expands/scales on press at 120Hz.
class AziSpringTap extends StatefulWidget {
  const AziSpringTap({
    super.key,
    required this.onTap,
    required this.child,
    this.pressedScale = 1.12,
  });

  final VoidCallback? onTap;
  final Widget child;
  final double pressedScale;

  @override
  State<AziSpringTap> createState() => _AziSpringTapState();
}

class _AziSpringTapState extends State<AziSpringTap> {
  bool _pressed = false;

  void _setPressed(bool v) {
    if (_pressed == v) return;
    setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: _pressed ? widget.pressedScale : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutBack,
        child: widget.child,
      ),
    );
  }
}

/// Smooth Play <-> Pause morphing button with AnimatedIcon and expanding squircle shape.
class AziMorphPlayButton extends StatefulWidget {
  const AziMorphPlayButton({
    super.key,
    required this.isPlaying,
    required this.onTap,
    this.compact = false,
  });

  final bool isPlaying;
  final VoidCallback onTap;
  final bool compact;

  @override
  State<AziMorphPlayButton> createState() => _AziMorphPlayButtonState();
}

class _AziMorphPlayButtonState extends State<AziMorphPlayButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _progress;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
      value: widget.isPlaying ? 1.0 : 0.0,
    );
    _progress = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void didUpdateWidget(covariant AziMorphPlayButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isPlaying != widget.isPlaying) {
      if (widget.isPlaying) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (widget.compact) {
      const baseSize = 48.0;
      return GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) {
          setState(() => _pressed = false);
          widget.onTap();
        },
        behavior: HitTestBehavior.opaque,
        child: AnimatedScale(
          scale: _pressed ? 1.14 : 1.0,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutBack,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            width: baseSize,
            height: baseSize,
            decoration: BoxDecoration(
              color: widget.isPlaying
                  ? scheme.primaryContainer
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(widget.isPlaying ? 15 : 24),
            ),
            alignment: Alignment.center,
            child: AnimatedIcon(
              icon: AnimatedIcons.play_pause,
              progress: _progress,
              size: 28,
              color: scheme.primary,
            ),
          ),
        ),
      );
    }

    final width = _pressed
        ? 84.0
        : (widget.isPlaying ? 80.0 : 72.0);
    final height = _pressed ? 76.0 : 72.0;
    final radius = _pressed
        ? 26.0
        : (widget.isPlaying ? 22.0 : 36.0);

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      child: Semantics(
        button: true,
        label: widget.isPlaying ? 'Пауза' : 'Воспроизвести',
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutBack,
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: scheme.primary,
            borderRadius: BorderRadius.circular(radius),
            boxShadow: [
              BoxShadow(
                color: scheme.primary.withValues(alpha: _pressed ? 0.34 : 0.18),
                blurRadius: _pressed ? 24 : 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: AnimatedIcon(
            icon: AnimatedIcons.play_pause,
            progress: _progress,
            size: 34,
            color: scheme.onPrimary,
          ),
        ),
      ),
    );
  }
}
