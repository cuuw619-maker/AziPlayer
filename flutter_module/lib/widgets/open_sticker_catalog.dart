import 'package:flutter/widgets.dart';

import '../theme/azi_studio_theme.dart';
import 'azi_studio_icons.dart';
import 'azi_studio_ui.dart';

/// Open-source animated sticker/emoji catalog powered by Google Noto Animated Emoji
/// (CC BY 4.0 via fonts.gstatic.com) — zero API keys and zero proprietary Discord assets.
class OpenStickerItem {
  const OpenStickerItem({
    required this.id,
    required this.label,
    required this.category,
    required this.url,
    required this.fallbackEmoji,
  });

  final String id;
  final String label;
  final String category;
  final String url;
  final String fallbackEmoji;
}

class ParsedStickerMessage {
  const ParsedStickerMessage({
    required this.url,
    required this.label,
    required this.fallbackEmoji,
  });

  final String url;
  final String label;
  final String fallbackEmoji;
}

const String _kStickerPrefix = '[[azi-sticker:';
const String _kStickerSuffix = ']]';

String encodeStickerMessage(OpenStickerItem item) {
  return '$_kStickerPrefix${item.url}|${item.label}|${item.fallbackEmoji}$_kStickerSuffix';
}

ParsedStickerMessage? parseStickerMessage(String raw) {
  final t = raw.trim();
  if (!t.startsWith(_kStickerPrefix) || !t.endsWith(_kStickerSuffix)) {
    return null;
  }
  final inner =
      t.substring(_kStickerPrefix.length, t.length - _kStickerSuffix.length);
  final parts = inner.split('|');
  if (parts.isEmpty) return null;
  final url = parts[0].trim();
  if (!url.startsWith('https://')) return null;
  final label = parts.length > 1 ? parts[1].trim() : 'Стикер';
  final fallback = parts.length > 2 ? parts[2].trim() : '✨';
  return ParsedStickerMessage(
    url: url,
    label: label.isEmpty ? 'Стикер' : label,
    fallbackEmoji: fallback.isEmpty ? '✨' : fallback,
  );
}

const List<String> kOpenStickerCategories = <String>[
  'Хиты',
  'Эмоции',
  'Реакции',
  'Музыка',
];

const List<OpenStickerItem> kOpenStickerCatalog = <OpenStickerItem>[
  // Хиты
  OpenStickerItem(
    id: 'noto_fire',
    label: 'Огонь',
    category: 'Хиты',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f525/512.gif',
    fallbackEmoji: '🔥',
  ),
  OpenStickerItem(
    id: 'noto_heart_fire',
    label: 'Сердце в огне',
    category: 'Хиты',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/2764_fe0f_200d_1f525/512.gif',
    fallbackEmoji: '❤️‍🔥',
  ),
  OpenStickerItem(
    id: 'noto_sparkles',
    label: 'Сияние',
    category: 'Хиты',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/2728/512.gif',
    fallbackEmoji: '✨',
  ),
  OpenStickerItem(
    id: 'noto_100',
    label: 'Сотка',
    category: 'Хиты',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f4af/512.gif',
    fallbackEmoji: '💯',
  ),
  OpenStickerItem(
    id: 'noto_party',
    label: 'Праздник',
    category: 'Хиты',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f973/512.gif',
    fallbackEmoji: '🥳',
  ),
  OpenStickerItem(
    id: 'noto_star_struck',
    label: 'Восторг',
    category: 'Хиты',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f929/512.gif',
    fallbackEmoji: '🤩',
  ),
  OpenStickerItem(
    id: 'noto_sunglasses',
    label: 'Круто',
    category: 'Хиты',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f60e/512.gif',
    fallbackEmoji: '😎',
  ),
  OpenStickerItem(
    id: 'noto_mind_blown',
    label: 'Вау',
    category: 'Хиты',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f92f/512.gif',
    fallbackEmoji: '🤯',
  ),

  // Эмоции
  OpenStickerItem(
    id: 'noto_joy',
    label: 'Смех',
    category: 'Эмоции',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f602/512.gif',
    fallbackEmoji: '😂',
  ),
  OpenStickerItem(
    id: 'noto_rofl',
    label: 'Ха-ха',
    category: 'Эмоции',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f923/512.gif',
    fallbackEmoji: '🤣',
  ),
  OpenStickerItem(
    id: 'noto_heart_eyes',
    label: 'Влюблён',
    category: 'Эмоции',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f60d/512.gif',
    fallbackEmoji: '😍',
  ),
  OpenStickerItem(
    id: 'noto_cry',
    label: 'Слёзы',
    category: 'Эмоции',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f62d/512.gif',
    fallbackEmoji: '😭',
  ),
  OpenStickerItem(
    id: 'noto_melt',
    label: 'Таю',
    category: 'Эмоции',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/1fae0/512.gif',
    fallbackEmoji: '🫠',
  ),
  OpenStickerItem(
    id: 'noto_pleading',
    label: 'Пожалуйста',
    category: 'Эмоции',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f97a/512.gif',
    fallbackEmoji: '🥺',
  ),
  OpenStickerItem(
    id: 'noto_wink',
    label: 'Подмиг',
    category: 'Эмоции',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f609/512.gif',
    fallbackEmoji: '😉',
  ),
  OpenStickerItem(
    id: 'noto_thinking',
    label: 'Хмм',
    category: 'Эмоции',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f914/512.gif',
    fallbackEmoji: '🤔',
  ),

  // Реакции
  OpenStickerItem(
    id: 'noto_thumbs_up',
    label: 'Класс',
    category: 'Реакции',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f44d/512.gif',
    fallbackEmoji: '👍',
  ),
  OpenStickerItem(
    id: 'noto_clap',
    label: 'Браво',
    category: 'Реакции',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f44f/512.gif',
    fallbackEmoji: '👏',
  ),
  OpenStickerItem(
    id: 'noto_heart',
    label: 'Любовь',
    category: 'Реакции',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/2764_fe0f/512.gif',
    fallbackEmoji: '❤️',
  ),
  OpenStickerItem(
    id: 'noto_eyes',
    label: 'Смотрю',
    category: 'Реакции',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f440/512.gif',
    fallbackEmoji: '👀',
  ),
  OpenStickerItem(
    id: 'noto_wave',
    label: 'Привет',
    category: 'Реакции',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f44b/512.gif',
    fallbackEmoji: '👋',
  ),
  OpenStickerItem(
    id: 'noto_ok',
    label: 'Ок',
    category: 'Реакции',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f44c/512.gif',
    fallbackEmoji: '👌',
  ),
  OpenStickerItem(
    id: 'noto_salute',
    label: 'Принято',
    category: 'Реакции',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/1fae1/512.gif',
    fallbackEmoji: '🫡',
  ),
  OpenStickerItem(
    id: 'noto_handshake',
    label: 'Договорились',
    category: 'Реакции',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f91d/512.gif',
    fallbackEmoji: '🤝',
  ),

  // Музыка
  OpenStickerItem(
    id: 'noto_notes',
    label: 'Ноты',
    category: 'Музыка',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f3b6/512.gif',
    fallbackEmoji: '🎶',
  ),
  OpenStickerItem(
    id: 'noto_headphones',
    label: 'Вайб',
    category: 'Музыка',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f3a7/512.gif',
    fallbackEmoji: '🎧',
  ),
  OpenStickerItem(
    id: 'noto_mic',
    label: 'Треки',
    category: 'Музыка',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f3a4/512.gif',
    fallbackEmoji: '🎤',
  ),
  OpenStickerItem(
    id: 'noto_guitar',
    label: 'Рок',
    category: 'Музыка',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f3b8/512.gif',
    fallbackEmoji: '🎸',
  ),
  OpenStickerItem(
    id: 'noto_dancer',
    label: 'Танец',
    category: 'Музыка',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f57a/512.gif',
    fallbackEmoji: '🕺',
  ),
  OpenStickerItem(
    id: 'noto_speaker',
    label: 'Громче',
    category: 'Музыка',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f50a/512.gif',
    fallbackEmoji: '🔊',
  ),
  OpenStickerItem(
    id: 'noto_cd',
    label: 'Альбом',
    category: 'Музыка',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f4bf/512.gif',
    fallbackEmoji: '💿',
  ),
  OpenStickerItem(
    id: 'noto_rocket',
    label: 'Хит',
    category: 'Музыка',
    url: 'https://fonts.gstatic.com/s/e/notoemoji/latest/1f680/512.gif',
    fallbackEmoji: '🚀',
  ),
];

