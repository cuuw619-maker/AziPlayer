import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../bridge/azi_bridge.dart';
import '../theme/azi_studio_theme.dart';
import 'azi_studio_ui.dart';

/// Studio-style 5-band Equalizer console with a live smooth cubic-bezier
/// frequency response curve, aligned precision vertical faders, elastic preset
/// rail (8 presets + auto «Свой»), and integrated Bass Boost control.
class AziEqualizerDeck extends StatefulWidget {
  const AziEqualizerDeck({
    super.key,
    required this.enabled,
    required this.presetId,
    required this.bandsDb,
    required this.bassBoostStrength,
    required this.audioFxSupported,
    required this.onSelectPreset,
    required this.onBandChangeEnd,
    required this.onBassBoostChangeEnd,
  });

  final bool enabled;
  final String presetId;
  final List<double> bandsDb;
  final int bassBoostStrength;
  final bool audioFxSupported;
  final ValueChanged<String> onSelectPreset;
  final void Function(int bandIndex, double gainDb) onBandChangeEnd;
  final ValueChanged<int> onBassBoostChangeEnd;

  @override
  State<AziEqualizerDeck> createState() => _AziEqualizerDeckState();
}

class _AziEqualizerDeckState extends State<AziEqualizerDeck>
    with SingleTickerProviderStateMixin {
  static const List<String> _freqLabels = <String>[
    '60 Гц',
    '230',
    '910',
    '3.6 к',
    '14 к',
  ];

  final Map<int, double> _localBands = <int, double>{};
  double? _localBassPct;
  int? _draggingBand;
  final Map<int, bool> _crossedZero = <int, bool>{};

  late final AnimationController _curveAnim;
  List<double> _fromBands = <double>[0.0, 0.0, 0.0, 0.0, 0.0];
  List<double> _toBands = <double>[0.0, 0.0, 0.0, 0.0, 0.0];

  @override
  void initState() {
    super.initState();
    final initial = _normalizeBands(widget.bandsDb);
    _fromBands = List<double>.from(initial);
    _toBands = List<double>.from(initial);
    _curveAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
      value: 1.0,
    );
  }

  @override
  void didUpdateWidget(covariant AziEqualizerDeck oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_draggingBand == null && _localBands.isEmpty) {
      final currentRendered = _interpolatedBands();
      final next = _normalizeBands(widget.bandsDb);
      var changed = false;
      for (int i = 0; i < 5; i++) {
        if ((next[i] - _toBands[i]).abs() > 0.01) {
          changed = true;
          break;
        }
      }
      if (changed) {
        _fromBands = currentRendered;
        _toBands = next;
        _curveAnim.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _curveAnim.dispose();
    super.dispose();
  }

  List<double> _normalizeBands(List<double> input) {
    return List<double>.generate(
      5,
      (i) => (i < input.length ? input[i] : 0.0).clamp(-12.0, 12.0),
    );
  }

  List<double> _interpolatedBands() {
    final t = Curves.easeOutCubic.transform(_curveAnim.value);
    return List<double>.generate(5, (i) {
      if (_localBands.containsKey(i)) return _localBands[i]!;
      return _fromBands[i] + (_toBands[i] - _fromBands[i]) * t;
    });
  }

  String _activeSchemeLabel() {
    if (widget.presetId == 'custom') return 'Свой';
    for (final p in AziEqPresetInfo.presets) {
      if (p.id == widget.presetId) return p.label;
    }
    return 'Ровный';
  }

  bool _isModified(List<double> bands, double bassPct) {
    if (widget.presetId != 'flat') return true;
    if (bassPct > 0.5) return true;
    for (final b in bands) {
      if (b.abs() > 0.08) return true;
    }
    return false;
  }

  void _handleBandDrag(int idx, double localDy, double height) {
    final usable = (height - 20.0).clamp(1.0, height);
    final norm = ((localDy - 10.0) / usable).clamp(0.0, 1.0);
    final rawDb = 12.0 - norm * 24.0;
    // Gentle magnetic snap right around 0 dB for crisp neutral alignment.
    final db = rawDb.abs() < 0.45 ? 0.0 : (rawDb * 2.0).round() / 2.0;

    final wasZero = _crossedZero[idx] ?? ((_localBands[idx] ?? 0.0) == 0.0);
    if (db == 0.0 && !wasZero) {
      HapticFeedback.selectionClick();
    }
    _crossedZero[idx] = db == 0.0;

    setState(() {
      _draggingBand = idx;
      _localBands[idx] = db;
    });
  }

  void _commitBandDrag(int idx) {
    final finalDb = _localBands[idx];
    if (finalDb == null) return;
    _fromBands = _interpolatedBands();
    _toBands = List<double>.from(_fromBands);
    _toBands[idx] = finalDb;
    _curveAnim.value = 1.0;
    setState(() {
      _draggingBand = null;
      _localBands.remove(idx);
    });
    widget.onBandChangeEnd(idx, finalDb);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);
    final bassPct = _localBassPct ?? (widget.bassBoostStrength / 10.0);

    final presets = AziEqPresetInfo.presets;
    final isCustom = widget.presetId == 'custom';
    final railLabels = <String>[
      ...presets.map((p) => p.label),
      if (isCustom) 'Свой',
    ];
    final selectedRailIdx = isCustom
        ? presets.length
        : presets
            .indexWhere((p) => p.id == widget.presetId)
            .clamp(0, presets.length - 1);

    final isActive = widget.enabled || _draggingBand != null;

    return AnimatedBuilder(
      animation: _curveAnim,
      builder: (context, _) {
        final bands = _interpolatedBands();
        final modified = _isModified(bands, bassPct);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // Status strip: active scheme pill + quick flat reset
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isActive ? colors.accent : colors.textMuted,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Text(
                      _activeSchemeLabel(),
                      style: type.caption.copyWith(
                        fontWeight: FontWeight.w600,
                        color: isActive
                            ? colors.textPrimary
                            : colors.textSecondary,
                      ),
                    ),
                    if (!isActive) ...<Widget>[
                      const SizedBox(width: 6),
                      Text(
                        'обход',
                        style: type.caption.copyWith(
                          color: colors.textMuted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ],
                ),
                if (modified)
                  AziSpringPress(
                    scaleDown: 0.92,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _localBands.clear();
                        _localBassPct = null;
                      });
                      widget.onSelectPreset('flat');
                    },
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Text(
                        'Сбросить',
                        style: type.caption.copyWith(
                          color: colors.accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  )
                else
                  const SizedBox(height: 48),
              ],
            ),

            // Live Frequency Response Curve Console
            AnimatedOpacity(
              duration: const Duration(milliseconds: 220),
              opacity: isActive ? 1.0 : 0.45,
              child: Container(
                height: 118,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: colors.panelSubtle.withValues(
                    alpha: colors.isDark ? 0.65 : 0.80,
                  ),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: colors.hairlineStrong.withValues(alpha: 0.55),
                    width: 1,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _EqCurvePainter(
                      bandsDb: bands,
                      activeIndex: _draggingBand,
                      accentColor: isActive ? colors.accent : colors.textMuted,
                      gridColor: colors.hairline,
                      zeroLineColor: colors.hairlineStrong,
                      labelColor: colors.textMuted,
                      isDark: colors.isDark,
                    ),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 12),

            // 5 Precision Vertical Faders directly aligned under curve nodes
            AnimatedOpacity(
              duration: const Duration(milliseconds: 220),
              opacity: isActive ? 1.0 : 0.55,
              child: SizedBox(
                height: 196,
                child: Row(
                  children: List<Widget>.generate(5, (idx) {
                    final db = bands[idx];
                    final sign = db > 0.05 ? '+' : '';
                    final active = _draggingBand == idx;
                    final labelColor = active
                        ? colors.accent
                        : (db.abs() > 0.1
                            ? colors.textPrimary
                            : colors.textSecondary);
                    return Expanded(
                      child: Column(
                        children: <Widget>[
                          Text(
                            '$sign${db.toStringAsFixed(db == db.roundToDouble() ? 0 : 1)}',
                            maxLines: 1,
                            style: type.monoTimer.copyWith(
                              fontSize: 11,
                              fontWeight: active
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              color: labelColor,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Expanded(
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                final h = constraints.maxHeight;
                                return Semantics(
                                  label:
                                      'Полоса ${_freqLabels[idx]}, ${db.toStringAsFixed(1)} дБ',
                                  slider: true,
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onVerticalDragStart: (d) =>
                                        _handleBandDrag(idx, d.localPosition.dy, h),
                                    onVerticalDragUpdate: (d) =>
                                        _handleBandDrag(idx, d.localPosition.dy, h),
                                    onVerticalDragEnd: (_) =>
                                        _commitBandDrag(idx),
                                    onVerticalDragCancel: () =>
                                        _commitBandDrag(idx),
                                    onTapDown: (d) {
                                      _handleBandDrag(idx, d.localPosition.dy, h);
                                    },
                                    onTapUp: (_) => _commitBandDrag(idx),
                                    child: Center(
                                      child: SizedBox(
                                        width: 48,
                                        height: h,
                                        child: CustomPaint(
                                          painter: _VerticalFaderPainter(
                                            valueDb: db,
                                            isDragging: active,
                                            accentColor: isActive
                                                ? colors.accent
                                                : colors.textMuted,
                                            trackColor: colors.hairlineStrong
                                                .withValues(alpha: 0.45),
                                            zeroColor: colors.hairlineStrong,
                                            knobSurface: colors.panelElevated,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _freqLabels[idx],
                            maxLines: 1,
                            style: type.caption.copyWith(
                              fontSize: 11,
                              color: active
                                  ? colors.accent
                                  : colors.textMuted,
                              fontWeight: active
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ),
              ),
            ),

            const SizedBox(height: 14),

            // 8 Curated Schemes + auto «Свой» using elastic spring rail
            AziSegmentedRail(
              labels: railLabels,
              selectedIndex: selectedRailIdx,
              onSelected: (i) {
                if (i >= presets.length) return;
                setState(() {
                  _localBands.clear();
                  _localBassPct = null;
                });
                widget.onSelectPreset(presets[i].id);
              },
            ),

            const SizedBox(height: 14),

            // Integrated Bass Boost bar
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text('Усиление баса', style: type.bodyMedium),
                Text(
                  '${bassPct.round()}%',
                  style: type.monoTimer.copyWith(
                    color: bassPct > 0.5 && isActive
                        ? colors.accent
                        : colors.textSecondary,
                  ),
                ),
              ],
            ),
            AziSlider(
              value: bassPct,
              min: 0.0,
              max: 100.0,
              onChanged: (v) => setState(() => _localBassPct = v),
              onChangeEnd: (v) {
                setState(() => _localBassPct = null);
                widget.onBassBoostChangeEnd((v * 10).round());
              },
            ),

            if (!widget.audioFxSupported)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Аппаратный AudioFX недоступен на этом устройстве; настройки сохранены.',
                  style: type.caption,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _EqCurvePainter extends CustomPainter {
  _EqCurvePainter({
    required this.bandsDb,
    required this.activeIndex,
    required this.accentColor,
    required this.gridColor,
    required this.zeroLineColor,
    required this.labelColor,
    required this.isDark,
  });

  final List<double> bandsDb;
  final int? activeIndex;
  final Color accentColor;
  final Color gridColor;
  final Color zeroLineColor;
  final Color labelColor;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    const padTop = 16.0;
    const padBottom = 16.0;
    final usableH = size.height - padTop - padBottom;
    final zeroY = padTop + usableH * 0.5;

    double dbToY(double db) {
      final norm = (12.0 - db.clamp(-12.0, 12.0)) / 24.0;
      return padTop + norm * usableH;
    }

    // Subtle horizontal dB grid lines (+12, +6, 0, -6, -12)
    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: isDark ? 0.55 : 0.70)
      ..strokeWidth = 0.75;
    for (final db in const <double>[12.0, 6.0, -6.0, -12.0]) {
      final y = dbToY(db);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    // Zero reference line
    final zeroPaint = Paint()
      ..color = zeroLineColor.withValues(alpha: 0.75)
      ..strokeWidth = 1.0;
    canvas.drawLine(Offset(0, zeroY), Offset(size.width, zeroY), zeroPaint);

    // Subtle scale markers (+12 / 0 / -12)
    for (final entry in const <(double, String)>[
      (12.0, '+12'),
      (0.0, '0'),
      (-12.0, '-12'),
    ]) {
      final tp = TextPainter(
        text: TextSpan(
          text: entry.$2,
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 9,
            fontWeight: FontWeight.w500,
            color: labelColor.withValues(alpha: 0.75),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(8, dbToY(entry.$1) - tp.height * 0.5));
    }

    // Compute node positions matching the 5 Expanded fader columns underneath
    final colW = size.width / 5.0;
    final nodes = List<Offset>.generate(5, (i) {
      return Offset(colW * (i + 0.5), dbToY(bandsDb[i]));
    });

    // Subtle vertical guides aligned to each band center
    final vGuidePaint = Paint()
      ..color = gridColor.withValues(alpha: isDark ? 0.32 : 0.45)
      ..strokeWidth = 0.75;
    for (final p in nodes) {
      canvas.drawLine(Offset(p.dx, padTop * 0.5), Offset(p.dx, size.height - padBottom * 0.5), vGuidePaint);
    }

    // Build smooth cubic curve across edges + all 5 nodes
    final path = Path();
    path.moveTo(0, nodes.first.dy);
    path.lineTo(nodes.first.dx * 0.45, nodes.first.dy);
    path.cubicTo(
      nodes.first.dx * 0.72,
      nodes.first.dy,
      nodes.first.dx * 0.85,
      nodes.first.dy,
      nodes.first.dx,
      nodes.first.dy,
    );
    for (int i = 0; i < nodes.length - 1; i++) {
      final p0 = nodes[i];
      final p1 = nodes[i + 1];
      final midX = (p0.dx + p1.dx) * 0.5;
      path.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
    }
    path.cubicTo(
      nodes.last.dx + (size.width - nodes.last.dx) * 0.25,
      nodes.last.dy,
      nodes.last.dx + (size.width - nodes.last.dx) * 0.55,
      nodes.last.dy,
      size.width,
      nodes.last.dy,
    );

    // Soft area fill anchored to the 0 dB axis
    final fillPath = Path.from(path)
      ..lineTo(size.width, zeroY)
      ..lineTo(0, zeroY)
      ..close();
    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          accentColor.withValues(alpha: isDark ? 0.22 : 0.16),
          accentColor.withValues(alpha: 0.02),
          accentColor.withValues(alpha: isDark ? 0.14 : 0.10),
        ],
        stops: const <double>[0.0, 0.5, 1.0],
      ).createShader(Offset.zero & size);
    canvas.drawPath(fillPath, fillPaint);

    // Soft outer glow stroke
    final glowPaint = Paint()
      ..color = accentColor.withValues(alpha: isDark ? 0.34 : 0.20)
      ..strokeWidth = 5.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0);
    canvas.drawPath(path, glowPaint);

    // Crisp vector stroke
    final strokePaint = Paint()
      ..color = accentColor
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(path, strokePaint);

    // Band node markers
    for (int i = 0; i < nodes.length; i++) {
      final p = nodes[i];
      final isHot = activeIndex == i;
      if (isHot) {
        canvas.drawCircle(
          p,
          9.5,
          Paint()..color = accentColor.withValues(alpha: 0.22),
        );
      }
      canvas.drawCircle(
        p,
        isHot ? 5.2 : 3.8,
        Paint()..color = accentColor,
      );
      canvas.drawCircle(
        p,
        isHot ? 2.4 : 1.7,
        Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.92),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _EqCurvePainter oldDelegate) {
    if (oldDelegate.activeIndex != activeIndex ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.isDark != isDark) {
      return true;
    }
    for (int i = 0; i < 5; i++) {
      if ((oldDelegate.bandsDb[i] - bandsDb[i]).abs() > 0.005) {
        return true;
      }
    }
    return false;
  }
}

class _VerticalFaderPainter extends CustomPainter {
  _VerticalFaderPainter({
    required this.valueDb,
    required this.isDragging,
    required this.accentColor,
    required this.trackColor,
    required this.zeroColor,
    required this.knobSurface,
  });

  final double valueDb;
  final bool isDragging;
  final Color accentColor;
  final Color trackColor;
  final Color zeroColor;
  final Color knobSurface;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    const pad = 10.0;
    final top = pad;
    final bottom = size.height - pad;
    final usable = (bottom - top).clamp(1.0, size.height);
    final zeroY = top + usable * 0.5;
    final norm = (12.0 - valueDb.clamp(-12.0, 12.0)) / 24.0;
    final knobY = top + norm * usable;

    // Background channel
    final trackPaint = Paint()
      ..color = trackColor
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(cx, top), Offset(cx, bottom), trackPaint);

    // Center 0 dB tick mark
    final tickPaint = Paint()
      ..color = zeroColor.withValues(alpha: 0.85)
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(cx - 8, zeroY), Offset(cx + 8, zeroY), tickPaint);

    // Active filled stem radiating from 0 dB
    if ((knobY - zeroY).abs() > 1.0) {
      final activePaint = Paint()
        ..color = accentColor
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(cx, zeroY), Offset(cx, knobY), activePaint);
    }

    // Subtle halo when dragging
    if (isDragging) {
      canvas.drawCircle(
        Offset(cx, knobY),
        14.0,
        Paint()..color = accentColor.withValues(alpha: 0.18),
      );
    }

    // Precision horizontal fader cap
    final capW = isDragging ? 24.0 : 20.0;
    final capH = isDragging ? 13.0 : 11.0;
    final capRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(cx, knobY), width: capW, height: capH),
      const Radius.circular(6),
    );
    canvas.drawRRect(capRect, Paint()..color = knobSurface);
    canvas.drawRRect(
      capRect,
      Paint()
        ..color = isDragging ? accentColor : accentColor.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = isDragging ? 2.0 : 1.5,
    );
    // Center hairline notch on cap
    canvas.drawLine(
      Offset(cx - 5, knobY),
      Offset(cx + 5, knobY),
      Paint()
        ..color = accentColor
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _VerticalFaderPainter oldDelegate) {
    return (oldDelegate.valueDb - valueDb).abs() > 0.005 ||
        oldDelegate.isDragging != isDragging ||
        oldDelegate.accentColor != accentColor;
  }
}
