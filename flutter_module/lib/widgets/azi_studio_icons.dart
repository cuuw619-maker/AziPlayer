import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Crisp procedural vector icons painted directly on Canvas
/// so the Dark Studio WidgetsApp shell has zero Material icon dependency.
enum AziIconKind {
  music,
  chat,
  plugins,
  profile,
  play,
  pause,
  next,
  prev,
  shuffle,
  repeat,
  repeatOne,
  heart,
  heartFilled,
  lyrics,
  search,
  refresh,
  close,
  chevronDown,
  chevronRight,
  plus,
  trash,
  check,
  lock,
  phone,
  mic,
  micOff,
  speaker,
  shield,
  warning,
  settings,
  download,
  upload,
  copy,
  sliders,
  spark,
  sun,
  moon,
  verified,
  crown,
  send,
  arrowLeft,
  info,
}

class AziIcon extends StatelessWidget {
  const AziIcon(
    this.kind, {
    super.key,
    this.size = 20,
    this.color = const Color(0xFFF5F4F0),
    this.strokeWidth = 1.85,
  });

  final AziIconKind kind;
  final double size;
  final Color color;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _AziIconPainter(
          kind: kind,
          color: color,
          strokeWidth: strokeWidth,
        ),
      ),
    );
  }
}

class _AziIconPainter extends CustomPainter {
  const _AziIconPainter({
    required this.kind,
    required this.color,
    required this.strokeWidth,
  });

  final AziIconKind kind;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth * (s / 24.0)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    canvas.scale(s / 24.0, h / 24.0);

