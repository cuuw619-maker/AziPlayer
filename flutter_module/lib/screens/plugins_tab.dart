import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../bridge/azi_bridge.dart';
import '../services/azi_crash_shield.dart';
import '../theme/azi_studio_theme.dart';
import '../widgets/azi_studio_icons.dart';
import '../widgets/azi_studio_ui.dart';

/// Safe declarative JSON Plugin Sandbox opened from Settings (zero DCL, Google Play compliant).
class PluginsTab extends StatefulWidget {
  const PluginsTab({
    super.key,
    required this.bridge,
    this.asPushedPage = false,
  });

  final AziBridgeController bridge;
  final bool asPushedPage;

  @override
  State<PluginsTab> createState() => _PluginsTabState();
}

class _PluginsTabState extends State<PluginsTab> {
  int _selectedFilter = 0; // 0=Все, 1=Шейдер, 2=Аудио, 3=SyncLRC, 4=Фильтр
  String? _statusMessage;
  bool _statusIsError = false;

  PluginItem? _editingPlugin;
  bool _showEditor = false;
  bool _showImportExport = false;
  bool _isExportMode = false;

  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _idCtrl = TextEditingController();
  final TextEditingController _descCtrl = TextEditingController();
  final TextEditingController _configCtrl = TextEditingController();
  final TextEditingController _ioCtrl = TextEditingController();
  String _editorCategory = 'shader';
  String? _editorError;
  bool _editorSaving = false;

  static const List<String> _filterLabels = <String>[
    'Все',
    'Шейдер',
    'Аудио',
    'Тексты',
    'Фильтр',
  ];
  static const List<String> _filterKeys = <String>[
    'all',
    'shader',
    'audio',
    'lyrics',
    'filter',
  ];

  @override
  void dispose() {
    _nameCtrl.dispose();
    _idCtrl.dispose();
    _descCtrl.dispose();
    _configCtrl.dispose();
    _ioCtrl.dispose();
    super.dispose();
  }

  void _setStatus(String msg, {bool isError = false}) {
    if (!mounted) return;
    setState(() {
      _statusMessage = msg;
      _statusIsError = isError;
    });
  }

  void _openCreateEditor() {
    _editingPlugin = null;
    _editorCategory = 'shader';
    _idCtrl.text = 'studio_preset_${DateTime.now().millisecondsSinceEpoch % 10000}';
    _nameCtrl.text = 'Мой пресет';
    _descCtrl.text = 'Настраиваемое свечение обложки и плавность анимации.';
    _configCtrl.text =
        '{\n  "glowIntensity": 0.95,\n  "speedMultiplier": 1.15,\n  "vignetteStrength": 0.48\n}';
    _editorError = null;
    setState(() => _showEditor = true);
  }

  void _openEditEditor(PluginItem item) {
    _editingPlugin = item;
    _editorCategory = item.category;
    _idCtrl.text = item.id;
    _nameCtrl.text = item.name;
    _descCtrl.text = item.description;
    try {
      final decoded = jsonDecode(item.configJson);
      _configCtrl.text = const JsonEncoder.withIndent('  ').convert(decoded);
    } catch (_) {
      _configCtrl.text = item.configJson;
    }
    _editorError = null;
    setState(() => _showEditor = true);
  }

  void _applyCategoryTemplate(String category) {
    _editorCategory = category;
    switch (category) {
      case 'shader':
        _configCtrl.text =
            '{\n  "glowIntensity": 0.9,\n  "speedMultiplier": 1.0,\n  "vignetteStrength": 0.50\n}';
        break;
      case 'audio':
        _configCtrl.text =
            '{\n  "bassGainDb": 2.0,\n  "midGainDb": 0.5,\n  "trebleGainDb": 1.0,\n  "preampDb": -0.5\n}';
        break;
      case 'lyrics':
        _configCtrl.text =
            '{\n  "timingOffsetMs": 0,\n  "stripBrackets": true,\n  "stripParensTags": true\n}';
        break;
      case 'filter':
        _configCtrl.text =
            '{\n  "minDurationSec": 30,\n  "maxDurationSec": 0,\n  "excludeKeywords": ["ringtone"]\n}';
        break;
    }
    setState(() {});
  }

