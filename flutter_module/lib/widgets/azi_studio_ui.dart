import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../services/azi_crash_shield.dart';
import '../theme/azi_studio_theme.dart';
import 'azi_studio_icons.dart';

/// Returns true when raw image bytes start with a valid GIF87a or GIF89a header.
bool isGifBytes(Uint8List? bytes) {
  if (bytes == null || bytes.length < 6) return false;
  return bytes[0] == 0x47 && // G
      bytes[1] == 0x49 && // I
      bytes[2] == 0x46 && // F
      bytes[3] == 0x38 && // 8
      (bytes[4] == 0x37 || bytes[4] == 0x39) && // 7 or 9
      bytes[5] == 0x61; // a
}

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

/// Horizontal scrollable segmented tab rail with sliding elastic spring capsule,
/// velocity-coupled stretch, lively bouncing overscroll, and auto-centering.
class AziSegmentedRail extends StatefulWidget {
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
  State<AziSegmentedRail> createState() => _AziSegmentedRailState();
}

class _AziSegmentedRailState extends State<AziSegmentedRail>
    with SingleTickerProviderStateMixin {
  final ScrollController _scrollCtrl = ScrollController();
  final GlobalKey _rowKey = GlobalKey();
  List<GlobalKey> _itemKeys = <GlobalKey>[];
  List<Rect> _itemRects = <Rect>[];
  late final AnimationController _pillCtrl;
  double _scrollVelocitySkew = 0.0;
  double _lastScrollOffset = 0.0;
  int _lastScrollTimeUs = 0;

  @override
  void initState() {
    super.initState();
    _syncKeys();
    _pillCtrl = AnimationController.unbounded(
      vsync: this,
      value: widget.selectedIndex.toDouble(),
    );
    _scrollCtrl.addListener(_onScrollChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureItems());
  }

  void _syncKeys() {
    if (_itemKeys.length != widget.labels.length) {
      _itemKeys = List<GlobalKey>.generate(
        widget.labels.length,
        (_) => GlobalKey(),
      );
      _itemRects = List<Rect>.filled(widget.labels.length, Rect.zero);
    }
  }

  void _onScrollChanged() {
    if (!_scrollCtrl.hasClients) return;
    final nowUs = DateTime.now().microsecondsSinceEpoch;
    final pos = _scrollCtrl.offset;
    if (_lastScrollTimeUs > 0) {
      final dtSec = ((nowUs - _lastScrollTimeUs) / 1e6).clamp(0.004, 0.2);
      final rawVel = (pos - _lastScrollOffset) / dtSec;
      final targetSkew = (rawVel / 2200.0).clamp(-0.08, 0.08);
      if ((targetSkew - _scrollVelocitySkew).abs() > 0.004) {
        setState(() => _scrollVelocitySkew = targetSkew);
      }
    }
    _lastScrollOffset = pos;
    _lastScrollTimeUs = nowUs;
  }

  void _measureItems() {
    if (!mounted) return;
    final rowBox = _rowKey.currentContext?.findRenderObject() as RenderBox?;
    if (rowBox == null || !rowBox.hasSize) return;
    final next = <Rect>[];
    var changed = false;
    for (int i = 0; i < _itemKeys.length; i++) {
      final box = _itemKeys[i].currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) {
        next.add(i < _itemRects.length ? _itemRects[i] : Rect.zero);
        continue;
      }
      final topLeft = box.localToGlobal(Offset.zero, ancestor: rowBox);
      final rect = topLeft & box.size;
      next.add(rect);
      if (i >= _itemRects.length || _itemRects[i] != rect) {
        changed = true;
      }
    }
    if (changed) {
      setState(() => _itemRects = next);
    }
  }

  void _scrollToSelected(int idx) {
    if (!_scrollCtrl.hasClients || idx < 0 || idx >= _itemRects.length) return;
    final rect = _itemRects[idx];
    if (rect.isEmpty) return;
    final viewport = _scrollCtrl.position.viewportDimension;
    final target = (rect.center.dx - viewport * 0.5)
        .clamp(0.0, _scrollCtrl.position.maxScrollExtent);
    _scrollCtrl.animateTo(
      target,
      duration: const Duration(milliseconds: 340),
      curve: Curves.easeOutBack,
    );
  }

  @override
  void didUpdateWidget(covariant AziSegmentedRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    final countChanged = oldWidget.labels.length != widget.labels.length;
    if (countChanged) {
      _syncKeys();
    }
    if (oldWidget.selectedIndex != widget.selectedIndex || countChanged) {
      final maxIdx = math.max(widget.labels.length - 1, 0);
      final target = widget.selectedIndex.clamp(0, maxIdx).toDouble();
      _pillCtrl.animateWith(
        SpringSimulation(
          AziSprings.railPill,
          _pillCtrl.value,
          target,
          _pillCtrl.velocity.clamp(-6.0, 6.0),
        ),
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _measureItems();
        _scrollToSelected(widget.selectedIndex);
      });
    } else if (oldWidget.badges != widget.badges) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _measureItems());
    }
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_onScrollChanged);
    _scrollCtrl.dispose();
    _pillCtrl.dispose();
    super.dispose();
  }

  Rect _interpolatedRect(double t) {
    if (_itemRects.isEmpty) return Rect.zero;
    final last = _itemRects.length - 1;
    final clamped = t.clamp(0.0, last.toDouble());
    final lo = clamped.floor().clamp(0, last);
    final hi = clamped.ceil().clamp(0, last);
    final r0 = _itemRects[lo];
    final r1 = _itemRects[hi];
    if (r0.isEmpty && r1.isEmpty) return Rect.zero;
    if (lo == hi) return r0;
    final frac = clamped - lo;
    return Rect.lerp(r0, r1, frac) ?? r0;
  }

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final count = widget.labels.length;
    return NotificationListener<ScrollEndNotification>(
      onNotification: (_) {
        if (_scrollVelocitySkew.abs() > 0.001) {
          setState(() => _scrollVelocitySkew = 0.0);
        }
        return false;
      },
      child: SingleChildScrollView(
        controller: _scrollCtrl,
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            // Elastic spring-driven sliding background capsule
            AnimatedBuilder(
              animation: _pillCtrl,
              builder: (context, _) {
                final rect = _interpolatedRect(_pillCtrl.value);
                if (rect.isEmpty) return const SizedBox.shrink();
                final vel = _pillCtrl.velocity.abs();
                final stretchX = 1.0 + (vel * 0.042).clamp(0.0, 0.22);
                final squashY = 1.0 - (vel * 0.016).clamp(0.0, 0.08);
                final overLeft = _pillCtrl.value < 0
                    ? (-_pillCtrl.value * 14.0).clamp(0.0, 14.0)
                    : 0.0;
                final overRight = _pillCtrl.value > count - 1
                    ? ((_pillCtrl.value - (count - 1)) * 14.0).clamp(0.0, 14.0)
                    : 0.0;
                final dx = overRight - overLeft;
                return Positioned(
                  left: rect.left + dx,
                  top: rect.top,
                  width: rect.width,
                  height: rect.height,
                  child: Transform.scale(
                    scaleX: stretchX,
                    scaleY: squashY,
                    child: Container(
                      decoration: BoxDecoration(
                        color: colors.accent.withValues(
                          alpha: colors.isDark ? 0.18 : 0.13,
                        ),
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(
                          color: colors.accent.withValues(
                            alpha: colors.isDark ? 0.50 : 0.36,
                          ),
                          width: 1,
                        ),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: colors.accent.withValues(
                              alpha: (0.10 + (vel * 0.04).clamp(0.0, 0.18))
                                  .clamp(0.0, 0.28),
                            ),
                            blurRadius: 14,
                            spreadRadius: -4,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
            Row(
              key: _rowKey,
              children: List<Widget>.generate(count, (i) {
                final active = i == widget.selectedIndex;
                final badgeCount = (widget.badges != null &&
                        i < widget.badges!.length)
                    ? widget.badges![i]
                    : 0;
                return Padding(
                  padding: EdgeInsets.only(right: i == count - 1 ? 0 : 6),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    transform: Matrix4.skewX(_scrollVelocitySkew),
                    transformAlignment: Alignment.center,
                    child: AziSpringPress(
                      scaleDown: 0.92,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        widget.onSelected(i);
                      },
                      child: Container(
                        key: _itemKeys[i],
                        constraints: const BoxConstraints(minHeight: 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: active
                              ? const Color(0x00000000)
                              : colors.panelSubtle.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(
                            color: active
                                ? const Color(0x00000000)
                                : colors.hairline,
                            width: 1,
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: <Widget>[
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                AnimatedDefaultTextStyle(
                                  duration: const Duration(milliseconds: 200),
                                  curve: Curves.easeOutCubic,
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 13,
                                    fontWeight: active
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                    color: active
                                        ? colors.textPrimary
                                        : colors.textSecondary,
                                  ),
                                  child: Text(widget.labels[i], maxLines: 1),
                                ),
                                if (badgeCount > 0) ...<Widget>[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          colors.accent.withValues(alpha: 0.2),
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
                            const SizedBox(height: 4),
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 260),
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
                  ),
                );
              }),
            ),
          ],
        ),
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

/// Floating frosted-surface 4-tab dock bar with a physically draggable spring
/// capsule indicator, elastic velocity stretch, and lively overshoot bounce.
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
  bool _isDragging = false;
  int _lastHoveredIndex = 0;
  double _dragVelocityNorm = 0.0;
  double _grabOffsetIdx = 0.0;

  @override
  void initState() {
    super.initState();
    _lastHoveredIndex = widget.selectedIndex;
    _pillCtrl = AnimationController.unbounded(
      vsync: this,
      value: widget.selectedIndex.toDouble(),
    );
  }

  @override
  void didUpdateWidget(covariant AziDockNav oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex && !_isDragging) {
      _lastHoveredIndex = widget.selectedIndex;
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

  double _rubberBand(double raw, double minV, double maxV) {
    if (raw < minV) {
      final over = minV - raw;
      return minV - (over / (1.0 + over * 2.6)) * 0.24;
    }
    if (raw > maxV) {
      final over = raw - maxV;
      return maxV + (over / (1.0 + over * 2.6)) * 0.24;
    }
    return raw;
  }

  void _onDragStart(DragStartDetails details, double tabW, int count) {
    _pillCtrl.stop();
    _dragVelocityNorm = 0.0;
    _lastHoveredIndex = _pillCtrl.value.round().clamp(0, count - 1);
    setState(() => _isDragging = true);
    HapticFeedback.selectionClick();
    if (tabW > 0) {
      final fingerIdx = (details.localPosition.dx / tabW) - 0.5;
      final distFromPill = fingerIdx - _pillCtrl.value;
      // If user grabs the inner pill itself, preserve relative offset so it feels locked to the finger.
      // If user drags starting on another tab, glide directly under the finger.
      if (distFromPill.abs() <= 0.65) {
        _grabOffsetIdx = distFromPill;
      } else {
        _grabOffsetIdx = 0.0;
        _pillCtrl.value = _rubberBand(fingerIdx, 0.0, (count - 1).toDouble());
      }
    } else {
      _grabOffsetIdx = 0.0;
    }
  }

  void _onDragUpdate(DragUpdateDetails details, double tabW, int count) {
    if (tabW <= 0) return;
    final fingerIdx = (details.localPosition.dx / tabW) - 0.5;
    final targetIdx = fingerIdx - _grabOffsetIdx;
    final banded = _rubberBand(targetIdx, 0.0, (count - 1).toDouble());
    _dragVelocityNorm =
        (_dragVelocityNorm * 0.50 + (details.delta.dx / tabW) * 12.0)
            .clamp(-4.5, 4.5);
    _pillCtrl.value = banded;
    final hovered = banded.round().clamp(0, count - 1);
    if (hovered != _lastHoveredIndex) {
      _lastHoveredIndex = hovered;
      HapticFeedback.selectionClick();
    }
  }

  void _onDragEnd(DragEndDetails details, double tabW, int count) {
    // Strictly snap to the nearest tab where the user released the capsule (no velocity fling ahead).
    final target = _pillCtrl.value.round().clamp(0, count - 1);
    _dragVelocityNorm = 0.0;
    _grabOffsetIdx = 0.0;
    setState(() => _isDragging = false);
    _lastHoveredIndex = target;
    _pillCtrl.animateWith(
      SpringSimulation(
        AziSprings.dockPill,
        _pillCtrl.value,
        target.toDouble(),
        0.0,
      ),
    );
    if (target != widget.selectedIndex) {
      widget.onSelected(target);
    }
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
              return GestureDetector(
                behavior: HitTestBehavior.translucent,
                onHorizontalDragStart: (d) => _onDragStart(d, tabW, count),
                onHorizontalDragUpdate: (d) => _onDragUpdate(d, tabW, count),
                onHorizontalDragEnd: (d) => _onDragEnd(d, tabW, count),
                onHorizontalDragCancel: () {
                  _dragVelocityNorm = 0.0;
                  _grabOffsetIdx = 0.0;
                  setState(() => _isDragging = false);
                  _pillCtrl.animateWith(
                    SpringSimulation(
                      AziSprings.dockPill,
                      _pillCtrl.value,
                      widget.selectedIndex.toDouble(),
                      0.0,
                    ),
                  );
                },
                child: Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    AnimatedBuilder(
                      animation: _pillCtrl,
                      builder: (context, _) {
                        final clamped = _pillCtrl.value.clamp(
                          -0.22,
                          count - 0.78,
                        );
                        final speed = _isDragging
                            ? _dragVelocityNorm.abs()
                            : _pillCtrl.velocity.abs();
                        // Elastic capsule stretch coupled directly to velocity & drag
                        final stretchX = 1.0 +
                            (_isDragging ? 0.08 : 0.0) +
                            (speed * 0.048).clamp(0.0, 0.24);
                        final scaleY = 1.0 +
                            (_isDragging ? 0.03 : 0.0) -
                            (speed * 0.018).clamp(0.0, 0.08);
                        return Positioned(
                          left: clamped * tabW,
                          top: 0,
                          bottom: 0,
                          width: tabW,
                          child: Transform.scale(
                            scaleX: stretchX,
                            scaleY: scaleY,
                            child: Container(
                              decoration: BoxDecoration(
                                color: colors.accent.withValues(
                                  alpha: _isDragging
                                      ? (colors.isDark ? 0.22 : 0.16)
                                      : (colors.isDark ? 0.15 : 0.11),
                                ),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: colors.accent.withValues(
                                    alpha: _isDragging
                                        ? (colors.isDark ? 0.48 : 0.34)
                                        : (colors.isDark ? 0.28 : 0.20),
                                  ),
                                  width: 1,
                                ),
                                boxShadow: <BoxShadow>[
                                  BoxShadow(
                                    color: colors.accent.withValues(
                                      alpha: (_isDragging ? 0.22 : 0.10) +
                                          (speed * 0.03).clamp(0.0, 0.16),
                                    ),
                                    blurRadius: 16,
                                    spreadRadius: -4,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    Row(
                      children: List<Widget>.generate(widget.items.length, (i) {
                        final item = widget.items[i];
                        final active = _isDragging
                            ? i == _lastHoveredIndex
                            : i == widget.selectedIndex;
                        final shownIcon =
                            active ? (item.activeIcon ?? item.icon) : item.icon;
                        final isGear = item.icon == AziIconKind.settings;
                        return Expanded(
                          child: Semantics(
                            button: true,
                            selected: active,
                            label: item.label,
                            child: AziSpringPress(
                              scaleDown: 0.88,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                widget.onSelected(i);
                              },
                              child: SizedBox(
                                height: 56,
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: <Widget>[
                                    Stack(
                                      clipBehavior: Clip.none,
                                      children: <Widget>[
                                        AnimatedSlide(
                                          offset: Offset(
                                            0,
                                            active ? -0.08 : 0.0,
                                          ),
                                          duration:
                                              const Duration(milliseconds: 260),
                                          curve: Curves.easeOutBack,
                                          child: AnimatedScale(
                                            scale: active ? 1.14 : 1.0,
                                            duration: const Duration(
                                              milliseconds: 260,
                                            ),
                                            curve: Curves.easeOutBack,
                                            child: AziAnimatedIcon(
                                              shownIcon,
                                              size: 21,
                                              motion: isGear
                                                  ? AziIconMotion.spin
                                                  : AziIconMotion.bounce,
                                              triggerKey: active ? 1 : 0,
                                              color: active
                                                  ? colors.accent
                                                  : colors.textMuted,
                                              strokeWidth: active ? 2.0 : 1.7,
                                            ),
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
                                              padding:
                                                  const EdgeInsets.symmetric(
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
                                    AnimatedDefaultTextStyle(
                                      duration:
                                          const Duration(milliseconds: 220),
                                      curve: Curves.easeOutCubic,
                                      style: TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: 10.5,
                                        fontWeight: active
                                            ? FontWeight.w600
                                            : FontWeight.w500,
                                        letterSpacing: active ? 0.14 : 0.06,
                                        color: active
                                            ? colors.textPrimary
                                            : colors.textMuted,
                                      ),
                                      child: Text(
                                        item.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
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
                ),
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

typedef AziWgslFrameCallback = Future<Uint8List?> Function({
  required int width,
  required int height,
  required double timeSec,
  required double energy,
  required double intensity,
  required bool isDark,
  required int colorA,
  required int colorB,
  required int colorC,
});

/// Adaptive ambient backdrop supporting:
/// - `wgsl`: Rust WGSL shader evaluated into compact RGBA8 frame (~12fps while playing)
/// - `impeller`: Flutter FragmentProgram (`shaders/studio_glow.frag`) fallback
/// - `auto`: WGSL frame if available, otherwise Impeller shader, otherwise gradient
/// - `minimal`: zero-idle-cost static 3-orb gradient
class AziAmbientBackdrop extends StatefulWidget {
  const AziAmbientBackdrop({
    super.key,
    required this.colors,
    required this.isDark,
    this.glowIntensity = 0.75,
    this.shaderMode = 'minimal',
    this.isPlaying = false,
    this.energy = 0.45,
    this.wgslFrameCallback,
    this.child,
  });

  final List<Color> colors;
  final bool isDark;
  final double glowIntensity;
  final String shaderMode;
  final bool isPlaying;
  final double energy;
  final AziWgslFrameCallback? wgslFrameCallback;
  final Widget? child;

  @override
  State<AziAmbientBackdrop> createState() => _AziAmbientBackdropState();
}

class _AziAmbientBackdropState extends State<AziAmbientBackdrop>
    with SingleTickerProviderStateMixin {
  static ui.FragmentProgram? _cachedProgram;
  static bool _programAttempted = false;

  late final AnimationController _fadeCtrl;
  late Color _from0;
  late Color _from1;
  late Color _from2;
  late Color _to0;
  late Color _to1;
  late Color _to2;

  ui.FragmentShader? _shader;
  ui.Image? _wgslImage;
  Timer? _shaderTimer;
  double _timeSec = 0.0;
  bool _fetchingWgsl = false;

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
    _configureShaderMode();
  }

  void _configureShaderMode() {
    _shaderTimer?.cancel();
    _shaderTimer = null;
    final mode = widget.shaderMode;
    if (mode == 'minimal') {
      _wgslImage?.dispose();
      _wgslImage = null;
      return;
    }
    if ((mode == 'impeller' || mode == 'auto') && _shader == null) {
      unawaited(_ensureFragmentShader());
    }
    final wantsTick = widget.isPlaying && (mode == 'wgsl' || mode == 'impeller' || mode == 'auto');
    if (wantsTick) {
      final intervalMs = mode == 'wgsl' ? 95 : 42;
      _shaderTimer = Timer.periodic(Duration(milliseconds: intervalMs), (_) {
        if (!mounted) return;
        _timeSec += intervalMs / 1000.0;
        if ((mode == 'wgsl' || mode == 'auto') && widget.wgslFrameCallback != null) {
          unawaited(_pullWgslFrame());
        } else {
          setState(() {});
        }
      });
    } else if (mode == 'wgsl' && widget.wgslFrameCallback != null) {
      unawaited(_pullWgslFrame());
    }
  }

  Future<void> _ensureFragmentShader() async {
    if (_programAttempted) {
      if (_cachedProgram != null && mounted && _shader == null) {
        setState(() => _shader = _cachedProgram!.fragmentShader());
      }
      return;
    }
    _programAttempted = true;
    try {
      final program = await ui.FragmentProgram.fromAsset('shaders/studio_glow.frag');
      _cachedProgram = program;
      if (mounted) {
        setState(() => _shader = program.fragmentShader());
      }
    } catch (_) {
      // Headless tests or devices without shader support gracefully fall back.
    }
  }

  Future<void> _pullWgslFrame() async {
    final cb = widget.wgslFrameCallback;
    if (cb == null || _fetchingWgsl || !mounted) return;
    _fetchingWgsl = true;
    try {
      final bytes = await cb(
        width: 44,
        height: 76,
        timeSec: _timeSec,
        energy: widget.energy,
        intensity: widget.glowIntensity,
        isDark: widget.isDark,
        colorA: _to0.toARGB32(),
        colorB: _to1.toARGB32(),
        colorC: _to2.toARGB32(),
      );
      if (bytes != null && bytes.length == 44 * 76 * 4 && mounted) {
        final completer = Completer<ui.Image>();
        ui.decodeImageFromPixels(
          bytes,
          44,
          76,
          ui.PixelFormat.rgba8888,
          completer.complete,
        );
        final nextImg = await completer.future;
        if (!mounted) {
          nextImg.dispose();
          return;
        }
        final old = _wgslImage;
        setState(() => _wgslImage = nextImg);
        old?.dispose();
      }
    } catch (_) {
      // Fall back to Impeller shader or radial gradient.
    } finally {
      _fetchingWgsl = false;
    }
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
    if (oldWidget.shaderMode != widget.shaderMode ||
        oldWidget.isPlaying != widget.isPlaying ||
        oldWidget.wgslFrameCallback != widget.wgslFrameCallback) {
      _configureShaderMode();
    }
  }

  @override
  void dispose() {
    _shaderTimer?.cancel();
    _wgslImage?.dispose();
    _shader?.dispose();
    _fadeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final useWgsl = (widget.shaderMode == 'wgsl' || widget.shaderMode == 'auto') &&
        _wgslImage != null;
    final useImpeller = !useWgsl &&
        (widget.shaderMode == 'impeller' || widget.shaderMode == 'auto') &&
        _shader != null;

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        RepaintBoundary(
          child: AnimatedBuilder(
            animation: _fadeCtrl,
            builder: (context, _) {
              final t = Curves.easeOutCubic.transform(_fadeCtrl.value);
              final c0 = Color.lerp(_from0, _to0, t) ?? _to0;
              final c1 = Color.lerp(_from1, _to1, t) ?? _to1;
              final c2 = Color.lerp(_from2, _to2, t) ?? _to2;
              if (useWgsl) {
                return RawImage(
                  image: _wgslImage,
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.medium,
                );
              }
              if (useImpeller) {
                return CustomPaint(
                  painter: _ImpellerGlowPainter(
                    shader: _shader!,
                    timeSec: _timeSec,
                    energy: widget.energy,
                    isPlaying: widget.isPlaying,
                    glowIntensity: widget.glowIntensity,
                    isDark: widget.isDark,
                    c0: c0,
                    c1: c1,
                    c2: c2,
                  ),
                );
              }
              return CustomPaint(
                painter: _AmbientGradientPainter(
                  isDark: widget.isDark,
                  glowIntensity: widget.glowIntensity,
                  c0: c0,
                  c1: c1,
                  c2: c2,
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

class _ImpellerGlowPainter extends CustomPainter {
  const _ImpellerGlowPainter({
    required this.shader,
    required this.timeSec,
    required this.energy,
    required this.isPlaying,
    required this.glowIntensity,
    required this.isDark,
    required this.c0,
    required this.c1,
    required this.c2,
  });

  final ui.FragmentShader shader;
  final double timeSec;
  final double energy;
  final bool isPlaying;
  final double glowIntensity;
  final bool isDark;
  final Color c0;
  final Color c1;
  final Color c2;

  @override
  void paint(Canvas canvas, Size size) {
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, timeSec)
      ..setFloat(3, energy.clamp(0.0, 1.0))
      ..setFloat(4, isPlaying ? 1.0 : 0.2)
      ..setFloat(5, glowIntensity.clamp(0.15, 1.4))
      ..setFloat(6, 0.56)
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
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(covariant _ImpellerGlowPainter oldDelegate) =>
      oldDelegate.timeSec != timeSec ||
      oldDelegate.isDark != isDark ||
      oldDelegate.isPlaying != isPlaying ||
      oldDelegate.glowIntensity != glowIntensity ||
      oldDelegate.c0 != c0 ||
      oldDelegate.c1 != c1 ||
      oldDelegate.c2 != c2;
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

/// Elastic pulsing arc loader with a breathing stroke and orbiting glowing tail.
class AziSpinner extends StatefulWidget {
  const AziSpinner({
    super.key,
    this.size = 22,
    this.color,
    this.strokeWidth = 2.3,
  });

  final double size;
  final Color? color;
  final double strokeWidth;

  @override
  State<AziSpinner> createState() => _AziSpinnerState();
}

class _AziSpinnerState extends State<AziSpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _phase;

  @override
  void initState() {
    super.initState();
    _phase = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1450),
    )..repeat();
  }

  @override
  void dispose() {
    _phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.color ?? AziStudioTheme.colorsOf(context).accent;
    return RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: AnimatedBuilder(
          animation: _phase,
          builder: (context, _) => CustomPaint(
            painter: _SpinnerPainter(
              color: c,
              strokeWidth: widget.strokeWidth,
              progress: _phase.value,
            ),
          ),
        ),
      ),
    );
  }
}

class _SpinnerPainter extends CustomPainter {
  const _SpinnerPainter({
    required this.color,
    required this.strokeWidth,
    required this.progress,
  });

  final Color color;
  final double strokeWidth;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final minSide = math.min(size.width, size.height);
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final radius = math.max(2.0, (minSide - strokeWidth * 2.1) * 0.5);
    final rect = Rect.fromCircle(center: center, radius: radius);

    final double tau = math.pi * 2.0;
    final double theta = progress * tau;
    final double breathe = 0.5 + 0.5 * math.sin(theta * 2.0);
    final double elasticSweep =
        0.55 + math.pow(math.sin(progress * math.pi), 1.35) * 3.1;
    final double elasticStroke = strokeWidth * (0.84 + 0.30 * breathe);

    // Subtle track ring
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = color.withValues(alpha: 0.14)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth * 0.72,
    );

    // Elastic leading arc with breathing thickness
    final double startAngle =
        theta * 1.15 - math.sin(theta) * 0.65 - math.pi * 0.5;
    canvas.drawArc(
      rect,
      startAngle,
      elasticSweep,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = elasticStroke
        ..strokeCap = StrokeCap.round,
    );

    // Soft secondary counter-arc for depth
    canvas.drawArc(
      rect,
      startAngle + elasticSweep + 0.55,
      0.42 + 0.25 * (1.0 - breathe),
      false,
      Paint()
        ..color = color.withValues(alpha: 0.38)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth * 0.68
        ..strokeCap = StrokeCap.round,
    );

    // Orbiting glowing head dot + trailing tail dots
    final double headAngle = startAngle + elasticSweep;
    for (int i = 3; i >= 0; i--) {
      final double dotAngle = headAngle - i * 0.26;
      final Offset dotPos = Offset(
        center.dx + math.cos(dotAngle) * radius,
        center.dy + math.sin(dotAngle) * radius,
      );
      final double dotR = i == 0
          ? elasticStroke * 0.78
          : elasticStroke * (0.58 - i * 0.11);
      final double dotAlpha = i == 0 ? 1.0 : (0.58 - i * 0.15).clamp(0.12, 1.0);
      if (i == 0) {
        canvas.drawCircle(
          dotPos,
          dotR * 1.9,
          Paint()..color = color.withValues(alpha: 0.28),
        );
      }
      canvas.drawCircle(
        dotPos,
        math.max(0.8, dotR),
        Paint()..color = color.withValues(alpha: dotAlpha),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SpinnerPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.progress != progress;
}

/// Coordinates deterministic overlay z-ordering so modals, sheets, and player
/// layers never collide or remain stranded behind a higher surface.
class AziOverlayCoordinator extends ChangeNotifier {
  AziOverlayCoordinator._();

  static final AziOverlayCoordinator instance = AziOverlayCoordinator._();

  int _dismissToken = 0;
  int get dismissToken => _dismissToken;

  /// Requests any lower screen-local overlays/menus to close immediately
  /// (and dismisses the soft keyboard) before presenting a higher layer.
  void dismissSecondaryMenus() {
    FocusManager.instance.primaryFocus?.unfocus();
    _dismissToken++;
    notifyListeners();
  }
}

/// Lightweight listener mixin/helper tracking smoothed scroll speed (px/s)
/// to drive velocity-reactive list item entrance animations.
class AziScrollVelocityTracker {
  double _lastPixels = 0.0;
  int _lastTimeMs = 0;
  double _velocity = 0.0;

  double get velocity => _velocity;

  void record(ScrollNotification notification) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final pixels = notification.metrics.pixels;
    if (notification is ScrollEndNotification) {
      _velocity = 0.0;
      _lastPixels = pixels;
      _lastTimeMs = nowMs;
      return;
    }
    if (_lastTimeMs > 0) {
      final dtMs = math.max(1, nowMs - _lastTimeMs);
      final inst = (pixels - _lastPixels) / (dtMs / 1000.0);
      _velocity = _velocity * 0.55 + inst * 0.45;
    }
    _lastPixels = pixels;
    _lastTimeMs = nowMs;
  }
}

/// Velocity-aware spring reveal for list rows: responds smoothly to slow
/// browsing and stays tight and snappy during fast flings.
class AziVelocityReveal extends StatefulWidget {
  const AziVelocityReveal({
    super.key,
    required this.index,
    required this.velocity,
    required this.child,
  });

  final int index;
  final double velocity;
  final Widget child;

  @override
  State<AziVelocityReveal> createState() => _AziVelocityRevealState();
}

class _AziVelocityRevealState extends State<AziVelocityReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final double _direction;
  late final double _intensity;
  late final double _startFrac;

  @override
  void initState() {
    super.initState();
    final v = widget.velocity;
    final absV = v.abs();
    _direction = absV < 40 ? 1.0 : (v >= 0 ? 1.0 : -1.0);
    _intensity = (absV / 2200.0).clamp(0.28, 1.0);
    final staggerMs = math.min(widget.index, 6) * (absV > 500 ? 0 : 20);
    final baseMs = (240 + (1.0 - _intensity) * 140).round();
    final totalMs = baseMs + staggerMs;
    _startFrac = totalMs == 0 ? 0.0 : (staggerMs / totalMs).clamp(0.0, 0.45);
    _ctrl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: totalMs),
    )..forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, child) {
          final span = math.max(0.01, 1.0 - _startFrac);
          final local = ((_ctrl.value - _startFrac) / span).clamp(0.0, 1.0);
          final t = Curves.easeOutBack.transform(local);
          final inv = (1.0 - t).clamp(-0.18, 1.0);
          final opacity = local;
          final dy = inv * (14.0 + 16.0 * _intensity) * _direction;
          final scale = 1.0 - (1.0 - t).clamp(0.0, 1.0) * (0.042 + 0.032 * _intensity);
          return Opacity(
            opacity: opacity,
            child: Transform.translate(
              offset: Offset(0, dy),
              child: Transform.scale(
                scale: scale,
                child: child,
              ),
            ),
          );
        },
        child: widget.child,
      ),
    );
  }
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
                cacheWidth: isGifBytes(bytes) ? null : px,
                cacheHeight: isGifBytes(bytes) ? null : px,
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
  bool _closing = false;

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

  void _handleClose() {
    if (_closing) return;
    _closing = true;
    _slideCtrl
        .animateTo(
          0.0,
          duration: const Duration(milliseconds: 230),
          curve: Curves.easeInCubic,
        )
        .whenComplete(() {
      if (mounted) widget.onClose();
    });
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
        AnimatedBuilder(
          animation: _slideCtrl,
          builder: (context, _) {
            final fade = _slideCtrl.value.clamp(0.0, 1.0);
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _handleClose,
              child: ColoredBox(
                color: colors.scrim.withValues(alpha: colors.scrim.a * fade),
              ),
            );
          },
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: AnimatedBuilder(
            animation: _slideCtrl,
            builder: (context, child) {
              final p = _slideCtrl.value.clamp(0.0, 1.04);
              final fade = p.clamp(0.0, 1.0);
              final scale = 0.96 + (fade * 0.04);
              return Transform.translate(
                offset: Offset(0, (1.0 - p) * 260),
                child: Transform.scale(
                  scale: scale,
                  alignment: Alignment.bottomCenter,
                  child: Opacity(
                    opacity: fade,
                    child: child,
                  ),
                ),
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
                              onPressed: _handleClose,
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

/// Custom spring-animated matte dialog sheet wrapper for pure WidgetsApp overlays.
class AziModalFrame extends StatefulWidget {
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
  State<AziModalFrame> createState() => _AziModalFrameState();
}

class _AziModalFrameState extends State<AziModalFrame>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController.unbounded(vsync: this, value: 0.0);
    _ctrl.animateWith(
      SpringSimulation(AziSprings.sheetExpand, 0.0, 1.0, 0.45),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _handleClose() {
    if (_closing) return;
    _closing = true;
    _ctrl
        .animateTo(
          0.0,
          duration: const Duration(milliseconds: 195),
          curve: Curves.easeInCubic,
        )
        .whenComplete(() {
      if (mounted) widget.onClose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) {
        final p = _ctrl.value.clamp(0.0, 1.04);
        final fade = p.clamp(0.0, 1.0);
        return ColoredBox(
          color: colors.scrim.withValues(alpha: colors.scrim.a * fade),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _handleClose,
            child: Center(
              child: Transform.translate(
                offset: Offset(0, (1.0 - p) * 20),
                child: Transform.scale(
                  scale: 0.91 + p * 0.09,
                  child: Opacity(opacity: fade, child: child),
                ),
              ),
            ),
          ),
        );
      },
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
                          Text(widget.title, style: type.titleMd),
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
                      onPressed: _handleClose,
                    ),
                  ],
                ),
              ),
              Container(height: 1, color: colors.hairline),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(18),
                  child: widget.child,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tactile pure-WidgetsApp slider (>= 48dp touch height) for speed, pitch, EQ, and bass boost.
class AziSlider extends StatefulWidget {
  const AziSlider({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.onChangeEnd,
    this.activeColor,
    this.centerOrigin = false,
  });

  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onChangeEnd;
  final Color? activeColor;
  final bool centerOrigin;

  @override
  State<AziSlider> createState() => _AziSliderState();
}

class _AziSliderState extends State<AziSlider> {
  double? _draggingValue;

  double _valueFromDx(double dx, double width) {
    if (width <= 0) return widget.value;
    final t = (dx / width).clamp(0.0, 1.0);
    return widget.min + t * (widget.max - widget.min);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final shown = (_draggingValue ?? widget.value).clamp(widget.min, widget.max);
    final span = math.max(widget.max - widget.min, 0.0001);
    final norm = ((shown - widget.min) / span).clamp(0.0, 1.0);
    final accent = widget.activeColor ?? colors.accent;

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (d) {
            final v = _valueFromDx(d.localPosition.dx, w);
            setState(() => _draggingValue = v);
            widget.onChanged(v);
          },
          onHorizontalDragUpdate: (d) {
            final v = _valueFromDx(d.localPosition.dx, w);
            setState(() => _draggingValue = v);
            widget.onChanged(v);
          },
          onHorizontalDragEnd: (_) {
            final endV = _draggingValue ?? widget.value;
            setState(() => _draggingValue = null);
            widget.onChangeEnd?.call(endV);
          },
          onTapDown: (d) {
            final v = _valueFromDx(d.localPosition.dx, w);
            setState(() => _draggingValue = null);
            widget.onChanged(v);
            widget.onChangeEnd?.call(v);
          },
          child: SizedBox(
            height: 48,
            width: double.infinity,
            child: CustomPaint(
              painter: _AziSliderPainter(
                norm: norm,
                dragging: _draggingValue != null,
                centerOrigin: widget.centerOrigin,
                activeColor: accent,
                trackColor: colors.hairlineStrong,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _AziSliderPainter extends CustomPainter {
  const _AziSliderPainter({
    required this.norm,
    required this.dragging,
    required this.centerOrigin,
    required this.activeColor,
    required this.trackColor,
  });

  final double norm;
  final bool dragging;
  final bool centerOrigin;
  final Color activeColor;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height * 0.5;
    final h = dragging ? 5.0 : 3.5;
    final r = Radius.circular(h * 0.5);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(0, cy - h * 0.5, size.width, h), r),
      Paint()..color = trackColor,
    );

    final startX = centerOrigin ? size.width * 0.5 : 0.0;
    final endX = size.width * norm;
    final left = math.min(startX, endX);
    final width = (endX - startX).abs();
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(left, cy - h * 0.5, width, h), r),
      Paint()..color = activeColor,
    );

    if (centerOrigin) {
      canvas.drawCircle(
        Offset(size.width * 0.5, cy),
        2.0,
        Paint()..color = trackColor,
      );
    }

    final thumbR = dragging ? 9.5 : 7.5;
    if (dragging) {
      canvas.drawCircle(
        Offset(endX, cy),
        14.0,
        Paint()..color = activeColor.withValues(alpha: 0.22),
      );
    }
    canvas.drawCircle(
      Offset(endX, cy),
      thumbR,
      Paint()..color = activeColor,
    );
  }

  @override
  bool shouldRepaint(covariant _AziSliderPainter oldDelegate) =>
      oldDelegate.norm != norm ||
      oldDelegate.dragging != dragging ||
      oldDelegate.activeColor != activeColor ||
      oldDelegate.trackColor != trackColor;
}

/// Depth spring page route (horizontal slide + subtle scale-back of previous route).
class AziDepthPageRoute<T> extends PageRouteBuilder<T> {
  AziDepthPageRoute({required WidgetBuilder builder})
      : super(
          transitionDuration: const Duration(milliseconds: 340),
          reverseTransitionDuration: const Duration(milliseconds: 250),
          pageBuilder: (context, animation, secondaryAnimation) => builder(context),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            final enter = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutQuart,
              reverseCurve: Curves.easeInCubic,
            );
            final exitDepth = CurvedAnimation(
              parent: secondaryAnimation,
              curve: Curves.easeOutQuart,
              reverseCurve: Curves.easeInCubic,
            );
            return SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0.95, 0.0),
                end: Offset.zero,
              ).animate(enter),
              child: ScaleTransition(
                scale: Tween<double>(begin: 1.0, end: 0.95).animate(exitDepth),
                child: FadeTransition(
                  opacity: Tween<double>(begin: 0.0, end: 1.0).animate(
                    CurvedAnimation(
                      parent: animation,
                      curve: const Interval(0.0, 0.70, curve: Curves.easeOutCubic),
                      reverseCurve: const Interval(0.15, 1.0, curve: Curves.easeInCubic),
                    ),
                  ),
                  child: child,
                ),
              ),
            );
          },
        );
}
