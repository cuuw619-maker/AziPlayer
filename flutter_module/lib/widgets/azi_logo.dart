import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import '../bridge/azi_bridge.dart';

class AziLogoMark extends StatelessWidget {
  const AziLogoMark({
    super.key,
    this.size = 44,
    this.accentColor,
    this.innerColor,
  });

  final double size;
  final Color? accentColor;
  final Color? innerColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _AziLogoPainter(
          accent: accentColor ?? scheme.primary,
          inner: innerColor ?? scheme.onSurface,
        ),
      ),
    );
  }
}

class _AziLogoPainter extends CustomPainter {
  const _AziLogoPainter({
    required this.accent,
    required this.inner,
  });

  final Color accent;
  final Color inner;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 48.0;
    canvas.save();
    canvas.scale(scale, scale);

    final arcPaint = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;

    final arcPath = Path()
      ..moveTo(24, 5)
      ..arcToPoint(
        const Offset(7.6, 33.5),
        radius: const Radius.circular(19),
        largeArc: true,
        clockwise: true,
      );
    canvas.drawPath(arcPath, arcPaint);

    final chevronPaint = Paint()
      ..color = accent
      ..style = PaintingStyle.fill;

    final chevronPath = Path()
      ..moveTo(24, 13)
      ..lineTo(34, 33.5)
      ..lineTo(29.5, 33.5)
      ..lineTo(24, 21.5)
      ..lineTo(18.5, 33.5)
      ..lineTo(14, 33.5)
      ..close();
    canvas.drawPath(chevronPath, chevronPaint);

    final playPaint = Paint()
      ..color = inner
      ..style = PaintingStyle.fill;

    final playPath = Path()
      ..moveTo(22, 26)
      ..lineTo(28, 29.5)
      ..lineTo(22, 33)
      ..close();
    canvas.drawPath(playPath, playPaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AziLogoPainter oldDelegate) {
    return oldDelegate.accent != accent || oldDelegate.inner != inner;
  }
}

class ArtworkBox extends StatefulWidget {
  const ArtworkBox({
    super.key,
    required this.bridge,
    required this.albumArtUri,
    required this.size,
    required this.borderRadius,
    this.isActive = false,
    this.iconSize = 24,
  });

  final AziBridgeController bridge;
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
  String? _loadedUri;

  @override
  void initState() {
    super.initState();
    _resolveArt();
  }

  @override
  void didUpdateWidget(covariant ArtworkBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.albumArtUri != widget.albumArtUri) {
      _resolveArt();
    }
  }

  void _resolveArt() {
    final uri = widget.albumArtUri;
    if (uri == null || uri.isEmpty) {
      _loadedUri = null;
      _bytes = null;
      return;
    }
    final cached = widget.bridge.getCachedArt(uri);
    if (cached != null) {
      _loadedUri = uri;
      _bytes = cached;
      return;
    }
    _loadedUri = uri;
    _bytes = null;
    widget.bridge.loadAlbumArt(uri).then((data) {
      if (!mounted || _loadedUri != uri) return;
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
                key: ValueKey<String>(widget.albumArtUri ?? 'art'),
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
