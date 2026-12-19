import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../bridge/azi_bridge.dart';
import '../services/azi_crash_shield.dart';
import '../theme/azi_studio_theme.dart';
import '../theme/azi_theme.dart';
import '../widgets/azi_equalizer_deck.dart';
import '../widgets/azi_studio_icons.dart';
import '../widgets/azi_studio_ui.dart';

/// 4th bottom dock tab: «Настройки».
/// Features:
/// - Working «Функции» Lab (DSP audio effects, visualizer/cover glow, lyrics offset/font/cache)
/// - Speed, Pitch, and 5-band studio Equalizer
/// - Sleep timer with configurable fade-out duration
/// - Appearance with 7 smooth muted studio colors + 8th pencil custom muted color picker
/// - GitHub Releases updater (0.3 alpha)
/// - Clear unwrapped Russian buttons for Safe Mode and Account
class SettingsTab extends StatefulWidget {
  const SettingsTab({super.key, required this.bridge, required this.state});

  final AziBridgeController bridge;
  final AziPlayerState state;

  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  static const List<(String id, String label)> _shaderModes = <(String, String)>[
    ('auto', 'Авто'),
    ('wgsl', 'WGSL'),
    ('impeller', 'Плавный'),
    ('minimal', 'Минимум'),
  ];

  static const List<(int id, String label)> _reverbPresets = <(int, String)>[
    (0, 'Выкл'),
    (1, 'Комната'),
    (2, 'Средний'),
    (3, 'Зал'),
    (5, 'Пластина'),
  ];

  double? _localSpeed;
  double? _localPitch;
  double? _localCrossfade;
  double? _localVirtualizer;
  double? _localSleepFade;
  double? _localLyricsOffset;
  double? _localLyricsScale;

  bool _checkingUpdates = false;
  AppUpdateInfo? _updateInfo;
  String? _updateMessage;
  bool _showRepoEditor = false;
  final TextEditingController _repoCtrl = TextEditingController();