  Future<void> _savePlugin() async {
    if (_editorSaving) return;
    final id = _idCtrl.text.trim().toLowerCase();
    final name = _nameCtrl.text.trim();
    final configRaw = _configCtrl.text.trim();

    if (id.isEmpty || name.isEmpty) {
      setState(() => _editorError = 'Укажите id и название плагина.');
      return;
    }
    try {
      final decoded = jsonDecode(configRaw);
      if (decoded is! Map<Object?, Object?>) {
        setState(() => _editorError = 'Конфигурация должна быть JSON-объектом {...}.');
        return;
      }
    } catch (e) {
      setState(() => _editorError = 'Ошибка JSON: $e');
      return;
    }

    setState(() {
      _editorSaving = true;
      _editorError = null;
    });

    final payload = jsonEncode(<String, Object?>{
      'id': id,
      'name': name,
      'version': _editingPlugin?.version ?? '1.0.0',
      'author': _editingPlugin?.author ?? 'Пользователь',
      'category': _editorCategory,
      'enabled': _editingPlugin?.enabled ?? true,
      'description': _descCtrl.text.trim(),
      'configJson': configRaw,
      'builtIn': _editingPlugin?.builtIn ?? false,
    });

    final err = await widget.bridge.savePluginJson(payload);
    if (!mounted) return;
    setState(() => _editorSaving = false);
    if (err != null) {
      setState(() => _editorError = err);
      return;
    }
    setState(() => _showEditor = false);
    _setStatus('Плагин «$name» проверен и сохранён.');
  }

  Future<void> _openExport() async {
    final jsonText = await widget.bridge.exportPluginsJson();
    if (!mounted) return;
    _ioCtrl.text = jsonText;
    setState(() {
      _isExportMode = true;
      _showImportExport = true;
    });
  }

  void _openImport() {
    _ioCtrl.text = '';
    setState(() {
      _isExportMode = false;
      _showImportExport = true;
    });
  }

  Future<void> _submitImport() async {
    final err = await widget.bridge.importPluginsJson(_ioCtrl.text.trim());
    if (!mounted) return;
    if (err != null) {
      _setStatus(err, isError: true);
    } else {
      _setStatus('Плагины успешно импортированы.');
    }
    setState(() => _showImportExport = false);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);
    final state = widget.bridge.state;
    final safeMode = state.safeModeEnabled || AziCrashShield.instance.safeMode;
    final activeFilter = _filterKeys[_selectedFilter];
    final items = activeFilter == 'all'
        ? state.plugins
        : state.plugins.where((p) => p.category == activeFilter).toList();
    final enabledCount = state.plugins.where((p) => p.enabled).length;

