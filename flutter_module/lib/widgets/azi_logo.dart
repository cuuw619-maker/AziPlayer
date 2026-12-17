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

/// Crisp physical press wrapper (subtle inward micro-press instead of ballooning glow).
class AziSpringTap extends StatefulWidget {
  const AziSpringTap({
    super.key,
    required this.onTap,
    required this.child,
    this.pressedScale = 0.95,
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
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}
