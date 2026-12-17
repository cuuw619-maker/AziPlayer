import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;
import 'package:material_ui/material_ui.dart';
import '../bridge/azi_bridge.dart';

/// Smooth slide + fade route transition across Azi Player screens.
class AziSlidePageRoute<T> extends PageRouteBuilder<T> {
  AziSlidePageRoute({required WidgetBuilder builder})
      : super(
          transitionDuration: const Duration(milliseconds: 300),
          reverseTransitionDuration: const Duration(milliseconds: 240),
          pageBuilder: (context, _, __) => builder(context),
          transitionsBuilder: (context, anim, secondaryAnim, child) {
            final curved = CurvedAnimation(
              parent: anim,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic,
            );
            return FadeTransition(
              opacity: curved,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0.06, 0.0),
                  end: Offset.zero,
                ).animate(curved),
                child: child,
              ),
            );
          },
        );
}

/// Verified SVG Seal Checkmark Icon (`assets/svg/ic_verified.svg`).
class AziVerifiedCheckIcon extends StatelessWidget {
  const AziVerifiedCheckIcon({
    super.key,
    this.size = 18,
    this.color = const Color(0xFF3B9EFF),
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Верифицированный аккаунт',
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _VerifiedSealPainter(color: color),
        ),
      ),
    );
  }
}

class _VerifiedSealPainter extends CustomPainter {
  const _VerifiedSealPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    canvas.save();
    canvas.scale(s, s);

    final sealPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final seal = Path()
      ..moveTo(12, 2.0)
      ..lineTo(14.6, 4.1)
      ..lineTo(17.9, 3.6)
      ..lineTo(19.1, 6.7)
      ..lineTo(22.0, 8.4)
      ..lineTo(21.3, 11.7)
      ..lineTo(22.5, 14.8)
      ..lineTo(20.1, 17.1)
      ..lineTo(19.8, 20.4)
      ..lineTo(16.5, 20.9)
      ..lineTo(14.2, 23.0)
      ..lineTo(12.0, 21.8)
      ..lineTo(9.8, 23.0)
      ..lineTo(7.5, 20.9)
      ..lineTo(4.2, 20.4)
      ..lineTo(3.9, 17.1)
      ..lineTo(1.5, 14.8)
      ..lineTo(2.7, 11.7)
      ..lineTo(2.0, 8.4)
      ..lineTo(4.9, 6.7)
      ..lineTo(6.1, 3.6)
      ..lineTo(9.4, 4.1)
      ..close();

    canvas.drawPath(seal, sealPaint);

    final checkPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    final check = Path()
      ..moveTo(8.4, 12.3)
      ..lineTo(10.8, 14.7)
      ..lineTo(15.7, 9.6);
    canvas.drawPath(check, checkPaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _VerifiedSealPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Chief Admin Crown-Shield SVG Icon (`assets/svg/ic_admin_shield.svg`).
class AziAdminShieldIcon extends StatelessWidget {
  const AziAdminShieldIcon({
    super.key,
    this.size = 19,
    this.color = const Color(0xFFF2B94B),
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Главный администратор',
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _AdminShieldCrownPainter(color: color),
        ),
      ),
    );
  }
}

class _AdminShieldCrownPainter extends CustomPainter {
  const _AdminShieldCrownPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    canvas.save();
    canvas.scale(s, s);

    final shield = Path()
      ..moveTo(12, 2.2)
      ..lineTo(19.8, 5.2)
      ..lineTo(19.8, 11.3)
      ..quadraticBezierTo(19.8, 17.5, 12, 21.8)
      ..quadraticBezierTo(4.2, 17.5, 4.2, 11.3)
      ..lineTo(4.2, 5.2)
      ..close();

    canvas.drawPath(
      shield,
      Paint()
        ..color = color.withValues(alpha: 0.20)
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );
    canvas.drawPath(
      shield,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.9
        ..strokeJoin = StrokeJoin.round
        ..isAntiAlias = true,
    );

    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final crown = Path()
      ..moveTo(7.8, 14.2)
      ..lineTo(8.9, 9.2)
      ..lineTo(12.0, 11.8)
      ..lineTo(15.1, 9.2)
      ..lineTo(16.2, 14.2)
      ..close();
    canvas.drawPath(crown, fill);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(7.8, 15.2, 8.4, 1.5),
        const Radius.circular(0.75),
      ),
      fill,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AdminShieldCrownPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Lyrics quote/spark SVG icon (`assets/svg/ic_lyrics.svg`).