    final content = Stack(
      children: <Widget>[
        CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: <Widget>[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        if (widget.asPushedPage) ...<Widget>[
                          AziIconButton(
                            icon: AziIconKind.chevronLeft,
                            semanticsLabel: 'Назад к настройкам',
                            backgroundColor: colors.panelElevated,
                            borderColor: colors.hairline,
                            onPressed: () => Navigator.of(context).maybePop(),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text('Плагины', style: type.display),
                              const SizedBox(height: 4),
                              Text(
                                'Активных: $enabledCount из ${state.plugins.length}',
                                style: type.caption,
                              ),
                            ],
                          ),
                        ),
                        AziIconButton(
                          icon: AziIconKind.download,
                          semanticsLabel: 'Импорт JSON',
                          backgroundColor: colors.panelElevated,
                          borderColor: colors.hairline,
                          onPressed: _openImport,
                        ),
                        const SizedBox(width: 4),
                        AziIconButton(
                          icon: AziIconKind.upload,
                          semanticsLabel: 'Экспорт JSON',
                          backgroundColor: colors.panelElevated,
                          borderColor: colors.hairline,
                          onPressed: _openExport,
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: <Widget>[
                        AziButton(
                          label: 'Создать плагин',
                          icon: AziIconKind.plus,
                          compact: true,
                          onPressed: _openCreateEditor,
                        ),
                        AziButton(
                          label: safeMode
                              ? 'Выключить безопасный режим'
                              : 'Безопасный режим',
                          icon: AziIconKind.shield,
                          variant: safeMode
                              ? AziButtonVariant.primary
                              : AziButtonVariant.secondary,
                          compact: true,
                          onPressed: () async {
                            if (safeMode) {
                              await widget.bridge.setSafeModeEnabled(false);
                              _setStatus('Безопасный режим отключён.');
                            } else {
                              await widget.bridge.disableAllPlugins();
                              _setStatus(
                                'Все плагины отключены (Безопасный режим).',
                              );
                            }
                          },
                        ),
                      ],
                    ),
                    if (safeMode) ...<Widget>[
                      const SizedBox(height: 12),
                      AziPanel(
                        color: colors.dangerSurface,
                        borderColor: colors.danger.withValues(alpha: 0.4),
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: <Widget>[
                            AziIcon(AziIconKind.shield, size: 18, color: colors.danger),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Активен Безопасный режим: сторонние правила и пресеты временно приостановлены.',
                                style: type.caption.copyWith(color: colors.danger),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (_statusMessage != null) ...<Widget>[
                      const SizedBox(height: 10),
                      AziPanel(
                        color: _statusIsError ? colors.dangerSurface : colors.panelElevated,
                        borderColor: _statusIsError
                            ? colors.danger.withValues(alpha: 0.4)
                            : colors.hairlineStrong,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                _statusMessage!,
                                style: type.caption.copyWith(
                                  color: _statusIsError ? colors.danger : colors.textPrimary,
                                ),
                              ),
                            ),
                            AziIconButton(
                              icon: AziIconKind.close,
                              iconSize: 16,
                              visualSize: 32,
                              semanticsLabel: 'Скрыть сообщение',
                              onPressed: () => setState(() => _statusMessage = null),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    AziSegmentedRail(
                      labels: _filterLabels,
                      selectedIndex: _selectedFilter,
                      onSelected: (i) => setState(() => _selectedFilter = i),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Поддерживаются только безопасные JSON-настройки без стороннего кода.',
                      style: type.caption,
                    ),
                  ],
                ),
              ),
            ),
            if (items.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 140),
                  child: Center(
                    child: AziPanel(
                      padding: const EdgeInsets.all(22),
                      borderRadius: 20,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          AziIcon(
                            AziIconKind.plugins,
                            size: 36,
                            color: colors.textMuted,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Плагинов пока нет',
                            style: type.titleMd,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Встроенные пресеты убраны. Создайте свой JSON-плагин или импортируйте готовый файл.',
                            textAlign: TextAlign.center,
                            style: type.caption,
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            alignment: WrapAlignment.center,
                            children: <Widget>[
                              AziButton(
                                label: 'Создать плагин',
                                icon: AziIconKind.plus,
                                compact: true,
                                onPressed: _openCreateEditor,
                              ),
                              AziButton(
                                label: 'Импорт JSON',
                                icon: AziIconKind.download,
                                variant: AziButtonVariant.secondary,
                                compact: true,
                                onPressed: _openImport,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 170),
                sliver: SliverList.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return _PluginCard(
                      item: item,
                      onToggle: (next) async {
                        final err = await widget.bridge.togglePlugin(item.id, next);
                        if (err != null) {
                          _setStatus(err, isError: true);
                        }
                      },
                      onEdit: () => _openEditEditor(item),
                      onDelete: () async {
                        final err = await widget.bridge.deletePlugin(item.id);
                        if (err != null) {
                          _setStatus(err, isError: true);
                        } else {
                          _setStatus('Плагин «${item.name}» удалён.');
                        }
                      },
                    );
                  },
                ),
              ),
          ],
        ),
        if (_showEditor)
          Positioned.fill(
            child: AziModalFrame(
              title: _editingPlugin == null ? 'Новый плагин' : 'Настройка плагина',
              subtitle: 'Проверка безопасности настроек',
              onClose: () => setState(() => _showEditor = false),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  AziSegmentedRail(
                    labels: const <String>['Фон', 'Звук', 'Тексты', 'Фильтр'],
                    selectedIndex: const <String>['shader', 'audio', 'lyrics', 'filter']
                        .indexOf(_editorCategory)
                        .clamp(0, 3),
                    onSelected: (idx) {
                      const keys = <String>['shader', 'audio', 'lyrics', 'filter'];
                      _applyCategoryTemplate(keys[idx]);
                    },
                  ),
                  const SizedBox(height: 12),
                  Text('ID плагина', style: type.caption),
                  const SizedBox(height: 6),
                  AziTextField(
                    controller: _idCtrl,
                    placeholder: 'studio_glow_custom',
                    monospace: true,
                  ),
                  const SizedBox(height: 10),
                  Text('Название', style: type.caption),
                  const SizedBox(height: 6),
                  AziTextField(
                    controller: _nameCtrl,
                    placeholder: 'Например, Тёплый винил',
                  ),
                  const SizedBox(height: 10),
                  Text('Описание', style: type.caption),
                  const SizedBox(height: 6),
                  AziTextField(
                    controller: _descCtrl,
                    placeholder: 'Короткое описание эффекта',
                  ),
                  const SizedBox(height: 10),
                  Text('Параметры (JSON)', style: type.caption),
                  const SizedBox(height: 6),
                  AziTextField(
                    controller: _configCtrl,
                    placeholder: '{"glowIntensity": 0.9}',
                    maxLines: 7,
                    minLines: 4,
                    monospace: true,
                  ),
                  if (_editorError != null) ...<Widget>[
                    const SizedBox(height: 10),
                    Text(
                      _editorError!,
                      style: type.caption.copyWith(color: colors.danger),
                    ),
                  ],
                  const SizedBox(height: 16),
                  AziButton(
                    label: _editorSaving ? 'Проверка…' : 'Сохранить плагин',
                    icon: AziIconKind.check,
                    expanded: true,
                    onPressed: _editorSaving ? null : _savePlugin,
                  ),
                ],
              ),
            ),
          ),
        if (_showImportExport)
          Positioned.fill(
            child: AziModalFrame(
              title: _isExportMode ? 'Экспорт плагинов' : 'Импорт плагинов',
              subtitle: _isExportMode
                  ? 'Скопируйте JSON-конфигурацию'
                  : 'Вставьте JSON объекта или массива плагинов',
              onClose: () => setState(() => _showImportExport = false),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  AziTextField(
                    controller: _ioCtrl,
                    placeholder: '[{"id":"...","category":"shader","configJson":"{}"}]',
                    maxLines: 10,
                    minLines: 6,
                    monospace: true,
                  ),
                  const SizedBox(height: 14),
                  if (_isExportMode)
                    AziButton(
                      label: 'Скопировать JSON',
                      icon: AziIconKind.copy,
                      expanded: true,
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: _ioCtrl.text));
                        if (!mounted) return;
                        setState(() => _showImportExport = false);
                        _setStatus('JSON плагинов скопирован в буфер обмена.');
                      },
                    )
                  else
                    AziButton(
                      label: 'Импортировать',
                      icon: AziIconKind.download,
                      expanded: true,
                      onPressed: _submitImport,
                    ),
                ],
              ),
            ),
          ),
      ],
    );

    if (!widget.asPushedPage) {
      return content;
    }

    return ColoredBox(
      color: colors.background,
      child: SafeArea(child: content),
    );
  }
}

