import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Unified strict SF-Symbol-inspired vector icon pack drawn directly on Canvas
/// on a crisp 24x24 grid. Zero Material Icons font dependency — guaranteed 100%
/// crisp rendering even with `uses-material-design: false`.
enum AziIconKind {
  // Navigation (outline + filled pairs for active dock tabs)
  music,
  musicFilled,
  chat,
  chatFilled,
  plugins,
  pluginsFilled,
  profile,
  profileFilled,

  // Playback & Transport
  play,
  pause,
  playCircle,
  pauseCircle,
  next,
  prev,
  shuffle,
  repeat,
  repeatOne,
  heart,
  heartFilled,
  lyrics,
  lyricsFilled,
  graphicEq,
  headphones,
  volume,
  speaker,

  // Actions & Navigation Chrome
  search,
  refresh,
  sync,
  close,
  chevronDown,
  chevronRight,
  chevronLeft,
  arrowLeft,
  arrowRight,
  arrowUp,
  plus,
  trash,
  edit,
  check,
  copy,
  download,
  upload,
  logout,
  send,
  more,

  // Comms & Calls
  phone,
  callEnd,
  hearing,
  mic,
  micOff,
  videocam,
  videocamOff,
  camera,
  wallpaper,
  motion,
  reactionAdd,
  emoji,

  // Identity, Security & System
  lock,
  lockClock,
  shield,
  shieldPlus,
  warning,
  flag,
  hourglass,
  info,
  verified,
  crown,
  at,
  shortText,

  // Plugins, Sound & Theme
  settings,
  settingsFilled,
  sliders,
  equalizer,
  timer,
  speed,
  history,
  arrowBack,
  spark,
  sun,
  moon,
}

class AziIcon extends StatelessWidget {
  const AziIcon(
    this.kind, {
    super.key,
    this.size = 20,
    this.color = const Color(0xFFF6F5F1),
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
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    final softFill = Paint()
      ..color = color.withValues(alpha: 0.22)
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    canvas.scale(s / 24.0, h / 24.0);

    switch (kind) {
      case AziIconKind.music:
      case AziIconKind.musicFilled:
        final filled = kind == AziIconKind.musicFilled;
        final beam = Path()
          ..moveTo(9, 17)
          ..lineTo(9, 5.5)
          ..lineTo(19, 3.8)
          ..lineTo(19, 15.5);
        canvas.drawPath(beam, stroke);
        if (filled) {
          final ribbon = Path()
            ..moveTo(9, 5.5)
            ..lineTo(19, 3.8)
            ..lineTo(19, 7.6)
            ..lineTo(9, 9.3)
            ..close();
          canvas.drawPath(ribbon, fill);
        }
        canvas.drawOval(
          const Rect.fromLTWH(4.0, 14.8, 5.6, 4.8),
          filled ? fill : stroke,
        );
        canvas.drawOval(
          const Rect.fromLTWH(14.0, 13.2, 5.6, 4.8),
          filled ? fill : stroke,
        );
        break;

      case AziIconKind.chat:
      case AziIconKind.chatFilled:
        final filled = kind == AziIconKind.chatFilled;
        final bubble = Path()
          ..moveTo(4, 6.8)
          ..quadraticBezierTo(4, 4, 6.8, 4)
          ..lineTo(17.2, 4)
          ..quadraticBezierTo(20, 4, 20, 6.8)
          ..lineTo(20, 13.6)
          ..quadraticBezierTo(20, 16.4, 17.2, 16.4)
          ..lineTo(10.2, 16.4)
          ..lineTo(5.6, 20)
          ..lineTo(6.3, 16.4)
          ..quadraticBezierTo(4, 16.2, 4, 13.6)
          ..close();
        if (filled) {
          canvas.drawPath(bubble, fill);
        } else {
          canvas.drawPath(bubble, stroke);
        }
        break;

      case AziIconKind.plugins:
      case AziIconKind.pluginsFilled:
        final filled = kind == AziIconKind.pluginsFilled;
        final r1 = RRect.fromRectAndRadius(
          const Rect.fromLTWH(3.5, 3.5, 7, 7),
          const Radius.circular(2.2),
        );
        final r2 = RRect.fromRectAndRadius(
          const Rect.fromLTWH(13.5, 13.5, 7, 7),
          const Radius.circular(2.2),
        );
        final r3 = RRect.fromRectAndRadius(
          const Rect.fromLTWH(3.5, 13.5, 7, 7),
          const Radius.circular(2.2),
        );
        canvas.drawRRect(r1, filled ? fill : stroke);
        canvas.drawRRect(r2, filled ? fill : stroke);
        canvas.drawRRect(r3, filled ? fill : stroke);
        if (filled) {
          final r4 = RRect.fromRectAndRadius(
            const Rect.fromLTWH(13.5, 3.5, 7, 7),
            const Radius.circular(2.2),
          );
          canvas.drawRRect(r4, stroke);
        }
        canvas.drawLine(const Offset(17, 4.8), const Offset(17, 9.2), stroke);
        canvas.drawLine(const Offset(14.8, 7), const Offset(19.2, 7), stroke);
        break;

      case AziIconKind.profile:
      case AziIconKind.profileFilled:
        final filled = kind == AziIconKind.profileFilled;
        canvas.drawCircle(const Offset(12, 8.2), 3.9, filled ? fill : stroke);
        final body = Path()
          ..moveTo(4.8, 19.6)
          ..quadraticBezierTo(4.8, 14.3, 12, 14.3)
          ..quadraticBezierTo(19.2, 14.3, 19.2, 19.6);
        if (filled) {
          body.close();
          canvas.drawPath(body, fill);
        } else {
          canvas.drawPath(body, stroke);
        }
        break;

      case AziIconKind.play:
        final p = Path()
          ..moveTo(7.2, 4.8)
          ..quadraticBezierTo(7.2, 4.2, 7.8, 4.6)
          ..lineTo(19.1, 11.6)
          ..quadraticBezierTo(19.6, 12.0, 19.1, 12.4)
          ..lineTo(7.8, 19.4)
          ..quadraticBezierTo(7.2, 19.8, 7.2, 19.2)
          ..close();
        canvas.drawPath(p, fill);
        break;

      case AziIconKind.pause:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(6.3, 4.8, 4.0, 14.4),
            const Radius.circular(1.6),
          ),
          fill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(13.7, 4.8, 4.0, 14.4),
            const Radius.circular(1.6),
          ),
          fill,
        );
        break;

