import 'dart:math' as math;

import 'package:flutter/physics.dart';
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

/// Horizontal scrollable segmented tab rail with sliding spring active pill.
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
          final badgeCount =
              (badges != null && i < badges!.length) ? badges![i] : 0;
          return Padding(
            padding: EdgeInsets.only(right: i == labels.length - 1 ? 0 : 6),
            child: AziSpringPress(
              scaleDown: 0.94,
              onTap: () => onSelected(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: AziSprings.smoothOut,
                constraints: const BoxConstraints(minHeight: 48),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: active
                      ? colors.accent.withValues(alpha: colors.isDark ? 0.16 : 0.12)
                      : colors.panelSubtle.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: active
                        ? colors.accent.withValues(alpha: 0.45)
                        : colors.hairline,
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
                            fontWeight:
                                active ? FontWeight.w600 : FontWeight.w500,
                            color: active
                                ? colors.textPrimary
                                : colors.textSecondary,
                          ),
                        ),
                        if (badgeCount > 0) ...<Widget>[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colors.accent.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              badgeCount > 99 ? '99+' : '$badgeCount',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: colors.accent,
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 5),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 240),
                      curve: Curves.easeOutBack,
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
    this.activeIcon,
    this.badgeCount = 0,
  });

  final AziIconKind icon;
  final AziIconKind? activeIcon;
  final String label;
  final int badgeCount;
}

/// Floating frosted-surface 4-tab dock bar with a physically sliding spring
/// capsule indicator. Zero BackdropFilter blur passes for silky 120Hz scrolling.
class AziDockNav extends StatefulWidget {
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
  State<AziDockNav> createState() => _AziDockNavState();
}