  bool _showCustomColorPicker = false;
  double _customHue = 210.0;
  final TextEditingController _hexCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _repoCtrl.text = widget.state.githubRepo;
    final currentHex = AziStudioAccent.parseHex(widget.state.accentPalette);
    if (currentHex != null) {
      _customHue = HSLColor.fromColor(currentHex).hue;
      _hexCtrl.text = widget.state.accentPalette;
    }
  }

  @override
  void dispose() {
    _repoCtrl.dispose();
    _hexCtrl.dispose();
    super.dispose();
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes Б';
    final kb = bytes / 1024.0;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} КБ';
    return '${(kb / 1024.0).toStringAsFixed(2)} МБ';
  }

  Future<void> _checkUpdates() async {
    setState(() {
      _checkingUpdates = true;
      _updateMessage = null;
    });
    final info = await widget.bridge.checkForUpdates();
    if (!mounted) return;
    setState(() {
      _checkingUpdates = false;
      _updateInfo = info;
      if (info == null) {
        _updateMessage = widget.state.githubRepo.isEmpty
            ? 'Укажите репозиторий GitHub (owner/repo) для проверки релизов.'
            : 'Не удалось проверить обновления. Проверьте сеть и имя репозитория.';
      } else if (!info.hasUpdate) {
        _updateMessage =
            'Установлена актуальная версия (${widget.state.appVersion}).';
      }
    });
  }

  void _openCustomColorModal() {
    final currentHex = AziStudioAccent.parseHex(widget.state.accentPalette);
    if (currentHex != null) {
      _customHue = HSLColor.fromColor(currentHex).hue;
      _hexCtrl.text = widget.state.accentPalette;
    } else {
      final preview = AziStudioAccent.mutedFromHue(_customHue, isDark: true);
      _hexCtrl.text = AziStudioAccent.toMutedHex(preview);
    }
    setState(() => _showCustomColorPicker = true);
  }

  Future<void> _applyCustomMutedColor() async {
    final typed = AziStudioAccent.parseHex(_hexCtrl.text.trim());
    final raw = typed ?? AziStudioAccent.mutedFromHue(_customHue, isDark: true);
    final mutedHex = AziStudioAccent.toMutedHex(raw);
    HapticFeedback.selectionClick();
    await widget.bridge.setAccentPalette(mutedHex);
    if (!mounted) return;
    setState(() => _showCustomColorPicker = false);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);
    final state = widget.state;
    final pb = state.playback;
    final safeMode = state.safeModeEnabled || AziCrashShield.instance.safeMode;
    final isCustomColor = AziStudioAccent.isCustomHex(state.accentPalette);
    final selectedPalette = AziAccentPalette.fromId(state.accentPalette);
    final shownSpeed = _localSpeed ?? pb.playbackSpeed;
    final shownPitch = _localPitch ?? pb.playbackPitch;
    final shownCrossfade = _localCrossfade ?? state.crossfadeSec.toDouble();
    final shownVirtualizer =
        _localVirtualizer ?? state.virtualizerStrength.toDouble();
    final shownSleepFade = _localSleepFade ?? state.sleepFadeSec.toDouble();
    final shownLyricsOffset =
        _localLyricsOffset ?? state.lyricsOffsetMs.toDouble();
    final shownLyricsScale = _localLyricsScale ?? state.lyricsFontScale;
    final sleepActive =
        state.sleepTimerEndOfTrack || state.sleepTimerRemainingSec > 0;
    final palettes = AziAccentPalette.values.take(7).toList(growable: false);
    final topPaletteRow = palettes.take(4).toList(growable: false);
    final bottomPaletteRow = palettes.skip(4).take(3).toList(growable: false);

    return Stack(
      children: <Widget>[
        ListView(
          key: const PageStorageKey<String>('settings_tab_list'),
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 168),
          children: <Widget>[
            Row(
              children: <Widget>[
                AziIcon(AziIconKind.settings, size: 26, color: colors.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text('Настройки', style: type.display),
                      const SizedBox(height: 2),
                      Text(
                        'Функции звука, тексты, обновления и стиль',
                        style: type.caption,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // 1. Working «Функции» section (replaces locked Plugins placeholder)
            _SettingsSection(
              title: 'Функции',
              subtitle: 'Звук, визуализация и тексты песен',
              icon: AziIconKind.spark,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _FeatureToggleRow(
                    title: 'Нормализация громкости',
                    subtitle: 'Выравнивает тихие и громкие треки',
                    value: state.loudnessNormEnabled,
                    onChanged: widget.bridge.setLoudnessNormEnabled,
                  ),
                  const SizedBox(height: 10),
                  _FeatureToggleRow(
                    title: 'Пропуск тишины',
                    subtitle: 'Сокращает длинные паузы внутри аудио',
                    value: state.skipSilenceEnabled,
                    onChanged: widget.bridge.setSkipSilenceEnabled,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text('Плавный переход (Crossfade)', style: type.bodyMedium),
                      Text(
                        shownCrossfade.round() == 0
                            ? 'Выкл'
                            : '${shownCrossfade.round()} с',
                        style: type.monoTimer.copyWith(color: colors.accent),
                      ),
                    ],
                  ),
                  AziSlider(
                    value: shownCrossfade,
                    min: 0,
                    max: 12,
                    onChanged: (v) => setState(() => _localCrossfade = v),
                    onChangeEnd: (v) async {
                      setState(() => _localCrossfade = null);
                      await widget.bridge.setCrossfadeSec(v.round());
                    },
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text('Стереобаза (Virtualizer)', style: type.bodyMedium),
                      Text(
                        '${(shownVirtualizer / 10).round()}%',
                        style: type.monoTimer.copyWith(color: colors.accent),
                      ),
                    ],
                  ),
                  AziSlider(
                    value: shownVirtualizer,
                    min: 0,
                    max: 1000,
                    onChanged: (v) => setState(() => _localVirtualizer = v),
                    onChangeEnd: (v) async {
                      setState(() => _localVirtualizer = null);
                      await widget.bridge.setVirtualizerStrength(v.round());
                    },
                  ),
                  const SizedBox(height: 6),
                  Text('Реверберация', style: type.caption),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _reverbPresets
                        .map(
                          (entry) => AziChip(
                            label: entry.$2,
                            selected: state.reverbPreset == entry.$1,
                            onTap: () => widget.bridge.setReverbPreset(entry.$1),
                          ),
                        )
                        .toList(growable: false),
                  ),
                  const SizedBox(height: 12),
                  Container(height: 1, color: colors.hairline),
                  const SizedBox(height: 12),
                  _FeatureToggleRow(
                    title: 'Визуализатор спектра',
                    subtitle: 'Живая полоса частот в плеере',
                    value: state.visualizerEnabled,
                    onChanged: widget.bridge.setVisualizerEnabled,
                  ),
                  const SizedBox(height: 10),
                  _FeatureToggleRow(
                    title: 'Живые эффекты обложки',
                    subtitle: 'Мягкое дыхание и подсветка в такт музыке',
                    value: state.reactiveCoverEnabled,
                    onChanged: widget.bridge.setReactiveCoverEnabled,
                  ),
                  const SizedBox(height: 12),
                  Container(height: 1, color: colors.hairline),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text('Сдвиг таймингов текста', style: type.bodyMedium),
                      Text(
                        '${(shownLyricsOffset / 1000).toStringAsFixed(1)} с',
                        style: type.monoTimer.copyWith(color: colors.accent),
                      ),
                    ],
                  ),
                  AziSlider(
                    value: shownLyricsOffset,
                    min: -5000,
                    max: 5000,
                    onChanged: (v) => setState(() => _localLyricsOffset = v),
                    onChangeEnd: (v) async {
                      final snapped = (v / 100).round() * 100;
                      setState(() => _localLyricsOffset = null);
                      await widget.bridge.setLyricsOffsetMs(snapped);
                    },
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text('Размер шрифта текста', style: type.bodyMedium),
                      Text(
                        '${(shownLyricsScale * 100).round()}%',
                        style: type.monoTimer.copyWith(color: colors.accent),
                      ),
                    ],
                  ),
                  AziSlider(
                    value: shownLyricsScale,
                    min: 0.8,
                    max: 1.35,
                    onChanged: (v) => setState(() => _localLyricsScale = v),
                    onChangeEnd: (v) async {
                      setState(() => _localLyricsScale = null);
                      await widget.bridge.setLyricsFontScale(v);
                    },
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          'Офлайн-кэш текстов: ${_formatBytes(state.lyricsCacheBytes)}',
                          style: type.caption,
                        ),
                      ),
                      AziButton(
                        label: 'Очистить кэш',
                        variant: AziButtonVariant.ghost,
                        compact: true,
                        onPressed: widget.bridge.clearLyricsCache,
                      ),
                    ],
                  ),
                ],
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
                  AziEqualizerDeck(
                    enabled: state.eqEnabled,
                    presetId: state.eqPresetId,
                    bandsDb: state.eqBandsDb,
                    bassBoostStrength: state.bassBoostStrength,
                    audioFxSupported: state.audioFxSupported,
                    onSelectPreset: widget.bridge.setEqPreset,
                    onBandChangeEnd: (bandIdx, db) =>
                        widget.bridge.setEqBand(bandIdx, db),
                    onBassBoostChangeEnd: widget.bridge.setBassBoost,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // 3. Sleep Timer + Fade-out duration
            _SettingsSection(
              title: 'Таймер сна',
              icon: AziIconKind.timer,
              subtitle: state.sleepTimerEndOfTrack
                  ? 'Остановится по завершении текущего трека'
                  : state.sleepTimerRemainingSec > 0
                      ? 'Осталось: ${formatDurationMs(state.sleepTimerRemainingSec * 1000)} (плавное затухание)'
                      : 'Выключен',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Wrap(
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
                          onTap: () =>
                              widget.bridge.setSleepTimer(minutes: mins),
                        ),
                      ),
                      AziChip(
                        label: 'До конца трека',
                        selected: state.sleepTimerEndOfTrack,
                        onTap: () =>
                            widget.bridge.setSleepTimer(endOfTrack: true),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text('Длительность затухания', style: type.caption),
                      Text(
                        '${shownSleepFade.round()} с',
                        style: type.monoTimer.copyWith(color: colors.accent),
                      ),
                    ],
                  ),
                  AziSlider(
                    value: shownSleepFade,
                    min: 5,
                    max: 30,
                    onChanged: (v) => setState(() => _localSleepFade = v),
                    onChangeEnd: (v) async {
                      setState(() => _localSleepFade = null);
                      await widget.bridge.setSleepFadeSec(v.round());
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // 4. Appearance: 7 smooth muted presets + 8th pencil custom color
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
                                selected:
                                    !isCustomColor && palette == selectedPalette,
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
                        children: <Widget>[
                          ...bottomPaletteRow.map(
                            (palette) => _AccentColorCircle(
                              palette: palette,
                              isDark: colors.isDark,
                              selected:
                                  !isCustomColor && palette == selectedPalette,
                              ringColor: colors.hairlineStrong,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                widget.bridge.setAccentPalette(palette.id);
                              },
                            ),
                          ),
                          _CustomColorPencilCircle(
                            selected: isCustomColor,
                            activeColor: colors.accent,
                            ringColor: colors.hairlineStrong,
                            panelColor: colors.panelElevated,
                            iconColor: isCustomColor
                                ? colors.onAccent
                                : colors.textSecondary,
                            onTap: _openCustomColorModal,
                          ),
                        ],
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
                ],
              ),
            ),

            const SizedBox(height: 16),

            // 5. GitHub Releases Updater (0.3 alpha)
            _SettingsSection(
              title: 'Обновления',
              subtitle: 'Текущая версия: ${state.appVersion}',
              icon: AziIconKind.download,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      AziButton(
                        label: _checkingUpdates
                            ? 'Проверка…'
                            : 'Проверить обновления',
                        icon: AziIconKind.refresh,
                        compact: true,
                        onPressed: _checkingUpdates ? null : _checkUpdates,
                      ),
                      AziButton(
                        label: _showRepoEditor
                            ? 'Скрыть репозиторий'
                            : 'Репозиторий GitHub',
                        variant: AziButtonVariant.secondary,
                        compact: true,
                        onPressed: () =>
                            setState(() => _showRepoEditor = !_showRepoEditor),
                      ),
                    ],
                  ),
                  if (_showRepoEditor) ...<Widget>[
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: AziTextField(
                            controller: _repoCtrl,
                            placeholder: 'owner/repo',
                          ),
                        ),
                        const SizedBox(width: 8),
                        AziButton(
                          label: 'Сохранить',
                          compact: true,
                          onPressed: () async {
                            await widget.bridge
                                .setGithubReleasesRepo(_repoCtrl.text.trim());
                            if (!mounted) return;
                            setState(() => _showRepoEditor = false);
                          },
                        ),
                      ],
                    ),
                  ],
                  if (_updateMessage != null) ...<Widget>[
                    const SizedBox(height: 10),
                    Text(
                      _updateMessage!,
                      style: type.caption.copyWith(color: colors.textSecondary),
                    ),
                  ],
                  if (_updateInfo != null && _updateInfo!.hasUpdate) ...<Widget>[
                    const SizedBox(height: 12),
                    AziPanel(
                      color: colors.panelElevated,
                      borderColor: colors.accent.withValues(alpha: 0.45),
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Доступна версия ${_updateInfo!.latestVersion}',
                            style: type.titleSm.copyWith(color: colors.accent),
                          ),
                          if (_updateInfo!.releaseNotes.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 6),
                            Text(
                              _updateInfo!.releaseNotes,
                              maxLines: 6,
                              overflow: TextOverflow.ellipsis,
                              style: type.caption,
                            ),
                          ],
                          const SizedBox(height: 10),
                          AziButton(
                            label: 'Скачать обновление',
                            icon: AziIconKind.download,
                            expanded: true,
                            onPressed: () async {
                              final url = _updateInfo!.downloadUrl ??
                                  _updateInfo!.htmlUrl;
                              await widget.bridge.downloadUpdateApk(
                                url,
                                _updateInfo!.latestVersion,
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 16),

            // 6. Library & Account (clean unwrapped Russian labels)
            _SettingsSection(
              title: 'Библиотека и аккаунт',
              icon: AziIconKind.shield,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  AziButton(
                    label: 'Обновить список треков',
                    icon: AziIconKind.refresh,
                    variant: AziButtonVariant.secondary,
                    expanded: true,
                    onPressed: widget.bridge.refreshTracks,
                  ),
                  const SizedBox(height: 10),
                  AziButton(
                    label: safeMode
                        ? 'Выключить безопасный режим'
                        : 'Включить безопасный режим',
                    icon: AziIconKind.shield,
                    variant: safeMode
                        ? AziButtonVariant.primary
                        : AziButtonVariant.secondary,
                    expanded: true,
                    onPressed: () {
                      if (safeMode) {
                        widget.bridge.setSafeModeEnabled(false);
                      } else {
                        widget.bridge.disableAllPlugins();
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  AziButton(
                    label: state.isGuest ? 'Сменить аккаунт' : 'Выйти из аккаунта',
                    icon: AziIconKind.logout,
                    variant: AziButtonVariant.ghost,
                    expanded: true,
                    onPressed: widget.bridge.signOut,
                  ),
                ],
              ),
            ),
          ],
        ),

        if (_showCustomColorPicker)
          Positioned.fill(
            child: AziModalFrame(
              title: 'Свой оттенок',
              subtitle: 'Цвет автоматически смягчается под стиль плеера',
              onClose: () => setState(() => _showCustomColorPicker = false),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Center(
                    child: Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AziStudioAccent.mutedFromHue(
                          _customHue,
                          isDark: colors.isDark,
                        ),
                        border: Border.all(color: colors.hairlineStrong, width: 2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text('Оттенок', style: type.caption),
                  AziSlider(
                    value: _customHue,
                    min: 0,
                    max: 360,
                    onChanged: (v) {
                      final preview = AziStudioAccent.mutedFromHue(
                        v,
                        isDark: true,
                      );
                      setState(() {
                        _customHue = v;
                        _hexCtrl.text = AziStudioAccent.toMutedHex(preview);
                      });
                    },
                    onChangeEnd: (_) {},
                  ),
                  const SizedBox(height: 8),
                  AziTextField(
                    controller: _hexCtrl,
                    placeholder: '#9bb4cc',
                    monospace: true,
                  ),
                  const SizedBox(height: 14),
                  AziButton(
                    label: 'Применить оттенок',
                    expanded: true,
                    onPressed: _applyCustomMutedColor,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _FeatureToggleRow extends StatelessWidget {
  const _FeatureToggleRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final type = AziStudioTheme.typeOf(context);
    return Row(
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(title, style: type.bodyMedium),
              Text(subtitle, style: type.caption),
            ],
          ),
        ),
        const SizedBox(width: 8),
        AziToggle(
          value: value,
          semanticsLabel: title,
          onChanged: onChanged,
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
        ? const Color(0xFFFFFFFF).withValues(alpha: 0.22)
        : const Color(0xFF000000).withValues(alpha: 0.14);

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
                          color: swatch.withValues(alpha: isDark ? 0.36 : 0.24),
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

class _CustomColorPencilCircle extends StatelessWidget {
  const _CustomColorPencilCircle({
    required this.selected,
    required this.activeColor,
    required this.ringColor,
    required this.panelColor,
    required this.iconColor,
    required this.onTap,
  });

  final bool selected;
  final Color activeColor;
  final Color ringColor;
  final Color panelColor;
  final Color iconColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'Свой цвет акцента',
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
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? activeColor : panelColor,
                border: Border.all(
                  color: selected ? activeColor : ringColor,
                  width: selected ? 2.2 : 1.0,
                ),
              ),
              alignment: Alignment.center,
              child: AziIcon(AziIconKind.edit, size: 17, color: iconColor),
            ),
          ),
        ),
      ),
    );
  }
}
