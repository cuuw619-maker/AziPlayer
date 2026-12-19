import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../bridge/azi_bridge.dart';
import '../services/azi_crash_shield.dart';
import '../theme/azi_studio_theme.dart';
import '../theme/azi_theme.dart';
import '../widgets/azi_studio_icons.dart';
import '../widgets/azi_studio_ui.dart';

/// 4th bottom dock tab: «Настройки».
/// Combines locked Plugins status, Sound controls, Sleep Timer, Appearance
/// (10 unnamed circular swatches in 2 rows), background style, and account tools.
class SettingsTab extends StatefulWidget {
  const SettingsTab({super.key, required this.bridge, required this.state});

  final AziBridgeController bridge;
  final AziPlayerState state;

  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab>
    with SingleTickerProviderStateMixin {
  static const List<String> _bandLabels = <String>[
    '60 Гц',
    '230 Гц',
    '910 Гц',
    '3.6 кГц',
    '14 кГц',
  ];

  static const List<(String id, String label)> _shaderModes = <(String, String)>[
    ('auto', 'Авто'),
    ('wgsl', 'WGSL'),
    ('impeller', 'Плавный'),
    ('minimal', 'Минимум'),
  ];

  double? _localSpeed;
  double? _localPitch;
  double? _localBass;
  final Map<int, double> _localBands = <int, double>{};
  int _lockTapCount = 0;
  bool _showPluginsSoonHint = false;
  late final AnimationController _shakeCtrl;

  @override
  void initState() {
    super.initState();
    _shakeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
  }

  @override
  void dispose() {
    _shakeCtrl.dispose();
    super.dispose();
  }

  void _onLockedPluginsTap() {
    HapticFeedback.lightImpact();
    _shakeCtrl.forward(from: 0.0);
    setState(() {
      _lockTapCount++;
      _showPluginsSoonHint = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);
    final state = widget.state;
    final pb = state.playback;
    final safeMode = state.safeModeEnabled || AziCrashShield.instance.safeMode;
    final selectedPalette = AziAccentPalette.fromId(state.accentPalette);
    final shownSpeed = _localSpeed ?? pb.playbackSpeed;
    final shownPitch = _localPitch ?? pb.playbackPitch;
    final shownBass = _localBass ?? (state.bassBoostStrength / 10.0);
    final sleepActive =
        state.sleepTimerEndOfTrack || state.sleepTimerRemainingSec > 0;
    final palettes = AziAccentPalette.values;
    final topPaletteRow = palettes.take(5).toList(growable: false);
    final bottomPaletteRow = palettes.skip(5).take(5).toList(growable: false);

    return ListView(
      key: const PageStorageKey<String>('settings_tab_list'),
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 168),
      children: <Widget>[
        Row(
          children: <Widget>[
            AziAnimatedIcon(
              AziIconKind.settings,
              size: 26,
              color: colors.accent,
              motion: AziIconMotion.spin,
              triggerKey: _lockTapCount,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('Настройки', style: type.display),
                  const SizedBox(height: 2),
                  Text(
                    'Звук, таймер сна и внешний вид',
                    style: type.caption,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // 1. Locked Plugins card («В разработке» directly in Settings)
        AnimatedBuilder(
          animation: _shakeCtrl,
          builder: (context, child) {
            final t = _shakeCtrl.value;
            final dx = math.sin(t * math.pi * 4.0) * (1.0 - t) * 7.0;
            return Transform.translate(offset: Offset(dx, 0), child: child);
          },
          child: Opacity(
            opacity: safeMode ? 0.92 : 0.78,
            child: AziPanel(
              padding: const EdgeInsets.all(16),
              borderRadius: 20,
              color: colors.panelSubtle,
              borderColor: safeMode
                  ? colors.danger.withValues(alpha: 0.40)
                  : colors.hairlineStrong,
              onTap: _onLockedPluginsTap,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: colors.panelElevated,
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(color: colors.hairline),
                        ),
                        alignment: Alignment.center,
                        child: AziAnimatedIcon(
                          AziIconKind.lock,
                          size: 20,
                          color: safeMode ? colors.danger : colors.textSecondary,
                          motion: AziIconMotion.tilt,
                          triggerKey: _lockTapCount,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text('Плагины', style: type.titleMd),
                            const SizedBox(height: 2),
                            Text(
                              safeMode
                                  ? 'Отключены в безопасном режиме'
                                  : 'В разработке',
                              style: type.caption.copyWith(
                                color: safeMode
                                    ? colors.danger
                                    : colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: colors.panelElevated,
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(color: colors.hairlineStrong),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            AziIcon(
                              AziIconKind.lock,
                              size: 12,
                              color: colors.textMuted,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'В разработке',
                              style: type.caption.copyWith(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  AnimatedCrossFade(
                    duration: const Duration(milliseconds: 220),
                    crossFadeState: _showPluginsSoonHint
                        ? CrossFadeState.showSecond
                        : CrossFadeState.showFirst,
                    firstChild: const SizedBox.shrink(),
                    secondChild: Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        'Раздел появится в ближайшем обновлении.',
                        style: type.caption.copyWith(color: colors.textMuted),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        const SizedBox(height: 16),

        // 2. Sound: Speed, Pitch, 5-band Equalizer, Bass Boost
        _SettingsSection(
          title: 'Звук и эквалайзер',
          icon: AziIconKind.equalizer,
          trailing: AziToggle(
            value: state.eqEnabled,
            semanticsLabel: 'Включить эквалайзер',
            onChanged: widget.bridge.setEqEnabled,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              // Speed & Pitch
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      AziIcon(
                        AziIconKind.speed,
                        size: 16,
                        color: colors.textSecondary,
                      ),
                      const SizedBox(width: 6),
                      Text('Скорость', style: type.bodyMedium),
                    ],
                  ),
                  Text(
                    '${shownSpeed.toStringAsFixed(2)}×',
                    style: type.monoTimer.copyWith(color: colors.accent),
                  ),
                ],
              ),
              AziSlider(
                value: shownSpeed,
                min: 0.5,
                max: 2.0,
                onChanged: (v) => setState(() => _localSpeed = v),
                onChangeEnd: (v) async {
                  final snapped = (v * 20).round() / 20.0;
                  setState(() => _localSpeed = null);
                  await widget.bridge.setPlaybackSpeed(snapped);
                },
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text('Тональность', style: type.bodyMedium),
                  Text(
                    '${shownPitch.toStringAsFixed(2)}×',
                    style: type.monoTimer.copyWith(color: colors.accent),
                  ),
                ],
              ),
              AziSlider(
                value: shownPitch,
                min: 0.5,
                max: 2.0,
                onChanged: (v) => setState(() => _localPitch = v),
                onChangeEnd: (v) async {
                  final snapped = (v * 20).round() / 20.0;
                  setState(() => _localPitch = null);
                  await widget.bridge.setPlaybackPitch(snapped);
                },
              ),
              if ((pb.playbackSpeed - 1.0).abs() > 0.01 ||
                  (pb.playbackPitch - 1.0).abs() > 0.01) ...<Widget>[
                const SizedBox(height: 4),
                AziButton(
                  label: 'Сбросить скорость и тон (1.0×)',
                  variant: AziButtonVariant.ghost,
                  compact: true,
                  onPressed: () {
                    widget.bridge.setPlaybackSpeed(1.0);
                    widget.bridge.setPlaybackPitch(1.0);
                  },
                ),
              ],
              const SizedBox(height: 12),
              Container(height: 1, color: colors.hairline),
              const SizedBox(height: 12),

              // EQ Presets
              Text('Пресеты эквалайзера', style: type.caption),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: AziEqPresetInfo.presets
                    .map(
                      (preset) => AziChip(
                        label: preset.label,
                        selected: state.eqPresetId == preset.id,
                        onTap: () => widget.bridge.setEqPreset(preset.id),
                      ),
                    )
                    .toList(growable: false),
              ),
              const SizedBox(height: 14),

              // 5-band Equalizer sliders
              ...List<Widget>.generate(5, (bandIdx) {
                final remoteDb = bandIdx < state.eqBandsDb.length
                    ? state.eqBandsDb[bandIdx]
                    : 0.0;
                final shownDb = _localBands[bandIdx] ?? remoteDb;
                final sign = shownDb > 0.05 ? '+' : '';
                return Column(
                  children: <Widget>[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Text(_bandLabels[bandIdx], style: type.caption),
                        Text(
                          '$sign${shownDb.toStringAsFixed(1)} дБ',
                          style: type.monoTimer.copyWith(
                            fontSize: 11.5,
                            color: shownDb.abs() > 0.1
                                ? colors.accent
                                : colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    AziSlider(
                      value: shownDb,
                      min: -12.0,
                      max: 12.0,
                      centerOrigin: true,
                      onChanged: (v) => setState(() => _localBands[bandIdx] = v),
                      onChangeEnd: (v) async {
                        setState(() => _localBands.remove(bandIdx));
                        await widget.bridge.setEqBand(bandIdx, v);
                      },
                    ),
                  ],
                );
              }),

              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text('Усиление баса (Bass Boost)', style: type.bodyMedium),
                  Text(
                    '${shownBass.round()}%',
                    style: type.monoTimer.copyWith(color: colors.accent),
                  ),
                ],
              ),
              AziSlider(
                value: shownBass,
                min: 0.0,
                max: 100.0,
                onChanged: (v) => setState(() => _localBass = v),
                onChangeEnd: (v) async {
                  setState(() => _localBass = null);
                  await widget.bridge.setBassBoost((v * 10).round());
                },
              ),
              if (!state.audioFxSupported)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Аппаратный AudioFX недоступен на этом устройстве; настройки сохранены.',
                    style: type.caption,
                  ),
                ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // 3. Sleep Timer
        _SettingsSection(
          title: 'Таймер сна',
          icon: AziIconKind.timer,
          subtitle: state.sleepTimerEndOfTrack
              ? 'Остановится по завершении текущего трека'
              : state.sleepTimerRemainingSec > 0
                  ? 'Осталось: ${formatDurationMs(state.sleepTimerRemainingSec * 1000)} (плавное затухание)'
                  : 'Выключен',
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              AziChip(
                label: 'Выкл',
                selected: !sleepActive,
                onTap: widget.bridge.cancelSleepTimer,
              ),
              ...const <int>[5, 15, 30, 45, 60].map(
                (mins) => AziChip(
                  label: '$mins мин',
                  selected: !state.sleepTimerEndOfTrack &&
                      state.sleepTimerRemainingSec > (mins - 1) * 60 &&
                      state.sleepTimerRemainingSec <= mins * 60,
                  onTap: () => widget.bridge.setSleepTimer(minutes: mins),
                ),
              ),
              AziChip(
                label: 'До конца трека',
                selected: state.sleepTimerEndOfTrack,
                onTap: () => widget.bridge.setSleepTimer(endOfTrack: true),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // 4. Appearance & Shader Mode (WGSL + Impeller fallback)
        _SettingsSection(
          title: 'Оформление и шейдеры',
          icon: colors.isDark ? AziIconKind.moon : AziIconKind.sun,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: _SettingsModeButton(
                      label: 'Тёмная',
                      icon: AziIconKind.moon,
                      selected: state.darkTheme,
                      onTap: () {
                        if (!state.darkTheme) widget.bridge.toggleTheme();
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _SettingsModeButton(
                      label: 'Светлая',
                      icon: AziIconKind.sun,
                      selected: !state.darkTheme,
                      onTap: () {
                        if (state.darkTheme) widget.bridge.toggleTheme();
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text('Цвет акцента', style: type.caption),
              const SizedBox(height: 10),
              Column(
                children: <Widget>[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: topPaletteRow
                        .map(
                          (palette) => _AccentColorCircle(
                            palette: palette,
                            isDark: colors.isDark,
                            selected: palette == selectedPalette,
                            ringColor: colors.hairlineStrong,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              widget.bridge.setAccentPalette(palette.id);
                            },
                          ),
                        )
                        .toList(growable: false),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: bottomPaletteRow
                        .map(
                          (palette) => _AccentColorCircle(
                            palette: palette,
                            isDark: colors.isDark,
                            selected: palette == selectedPalette,
                            ringColor: colors.hairlineStrong,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              widget.bridge.setAccentPalette(palette.id);
                            },
                          ),
                        )
                        .toList(growable: false),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text('Фон плеера', style: type.caption),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _shaderModes
                    .map(
                      (entry) => AziChip(
                        label: entry.$2,
                        selected: state.shaderMode == entry.$1,
                        onTap: () => widget.bridge.setShaderMode(entry.$1),
                      ),
                    )
                    .toList(growable: false),
              ),
              const SizedBox(height: 6),
              Text(
                'Авто подбирает лучший способ отрисовки фона под устройство.',
                style: type.caption,
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // 5. Library & Account
        _SettingsSection(
          title: 'Библиотека и аккаунт',
          icon: AziIconKind.shield,
          child: Column(
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: AziButton(
                      label: 'Обновить треки',
                      icon: AziIconKind.refresh,
                      variant: AziButtonVariant.secondary,
                      compact: true,
                      onPressed: widget.bridge.refreshTracks,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AziButton(
                      label: safeMode ? 'Выйти из Safe' : 'Safe Mode',
                      icon: AziIconKind.shield,
                      variant: safeMode
                          ? AziButtonVariant.primary
                          : AziButtonVariant.secondary,
                      compact: true,
                      onPressed: () {
                        if (safeMode) {
                          widget.bridge.setSafeModeEnabled(false);
                        } else {
                          widget.bridge.disableAllPlugins();
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              AziButton(
                label: state.isGuest ? 'Сменить вход' : 'Выйти из аккаунта',
                icon: AziIconKind.logout,
                variant: AziButtonVariant.ghost,
                expanded: true,
                compact: true,
                onPressed: widget.bridge.signOut,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({
    required this.title,
    required this.icon,
    required this.child,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final AziIconKind icon;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);
    return AziPanel(
      padding: const EdgeInsets.all(16),
      borderRadius: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              AziIcon(icon, size: 19, color: colors.accent),
              const SizedBox(width: 9),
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
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _SettingsModeButton extends StatelessWidget {
  const _SettingsModeButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final AziIconKind icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);
    return AziSpringPress(
      scaleDown: 0.95,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: AziSprings.smoothOut,
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
        decoration: BoxDecoration(
          color: selected
              ? colors.accent.withValues(alpha: colors.isDark ? 0.18 : 0.12)
              : colors.panelElevated,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? colors.accent : colors.hairline,
            width: 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            AziIcon(
              icon,
              size: 18,
              color: selected ? colors.accent : colors.textSecondary,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: type.bodyMedium.copyWith(
                color: selected ? colors.textPrimary : colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Unnamed circular color swatch with crisp rim border, soft glow when active,
/// and spring selection ring (48x48 accessible touch target).
class _AccentColorCircle extends StatelessWidget {
  const _AccentColorCircle({
    required this.palette,
    required this.isDark,
    required this.selected,
    required this.ringColor,
    required this.onTap,
  });

  final AziAccentPalette palette;
  final bool isDark;
  final bool selected;
  final Color ringColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final swatch = isDark ? palette.darkAccent : palette.lightAccent;
    final innerBorder = isDark
        ? const Color(0xFFFFFFFF).withValues(alpha: 0.24)
        : const Color(0xFF000000).withValues(alpha: 0.16);

    return Semantics(
      button: true,
      selected: selected,
      label: palette.label,
      child: AziSpringPress(
        scaleDown: 0.86,
        onTap: onTap,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutBack,
              width: selected ? 40 : 34,
              height: selected ? 40 : 34,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? swatch : ringColor.withValues(alpha: 0.65),
                  width: selected ? 2.2 : 1.0,
                ),
                boxShadow: selected
                    ? <BoxShadow>[
                        BoxShadow(
                          color: swatch.withValues(alpha: isDark ? 0.42 : 0.28),
                          blurRadius: 12,
                          spreadRadius: 0,
                        ),
                      ]
                    : null,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: swatch,
                  shape: BoxShape.circle,
                  border: Border.all(color: innerBorder, width: 1.0),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