class _PluginCard extends StatelessWidget {
  const _PluginCard({
    required this.item,
    required this.onToggle,
    required this.onEdit,
    this.onDelete,
  });

  final PluginItem item;
  final ValueChanged<bool> onToggle;
  final VoidCallback onEdit;
  final VoidCallback? onDelete;

  AziIconKind get _icon {
    switch (item.category) {
      case 'shader':
        return AziIconKind.spark;
      case 'audio':
        return AziIconKind.sliders;
      case 'lyrics':
        return AziIconKind.lyrics;
      case 'filter':
        return AziIconKind.search;
      default:
        return AziIconKind.plugins;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);

    return AziPanel(
      padding: const EdgeInsets.all(14),
      borderColor: item.enabled ? colors.accent.withValues(alpha: 0.35) : colors.hairline,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: item.enabled
                      ? colors.accent.withValues(alpha: 0.14)
                      : colors.panelElevated,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: item.enabled
                        ? colors.accent.withValues(alpha: 0.32)
                        : colors.hairline,
                  ),
                ),
                alignment: Alignment.center,
                child: AziIcon(
                  _icon,
                  size: 19,
                  color: item.enabled ? colors.accent : colors.textSecondary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type.titleSm,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${item.categoryLabel} · v${item.version}${item.builtIn ? ' · Встроенный' : ''}',
                      style: type.caption,
                    ),
                  ],
                ),
              ),
              AziToggle(
                value: item.enabled,
                semanticsLabel: 'Включить ${item.name}',
                onChanged: onToggle,
              ),
            ],
          ),
          if (item.description.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              item.description,
              style: type.body.copyWith(color: colors.textSecondary, fontSize: 13),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              AziButton(
                label: 'Настроить',
                icon: AziIconKind.settings,
                variant: AziButtonVariant.ghost,
                compact: true,
                onPressed: onEdit,
              ),
              if (onDelete != null) ...<Widget>[
                const SizedBox(width: 8),
                AziButton(
                  label: 'Удалить',
                  icon: AziIconKind.trash,
                  variant: AziButtonVariant.danger,
                  compact: true,
                  onPressed: onDelete,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
