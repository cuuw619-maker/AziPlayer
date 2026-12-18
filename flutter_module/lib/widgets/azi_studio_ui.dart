import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../services/azi_crash_shield.dart';
import '../theme/azi_studio_theme.dart';
import 'azi_studio_icons.dart';

/// Tactile spring scale wrapper for custom studio buttons and rows.
class AziSpringPress extends StatefulWidget {
  const AziSpringPress({
    super.key,
    required this.child,
    this.onTap,
    this.scaleDown = 0.965,
    this.enabled = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double scaleDown;
  final bool enabled;

  @override
  State<AziSpringPress> createState() => _AziSpringPressState();
}

class _AziSpringPressState extends State<AziSpringPress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController.unbounded(vsync: this, value: 1.0);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _animateTo(double target) {
    _ctrl.animateWith(
      SpringSimulation(AziSprings.press, _ctrl.value, target, 0.0),
    );
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.enabled && widget.onTap != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: active ? (_) => _animateTo(widget.scaleDown) : null,
      onTapUp: active ? (_) => _animateTo(1.0) : null,
      onTapCancel: active ? () => _animateTo(1.0) : null,
      onTap: active
          ? () {
              HapticFeedback.selectionClick();
              widget.onTap?.call();
            }
          : null,
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, child) {
          final s = _ctrl.value.clamp(0.88, 1.04);
          return Transform.scale(scale: s, child: child);
        },
        child: widget.child,
      ),
    );
  }
}

/// Matte studio container with hairline border and optional subtle accent glow.
class AziPanel extends StatelessWidget {
  const AziPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = 18,
    this.color,
    this.borderColor,
    this.glowColor,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final Color? color;
  final Color? borderColor;
  final Color? glowColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final panel = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? colors.panel,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: borderColor ?? colors.hairline,
          width: 1,
        ),
        boxShadow: glowColor == null
            ? null
            : <BoxShadow>[
                BoxShadow(
                  color: glowColor!.withValues(alpha: 0.18),
                  blurRadius: 24,
                  spreadRadius: -4,
                ),
              ],
      ),
      child: child,
    );
    if (onTap == null) return panel;
    return AziSpringPress(onTap: onTap, child: panel);
  }
}

enum AziButtonVariant { primary, secondary, ghost, danger }

/// Architectural studio button (>= 48dp height, subtle 14dp radius).
class AziButton extends StatelessWidget {
  const AziButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.variant = AziButtonVariant.primary,
    this.expanded = false,
    this.compact = false,
    this.testKey,
  });

  final String label;
  final VoidCallback? onPressed;
  final AziIconKind? icon;
  final AziButtonVariant variant;
  final bool expanded;
  final bool compact;
  final Key? testKey;

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final enabled = onPressed != null;

    Color bg;
    Color fg;
    Color border;
    switch (variant) {
      case AziButtonVariant.primary:
        bg = enabled ? colors.accent : colors.panelElevated;
        fg = enabled ? colors.onAccent : colors.textMuted;
        border = bg;
        break;
      case AziButtonVariant.secondary:
        bg = colors.panelElevated;
        fg = enabled ? colors.textPrimary : colors.textMuted;
        border = colors.hairlineStrong;
        break;
      case AziButtonVariant.ghost:
        bg = const Color(0x00000000);
        fg = enabled ? colors.textSecondary : colors.textMuted;
        border = colors.hairline;
        break;
      case AziButtonVariant.danger:
        bg = colors.dangerSurface;
        fg = enabled ? colors.danger : colors.textMuted;
        border = colors.danger.withValues(alpha: 0.35);
        break;
    }

    final row = Row(
      mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        if (icon != null) ...<Widget>[
          AziIcon(icon!, size: 18, color: fg),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: compact ? 13 : 14,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.05,
              color: fg,
            ),
          ),
        ),
      ],
    );

    final body = Container(
      key: testKey,
      constraints: BoxConstraints(
        minHeight: 48,
        minWidth: expanded ? double.infinity : 48,
      ),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 14 : 18,
        vertical: 12,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border, width: 1),
      ),
      alignment: Alignment.center,
      child: row,
    );

    return AziSpringPress(
      enabled: enabled,
      onTap: onPressed,
      child: expanded ? SizedBox(width: double.infinity, child: body) : body,
    );
  }
}