      case AziIconKind.playCircle:
        canvas.drawCircle(const Offset(12, 12), 9.4, fill);
        final tri = Path()
          ..moveTo(10.0, 8.2)
          ..lineTo(16.2, 12.0)
          ..lineTo(10.0, 15.8)
          ..close();
        canvas.drawPath(
          tri,
          Paint()
            ..color = const Color(0xFF0A0A0D)
            ..style = PaintingStyle.fill
            ..isAntiAlias = true,
        );
        break;

      case AziIconKind.pauseCircle:
        canvas.drawCircle(const Offset(12, 12), 9.4, fill);
        final cut = Paint()
          ..color = const Color(0xFF0A0A0D)
          ..style = PaintingStyle.fill
          ..isAntiAlias = true;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(8.7, 8.2, 2.4, 7.6),
            const Radius.circular(1.0),
          ),
          cut,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(12.9, 8.2, 2.4, 7.6),
            const Radius.circular(1.0),
          ),
          cut,
        );
        break;

      case AziIconKind.next:
        final p1 = Path()
          ..moveTo(4.2, 6.4)
          ..lineTo(12.4, 12.0)
          ..lineTo(4.2, 17.6)
          ..close();
        final p2 = Path()
          ..moveTo(12.0, 6.4)
          ..lineTo(20.2, 12.0)
          ..lineTo(12.0, 17.6)
          ..close();
        canvas.drawPath(p1, fill);
        canvas.drawPath(p2, fill);
        break;

      case AziIconKind.prev:
        final p1 = Path()
          ..moveTo(19.8, 6.4)
          ..lineTo(11.6, 12.0)
          ..lineTo(19.8, 17.6)
          ..close();
        final p2 = Path()
          ..moveTo(12.0, 6.4)
          ..lineTo(3.8, 12.0)
          ..lineTo(12.0, 17.6)
          ..close();
        canvas.drawPath(p1, fill);
        canvas.drawPath(p2, fill);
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
          ..lineTo(10.8, 13.5);
        final p3 = Path()
          ..moveTo(13.2, 10.4)
          ..lineTo(15.5, 7)
          ..lineTo(20, 7);
        canvas.drawPath(p1, stroke);
        canvas.drawPath(p2, stroke);
        canvas.drawPath(p3, stroke);
        canvas.drawLine(const Offset(18, 4.8), const Offset(20.5, 7), stroke);
        canvas.drawLine(const Offset(18, 9.2), const Offset(20.5, 7), stroke);
        canvas.drawLine(const Offset(18, 14.8), const Offset(20.5, 17), stroke);
        canvas.drawLine(const Offset(18, 19.2), const Offset(20.5, 17), stroke);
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
        canvas.drawPath(top, stroke);
        canvas.drawPath(bot, stroke);
        canvas.drawLine(const Offset(16.8, 4.3), const Offset(19.2, 6.5), stroke);
        canvas.drawLine(const Offset(16.8, 8.7), const Offset(19.2, 6.5), stroke);
        canvas.drawLine(const Offset(7.2, 15.3), const Offset(4.8, 17.5), stroke);
        canvas.drawLine(const Offset(7.2, 19.7), const Offset(4.8, 17.5), stroke);
        if (kind == AziIconKind.repeatOne) {
          canvas.drawLine(const Offset(12, 9.6), const Offset(12, 14.4), stroke);
          canvas.drawLine(const Offset(10.8, 10.6), const Offset(12, 9.6), stroke);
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
        canvas.drawPath(p, kind == AziIconKind.heartFilled ? fill : stroke);
        break;

      case AziIconKind.lyrics:
      case AziIconKind.lyricsFilled:
        final rr = RRect.fromRectAndRadius(
          const Rect.fromLTWH(3.2, 4.0, 17.6, 14.8),
          const Radius.circular(4.5),
        );
        if (kind == AziIconKind.lyricsFilled) {
          canvas.drawRRect(rr, softFill);
        }
        canvas.drawRRect(rr, stroke);
        canvas.drawLine(const Offset(7.0, 9.4), const Offset(15.2, 9.4), stroke);
        canvas.drawLine(const Offset(7.0, 13.4), const Offset(11.8, 13.4), stroke);
        canvas.drawCircle(const Offset(16.6, 14.0), 1.5, fill);
        break;

      case AziIconKind.graphicEq:
        canvas.drawLine(const Offset(5, 10), const Offset(5, 14), stroke);
        canvas.drawLine(const Offset(8.5, 6.5), const Offset(8.5, 17.5), stroke);
        canvas.drawLine(const Offset(12, 4.5), const Offset(12, 19.5), stroke);
        canvas.drawLine(const Offset(15.5, 8), const Offset(15.5, 16), stroke);
        canvas.drawLine(const Offset(19, 10.5), const Offset(19, 13.5), stroke);
        break;

      case AziIconKind.headphones:
        canvas.drawArc(
          const Rect.fromLTWH(4.5, 4.5, 15, 14),
          math.pi,
          math.pi,
          false,
          stroke,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(3.8, 12.2, 3.8, 6.8),
            const Radius.circular(1.8),
          ),
          stroke,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(16.4, 12.2, 3.8, 6.8),
            const Radius.circular(1.8),
          ),
          stroke,
        );
        break;

      case AziIconKind.search:
        canvas.drawCircle(const Offset(10.5, 10.5), 6.2, stroke);
        canvas.drawLine(const Offset(15.2, 15.2), const Offset(20, 20), stroke);
        break;

      case AziIconKind.refresh:
      case AziIconKind.sync:
        canvas.drawArc(
          const Rect.fromLTWH(4.5, 4.5, 15, 15),
          -math.pi * 0.15,
          math.pi * 1.65,
          false,
          stroke,
        );
        canvas.drawLine(const Offset(15.5, 4.5), const Offset(19.5, 6.2), stroke);
        canvas.drawLine(const Offset(18.2, 10.2), const Offset(19.5, 6.2), stroke);
        break;

      case AziIconKind.close:
        canvas.drawLine(const Offset(6, 6), const Offset(18, 18), stroke);
        canvas.drawLine(const Offset(18, 6), const Offset(6, 18), stroke);
        break;

      case AziIconKind.chevronDown:
        canvas.drawLine(const Offset(6, 9.5), const Offset(12, 15.5), stroke);
        canvas.drawLine(const Offset(12, 15.5), const Offset(18, 9.5), stroke);
        break;

      case AziIconKind.chevronRight:
        canvas.drawLine(const Offset(9.5, 6), const Offset(15.5, 12), stroke);
        canvas.drawLine(const Offset(15.5, 12), const Offset(9.5, 18), stroke);
        break;

      case AziIconKind.chevronLeft:
        canvas.drawLine(const Offset(14.5, 6), const Offset(8.5, 12), stroke);
        canvas.drawLine(const Offset(8.5, 12), const Offset(14.5, 18), stroke);
        break;

      case AziIconKind.arrowLeft:
        canvas.drawLine(const Offset(19, 12), const Offset(5, 12), stroke);
        canvas.drawLine(const Offset(10.5, 6.5), const Offset(5, 12), stroke);
        canvas.drawLine(const Offset(10.5, 17.5), const Offset(5, 12), stroke);
        break;

      case AziIconKind.arrowRight:
        canvas.drawLine(const Offset(5, 12), const Offset(19, 12), stroke);
        canvas.drawLine(const Offset(13.5, 6.5), const Offset(19, 12), stroke);
        canvas.drawLine(const Offset(13.5, 17.5), const Offset(19, 12), stroke);
        break;

      case AziIconKind.arrowUp:
        canvas.drawLine(const Offset(12, 19), const Offset(12, 5.5), stroke);
        canvas.drawLine(const Offset(6.5, 11), const Offset(12, 5.5), stroke);
        canvas.drawLine(const Offset(17.5, 11), const Offset(12, 5.5), stroke);
        break;

      case AziIconKind.plus:
        canvas.drawLine(const Offset(12, 5), const Offset(12, 19), stroke);
        canvas.drawLine(const Offset(5, 12), const Offset(19, 12), stroke);
        break;

      case AziIconKind.trash:
        canvas.drawLine(const Offset(5, 6.5), const Offset(19, 6.5), stroke);
        canvas.drawLine(const Offset(9.5, 6.5), const Offset(9.5, 4.2), stroke);
        canvas.drawLine(const Offset(9.5, 4.2), const Offset(14.5, 4.2), stroke);
        canvas.drawLine(const Offset(14.5, 4.2), const Offset(14.5, 6.5), stroke);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(6.5, 6.5, 11, 13.5),
            const Radius.circular(2.2),
          ),
          stroke,
        );
        canvas.drawLine(const Offset(10.2, 10.5), const Offset(10.2, 16), stroke);
        canvas.drawLine(const Offset(13.8, 10.5), const Offset(13.8, 16), stroke);
        break;

      case AziIconKind.edit:
        final pen = Path()
          ..moveTo(4.8, 19.2)
          ..lineTo(5.6, 15.2)
          ..lineTo(15.6, 5.2)
          ..lineTo(18.8, 8.4)
          ..lineTo(8.8, 18.4)
          ..close();
        canvas.drawPath(pen, stroke);
        canvas.drawLine(const Offset(13.6, 7.2), const Offset(16.8, 10.4), stroke);
        break;

      case AziIconKind.check:
        canvas.drawLine(const Offset(5, 12.5), const Offset(10, 17.5), stroke);
        canvas.drawLine(const Offset(10, 17.5), const Offset(19, 7), stroke);
        break;

      case AziIconKind.copy:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(8.5, 8.5, 11, 11.5),
            const Radius.circular(2.2),
          ),
          stroke,
        );
        canvas.drawLine(const Offset(5, 15), const Offset(5, 5), stroke);
        canvas.drawLine(const Offset(5, 5), const Offset(14.5, 5), stroke);
        break;

      case AziIconKind.download:
        canvas.drawLine(const Offset(12, 4.5), const Offset(12, 15), stroke);
        canvas.drawLine(const Offset(7.5, 10.8), const Offset(12, 15.2), stroke);
        canvas.drawLine(const Offset(16.5, 10.8), const Offset(12, 15.2), stroke);
        canvas.drawLine(const Offset(5, 19.2), const Offset(19, 19.2), stroke);
        break;

      case AziIconKind.upload:
        canvas.drawLine(const Offset(12, 15.2), const Offset(12, 4.5), stroke);
        canvas.drawLine(const Offset(7.5, 8.8), const Offset(12, 4.5), stroke);
        canvas.drawLine(const Offset(16.5, 8.8), const Offset(12, 4.5), stroke);
        canvas.drawLine(const Offset(5, 19.2), const Offset(19, 19.2), stroke);
        break;

      case AziIconKind.logout:
        final frame = Path()
          ..moveTo(10, 4.8)
          ..lineTo(6.2, 4.8)
          ..quadraticBezierTo(4.5, 4.8, 4.5, 6.5)
          ..lineTo(4.5, 17.5)
          ..quadraticBezierTo(4.5, 19.2, 6.2, 19.2)
          ..lineTo(10, 19.2);
        canvas.drawPath(frame, stroke);
        canvas.drawLine(const Offset(9.5, 12), const Offset(19.5, 12), stroke);
        canvas.drawLine(const Offset(15.5, 8), const Offset(19.5, 12), stroke);
        canvas.drawLine(const Offset(15.5, 16), const Offset(19.5, 12), stroke);
        break;

      case AziIconKind.send:
        final sPath = Path()
          ..moveTo(4, 5)
          ..lineTo(20, 12)
          ..lineTo(4, 19)
          ..lineTo(7, 12)
          ..close();
        canvas.drawPath(sPath, stroke);
        break;

      case AziIconKind.more:
        canvas.drawCircle(const Offset(6, 12), 1.6, fill);
        canvas.drawCircle(const Offset(12, 12), 1.6, fill);
        canvas.drawCircle(const Offset(18, 12), 1.6, fill);
        break;

      case AziIconKind.lock:
      case AziIconKind.lockClock:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(5, 10.5, 14, 9.5),
            const Radius.circular(2.6),
          ),
          stroke,
        );
        canvas.drawArc(
          const Rect.fromLTWH(8, 4.5, 8, 9),
          math.pi,
          math.pi,
          false,
          stroke,
        );
        if (kind == AziIconKind.lockClock) {
          canvas.drawLine(const Offset(12, 13.5), const Offset(12, 15.8), stroke);
          canvas.drawLine(const Offset(12, 15.8), const Offset(13.8, 16.6), stroke);
        }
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
        canvas.drawPath(p, stroke);
        break;

      case AziIconKind.callEnd:
        final hang = Path()
          ..moveTo(3.5, 14.8)
          ..quadraticBezierTo(12, 7.8, 20.5, 14.8)
          ..lineTo(18.6, 17.2)
          ..quadraticBezierTo(15.6, 14.6, 14.6, 14.4)
          ..lineTo(14.3, 12.6)
          ..quadraticBezierTo(12, 11.8, 9.7, 12.6)
          ..lineTo(9.4, 14.4)
          ..quadraticBezierTo(8.4, 14.6, 5.4, 17.2)
          ..close();
        canvas.drawPath(hang, fill);
        break;

      case AziIconKind.hearing:
        canvas.drawArc(
          const Rect.fromLTWH(6.5, 4.2, 10.2, 11.5),
          math.pi * 0.9,
          math.pi * 1.35,
          false,
          stroke,
        );
        final canal = Path()
          ..moveTo(15.8, 13.2)
          ..quadraticBezierTo(13.5, 15.4, 12.8, 17.6)
          ..quadraticBezierTo(11.6, 20.0, 9.2, 19.4)
          ..quadraticBezierTo(7.4, 19.0, 7.4, 17.2);
        canvas.drawPath(canal, stroke);
        canvas.drawCircle(const Offset(12, 9.6), 2.1, stroke);
        break;

      case AziIconKind.mic:
      case AziIconKind.micOff:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(9, 3.5, 6, 10.5),
            const Radius.circular(3),
          ),
          stroke,
        );
        canvas.drawArc(const Rect.fromLTWH(6, 8, 12, 9.5), 0, math.pi, false, stroke);
        canvas.drawLine(const Offset(12, 17.5), const Offset(12, 20.5), stroke);
        if (kind == AziIconKind.micOff) {
          canvas.drawLine(const Offset(4, 4), const Offset(20, 20), stroke);
        }
        break;

      case AziIconKind.volume:
      case AziIconKind.speaker:
        final sp = Path()
          ..moveTo(4.5, 9.5)
          ..lineTo(8.2, 9.5)
          ..lineTo(12.8, 5.5)
          ..lineTo(12.8, 18.5)
          ..lineTo(8.2, 14.5)
          ..lineTo(4.5, 14.5)
          ..close();
        canvas.drawPath(sp, stroke);
        canvas.drawArc(
          const Rect.fromLTWH(13.5, 8.2, 4.2, 7.6),
          -math.pi / 3,
          math.pi * 2 / 3,
          false,
          stroke,
        );
        canvas.drawArc(
          const Rect.fromLTWH(14.5, 5.5, 6.5, 13),
          -math.pi / 3,
          math.pi * 2 / 3,
          false,
          stroke,
        );
        break;

      case AziIconKind.videocam:
      case AziIconKind.videocamOff:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(3.5, 6.5, 12.2, 11.0),
            const Radius.circular(2.6),
          ),
          stroke,
        );
        final lens = Path()
          ..moveTo(15.8, 10.0)
          ..lineTo(20.5, 7.4)
          ..lineTo(20.5, 16.6)
          ..lineTo(15.8, 14.0)
          ..close();
        canvas.drawPath(lens, stroke);
        if (kind == AziIconKind.videocamOff) {
          canvas.drawLine(const Offset(4, 4), const Offset(20, 20), stroke);
        }
        break;

      case AziIconKind.camera:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(3.5, 7, 17, 12.2),
            const Radius.circular(2.8),
          ),
          stroke,
        );
        final top = Path()
          ..moveTo(8, 7)
          ..lineTo(9.5, 4.5)
          ..lineTo(14.5, 4.5)
          ..lineTo(16, 7);
        canvas.drawPath(top, stroke);
        canvas.drawCircle(const Offset(12, 13.1), 3.3, stroke);
        break;

      case AziIconKind.wallpaper:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(3.5, 4.5, 17, 15),
            const Radius.circular(2.8),
          ),
          stroke,
        );
        canvas.drawCircle(const Offset(8.5, 9.2), 1.6, fill);
        final hills = Path()
          ..moveTo(4.5, 17.5)
          ..lineTo(9.5, 12.6)
          ..lineTo(13.2, 16.2)
          ..lineTo(16.0, 13.4)
          ..lineTo(19.5, 17.5);
        canvas.drawPath(hills, stroke);
        break;

      case AziIconKind.motion:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(10, 5, 10, 14),
            const Radius.circular(2.5),
          ),
          stroke,
        );
        canvas.drawLine(const Offset(7, 7), const Offset(7, 17), stroke);
        canvas.drawLine(const Offset(4, 9), const Offset(4, 15), stroke);
        break;

      case AziIconKind.emoji:
      case AziIconKind.reactionAdd:
        canvas.drawCircle(const Offset(11.5, 12.5), 7.8, stroke);
        canvas.drawCircle(const Offset(9.0, 10.6), 0.9, fill);
        canvas.drawCircle(const Offset(14.0, 10.6), 0.9, fill);
        canvas.drawArc(
          const Rect.fromLTWH(8.0, 12.2, 7.0, 4.6),
          0.2,
          math.pi - 0.4,
          false,
          stroke,
        );
        if (kind == AziIconKind.reactionAdd) {
          canvas.drawLine(const Offset(18.5, 3.8), const Offset(18.5, 8.2), stroke);
          canvas.drawLine(const Offset(16.3, 6.0), const Offset(20.7, 6.0), stroke);
        }
        break;

      case AziIconKind.shield:
      case AziIconKind.shieldPlus:
        final sh = Path()
          ..moveTo(12, 3.5)
          ..lineTo(19, 6.5)
          ..lineTo(19, 12.2)
          ..quadraticBezierTo(19, 17.4, 12, 20.5)
          ..quadraticBezierTo(5, 17.4, 5, 12.2)
          ..lineTo(5, 6.5)
          ..close();
        canvas.drawPath(sh, stroke);
        if (kind == AziIconKind.shieldPlus) {
          canvas.drawLine(const Offset(12, 8.8), const Offset(12, 15.0), stroke);
          canvas.drawLine(const Offset(8.9, 11.9), const Offset(15.1, 11.9), stroke);
        } else {
          canvas.drawLine(const Offset(9, 12.2), const Offset(11.3, 14.4), stroke);
          canvas.drawLine(const Offset(11.3, 14.4), const Offset(15.4, 10), stroke);
        }
        break;

      case AziIconKind.warning:
        final tri = Path()
          ..moveTo(12, 4)
          ..lineTo(20.2, 19)
          ..lineTo(3.8, 19)
          ..close();
        canvas.drawPath(tri, stroke);
        canvas.drawLine(const Offset(12, 9.5), const Offset(12, 14), stroke);
        canvas.drawCircle(const Offset(12, 16.6), 0.75, fill);
        break;

      case AziIconKind.flag:
        canvas.drawLine(const Offset(6, 4.2), const Offset(6, 20.2), stroke);
        final cloth = Path()
          ..moveTo(6, 4.8)
          ..lineTo(18.5, 4.8)
          ..lineTo(15.5, 9.4)
          ..lineTo(18.5, 14.0)
          ..lineTo(6, 14.0);
        canvas.drawPath(cloth, stroke);
        break;

      case AziIconKind.hourglass:
        canvas.drawLine(const Offset(6.5, 4.2), const Offset(17.5, 4.2), stroke);
        canvas.drawLine(const Offset(6.5, 19.8), const Offset(17.5, 19.8), stroke);
        final hg = Path()
          ..moveTo(7.8, 4.2)
          ..lineTo(7.8, 7.6)
          ..lineTo(12, 12)
          ..lineTo(16.2, 7.6)
          ..lineTo(16.2, 4.2);
        final hg2 = Path()
          ..moveTo(7.8, 19.8)
          ..lineTo(7.8, 16.4)
          ..lineTo(12, 12)
          ..lineTo(16.2, 16.4)
          ..lineTo(16.2, 19.8);
        canvas.drawPath(hg, stroke);
        canvas.drawPath(hg2, stroke);
        break;

      case AziIconKind.at:
        canvas.drawCircle(const Offset(12, 12), 3.4, stroke);
        canvas.drawArc(
          const Rect.fromLTWH(4.2, 4.2, 15.6, 15.6),
          0.35,
          math.pi * 1.65,
          false,
          stroke,
        );
        final tail = Path()
          ..moveTo(15.4, 8.6)
          ..lineTo(15.4, 13.6)
          ..quadraticBezierTo(15.4, 15.8, 17.6, 15.8)
          ..quadraticBezierTo(19.6, 15.8, 19.8, 12.2);
        canvas.drawPath(tail, stroke);
        break;

      case AziIconKind.shortText:
        canvas.drawLine(const Offset(4.5, 9), const Offset(19.5, 9), stroke);
        canvas.drawLine(const Offset(4.5, 15), const Offset(13.5, 15), stroke);
        break;

      case AziIconKind.settings:
        canvas.drawCircle(const Offset(12, 12), 3.1, stroke);
        for (int i = 0; i < 8; i++) {
          final a = i * math.pi / 4;
          canvas.drawLine(
            Offset(12 + math.cos(a) * 6.5, 12 + math.sin(a) * 6.5),
            Offset(12 + math.cos(a) * 9.0, 12 + math.sin(a) * 9.0),
            stroke..strokeWidth = s * (strokeWidth * 1.18 / 24.0),
          );
        }
        stroke.strokeWidth = s * (strokeWidth / 24.0);
        canvas.drawCircle(const Offset(12, 12), 6.2, stroke);
        break;

      case AziIconKind.settingsFilled:
        for (int i = 0; i < 8; i++) {
          final a = i * math.pi / 4;
          canvas.drawLine(
            Offset(12 + math.cos(a) * 6.0, 12 + math.sin(a) * 6.0),
            Offset(12 + math.cos(a) * 9.2, 12 + math.sin(a) * 9.2),
            stroke..strokeWidth = s * (3.1 / 24.0),
          );
        }
        stroke.strokeWidth = s * (strokeWidth / 24.0);
        final gearPath = Path()
          ..fillType = PathFillType.evenOdd
          ..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 6.8))
          ..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 2.9));
        canvas.drawPath(gearPath, fill);
        break;

      case AziIconKind.sliders:
        canvas.drawLine(const Offset(4, 7), const Offset(20, 7), stroke);
        canvas.drawCircle(const Offset(9, 7), 2.1, fill);
        canvas.drawLine(const Offset(4, 12), const Offset(20, 12), stroke);
        canvas.drawCircle(const Offset(15.5, 12), 2.1, fill);
        canvas.drawLine(const Offset(4, 17), const Offset(20, 17), stroke);
        canvas.drawCircle(const Offset(10.5, 17), 2.1, fill);
        break;

      case AziIconKind.equalizer:
        canvas.drawLine(const Offset(6, 19), const Offset(6, 10), stroke);
        canvas.drawLine(const Offset(10, 19), const Offset(10, 5), stroke);
        canvas.drawLine(const Offset(14, 19), const Offset(14, 12.5), stroke);
        canvas.drawLine(const Offset(18, 19), const Offset(18, 7.5), stroke);
        break;

      case AziIconKind.timer:
        canvas.drawCircle(const Offset(12, 13), 7.2, stroke);
        canvas.drawLine(const Offset(9.5, 3.8), const Offset(14.5, 3.8), stroke);
        canvas.drawLine(const Offset(12, 3.8), const Offset(12, 5.8), stroke);
        canvas.drawLine(const Offset(12, 13), const Offset(12, 9.2), stroke);
        canvas.drawLine(const Offset(12, 13), const Offset(15.2, 14.5), stroke);
        break;

      case AziIconKind.speed:
        canvas.drawArc(
          const Rect.fromLTWH(4, 5.5, 16, 16),
          math.pi * 0.85,
          math.pi * 1.3,
          false,
          stroke,
        );
        canvas.drawLine(const Offset(12, 14), const Offset(16.2, 9.2), stroke);
        canvas.drawCircle(const Offset(12, 14), 1.6, fill);
        break;

      case AziIconKind.history:
        canvas.drawArc(
          const Rect.fromLTWH(4.5, 4.5, 15, 15),
          -math.pi * 0.72,
          math.pi * 1.68,
          false,
          stroke,
        );
        canvas.drawLine(const Offset(4.4, 5.4), const Offset(4.8, 9.8), stroke);
        canvas.drawLine(const Offset(4.8, 9.8), const Offset(9.0, 9.0), stroke);
        canvas.drawLine(const Offset(12, 8.2), const Offset(12, 12.4), stroke);
        canvas.drawLine(const Offset(12, 12.4), const Offset(15.2, 14.2), stroke);
        break;

      case AziIconKind.arrowBack:
        canvas.drawLine(const Offset(19, 12), const Offset(5, 12), stroke);
        canvas.drawLine(const Offset(10.8, 6.2), const Offset(5, 12), stroke);
        canvas.drawLine(const Offset(10.8, 17.8), const Offset(5, 12), stroke);
        break;

      case AziIconKind.spark:
        final sp = Path()
          ..moveTo(12, 3.5)
          ..quadraticBezierTo(13, 10.5, 20.5, 12)
          ..quadraticBezierTo(13, 13.5, 12, 20.5)
          ..quadraticBezierTo(11, 13.5, 3.5, 12)
          ..quadraticBezierTo(11, 10.5, 12, 3.5)
          ..close();
        canvas.drawPath(sp, stroke);
        break;

      case AziIconKind.sun:
        canvas.drawCircle(const Offset(12, 12), 4.2, stroke);
        for (int i = 0; i < 8; i++) {
          final a = i * math.pi / 4;
          canvas.drawLine(
            Offset(12 + math.cos(a) * 6.8, 12 + math.sin(a) * 6.8),
            Offset(12 + math.cos(a) * 9.0, 12 + math.sin(a) * 9.0),
            stroke,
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
        canvas.drawPath(m, stroke);
        break;

      case AziIconKind.verified:
        canvas.drawCircle(const Offset(12, 12), 8.2, stroke);
        canvas.drawLine(const Offset(8.5, 12.2), const Offset(11, 14.8), stroke);
        canvas.drawLine(const Offset(11, 14.8), const Offset(15.8, 9.5), stroke);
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
        canvas.drawPath(c, stroke);
        break;

      case AziIconKind.info:
        canvas.drawCircle(const Offset(12, 12), 8.2, stroke);
        canvas.drawLine(const Offset(12, 11), const Offset(12, 16.5), stroke);
        canvas.drawCircle(const Offset(12, 7.8), 0.75, fill);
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

enum AziIconMotion { bounce, spin, tilt, pulse }

/// Animated wrapper for crisp Canvas vector icons that performs tactile motion
/// when [triggerKey] changes or while [looping] is enabled.
class AziAnimatedIcon extends StatefulWidget {
  const AziAnimatedIcon(
    this.kind, {
    super.key,
    this.size = 20,
    this.color = const Color(0xFFF6F5F1),
    this.strokeWidth = 1.85,
    this.motion = AziIconMotion.bounce,
    this.triggerKey,
    this.looping = false,
  });

  final AziIconKind kind;
  final double size;
  final Color color;
  final double strokeWidth;
  final AziIconMotion motion;
  final Object? triggerKey;
  final bool looping;

  @override
  State<AziAnimatedIcon> createState() => _AziAnimatedIconState();
}

class _AziAnimatedIconState extends State<AziAnimatedIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: Duration(
        milliseconds: widget.motion == AziIconMotion.pulse ? 1300 : 420,
      ),
    );
    if (widget.looping) {
      _ctrl.repeat(reverse: widget.motion == AziIconMotion.pulse);
    }
  }

  @override
  void didUpdateWidget(covariant AziAnimatedIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.looping != oldWidget.looping) {
      if (widget.looping) {
        _ctrl.repeat(reverse: widget.motion == AziIconMotion.pulse);
      } else {
        _ctrl.stop();
        _ctrl.value = 0.0;
      }
      return;
    }
    if (widget.triggerKey != oldWidget.triggerKey && !widget.looping) {
      _ctrl.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final icon = AziIcon(
      widget.kind,
      size: widget.size,
      color: widget.color,
      strokeWidth: widget.strokeWidth,
    );
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) {
        final t = _ctrl.value;
        switch (widget.motion) {
          case AziIconMotion.spin:
            final eased = widget.looping ? t : Curves.easeOutBack.transform(t);
            return Transform.rotate(
              angle: eased * math.pi * (widget.looping ? 2.0 : 1.0),
              child: child,
            );
          case AziIconMotion.tilt:
            final wave = math.sin(t * math.pi * 2.0) * (1.0 - t) * 0.22;
            final scale = 1.0 + math.sin(t * math.pi) * 0.14;
            return Transform.rotate(
              angle: wave,
              child: Transform.scale(scale: scale, child: child),
            );
          case AziIconMotion.pulse:
            final scale = widget.looping
                ? 0.94 + t * 0.14
                : 1.0 + math.sin(t * math.pi) * 0.18;
            return Transform.scale(scale: scale, child: child);
          case AziIconMotion.bounce:
            final scale = 1.0 + math.sin(t * math.pi) * 0.20;
            final dy = -math.sin(t * math.pi) * 2.6;
            return Transform.translate(
              offset: Offset(0, dy),
              child: Transform.scale(scale: scale, child: child),
            );
        }
      },
      child: icon,
    );
  }
}