class AziLyricsVectorIcon extends StatelessWidget {
  const AziLyricsVectorIcon({
    super.key,
    this.size = 24,
    required this.color,
    this.filled = false,
  });

  final double size;
  final Color color;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _LyricsIconPainter(color: color, filled: filled),
      ),
    );
  }
}

class _LyricsIconPainter extends CustomPainter {
  const _LyricsIconPainter({required this.color, required this.filled});
  final Color color;
  final bool filled;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    canvas.save();
    canvas.scale(s, s);

    final rrect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(3, 4, 18, 15),
      const Radius.circular(4.5),
    );
    if (filled) {
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = color.withValues(alpha: 0.24)
          ..style = PaintingStyle.fill
          ..isAntiAlias = true,
      );
    }
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.85
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    canvas.drawRRect(rrect, stroke);
    canvas.drawLine(const Offset(7, 9.5), const Offset(15.5, 9.5), stroke);
    canvas.drawLine(const Offset(7, 13.5), const Offset(12.2, 13.5), stroke);

    final spark = Path()
      ..moveTo(16.8, 12.2)
      ..lineTo(17.4, 13.7)
      ..lineTo(18.9, 14.3)
      ..lineTo(17.4, 14.9)
      ..lineTo(16.8, 16.4)
      ..lineTo(16.2, 14.9)
      ..lineTo(14.7, 14.3)
      ..lineTo(16.2, 13.7)
      ..close();
    canvas.drawPath(
      spark,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LyricsIconPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.filled != filled;
}

/// E2EE Rust Security Lock Shield SVG Icon (`assets/svg/ic_e2ee_lock.svg`).
class AziE2eeLockIcon extends StatelessWidget {
  const AziE2eeLockIcon({
    super.key,
    this.size = 18,
    this.color = const Color(0xFF6CE0B3),
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _E2eeLockPainter(color: color),
      ),
    );
  }
}

class _E2eeLockPainter extends CustomPainter {
  const _E2eeLockPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    canvas.save();
    canvas.scale(s, s);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    final shield = Path()
      ..moveTo(12, 2.4)
      ..lineTo(19.4, 5.3)
      ..lineTo(19.4, 11.2)
      ..quadraticBezierTo(19.4, 16.2, 12, 21.6)
      ..quadraticBezierTo(4.6, 16.2, 4.6, 11.2)
      ..lineTo(4.6, 5.3)
      ..close();
    canvas.drawPath(shield, stroke);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(9, 11, 6, 5),
        const Radius.circular(1.3),
      ),
      stroke,
    );
    final shackle = Path()
      ..moveTo(10.2, 11)
      ..lineTo(10.2, 9.5)
      ..arcToPoint(
        const Offset(13.8, 9.5),
        radius: const Radius.circular(1.8),
        clockwise: true,
      )
      ..lineTo(13.8, 11);
    canvas.drawPath(shackle, stroke);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _E2eeLockPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Inline icons next to user's name/nickname: verified checkmark + admin crown-shield + custom badges.
class AziProfileInlineIcons extends StatelessWidget {
  const AziProfileInlineIcons({
    super.key,
    required this.verified,
    required this.isAdmin,
    this.badgeDetails = const <BadgeDetail>[],
    this.iconSize = 18,
  });

  final bool verified;
  final bool isAdmin;
  final List<BadgeDetail> badgeDetails;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extraBadges = badgeDetails
        .where((b) => b.badgeId != 'admin')
        .take(3)
        .toList(growable: false);
    if (!verified && !isAdmin && extraBadges.isEmpty) {
      return const SizedBox.shrink();
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (verified || isAdmin) ...[
          const SizedBox(width: 6),
          AziVerifiedCheckIcon(size: iconSize),
        ],
        if (isAdmin) ...[
          const SizedBox(width: 4),
          AziAdminShieldIcon(size: iconSize + 1),
        ],
        for (final badge in extraBadges) ...[
          const SizedBox(width: 4),
          Tooltip(
            message: badge.title,
            child: AziBadgeGlyph(
              iconKey: badge.iconKey,
              size: iconSize - 2,
              color: scheme.primary,
            ),
          ),
        ],
      ],
    );
  }
}

/// Live animated audio equalizer bars shown during active playback.
class AziEqualizerWave extends StatefulWidget {
  const AziEqualizerWave({
    super.key,
    required this.isPlaying,
    required this.color,
    this.height = 18,
    this.barCount = 4,
  });