class _AziDockNavState extends State<AziDockNav>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pillCtrl;

  @override
  void initState() {
    super.initState();
    _pillCtrl = AnimationController.unbounded(
      vsync: this,
      value: widget.selectedIndex.toDouble(),
    );
  }

  @override
  void didUpdateWidget(covariant AziDockNav oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex) {
      _pillCtrl.animateWith(
        SpringSimulation(
          AziSprings.dockPill,
          _pillCtrl.value,
          widget.selectedIndex.toDouble(),
          0.0,
        ),
      );
    }
  }

  @override
  void dispose() {
    _pillCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final count = math.max(widget.items.length, 1);

    return RepaintBoundary(
      child: Padding(
        padding: EdgeInsets.fromLTRB(14, 0, 14, math.max(bottomInset, 10)),
        child: Container(
          height: 64,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[colors.glassTop, colors.glassBottom],
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: colors.glassBorder, width: 1),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: const Color(0xFF000000)
                    .withValues(alpha: colors.isDark ? 0.42 : 0.08),
                blurRadius: 24,
                offset: const Offset(0, 10),
                spreadRadius: -4,
              ),
            ],
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final tabW = constraints.maxWidth / count;
              return Stack(
                children: <Widget>[
                  AnimatedBuilder(
                    animation: _pillCtrl,
                    builder: (context, _) {
                      final clamped = _pillCtrl.value.clamp(
                        -0.12,
                        count - 0.88,
                      );
                      return Positioned(
                        left: clamped * tabW,
                        top: 0,
                        bottom: 0,
                        width: tabW,
                        child: Container(
                          decoration: BoxDecoration(
                            color: colors.accent.withValues(
                              alpha: colors.isDark ? 0.14 : 0.10,
                            ),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: colors.accent.withValues(
                                alpha: colors.isDark ? 0.24 : 0.18,
                              ),
                              width: 1,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  Row(
                    children: List<Widget>.generate(widget.items.length, (i) {
                      final item = widget.items[i];
                      final active = i == widget.selectedIndex;
                      final shownIcon =
                          active ? (item.activeIcon ?? item.icon) : item.icon;
                      return Expanded(
                        child: Semantics(
                          button: true,
                          selected: active,
                          label: item.label,
                          child: AziSpringPress(
                            scaleDown: 0.90,
                            onTap: () => widget.onSelected(i),
                            child: SizedBox(
                              height: 56,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: <Widget>[
                                  Stack(
                                    clipBehavior: Clip.none,
                                    children: <Widget>[
                                      AnimatedScale(
                                        scale: active ? 1.08 : 1.0,
                                        duration:
                                            const Duration(milliseconds: 220),
                                        curve: Curves.easeOutBack,
                                        child: AziIcon(
                                          shownIcon,
                                          size: 21,
                                          color: active
                                              ? colors.accent
                                              : colors.textMuted,
                                          strokeWidth: active ? 2.0 : 1.7,
                                        ),
                                      ),
                                      if (item.badgeCount > 0)
                                        Positioned(
                                          right: -7,
                                          top: -4,
                                          child: Container(
                                            constraints: const BoxConstraints(
                                              minWidth: 9,
                                              minHeight: 9,
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: colors.accent,
                                              borderRadius:
                                                  BorderRadius.circular(5),
                                            ),
                                            child: item.badgeCount > 1
                                                ? Text(
                                                    item.badgeCount > 9
                                                        ? '9+'
                                                        : '${item.badgeCount}',
                                                    style: TextStyle(
                                                      fontFamily: 'Inter',
                                                      fontSize: 8.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: colors.onAccent,
                                                    ),
                                                  )
                                                : null,
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    item.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 10.5,
                                      fontWeight: active
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                      letterSpacing: 0.08,
                                      color: active
                                          ? colors.textPrimary
                                          : colors.textMuted,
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
                ],
              );
            },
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

/// Zero-idle-cost ambient cover-art gradient backdrop.
/// Smoothly crossfades its 3 soft radial orbs ONLY when the palette changes;
/// rests at 0% GPU/CPU usage between track switches.
class AziAmbientBackdrop extends StatefulWidget {
  const AziAmbientBackdrop({
    super.key,
    required this.colors,
    required this.isDark,
    this.glowIntensity = 0.75,
    this.child,
  });

  final List<Color> colors;
  final bool isDark;
  final double glowIntensity;
  final Widget? child;

  @override
  State<AziAmbientBackdrop> createState() => _AziAmbientBackdropState();
}

class _AziAmbientBackdropState extends State<AziAmbientBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fadeCtrl;
  late Color _from0;
  late Color _from1;
  late Color _from2;
  late Color _to0;
  late Color _to1;
  late Color _to2;

  Color _pick(List<Color> list, int idx, Color fallback) =>
      list.length > idx ? list[idx] : fallback;

  @override
  void initState() {
    super.initState();
    _to0 = _pick(widget.colors, 0, const Color(0xFF3E4566));
    _to1 = _pick(widget.colors, 1, const Color(0xFF23283A));
    _to2 = _pick(widget.colors, 2, const Color(0xFF5D4C3C));
    _from0 = _to0;
    _from1 = _to1;
    _from2 = _to2;
    _fadeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
      value: 1.0,
    );
  }

  @override
  void didUpdateWidget(covariant AziAmbientBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next0 = _pick(widget.colors, 0, const Color(0xFF3E4566));
    final next1 = _pick(widget.colors, 1, const Color(0xFF23283A));
    final next2 = _pick(widget.colors, 2, const Color(0xFF5D4C3C));
    if (next0 != _to0 ||
        next1 != _to1 ||
        next2 != _to2 ||
        oldWidget.isDark != widget.isDark) {
      final t = Curves.easeOutCubic.transform(_fadeCtrl.value);
      _from0 = Color.lerp(_from0, _to0, t) ?? _to0;
      _from1 = Color.lerp(_from1, _to1, t) ?? _to1;
      _from2 = Color.lerp(_from2, _to2, t) ?? _to2;
      _to0 = next0;
      _to1 = next1;
      _to2 = next2;
      _fadeCtrl.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        RepaintBoundary(
          child: AnimatedBuilder(
            animation: _fadeCtrl,
            builder: (context, _) {
              final t = Curves.easeOutCubic.transform(_fadeCtrl.value);
              return CustomPaint(
                painter: _AmbientGradientPainter(
                  isDark: widget.isDark,
                  glowIntensity: widget.glowIntensity,
                  c0: Color.lerp(_from0, _to0, t) ?? _to0,
                  c1: Color.lerp(_from1, _to1, t) ?? _to1,
                  c2: Color.lerp(_from2, _to2, t) ?? _to2,
                ),
              );
            },
          ),
        ),
        if (widget.child != null) widget.child!,
      ],
    );
  }
}

class _AmbientGradientPainter extends CustomPainter {
  const _AmbientGradientPainter({
    required this.isDark,
    required this.glowIntensity,
    required this.c0,
    required this.c1,
    required this.c2,
  });

  final bool isDark;
  final double glowIntensity;
  final Color c0;
  final Color c1;
  final Color c2;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final base = isDark ? const Color(0xFF08080B) : const Color(0xFFF5F4F0);
    final g = glowIntensity.clamp(0.15, 1.35);

    canvas.drawRect(rect, Paint()..color = base);

    final orb0 = RadialGradient(
      center: const Alignment(-0.45, -0.58),
      radius: 1.05,
      colors: <Color>[
        c0.withValues(alpha: (isDark ? 0.50 : 0.24) * g),
        base.withValues(alpha: 0.0),
      ],
    );
    canvas.drawRect(rect, Paint()..shader = orb0.createShader(rect));

    final orb1 = RadialGradient(
      center: const Alignment(0.58, -0.08),
      radius: 0.96,
      colors: <Color>[
        c1.withValues(alpha: (isDark ? 0.42 : 0.18) * g),
        base.withValues(alpha: 0.0),
      ],
    );
    canvas.drawRect(rect, Paint()..shader = orb1.createShader(rect));

    final orb2 = RadialGradient(
      center: const Alignment(-0.18, 0.72),
      radius: 1.08,
      colors: <Color>[
        c2.withValues(alpha: (isDark ? 0.34 : 0.15) * g),
        base.withValues(alpha: 0.0),
      ],
    );
    canvas.drawRect(rect, Paint()..shader = orb2.createShader(rect));

    final vignette = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: <Color>[
        base.withValues(alpha: isDark ? 0.10 : 0.0),
        base.withValues(alpha: 0.0),
        base.withValues(alpha: isDark ? 0.44 : 0.20),
      ],
      stops: const <double>[0.0, 0.5, 1.0],
    );
    canvas.drawRect(rect, Paint()..shader = vignette.createShader(rect));
  }

  @override
  bool shouldRepaint(covariant _AmbientGradientPainter oldDelegate) {
    return oldDelegate.isDark != isDark ||
        oldDelegate.glowIntensity != glowIntensity ||
        oldDelegate.c0 != c0 ||
        oldDelegate.c1 != c1 ||
        oldDelegate.c2 != c2;
  }
}

/// Bouncy spring favorite heart button (>= 48x48dp hit target).
class AziPopHeartButton extends StatefulWidget {
  const AziPopHeartButton({
    super.key,
    required this.isFavorite,
    required this.onPressed,
    this.activeColor,
    this.inactiveColor,
    this.size = 22,
    this.backgroundColor,
    this.semanticsLabel,
  });

  final bool isFavorite;
  final VoidCallback onPressed;
  final Color? activeColor;
  final Color? inactiveColor;
  final double size;
  final Color? backgroundColor;
  final String? semanticsLabel;

  @override
  State<AziPopHeartButton> createState() => _AziPopHeartButtonState();
}

class _AziPopHeartButtonState extends State<AziPopHeartButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _popCtrl;

  @override
  void initState() {
    super.initState();
    _popCtrl = AnimationController.unbounded(vsync: this, value: 1.0);
  }

  @override
  void didUpdateWidget(covariant AziPopHeartButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isFavorite && widget.isFavorite) {
      _popCtrl.value = 0.72;
      _popCtrl.animateWith(
        SpringSimulation(AziSprings.heartPop, 0.72, 1.0, 4.2),
      );
    } else if (oldWidget.isFavorite && !widget.isFavorite) {
      _popCtrl.value = 0.88;
      _popCtrl.animateWith(
        SpringSimulation(AziSprings.press, 0.88, 1.0, 0.0),
      );
    }
  }

  @override
  void dispose() {
    _popCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final fg = widget.isFavorite
        ? (widget.activeColor ?? const Color(0xFFFA586A))
        : (widget.inactiveColor ?? colors.textSecondary);

    return Semantics(
      button: true,
      toggled: widget.isFavorite,
      label: widget.semanticsLabel ??
          (widget.isFavorite ? 'Убрать из избранного' : 'В избранное'),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.lightImpact();
          widget.onPressed();
        },
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: AnimatedBuilder(
              animation: _popCtrl,
              builder: (context, child) {
                return Transform.scale(
                  scale: _popCtrl.value.clamp(0.6, 1.38),
                  child: child,
                );
              },
              child: Container(
                width: widget.backgroundColor == null ? widget.size + 8 : 38,
                height: widget.backgroundColor == null ? widget.size + 8 : 38,
                decoration: widget.backgroundColor == null
                    ? null
                    : BoxDecoration(
                        color: widget.backgroundColor,
                        shape: BoxShape.circle,
                      ),
                alignment: Alignment.center,
                child: AziIcon(
                  widget.isFavorite
                      ? AziIconKind.heartFilled
                      : AziIconKind.heart,
                  size: widget.size,
                  color: fg,
                  strokeWidth: 1.9,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Lightweight Canvas arc spinner (zero Material dependency).
class AziSpinner extends StatefulWidget {
  const AziSpinner({
    super.key,
    this.size = 20,
    this.color,
    this.strokeWidth = 2.2,
  });

  final double size;
  final Color? color;
  final double strokeWidth;

  @override
  State<AziSpinner> createState() => _AziSpinnerState();
}

class _AziSpinnerState extends State<AziSpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin;

  @override
  void initState() {
    super.initState();
    _spin = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.color ?? AziStudioTheme.colorsOf(context).accent;
    return RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: RotationTransition(
          turns: _spin,
          child: CustomPaint(
            painter: _SpinnerPainter(
              color: c,
              strokeWidth: widget.strokeWidth,
            ),
          ),
        ),
      ),
    );
  }
}

class _SpinnerPainter extends CustomPainter {
  const _SpinnerPainter({required this.color, required this.strokeWidth});

  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final inset = rect.deflate(strokeWidth * 0.5);
    canvas.drawArc(
      inset,
      0,
      math.pi * 2,
      false,
      Paint()
        ..color = color.withValues(alpha: 0.18)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth,
    );
    canvas.drawArc(
      inset,
      -math.pi * 0.5,
      math.pi * 1.15,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _SpinnerPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.strokeWidth != strokeWidth;
}

/// Crisp pure-Flutter linear progress bar.
class AziProgressBar extends StatelessWidget {
  const AziProgressBar({
    super.key,
    required this.value,
    this.height = 3.5,
    this.color,
    this.trackColor,
    this.borderRadius = 2,
  });

  final double value;
  final double height;
  final Color? color;
  final Color? trackColor;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final clamped = value.clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            ColoredBox(color: trackColor ?? colors.hairlineStrong),
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: clamped,
              child: ColoredBox(color: color ?? colors.accent),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tactile studio choice chip guaranteeing >= 48dp touch height.
class AziChip extends StatelessWidget {
  const AziChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.leading,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget? leading;
  final AziIconKind? icon;

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    return AziSpringPress(
      scaleDown: 0.94,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Center(
          widthFactor: 1.0,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: AziSprings.smoothOut,
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
            decoration: BoxDecoration(
              color: selected
                  ? colors.accent.withValues(alpha: colors.isDark ? 0.18 : 0.13)
                  : colors.panelElevated,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected ? colors.accent : colors.hairline,
                width: 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (leading != null) ...<Widget>[
                  leading!,
                  const SizedBox(width: 7),
                ] else if (icon != null) ...<Widget>[
                  AziIcon(
                    icon!,
                    size: 15,
                    color: selected ? colors.accent : colors.textSecondary,
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? colors.textPrimary : colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Memory-efficient circular avatar with device-pixel cache sizing.
class AziAvatar extends StatelessWidget {
  const AziAvatar({
    super.key,
    required this.name,
    this.bytes,
    this.size = 44,
    this.borderColor,
  });

  final String name;
  final Uint8List? bytes;
  final double size;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final px = (size * dpr).round().clamp(32, 320);
    final trimmed = name.trim();
    final initial = trimmed.isEmpty
        ? 'A'
        : String.fromCharCode(trimmed.runes.first).toUpperCase();

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: colors.panelElevated,
        border: Border.all(
          color: borderColor ?? colors.hairlineStrong,
          width: 1,
        ),
      ),
      child: ClipOval(
        child: bytes != null && bytes!.isNotEmpty
            ? Image.memory(
                bytes!,
                width: size,
                height: size,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                cacheWidth: px,
                cacheHeight: px,
                errorBuilder: (_, __, ___) => _fallback(colors, initial),
              )
            : _fallback(colors, initial),
      ),
    );
  }

  Widget _fallback(AziStudioColors colors, String initial) {
    return Center(
      child: Text(
        initial,
        style: TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: size * 0.42,
          fontWeight: FontWeight.w700,
          color: colors.textSecondary,
        ),
      ),
    );
  }
}

/// Spring-animated bottom sheet overlay for pure WidgetsApp screens.
class AziSheetFrame extends StatefulWidget {
  const AziSheetFrame({
    super.key,
    required this.child,
    required this.onClose,
    this.title,
    this.subtitle,
  });

  final Widget child;
  final VoidCallback onClose;
  final String? title;
  final String? subtitle;

  @override
  State<AziSheetFrame> createState() => _AziSheetFrameState();
}

class _AziSheetFrameState extends State<AziSheetFrame>
    with SingleTickerProviderStateMixin {
  late final AnimationController _slideCtrl;

  @override
  void initState() {
    super.initState();
    _slideCtrl = AnimationController.unbounded(vsync: this, value: 0.0);
    _slideCtrl.animateWith(
      SpringSimulation(AziSprings.sheetExpand, 0.0, 1.0, 0.0),
    );
  }

  @override
  void dispose() {
    _slideCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final safeBottom = MediaQuery.viewPaddingOf(context).bottom;

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onClose,
          child: ColoredBox(color: colors.scrim),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: AnimatedBuilder(
            animation: _slideCtrl,
            builder: (context, child) {
              final p = _slideCtrl.value.clamp(0.0, 1.08);
              return Transform.translate(
                offset: Offset(0, (1.0 - p) * 260),
                child: child,
              );
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560, maxHeight: 680),
              child: Container(
                width: double.infinity,
                margin: EdgeInsets.only(bottom: bottomInset),
                decoration: BoxDecoration(
                  color: colors.panel,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(26)),
                  border: Border.all(color: colors.glassBorder, width: 1),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const SizedBox(height: 10),
                    Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: colors.hairlineStrong,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    if (widget.title != null) ...<Widget>[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 10, 8),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(widget.title!, style: type.titleMd),
                                  if (widget.subtitle != null) ...<Widget>[
                                    const SizedBox(height: 2),
                                    Text(widget.subtitle!, style: type.caption),
                                  ],
                                ],
                              ),
                            ),
                            AziIconButton(
                              icon: AziIconKind.close,
                              semanticsLabel: 'Закрыть',
                              onPressed: widget.onClose,
                            ),
                          ],
                        ),
                      ),
                      Container(height: 1, color: colors.hairline),
                    ],
                    Flexible(
                      child: SingleChildScrollView(
                        padding: EdgeInsets.fromLTRB(
                          18,
                          14,
                          18,
                          math.max(safeBottom, 18),
                        ),
                        child: widget.child,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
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