/// Accessible icon button guaranteeing >= 48x48dp hit target.
class AziIconButton extends StatelessWidget {
  const AziIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.semanticsLabel,
    this.color,
    this.backgroundColor,
    this.borderColor,
    this.iconSize = 20,
    this.visualSize = 42,
    this.borderRadius = 13,
  });

  final AziIconKind icon;
  final VoidCallback? onPressed;
  final String semanticsLabel;
  final Color? color;
  final Color? backgroundColor;
  final Color? borderColor;
  final double iconSize;
  final double visualSize;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final fg = onPressed == null
        ? colors.textMuted
        : (color ?? colors.textPrimary);

    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: semanticsLabel,
      child: AziSpringPress(
        enabled: onPressed != null,
        onTap: onPressed,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: Container(
              width: visualSize,
              height: visualSize,
              decoration: backgroundColor == null && borderColor == null
                  ? null
                  : BoxDecoration(
                      color: backgroundColor ?? const Color(0x00000000),
                      borderRadius: BorderRadius.circular(borderRadius),
                      border: borderColor == null
                          ? null
                          : Border.all(color: borderColor!, width: 1),
                    ),
              alignment: Alignment.center,
              child: AziIcon(icon, size: iconSize, color: fg),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pure WidgetsApp text field built directly on EditableText.
class AziTextField extends StatefulWidget {
  const AziTextField({
    super.key,
    required this.controller,
    this.placeholder = '',
    this.leadingIcon,
    this.trailing,
    this.maxLines = 1,
    this.minLines,
    this.onChanged,
    this.onSubmitted,
    this.autofocus = false,
    this.monospace = false,
  });

  final TextEditingController controller;
  final String placeholder;
  final AziIconKind? leadingIcon;
  final Widget? trailing;
  final int maxLines;
  final int? minLines;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;
  final bool monospace;

  @override
  State<AziTextField> createState() => _AziTextFieldState();
}

class _AziTextFieldState extends State<AziTextField> {
  final FocusNode _focusNode = FocusNode();
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
    widget.controller.addListener(_onTextChange);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    widget.controller.removeListener(_onTextChange);
    _focusNode.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (mounted) setState(() => _focused = _focusNode.hasFocus);
  }

  void _onTextChange() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final isEmpty = widget.controller.text.isEmpty;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _focusNode.requestFocus(),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: AziSprings.smoothOut,
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: colors.panelElevated,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: _focused
                ? colors.accent.withValues(alpha: 0.65)
                : colors.hairline,
            width: 1,
          ),
        ),
        child: Row(
          crossAxisAlignment: widget.maxLines > 1
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.center,
          children: <Widget>[
            if (widget.leadingIcon != null) ...<Widget>[
              Padding(
                padding: EdgeInsets.only(top: widget.maxLines > 1 ? 2 : 0),
                child: AziIcon(
                  widget.leadingIcon!,
                  size: 18,
                  color: _focused ? colors.accent : colors.textMuted,
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Stack(
                alignment: Alignment.topLeft,
                children: <Widget>[
                  if (isEmpty && widget.placeholder.isNotEmpty)
                    IgnorePointer(
                      child: Text(
                        widget.placeholder,
                        maxLines: widget.maxLines,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: widget.monospace ? 12.5 : 14,
                          color: colors.textMuted,
                        ),
                      ),
                    ),
                  EditableText(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    autofocus: widget.autofocus,
                    maxLines: widget.maxLines,
                    minLines: widget.minLines,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: widget.monospace ? 12.5 : 14,
                      height: widget.monospace ? 1.45 : 1.32,
                      color: colors.textPrimary,
                    ),
                    cursorColor: colors.accent,
                    backgroundCursorColor: colors.panelSubtle,
                    onChanged: widget.onChanged,
                    onSubmitted: widget.onSubmitted,
                  ),
                ],
              ),
            ),
            if (widget.trailing != null) ...<Widget>[
              const SizedBox(width: 8),
              widget.trailing!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Custom spring studio toggle switch (>= 48dp touch height).
class AziToggle extends StatelessWidget {
  const AziToggle({
    super.key,
    required this.value,
    required this.onChanged,
    this.semanticsLabel,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    return Semantics(
      toggled: value,
      label: semanticsLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          onChanged(!value);
        },
        child: SizedBox(
          width: 56,
          height: 48,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: AziSprings.smoothOut,
              width: 48,
              height: 26,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: value ? colors.accent : colors.panelElevated,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(
                  color: value ? colors.accent : colors.hairlineStrong,
                  width: 1,
                ),
              ),
              child: AnimatedAlign(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutBack,
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: value ? colors.onAccent : colors.textSecondary,
                    shape: BoxShape.circle,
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

/// Horizontal scrollable segmented tab rail with glowing active underline.
/// Eliminates clipping on admin moderation tabs (`Доступ 3+`, `Никнеймы`, `Медиа`, `Эмодзи`, `Жалобы`).
class AziSegmentedRail extends StatelessWidget {
  const AziSegmentedRail({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onSelected,
    this.badges,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<int>? badges;

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: List<Widget>.generate(labels.length, (i) {
          final active = i == selectedIndex;
          final badgeCount = (badges != null && i < badges!.length) ? badges![i] : 0;
          return Padding(
            padding: EdgeInsets.only(right: i == labels.length - 1 ? 0 : 6),
            child: AziSpringPress(
              onTap: () => onSelected(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: AziSprings.smoothOut,
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: active ? colors.panelElevated : const Color(0x00000000),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: active ? colors.hairlineStrong : colors.hairline,
                    width: 1,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          labels[i],
                          maxLines: 1,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 13,
                            fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                            color: active ? colors.textPrimary : colors.textSecondary,
                          ),
                        ),
                        if (badgeCount > 0) ...<Widget>[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: colors.accent.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              badgeCount > 99 ? '99+' : '$badgeCount',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: colors.accent,
                                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 5),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: AziSprings.smoothOut,
                      height: 2,
                      width: active ? 22 : 0,
                      decoration: BoxDecoration(
                        color: colors.accent,
                        borderRadius: BorderRadius.circular(1),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class AziDockTabItem {
  const AziDockTabItem({
    required this.icon,
    required this.label,
    this.badgeCount = 0,
  });

  final AziIconKind icon;
  final String label;
  final int badgeCount;
}

/// Floating Dark Studio 4-tab dock bar with glowing active underline.
/// Replaces the Material 3 pill NavigationBar.
class AziDockNav extends StatelessWidget {
  const AziDockNav({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<AziDockTabItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(14, 0, 14, math.max(bottomInset, 10)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            height: 64,
            decoration: BoxDecoration(
              color: colors.panel.withValues(alpha: colors.isDark ? 0.88 : 0.92),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: colors.hairlineStrong, width: 1),
            ),
            child: Row(
              children: List<Widget>.generate(items.length, (i) {
                final item = items[i];
                final active = i == selectedIndex;
                return Expanded(
                  child: Semantics(
                    button: true,
                    selected: active,
                    label: item.label,
                    child: AziSpringPress(
                      scaleDown: 0.92,
                      onTap: () => onSelected(i),
                      child: SizedBox(
                        height: 64,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: <Widget>[
                            Stack(
                              clipBehavior: Clip.none,
                              children: <Widget>[
                                AziIcon(
                                  item.icon,
                                  size: 21,
                                  color: active ? colors.accent : colors.textMuted,
                                  strokeWidth: active ? 2.1 : 1.7,
                                ),
                                if (item.badgeCount > 0)
                                  Positioned(
                                    right: -6,
                                    top: -4,
                                    child: Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: colors.accent,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              item.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 10.5,
                                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                                letterSpacing: 0.1,
                                color: active ? colors.textPrimary : colors.textMuted,
                              ),
                            ),
                            const SizedBox(height: 4),
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 240),
                              curve: AziSprings.smoothOut,
                              height: 2,
                              width: active ? 18 : 0,
                              decoration: BoxDecoration(
                                color: colors.accent,
                                borderRadius: BorderRadius.circular(1),
                                boxShadow: active
                                    ? <BoxShadow>[
                                        BoxShadow(
                                          color: colors.accent.withValues(alpha: 0.7),
                                          blurRadius: 8,
                                        ),
                                      ]
                                    : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}

/// RepaintBoundary-isolated audio progress scrubber with smooth drag feedback.
class AziScrubber extends StatefulWidget {
  const AziScrubber({
    super.key,
    required this.value,
    required this.onChanged,
    this.onChangeEnd,
    this.activeColor,
    this.trackColor,
    this.height = 40,
  });

  final double value;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onChangeEnd;
  final Color? activeColor;
  final Color? trackColor;
  final double height;

  @override
  State<AziScrubber> createState() => _AziScrubberState();
}

class _AziScrubberState extends State<AziScrubber> {
  double? _dragValue;

  void _updateFromDx(double dx, double width) {
    if (width <= 0) return;
    final next = (dx / width).clamp(0.0, 1.0);
    setState(() => _dragValue = next);
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final shown = (_dragValue ?? widget.value).clamp(0.0, 1.0);
    final active = widget.activeColor ?? colors.accent;
    final track = widget.trackColor ?? colors.hairlineStrong;

    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final barHeight = _dragValue != null ? 5.0 : 3.0;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (d) => _updateFromDx(d.localPosition.dx, width),
            onHorizontalDragUpdate: (d) => _updateFromDx(d.localPosition.dx, width),
            onHorizontalDragEnd: (_) {
              final endVal = _dragValue ?? widget.value;
              setState(() => _dragValue = null);
              widget.onChangeEnd?.call(endVal);
            },
            onTapDown: (d) {
              _updateFromDx(d.localPosition.dx, width);
              final endVal = (d.localPosition.dx / width).clamp(0.0, 1.0);
              setState(() => _dragValue = null);
              widget.onChangeEnd?.call(endVal);
            },
            child: SizedBox(
              height: math.max(widget.height, 48),
              width: double.infinity,
              child: CustomPaint(
                painter: _AziScrubberPainter(
                  progress: shown,
                  barHeight: barHeight,
                  dragging: _dragValue != null,
                  activeColor: active,
                  trackColor: track,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _AziScrubberPainter extends CustomPainter {
  const _AziScrubberPainter({
    required this.progress,
    required this.barHeight,
    required this.dragging,
    required this.activeColor,
    required this.trackColor,
  });

  final double progress;
  final double barHeight;
  final bool dragging;
  final Color activeColor;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height * 0.5;
    final r = Radius.circular(barHeight * 0.5);
    final trackRect = Rect.fromLTWH(0, cy - barHeight * 0.5, size.width, barHeight);
    canvas.drawRRect(
      RRect.fromRectAndRadius(trackRect, r),
      Paint()..color = trackColor,
    );

    final fillW = (size.width * progress).clamp(0.0, size.width);
    final fillRect = Rect.fromLTWH(0, cy - barHeight * 0.5, fillW, barHeight);
    canvas.drawRRect(
      RRect.fromRectAndRadius(fillRect, r),
      Paint()..color = activeColor,
    );

    final thumbR = dragging ? 7.0 : 4.5;
    canvas.drawCircle(
      Offset(fillW, cy),
      thumbR,
      Paint()..color = activeColor,
    );
  }

  @override
  bool shouldRepaint(covariant _AziScrubberPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.dragging != dragging ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.trackColor != trackColor;
  }
}

/// Impeller GLSL Fragment Shader live cover-art backdrop with graceful
/// fallback for host VM tests where runtime shaders aren't compiled.
class AziShaderBackdrop extends StatefulWidget {
  const AziShaderBackdrop({
    super.key,
    required this.colors,
    required this.isPlaying,
    required this.isDark,
    this.energy = 0.25,
    this.glowIntensity = 0.78,
    this.speedMultiplier = 1.0,
    this.vignetteStrength = 0.52,
    this.child,
  });

  final List<Color> colors;
  final bool isPlaying;
  final bool isDark;
  final double energy;
  final double glowIntensity;
  final double speedMultiplier;
  final double vignetteStrength;
  final Widget? child;

  @override
  State<AziShaderBackdrop> createState() => _AziShaderBackdropState();
}

class _AziShaderBackdropState extends State<AziShaderBackdrop>
    with SingleTickerProviderStateMixin {
  static ui.FragmentProgram? _cachedProgram;
  static bool _loadAttempted = false;

  late final Ticker _ticker;
  ui.FragmentShader? _shader;
  double _time = 0.0;
  Duration _lastElapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    _initShader();
    _ticker = createTicker(_onTick)..start();
  }

  Future<void> _initShader() async {
    try {
      if (!_loadAttempted) {
        _loadAttempted = true;
        _cachedProgram = await ui.FragmentProgram.fromAsset('shaders/studio_glow.frag');
      }
      final prog = _cachedProgram;
      if (prog != null && mounted) {
        setState(() {
          _shader = prog.fragmentShader();
        });
      }
    } catch (_) {
      // Fallback gradient painter handles host VM tests / unsupported GPUs cleanly.
    }
  }

  void _onTick(Duration elapsed) {
    final dt = (elapsed - _lastElapsed).inMicroseconds / 1000000.0;
    _lastElapsed = elapsed;
    if (dt <= 0 || dt > 0.25) return;
    final speed = widget.speedMultiplier.clamp(0.0, 3.0);
    _time += dt * speed;
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c0 = widget.colors.isNotEmpty
        ? widget.colors[0]
        : const Color(0xFF4A5072);
    final c1 = widget.colors.length > 1
        ? widget.colors[1]
        : const Color(0xFF282C3E);
    final c2 = widget.colors.length > 2
        ? widget.colors[2]
        : const Color(0xFF6B5C48);

    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          CustomPaint(
            painter: _StudioShaderPainter(
              shader: _shader,
              time: _time,
              energy: widget.energy,
              isPlaying: widget.isPlaying,
              glowIntensity: widget.glowIntensity,
              vignette: widget.vignetteStrength,
              isDark: widget.isDark,
              c0: c0,
              c1: c1,
              c2: c2,
            ),
          ),
          if (widget.child != null) widget.child!,
        ],
      ),
    );
  }
}

class _StudioShaderPainter extends CustomPainter {
  const _StudioShaderPainter({
    required this.shader,
    required this.time,
    required this.energy,
    required this.isPlaying,
    required this.glowIntensity,
    required this.vignette,
    required this.isDark,
    required this.c0,
    required this.c1,
    required this.c2,
  });

  final ui.FragmentShader? shader;
  final double time;
  final double energy;
  final bool isPlaying;
  final double glowIntensity;
  final double vignette;
  final bool isDark;
  final Color c0;
  final Color c1;
  final Color c2;

  @override
  void paint(Canvas canvas, Size size) {
    final activeShader = shader;
    if (activeShader != null) {
      activeShader
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setFloat(2, time)
        ..setFloat(3, energy.clamp(0.0, 1.0))
        ..setFloat(4, isPlaying ? 1.0 : 0.0)
        ..setFloat(5, glowIntensity.clamp(0.0, 1.6))
        ..setFloat(6, vignette.clamp(0.0, 1.0))
        ..setFloat(7, c0.r)
        ..setFloat(8, c0.g)
        ..setFloat(9, c0.b)
        ..setFloat(10, c1.r)
        ..setFloat(11, c1.g)
        ..setFloat(12, c1.b)
        ..setFloat(13, c2.r)
        ..setFloat(14, c2.g)
        ..setFloat(15, c2.b)
        ..setFloat(16, isDark ? 1.0 : 0.0);

      canvas.drawRect(
        Offset.zero & size,
        Paint()..shader = activeShader,
      );
      return;
    }

    // Smooth software fallback matching shader mood when FragmentShader is unavailable.
    final base = isDark ? const Color(0xFF0A0A0D) : const Color(0xFFF4F3EF);
    canvas.drawRect(Offset.zero & size, Paint()..color = base);

    final dx0 = math.sin(time * 0.4) * size.width * 0.18;
    final dy0 = math.cos(time * 0.3) * size.height * 0.12;
    final grad0 = RadialGradient(
      center: Alignment(dx0 / math.max(size.width, 1), dy0 / math.max(size.height, 1) - 0.15),
      radius: 0.9,
      colors: <Color>[
        c0.withValues(alpha: (isDark ? 0.38 : 0.22) * glowIntensity.clamp(0.3, 1.4)),
        base.withValues(alpha: 0.0),
      ],
    );
    canvas.drawRect(
      Offset.zero & size,
      Paint()..shader = grad0.createShader(Offset.zero & size),
    );
    final grad1 = RadialGradient(
      center: Alignment(-dx0 / math.max(size.width, 1), -dy0 / math.max(size.height, 1) + 0.22),
      radius: 0.85,
      colors: <Color>[
        c1.withValues(alpha: (isDark ? 0.30 : 0.16) * glowIntensity.clamp(0.3, 1.4)),
        base.withValues(alpha: 0.0),
      ],
    );
    canvas.drawRect(
      Offset.zero & size,
      Paint()..shader = grad1.createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(covariant _StudioShaderPainter oldDelegate) => true;
}

/// Overlay shown whenever the 3-layer Crash Shield intercepts an error
/// across Dart/Flutter, Rust (`catch_unwind`), or Kotlin/Android.
class AziCrashShieldOverlay extends StatefulWidget {
  const AziCrashShieldOverlay({
    super.key,
    required this.report,
    required this.onContinue,
    required this.onEnableSafeMode,
    required this.onReloadScreen,
  });

  final AziCrashReport report;
  final VoidCallback onContinue;
  final VoidCallback onEnableSafeMode;
  final VoidCallback onReloadScreen;

  @override
  State<AziCrashShieldOverlay> createState() => _AziCrashShieldOverlayState();
}

class _AziCrashShieldOverlayState extends State<AziCrashShieldOverlay> {
  bool _showTrace = false;
  bool _copied = false;

  Future<void> _copyReport() async {
    await Clipboard.setData(ClipboardData(text: widget.report.formattedDetails));
    if (!mounted) return;
    setState(() => _copied = true);
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);

    return ColoredBox(
      color: colors.scrim,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: AziPanel(
                color: colors.panel,
                borderColor: colors.danger.withValues(alpha: 0.45),
                glowColor: colors.danger,
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: colors.dangerSurface,
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(color: colors.danger.withValues(alpha: 0.35)),
                          ),
                          alignment: Alignment.center,
                          child: AziIcon(AziIconKind.shield, size: 22, color: colors.danger),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text('Перехвачен сбой', style: type.titleMd),
                              const SizedBox(height: 2),
                              Text(
                                'Источник: ${widget.report.humanSource}',
                                style: type.caption.copyWith(color: colors.danger),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Azi Player остановил закрытие приложения. Вы можете продолжить работу или отключить плагины в Безопасном режиме.',
                      style: type.body.copyWith(color: colors.textSecondary),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colors.dangerSurface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: colors.danger.withValues(alpha: 0.25)),
                      ),
                      child: Text(
                        widget.report.message,
                        maxLines: 5,
                        overflow: TextOverflow.ellipsis,
                        style: type.monoCode.copyWith(color: colors.danger),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        AziButton(
                          label: _showTrace ? 'Скрыть детали' : 'Стек ошибки',
                          variant: AziButtonVariant.ghost,
                          compact: true,
                          onPressed: () => setState(() => _showTrace = !_showTrace),
                        ),
                        AziButton(
                          label: _copied ? 'Скопировано' : 'Копировать лог',
                          icon: _copied ? AziIconKind.check : AziIconKind.copy,
                          variant: AziButtonVariant.ghost,
                          compact: true,
                          onPressed: _copyReport,
                        ),
                      ],
                    ),
                    if (_showTrace && widget.report.stackTrace.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        constraints: const BoxConstraints(maxHeight: 160),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: colors.background,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: colors.hairline),
                        ),
                        child: SingleChildScrollView(
                          child: Text(
                            widget.report.stackTrace,
                            style: type.monoCode.copyWith(fontSize: 11),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    AziButton(
                      label: 'Продолжить работу',
                      expanded: true,
                      variant: AziButtonVariant.primary,
                      onPressed: widget.onContinue,
                    ),
                    const SizedBox(height: 8),
                    AziButton(
                      label: 'Отключить плагины (Безопасный режим)',
                      icon: AziIconKind.shield,
                      expanded: true,
                      variant: AziButtonVariant.danger,
                      onPressed: widget.onEnableSafeMode,
                    ),
                    const SizedBox(height: 8),
                    AziButton(
                      label: 'Перезагрузить экран',
                      icon: AziIconKind.refresh,
                      expanded: true,
                      variant: AziButtonVariant.secondary,
                      onPressed: widget.onReloadScreen,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Custom matte dialog sheet wrapper for pure WidgetsApp overlays.
class AziModalFrame extends StatelessWidget {
  const AziModalFrame({
    super.key,
    required this.title,
    required this.child,
    required this.onClose,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final Widget child;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);
    return ColoredBox(
      color: colors.scrim,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onClose,
        child: Center(
          child: GestureDetector(
            onTap: () {},
            child: Container(
              margin: const EdgeInsets.all(18),
              constraints: const BoxConstraints(maxWidth: 520, maxHeight: 680),
              decoration: BoxDecoration(
                color: colors.panel,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: colors.hairlineStrong),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 10, 10),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(title, style: type.titleMd),
                              if (subtitle != null) ...<Widget>[
                                const SizedBox(height: 2),
                                Text(subtitle!, style: type.caption),
                              ],
                            ],
                          ),
                        ),
                        AziIconButton(
                          icon: AziIconKind.close,
                          semanticsLabel: 'Закрыть',
                          onPressed: onClose,
                        ),
                      ],
                    ),
                  ),
                  Container(height: 1, color: colors.hairline),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(18),
                      child: child,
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
}