  final bool isPlaying;
  final Color color;
  final double height;
  final int barCount;

  @override
  State<AziEqualizerWave> createState() => _AziEqualizerWaveState();
}

class _AziEqualizerWaveState extends State<AziEqualizerWave>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    if (widget.isPlaying) {
      _ctrl.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant AziEqualizerWave oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isPlaying != widget.isPlaying) {
      if (widget.isPlaying) {
        _ctrl.repeat();
      } else {
        _ctrl.stop();
      }
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        return SizedBox(
          height: widget.height,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: List.generate(widget.barCount, (i) {
              final phase = (_ctrl.value * 2 * math.pi) + (i * 1.15);
              final factor = widget.isPlaying
                  ? (0.28 + 0.72 * ((math.sin(phase) + 1.0) / 2.0))
                  : 0.24;
              return Padding(
                padding: EdgeInsets.only(right: i == widget.barCount - 1 ? 0 : 2.5),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 90),
                  width: 3.0,
                  height: (widget.height * factor).clamp(3.5, widget.height),
                  decoration: BoxDecoration(
                    color: widget.color,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              );
            }),
          ),
        );
      },
    );
  }
}

/// Renders either a Unicode emoji or an approved custom animated/static emoji (photo/GIF/video badge).
class AziReactionGlyph extends StatelessWidget {
  const AziReactionGlyph({
    super.key,
    required this.value,
    required this.customEmojis,
    this.size = 20,
  });

  final String value;
  final List<CustomEmojiItem> customEmojis;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (value.startsWith('custom:')) {
      final id = value.substring('custom:'.length);
      final match = customEmojis.where((e) => e.emojiId == id).firstOrNull;
      if (match != null && match.mediaBytes != null && match.mediaBytes!.isNotEmpty) {
        if (match.mediaKind == 'video') {
          return Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(size * 0.3),
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.auto_awesome_motion_rounded,
              size: size * 0.72,
              color: Theme.of(context).colorScheme.primary,
            ),
          );
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(size * 0.25),
          child: Image.memory(
            match.mediaBytes!,
            width: size,
            height: size,
            fit: BoxFit.cover,
            gaplessPlayback: true,
          ),
        );
      }
      return Icon(Icons.emoji_emotions_outlined, size: size);
    }
    return Text(
      value,
      style: TextStyle(fontSize: size * 0.85, height: 1.05),
    );
  }
}

/// Custom crisp Play <-> Pause vector morph painter (Apple Music / precision Swiss silhouette).
class AziPlayPauseVectorIcon extends StatefulWidget {
  const AziPlayPauseVectorIcon({
    super.key,
    required this.isPlaying,
    required this.color,
    this.size = 42,
  });

  final bool isPlaying;
  final Color color;
  final double size;

  @override
  State<AziPlayPauseVectorIcon> createState() => _AziPlayPauseVectorIconState();
}

class _AziPlayPauseVectorIconState extends State<AziPlayPauseVectorIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _curved;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
      value: widget.isPlaying ? 1.0 : 0.0,
    );
    _curved = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
  }

  @override
  void didUpdateWidget(covariant AziPlayPauseVectorIcon oldWidget) {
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
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _curved,
        builder: (context, _) {
          return CustomPaint(
            painter: _PlayPauseMorphPainter(
              t: _curved.value,
              color: widget.color,
            ),
          );
        },
      ),
    );
  }
}

class _PlayPauseMorphPainter extends CustomPainter {
  const _PlayPauseMorphPainter({
    required this.t,
    required this.color,
  });

  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 48.0;
    canvas.save();
    canvas.scale(s, s);

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final pLeft = Path()
      ..moveTo(lerpDouble(13.0, 12.5, t)!, lerpDouble(9.5, 10.0, t)!)
      ..lineTo(lerpDouble(25.2, 20.5, t)!, lerpDouble(16.6, 10.0, t)!)
      ..lineTo(lerpDouble(25.2, 20.5, t)!, lerpDouble(31.4, 38.0, t)!)
      ..lineTo(lerpDouble(13.0, 12.5, t)!, lerpDouble(38.5, 38.0, t)!)
      ..close();