/// Renders an animated open sticker cleanly with graceful emoji fallback.
class OpenStickerGraphic extends StatelessWidget {
  const OpenStickerGraphic({
    super.key,
    required this.url,
    required this.fallbackEmoji,
    this.size = 64,
  });

  final String url;
  final String fallbackEmoji;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => Center(
          child: Text(
            fallbackEmoji,
            style: TextStyle(fontSize: size * 0.62),
          ),
        ),
        loadingBuilder: (_, child, progress) {
          if (progress == null) return child;
          return Center(
            child: Text(
              fallbackEmoji,
              style: TextStyle(fontSize: size * 0.56),
            ),
          );
        },
      ),
    );
  }
}

/// Polished in-tree sticker picker sheet with open animated packs.
class OpenStickerPickerSheet extends StatefulWidget {
  const OpenStickerPickerSheet({
    super.key,
    required this.onClose,
    required this.onPickSticker,
  });

  final VoidCallback onClose;
  final ValueChanged<OpenStickerItem> onPickSticker;

  @override
  State<OpenStickerPickerSheet> createState() => _OpenStickerPickerSheetState();
}

class _OpenStickerPickerSheetState extends State<OpenStickerPickerSheet> {
  int _catIdx = 0;

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);
    final activeCategory = kOpenStickerCategories[_catIdx];
    final items = kOpenStickerCatalog
        .where((e) => e.category == activeCategory)
        .toList(growable: false);

    return AziSheetFrame(
      title: 'Стикеры',
      subtitle: 'Анимированный открытый каталог',
      onClose: widget.onClose,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AziSegmentedRail(
            labels: kOpenStickerCategories,
            selectedIndex: _catIdx,
            onSelected: (i) => setState(() => _catIdx = i),
          ),
          const SizedBox(height: 14),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 270),
            child: GridView.builder(
              shrinkWrap: true,
              physics: const BouncingScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 0.9,
              ),
              itemCount: items.length,
              itemBuilder: (context, idx) {
                final item = items[idx];
                return AziSpringPress(
                  onTap: () => widget.onPickSticker(item),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: colors.panelElevated,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: colors.hairline),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Expanded(
                          child: OpenStickerGraphic(
                            url: item.url,
                            fallbackEmoji: item.fallbackEmoji,
                            size: 46,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: type.caption.copyWith(fontSize: 10),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              AziIcon(AziIconKind.info, size: 14, color: colors.textMuted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Наборы Noto Animated Emoji (CC BY 4.0) отправляются в E2EE-чате.',
                  style: type.caption.copyWith(color: colors.textMuted),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