    switch (kind) {
      case AziIconKind.music:
        canvas.drawLine(const Offset(9, 17), const Offset(9, 5), paint);
        canvas.drawLine(const Offset(9, 5), const Offset(19, 3.5), paint);
        canvas.drawLine(const Offset(19, 3.5), const Offset(19, 15.5), paint);
        canvas.drawCircle(const Offset(6.5, 17.5), 2.5, paint);
        canvas.drawCircle(const Offset(16.5, 16), 2.5, paint);
        break;
      case AziIconKind.chat:
        final path = Path()
          ..moveTo(4, 6.5)
          ..quadraticBezierTo(4, 4, 6.5, 4)
          ..lineTo(17.5, 4)
          ..quadraticBezierTo(20, 4, 20, 6.5)
          ..lineTo(20, 14)
          ..quadraticBezierTo(20, 16.5, 17.5, 16.5)
          ..lineTo(10, 16.5)
          ..lineTo(5.5, 20)
          ..lineTo(6.2, 16.5)
          ..quadraticBezierTo(4, 16.2, 4, 14)
          ..close();
        canvas.drawPath(path, paint);
        break;
      case AziIconKind.plugins:
        // Architectural modular plug/block grid
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(3.5, 3.5, 7, 7), const Radius.circular(2)),
          paint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(13.5, 13.5, 7, 7), const Radius.circular(2)),
          paint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(3.5, 13.5, 7, 7), const Radius.circular(2)),
          paint,
        );
        canvas.drawLine(const Offset(17, 3.5), const Offset(17, 10.5), paint);
        canvas.drawLine(const Offset(13.5, 7), const Offset(20.5, 7), paint);
        break;
      case AziIconKind.profile:
        canvas.drawCircle(const Offset(12, 8.2), 3.7, paint);
        final body = Path()
          ..moveTo(5, 19.8)
          ..quadraticBezierTo(5, 14.5, 12, 14.5)
          ..quadraticBezierTo(19, 14.5, 19, 19.8);
        canvas.drawPath(body, paint);
        break;
      case AziIconKind.play:
        final p = Path()
          ..moveTo(7, 4.8)
          ..lineTo(19, 12)
          ..lineTo(7, 19.2)
          ..close();
        canvas.drawPath(p, fill);
        break;
      case AziIconKind.pause:
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(6.5, 5, 3.8, 14), const Radius.circular(1.4)),
          fill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(13.7, 5, 3.8, 14), const Radius.circular(1.4)),
          fill,
        );
        break;
      case AziIconKind.next:
        final p = Path()
          ..moveTo(5.5, 5.5)
          ..lineTo(14.5, 12)
          ..lineTo(5.5, 18.5)
          ..close();
        canvas.drawPath(p, fill);
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(16.2, 5.5, 2.5, 13), const Radius.circular(1)),
          fill,
        );
        break;
      case AziIconKind.prev:
        final p = Path()
          ..moveTo(18.5, 5.5)
          ..lineTo(9.5, 12)
          ..lineTo(18.5, 18.5)
          ..close();
        canvas.drawPath(p, fill);
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(5.3, 5.5, 2.5, 13), const Radius.circular(1)),
          fill,
        );
        break;
      case AziIconKind.shuffle:
        final p1 = Path()
          ..moveTo(3.5, 7)
          ..lineTo(8.5, 7)
          ..lineTo(15.5, 17)
          ..lineTo(20, 17);
        final p2 = Path()
          ..moveTo(3.5, 17)
          ..lineTo(8.5, 17)
          ..lineTo(11, 13.4);
        final p3 = Path()
          ..moveTo(13.2, 10.3)
          ..lineTo(15.5, 7)
          ..lineTo(20, 7);
        canvas.drawPath(p1, paint);
        canvas.drawPath(p2, paint);
        canvas.drawPath(p3, paint);
        canvas.drawLine(const Offset(18, 5), const Offset(20.5, 7), paint);
        canvas.drawLine(const Offset(18, 9), const Offset(20.5, 7), paint);
        canvas.drawLine(const Offset(18, 15), const Offset(20.5, 17), paint);
        canvas.drawLine(const Offset(18, 19), const Offset(20.5, 17), paint);
        break;
      case AziIconKind.repeat:
      case AziIconKind.repeatOne:
        final top = Path()
          ..moveTo(4, 11)
          ..lineTo(4, 8.5)
          ..quadraticBezierTo(4, 6.5, 6, 6.5)
          ..lineTo(19, 6.5);
        final bot = Path()
          ..moveTo(20, 13)
          ..lineTo(20, 15.5)
          ..quadraticBezierTo(20, 17.5, 18, 17.5)
          ..lineTo(5, 17.5);
        canvas.drawPath(top, paint);
        canvas.drawPath(bot, paint);
        canvas.drawLine(const Offset(16.8, 4.3), const Offset(19.2, 6.5), paint);
        canvas.drawLine(const Offset(16.8, 8.7), const Offset(19.2, 6.5), paint);
        canvas.drawLine(const Offset(7.2, 15.3), const Offset(4.8, 17.5), paint);
        canvas.drawLine(const Offset(7.2, 19.7), const Offset(4.8, 17.5), paint);
        if (kind == AziIconKind.repeatOne) {
          canvas.drawLine(const Offset(12, 9.6), const Offset(12, 14.4), paint);
        }
        break;
      case AziIconKind.heart:
      case AziIconKind.heartFilled:
        final p = Path()
          ..moveTo(12, 19.8)
          ..cubicTo(4.2, 14.8, 3, 9.2, 6.5, 6.2)
          ..cubicTo(9, 4.1, 11.4, 5.8, 12, 7.6)
          ..cubicTo(12.6, 5.8, 15, 4.1, 17.5, 6.2)
          ..cubicTo(21, 9.2, 19.8, 14.8, 12, 19.8)
          ..close();
        canvas.drawPath(p, kind == AziIconKind.heartFilled ? fill : paint);
        break;
      case AziIconKind.lyrics:
        canvas.drawLine(const Offset(4, 6.5), const Offset(20, 6.5), paint);
        canvas.drawLine(const Offset(4, 12), const Offset(15, 12), paint);
        canvas.drawLine(const Offset(4, 17.5), const Offset(11.5, 17.5), paint);
        canvas.drawCircle(const Offset(18.5, 16.5), 2.1, fill);
        break;
      case AziIconKind.search:
        canvas.drawCircle(const Offset(10.5, 10.5), 6.2, paint);
        canvas.drawLine(const Offset(15.2, 15.2), const Offset(20, 20), paint);
        break;
      case AziIconKind.refresh:
        canvas.drawArc(
          const Rect.fromLTWH(4.5, 4.5, 15, 15),
          -math.pi * 0.15,
          math.pi * 1.65,
          false,
          paint,
        );
        canvas.drawLine(const Offset(15.5, 4.5), const Offset(19.5, 6.2), paint);
        canvas.drawLine(const Offset(18.2, 10.2), const Offset(19.5, 6.2), paint);
        break;
      case AziIconKind.close:
        canvas.drawLine(const Offset(6, 6), const Offset(18, 18), paint);
        canvas.drawLine(const Offset(18, 6), const Offset(6, 18), paint);
        break;
      case AziIconKind.chevronDown:
        canvas.drawLine(const Offset(6, 9.5), const Offset(12, 15.5), paint);
        canvas.drawLine(const Offset(12, 15.5), const Offset(18, 9.5), paint);
        break;
      case AziIconKind.chevronRight:
        canvas.drawLine(const Offset(9.5, 6), const Offset(15.5, 12), paint);
        canvas.drawLine(const Offset(15.5, 12), const Offset(9.5, 18), paint);
        break;
      case AziIconKind.arrowLeft:
        canvas.drawLine(const Offset(19, 12), const Offset(5, 12), paint);
        canvas.drawLine(const Offset(10.5, 6.5), const Offset(5, 12), paint);
        canvas.drawLine(const Offset(10.5, 17.5), const Offset(5, 12), paint);
        break;
      case AziIconKind.plus:
        canvas.drawLine(const Offset(12, 5), const Offset(12, 19), paint);
        canvas.drawLine(const Offset(5, 12), const Offset(19, 12), paint);
        break;
      case AziIconKind.trash:
        canvas.drawLine(const Offset(5, 6.5), const Offset(19, 6.5), paint);
        canvas.drawLine(const Offset(9.5, 6.5), const Offset(9.5, 4), paint);
        canvas.drawLine(const Offset(9.5, 4), const Offset(14.5, 4), paint);
        canvas.drawLine(const Offset(14.5, 4), const Offset(14.5, 6.5), paint);
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(6.5, 6.5, 11, 13.5), const Radius.circular(2)),
          paint,
        );
        canvas.drawLine(const Offset(10.2, 10.5), const Offset(10.2, 16), paint);
        canvas.drawLine(const Offset(13.8, 10.5), const Offset(13.8, 16), paint);
        break;
      case AziIconKind.check:
        canvas.drawLine(const Offset(5, 12.5), const Offset(10, 17.5), paint);
        canvas.drawLine(const Offset(10, 17.5), const Offset(19, 7), paint);
        break;
      case AziIconKind.lock:
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(5, 10.5, 14, 9.5), const Radius.circular(2.5)),
          paint,
        );
        canvas.drawArc(
          const Rect.fromLTWH(8, 4.5, 8, 9),
          math.pi,
          math.pi,
          false,
          paint,
        );
        break;
      case AziIconKind.phone:
        final p = Path()
          ..moveTo(6.6, 4.5)
          ..lineTo(9.8, 4.5)
          ..lineTo(11, 8.6)
          ..lineTo(8.7, 10.2)
          ..quadraticBezierTo(10.3, 13.7, 13.8, 15.3)
          ..lineTo(15.4, 13)
          ..lineTo(19.5, 14.2)
          ..lineTo(19.5, 17.4)
          ..quadraticBezierTo(19.5, 19.6, 17.1, 19.5)
          ..quadraticBezierTo(6.5, 18.8, 4.5, 6.9)
          ..quadraticBezierTo(4.4, 4.5, 6.6, 4.5)
          ..close();
        canvas.drawPath(p, paint);
        break;
      case AziIconKind.mic:
      case AziIconKind.micOff:
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(9, 3.5, 6, 10.5), const Radius.circular(3)),
          paint,
        );
        canvas.drawArc(const Rect.fromLTWH(6, 8, 12, 9.5), 0, math.pi, false, paint);
        canvas.drawLine(const Offset(12, 17.5), const Offset(12, 20.5), paint);
        if (kind == AziIconKind.micOff) {
          canvas.drawLine(const Offset(4, 4), const Offset(20, 20), paint);
        }
        break;
      case AziIconKind.speaker:
        final sp = Path()
          ..moveTo(4.5, 9.5)
          ..lineTo(8.2, 9.5)
          ..lineTo(12.8, 5.5)
          ..lineTo(12.8, 18.5)
          ..lineTo(8.2, 14.5)
          ..lineTo(4.5, 14.5)
          ..close();
        canvas.drawPath(sp, paint);
        canvas.drawArc(const Rect.fromLTWH(13.5, 8.2, 4.2, 7.6), -math.pi / 3, math.pi * 2 / 3, false, paint);
        canvas.drawArc(const Rect.fromLTWH(14.5, 5.5, 6.5, 13), -math.pi / 3, math.pi * 2 / 3, false, paint);
        break;
      case AziIconKind.shield:
        final sh = Path()
          ..moveTo(12, 3.5)
          ..lineTo(19, 6.5)
          ..lineTo(19, 12.2)
          ..quadraticBezierTo(19, 17.4, 12, 20.5)
          ..quadraticBezierTo(5, 17.4, 5, 12.2)
          ..lineTo(5, 6.5)
          ..close();
        canvas.drawPath(sh, paint);
        canvas.drawLine(const Offset(9, 12.2), const Offset(11.3, 14.4), paint);
        canvas.drawLine(const Offset(11.3, 14.4), const Offset(15.4, 10), paint);
        break;
      case AziIconKind.warning:
        final tri = Path()
          ..moveTo(12, 4)
          ..lineTo(20.2, 19)
          ..lineTo(3.8, 19)
          ..close();
        canvas.drawPath(tri, paint);
        canvas.drawLine(const Offset(12, 9.5), const Offset(12, 14), paint);
        canvas.drawCircle(const Offset(12, 16.6), 0.7, fill);
        break;
      case AziIconKind.settings:
      case AziIconKind.sliders:
        canvas.drawLine(const Offset(4, 7), const Offset(20, 7), paint);
        canvas.drawCircle(const Offset(9, 7), 2.1, fill);
        canvas.drawLine(const Offset(4, 12), const Offset(20, 12), paint);
        canvas.drawCircle(const Offset(15.5, 12), 2.1, fill);
        canvas.drawLine(const Offset(4, 17), const Offset(20, 17), paint);
        canvas.drawCircle(const Offset(10.5, 17), 2.1, fill);
        break;
      case AziIconKind.download:
        canvas.drawLine(const Offset(12, 4.5), const Offset(12, 15), paint);
        canvas.drawLine(const Offset(7.5, 10.8), const Offset(12, 15.2), paint);
        canvas.drawLine(const Offset(16.5, 10.8), const Offset(12, 15.2), paint);
        canvas.drawLine(const Offset(5, 19.2), const Offset(19, 19.2), paint);
        break;
      case AziIconKind.upload:
        canvas.drawLine(const Offset(12, 15.2), const Offset(12, 4.5), paint);
        canvas.drawLine(const Offset(7.5, 8.8), const Offset(12, 4.5), paint);
        canvas.drawLine(const Offset(16.5, 8.8), const Offset(12, 4.5), paint);
        canvas.drawLine(const Offset(5, 19.2), const Offset(19, 19.2), paint);
        break;
      case AziIconKind.copy:
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(8.5, 8.5, 11, 11.5), const Radius.circular(2)),
          paint,
        );
        canvas.drawLine(const Offset(5, 15), const Offset(5, 5), paint);
        canvas.drawLine(const Offset(5, 5), const Offset(14.5, 5), paint);
        break;
      case AziIconKind.spark:
        final sp = Path()
          ..moveTo(12, 3.5)
          ..quadraticBezierTo(13, 10.5, 20.5, 12)
          ..quadraticBezierTo(13, 13.5, 12, 20.5)
          ..quadraticBezierTo(11, 13.5, 3.5, 12)
          ..quadraticBezierTo(11, 10.5, 12, 3.5)
          ..close();
        canvas.drawPath(sp, paint);
        break;
      case AziIconKind.sun:
        canvas.drawCircle(const Offset(12, 12), 4.2, paint);
        for (int i = 0; i < 8; i++) {
          final a = i * math.pi / 4;
          canvas.drawLine(
            Offset(12 + math.cos(a) * 6.8, 12 + math.sin(a) * 6.8),
            Offset(12 + math.cos(a) * 9.0, 12 + math.sin(a) * 9.0),
            paint,
          );
        }
        break;
      case AziIconKind.moon:
        final m = Path()
          ..moveTo(15.8, 4.2)
          ..cubicTo(9.2, 5.2, 6.2, 12.2, 10.2, 17.5)
          ..cubicTo(12.2, 20, 15.8, 20.6, 18.6, 19.2)
          ..cubicTo(12.8, 19, 10.4, 12.8, 13.8, 7.6)
          ..quadraticBezierTo(14.6, 5.8, 15.8, 4.2)
          ..close();
        canvas.drawPath(m, paint);
        break;
      case AziIconKind.verified:
        canvas.drawCircle(const Offset(12, 12), 8.2, paint);
        canvas.drawLine(const Offset(8.5, 12.2), const Offset(11, 14.8), paint);
        canvas.drawLine(const Offset(11, 14.8), const Offset(15.8, 9.5), paint);
        break;
      case AziIconKind.crown:
        final c = Path()
          ..moveTo(4, 17.5)
          ..lineTo(5.5, 8)
          ..lineTo(9.5, 12)
          ..lineTo(12, 6.5)
          ..lineTo(14.5, 12)
          ..lineTo(18.5, 8)
          ..lineTo(20, 17.5)
          ..close();
        canvas.drawPath(c, paint);
        break;
      case AziIconKind.send:
        final sPath = Path()
          ..moveTo(4, 5)
          ..lineTo(20, 12)
          ..lineTo(4, 19)
          ..lineTo(7, 12)
          ..close();
        canvas.drawPath(sPath, paint);
        break;
      case AziIconKind.info:
        canvas.drawCircle(const Offset(12, 12), 8.2, paint);
        canvas.drawLine(const Offset(12, 11), const Offset(12, 16.5), paint);
        canvas.drawCircle(const Offset(12, 7.8), 0.7, fill);
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _AziIconPainter oldDelegate) {
    return oldDelegate.kind != kind ||
        oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}