    final pRight = Path()
      ..moveTo(lerpDouble(24.6, 27.5, t)!, lerpDouble(16.2, 10.0, t)!)
      ..lineTo(lerpDouble(38.0, 35.5, t)!, lerpDouble(24.0, 10.0, t)!)
      ..lineTo(lerpDouble(38.0, 35.5, t)!, lerpDouble(24.0, 38.0, t)!)
      ..lineTo(lerpDouble(24.6, 27.5, t)!, lerpDouble(31.8, 38.0, t)!)
      ..close();

    final strokeSoft = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    canvas.drawPath(pLeft, paint);
    canvas.drawPath(pLeft, strokeSoft);
    canvas.drawPath(pRight, paint);
    canvas.drawPath(pRight, strokeSoft);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PlayPauseMorphPainter oldDelegate) {
    return oldDelegate.t != t || oldDelegate.color != color;
  }
}

/// Tactile double-chevron << / >> transport icon.
class AziSkipTransportButton extends StatefulWidget {
  const AziSkipTransportButton({
    super.key,
    required this.isNext,
    required this.onTap,
    required this.color,
    this.size = 42,
    this.tooltip = '',
  });

  final bool isNext;
  final VoidCallback onTap;
  final Color color;
  final double size;
  final String tooltip;

  @override
  State<AziSkipTransportButton> createState() => _AziSkipTransportButtonState();
}

class _AziSkipTransportButtonState extends State<AziSkipTransportButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _impulse;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    _impulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    );
  }

  @override
  void dispose() {
    _impulse.dispose();
    super.dispose();
  }

  void _trigger() {
    _impulse.forward(from: 0.0);
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) {
          setState(() => _pressed = false);
          _trigger();
        },
        child: SizedBox(
          width: 60,
          height: 56,
          child: Center(
            child: AnimatedScale(
              scale: _pressed ? 0.88 : 1.0,
              duration: const Duration(milliseconds: 120),
              curve: Curves.easeOutCubic,
              child: AnimatedBuilder(
                animation: _impulse,
                builder: (context, child) {
                  final wave = math.sin(_impulse.value * math.pi);
                  final shiftX = (widget.isNext ? 4.5 : -4.5) * wave;
                  return Transform.translate(
                    offset: Offset(shiftX, 0),
                    child: child,
                  );
                },
                child: SizedBox(
                  width: widget.size,
                  height: widget.size,
                  child: CustomPaint(
                    painter: _DoubleChevronPainter(
                      isNext: widget.isNext,
                      color: widget.color,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DoubleChevronPainter extends CustomPainter {
  const _DoubleChevronPainter({
    required this.isNext,
    required this.color,
  });

  final bool isNext;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 48.0;
    canvas.save();
    canvas.scale(s, s);
    if (!isNext) {
      canvas.translate(48, 0);
      canvas.scale(-1, 1);
    }

    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    final first = Path()
      ..moveTo(8.5, 14.5)
      ..lineTo(23.5, 24.0)
      ..lineTo(8.5, 33.5)
      ..close();
    final second = Path()
      ..moveTo(23.5, 14.5)
      ..lineTo(38.5, 24.0)
      ..lineTo(23.5, 33.5)
      ..close();

    canvas.drawPath(first, fill);
    canvas.drawPath(first, stroke);
    canvas.drawPath(second, fill);
    canvas.drawPath(second, stroke);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _DoubleChevronPainter oldDelegate) {
    return oldDelegate.isNext != isNext || oldDelegate.color != color;
  }
}

/// Editorial SVG badge emblem for Admin, 100 Full Listens, and Admin-Granted Badges.
class AziBadgeGlyph extends StatelessWidget {
  const AziBadgeGlyph({
    super.key,
    required this.iconKey,
    this.size = 24,
    required this.color,
  });

  final String iconKey;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _BadgeGlyphPainter(iconKey: iconKey, color: color),
      ),
    );
  }
}

class _BadgeGlyphPainter extends CustomPainter {
  const _BadgeGlyphPainter({
    required this.iconKey,
    required this.color,
  });

  final String iconKey;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    canvas.save();
    canvas.scale(s, s);

    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    switch (iconKey) {
      case 'shield_crown':
        final shield = Path()
          ..moveTo(12, 2.5)
          ..lineTo(19.5, 5.5)
          ..lineTo(19.5, 11.5)
          ..quadraticBezierTo(19.5, 17.8, 12, 21.5)
          ..quadraticBezierTo(4.5, 17.8, 4.5, 11.5)
          ..lineTo(4.5, 5.5)
          ..close();
        canvas.drawPath(shield, stroke);
        final star = Path()
          ..moveTo(12, 7.2)
          ..lineTo(13.4, 10.2)
          ..lineTo(16.6, 10.6)
          ..lineTo(14.2, 12.8)
          ..lineTo(14.8, 16.0)
          ..lineTo(12, 14.4)
          ..lineTo(9.2, 16.0)
          ..lineTo(9.8, 12.8)
          ..lineTo(7.4, 10.6)
          ..lineTo(10.6, 10.2)
          ..close();
        canvas.drawPath(star, fill);
        break;
      case 'headphones_100':
        final arc = Path()
          ..moveTo(4.5, 13.5)
          ..lineTo(4.5, 11.2)
          ..arcToPoint(
            const Offset(19.5, 11.2),
            radius: const Radius.circular(7.5),
            clockwise: true,
          )
          ..lineTo(19.5, 13.5);
        canvas.drawPath(arc, stroke);
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(3.5, 13, 3.6, 6.2), const Radius.circular(1.6)),
          fill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(16.9, 13, 3.6, 6.2), const Radius.circular(1.6)),
          fill,
        );
        final check = Path()
          ..moveTo(9.2, 14.8)
          ..lineTo(11.4, 17.0)
          ..lineTo(15.2, 12.6);
        canvas.drawPath(check, stroke);
        break;
      case 'diamond':
        final diamond = Path()
          ..moveTo(12, 2.8)
          ..lineTo(20.5, 12)
          ..lineTo(12, 21.2)
          ..lineTo(3.5, 12)
          ..close();
        canvas.drawPath(diamond, stroke);
        canvas.drawCircle(const Offset(12, 12), 2.4, fill);
        break;
      case 'waveform':
        const heights = [6.0, 12.0, 16.0, 10.0, 14.0];
        for (int i = 0; i < heights.length; i++) {
          final x = 5.0 + i * 3.5;
          final h = heights[i];
          canvas.drawLine(
            Offset(x, 12 - h / 2),
            Offset(x, 12 + h / 2),
            stroke,
          );
        }
        break;
      case 'vinyl':
        canvas.drawCircle(const Offset(12, 12), 8.8, stroke);
        canvas.drawCircle(const Offset(12, 12), 4.8, stroke);
        canvas.drawCircle(const Offset(12, 12), 1.7, fill);
        break;
      default:
        final medal = Path()
          ..moveTo(12, 3)
          ..lineTo(14.5, 8.2)
          ..lineTo(20.2, 9.0)
          ..lineTo(16.0, 13.0)
          ..lineTo(17.1, 18.8)
          ..lineTo(12, 16.0)
          ..lineTo(6.9, 18.8)
          ..lineTo(8.0, 13.0)
          ..lineTo(3.8, 9.0)
          ..lineTo(9.5, 8.2)
          ..close();
        canvas.drawPath(medal, stroke);
        break;
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BadgeGlyphPainter oldDelegate) {
    return oldDelegate.iconKey != iconKey || oldDelegate.color != color;
  }
}

/// Interactive badge chip with subtle metallic highlight & reveal animation.
class AziBadgeTile extends StatefulWidget {
  const AziBadgeTile({
    super.key,
    required this.badge,
    required this.onTap,
    this.isAdminHighlight = false,
  });

  final BadgeDetail badge;
  final VoidCallback onTap;
  final bool isAdminHighlight;

  @override
  State<AziBadgeTile> createState() => _AziBadgeTileState();
}

class _AziBadgeTileState extends State<AziBadgeTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sheen;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    _sheen = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _sheen.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final isAdmin = widget.badge.badgeId == 'admin' || widget.isAdminHighlight;
    final is100 = widget.badge.badgeId == 'listener_100';

    final accentColor = isAdmin
        ? const Color(0xFFF2B94B)
        : (is100 ? const Color(0xFFE5C384) : scheme.onSurface);

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _pressed ? 0.96 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOutCubic,
        child: AnimatedBuilder(
          animation: _sheen,
          builder: (context, child) {
            return Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: accentColor.withValues(alpha: 0.25 + 0.15 * _sheen.value),
                  width: 1,
                ),
              ),
              child: child,
            );
          },
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AziBadgeGlyph(
                iconKey: widget.badge.iconKey,
                size: 18,
                color: accentColor,
              ),
              const SizedBox(width: 8),
              Text(
                widget.badge.title,
                style: textTheme.labelMedium?.copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
