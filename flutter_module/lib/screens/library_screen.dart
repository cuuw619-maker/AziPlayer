import 'package:material_ui/material_ui.dart';
import '../bridge/azi_bridge.dart';
import '../theme/azi_theme.dart';
import '../widgets/azi_logo.dart';
import '../widgets/now_playing_sheet.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({
    super.key,
    required this.bridge,
  });

  final AziBridgeController bridge;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  int _tabIndex = 0;
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: widget.bridge.state.searchQuery,
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openNowPlaying() {
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 300),
        reverseTransitionDuration: const Duration(milliseconds: 240),
        pageBuilder: (context, animation, secondaryAnimation) =>
            NowPlayingSheet(bridge: widget.bridge),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 1),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.bridge.state;
    final scheme = Theme.of(context).colorScheme;
    final currentTrack = state.currentTrack;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              children: [
                Expanded(
                  child: IndexedStack(
                    index: _tabIndex,
                    children: [
                      _SongsTab(
                        bridge: widget.bridge,
                        state: state,
                        searchController: _searchController,
                      ),
                      _SettingsTab(
                        bridge: widget.bridge,
                        state: state,
                      ),
                    ],
                  ),
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  child: currentTrack == null
                      ? const SizedBox.shrink()
                      : _MiniPlayerBar(
                          bridge: widget.bridge,
                          track: currentTrack,
                          playback: state.playback,
                          onTap: _openNowPlaying,
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: RepaintBoundary(
        child: NavigationBar(
          selectedIndex: _tabIndex,
          onDestinationSelected: (idx) {
            if (_tabIndex == idx) return;
            setState(() => _tabIndex = idx);
          },
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.music_note_outlined),
              selectedIcon: Icon(
                Icons.music_note_rounded,
                color: scheme.primary,
              ),
              label: 'Песни',
            ),
            NavigationDestination(
              icon: const Icon(Icons.tune_outlined),
              selectedIcon: Icon(
                Icons.tune_rounded,
                color: scheme.primary,
              ),
              label: 'Настройки',
            ),
          ],
        ),
      ),
    );
  }
}

class _SongsTab extends StatelessWidget {
  const _SongsTab({
    required this.bridge,
    required this.state,
    required this.searchController,
  });

  final AziBridgeController bridge;
  final AziPlayerState state;
  final TextEditingController searchController;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              AziLogoMark(size: 28, primaryColor: scheme.onSurface),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Песни',
                  style: textTheme.titleLarge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (state.hasAudioPermission)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${state.tracks.length}',
                    style: textTheme.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        ),

        // Persistent Search Field inside Songs tab
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
          child: TextField(
            controller: searchController,
            onChanged: (value) {
              bridge.setSearchQuery(value);
            },
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Поиск треков, исполнителей, альбомов',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: ValueListenableBuilder<TextEditingValue>(
                valueListenable: searchController,
                builder: (context, value, _) {
                  if (value.text.isEmpty) return const SizedBox.shrink();
                  return AziSpringTap(
                    onTap: () {
                      searchController.clear();
                      bridge.setSearchQuery('');
                    },
                    child: IconButton(
                      onPressed: () {
                        searchController.clear();
                        bridge.setSearchQuery('');
                      },
                      tooltip: 'Очистить',
                      icon: const Icon(Icons.clear_rounded),
                    ),
                  );
                },
              ),
              filled: true,
              fillColor: scheme.surfaceContainer,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
            ),
          ),
        ),

        // Filter & Sort interactive pills
        if (state.hasAudioPermission)
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _MorphPillChip(
                  label: 'Избранное',
                  icon: state.favoritesOnly
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  selected: state.favoritesOnly,
                  onTap: bridge.toggleFavoritesFilter,
                ),
                const SizedBox(width: 8),
                _MorphPillChip(
                  label: 'Название',
                  selected: state.sortOrder == 'title',
                  onTap: () => bridge.setSortOrder('title'),
                ),
                const SizedBox(width: 8),
                _MorphPillChip(
                  label: 'Исполнитель',
                  selected: state.sortOrder == 'artist',
                  onTap: () => bridge.setSortOrder('artist'),
                ),
                const SizedBox(width: 8),
                _MorphPillChip(
                  label: 'Время',
                  selected: state.sortOrder == 'duration',
                  onTap: () => bridge.setSortOrder('duration'),
                ),
                const SizedBox(width: 8),
                _MorphPillChip(
                  label: 'Недавние',
                  selected: state.sortOrder == 'recent',
                  onTap: () => bridge.setSortOrder('recent'),
                ),
              ],
            ),
          ),

        const SizedBox(height: 6),

        Expanded(
          child: _buildBody(context, state),
        ),
      ],
    );
  }

  Widget _buildBody(BuildContext context, AziPlayerState state) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    if (!state.hasAudioPermission) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.library_music_rounded,
                size: 52,
                color: scheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                'Доступ к аудиофайлам',
                style: textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: bridge.requestAudioPermission,
                child: const Text('Разрешить доступ'),
              ),
            ],
          ),
        ),
      );
    }

    if (state.isLoadingTracks && state.tracks.isEmpty) {
      return Center(
        child: CircularProgressIndicator(color: scheme.primary),
      );
    }

    if (state.tracks.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                state.favoritesOnly
                    ? Icons.favorite_border_rounded
                    : (state.searchQuery.isNotEmpty
                        ? Icons.search_off_rounded
                        : Icons.music_off_rounded),
                size: 46,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(height: 14),
              Text(
                state.searchQuery.isNotEmpty
                    ? 'Ничего не найдено по запросу'
                    : (state.favoritesOnly
                        ? 'Нет избранных треков'
                        : 'Локальные треки не найдены'),
                style: textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              if (!state.favoritesOnly && state.searchQuery.isEmpty) ...[
                const SizedBox(height: 14),
                OutlinedButton(
                  onPressed: bridge.refreshTracks,
                  child: const Text('Обновить'),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: scheme.primary,
      onRefresh: bridge.refreshTracks,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        scrollCacheExtent: const ScrollCacheExtent.pixels(960),
        padding: const EdgeInsets.fromLTRB(12, 2, 12, 14),
        itemExtent: 76,
        itemCount: state.tracks.length,
        itemBuilder: (context, index) {
          final track = state.tracks[index];
          final isCurrent =
              state.playback.currentTrackKey == track.trackKey;
          final isFav = state.favoriteTrackKeys.contains(track.trackKey);

          return RepaintBoundary(
            child: _TrackTile(
              key: ValueKey<String>(track.trackKey),
              bridge: bridge,
              track: track,
              isCurrent: isCurrent,
              isPlaying: isCurrent && state.playback.isPlaying,
              isFavorite: isFav,
              onPlay: () => bridge.playTrack(track.trackKey),
              onToggleFavorite: () =>
                  bridge.toggleFavorite(track.trackKey),
            ),
          );
        },
      ),
    );
  }
}

class _MorphPillChip extends StatefulWidget {
  const _MorphPillChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  State<_MorphPillChip> createState() => _MorphPillChipState();
}

class _MorphPillChipState extends State<_MorphPillChip> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _pressed ? 1.07 : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutBack,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: EdgeInsets.symmetric(
            horizontal: widget.selected ? 16 : 13,
            vertical: 8,
          ),
          decoration: BoxDecoration(
            color: widget.selected
                ? scheme.primaryContainer
                : scheme.surfaceContainer,
            borderRadius: BorderRadius.circular(widget.selected ? 14 : 20),
            border: Border.all(
              color: widget.selected ? scheme.primary : scheme.outlineVariant,
              width: widget.selected ? 1.2 : 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[
                Icon(
                  widget.icon,
                  size: 16,
                  color: widget.selected
                      ? scheme.primary
                      : scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                widget.label,
                style: textTheme.labelMedium?.copyWith(
                  color: widget.selected
                      ? scheme.onPrimaryContainer
                      : scheme.onSurfaceVariant,
                  fontWeight:
                      widget.selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsTab extends StatelessWidget {
  const _SettingsTab({
    required this.bridge,
    required this.state,
  });

  final AziBridgeController bridge;
  final AziPlayerState state;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final selectedPalette = AziAccentPalette.fromId(state.accentPalette);

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Row(
            children: [
              AziLogoMark(size: 28, primaryColor: scheme.onSurface),
              const SizedBox(width: 10),
              Text('Настройки', style: textTheme.titleLarge),
            ],
          ),
        ),

        // Theme section
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Тема оформления', style: textTheme.titleMedium),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _ThemeChoiceCard(
                        icon: Icons.dark_mode_rounded,
                        label: 'Тёмная',
                        selected: state.darkTheme,
                        onTap: () {
                          if (!state.darkTheme) bridge.toggleTheme();
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ThemeChoiceCard(
                        icon: Icons.light_mode_rounded,
                        label: 'Светлая',
                        selected: !state.darkTheme,
                        onTap: () {
                          if (state.darkTheme) bridge.toggleTheme();
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Text('Акцентный цвет', style: textTheme.titleMedium),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: AziAccentPalette.values.map((palette) {
                    final swatchColor = state.darkTheme
                        ? palette.darkPrimary
                        : palette.lightPrimary;
                    final isSelected = selectedPalette == palette;
                    return _AccentSwatchTile(
                      label: palette.label,
                      swatchColor: swatchColor,
                      selected: isSelected,
                      onTap: () => bridge.setAccentPalette(palette.id),
                    );
                  }).toList(growable: false),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 12),

        // Library & Rust Core card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Медиатека', style: textTheme.titleMedium),
                const SizedBox(height: 8),
                Text(
                  state.hasAudioPermission
                      ? 'Треков в библиотеке: ${state.tracks.length}'
                      : 'Разрешение на чтение аудио не выдано',
                  style: textTheme.bodyMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  state.rustLoaded
                      ? 'Ядро обработки: Rust Native Core активно'
                      : 'Ядро обработки: резервный режим Kotlin',
                  style: textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                AziSpringTap(
                  pressedScale: 1.03,
                  onTap: state.hasAudioPermission
                      ? bridge.refreshTracks
                      : bridge.requestAudioPermission,
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: state.hasAudioPermission
                          ? bridge.refreshTracks
                          : bridge.requestAudioPermission,
                      icon: Icon(
                        state.hasAudioPermission
                            ? Icons.refresh_rounded
                            : Icons.folder_open_rounded,
                      ),
                      label: Text(
                        state.hasAudioPermission
                            ? 'Обновить треки'
                            : 'Разрешить доступ к аудио',
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 12),

        // Account card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.account_circle_rounded,
                      color: state.isGuest
                          ? scheme.onSurfaceVariant
                          : scheme.primary,
                      size: 28,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            state.isGuest
                                ? 'Гостевой режим'
                                : (state.userEmail ?? 'Google Аккаунт'),
                            style: textTheme.titleMedium,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            state.isGuest
                                ? 'Настройки сохраняются локально'
                                : 'Синхронизация с облаком активна',
                            style: textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (state.isGuest && !state.googleSignInAvailable) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Google Sign-In недоступен: в сборку не добавлен google-services.json.',
                    style: textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 14),
                if (state.isGuest && state.googleSignInAvailable) ...[
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed:
                          bridge.isSigningIn ? null : bridge.signInWithGoogle,
                      icon: const Icon(Icons.login_rounded),
                      label: const Text('Войти через Google'),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: bridge.signOut,
                    icon: const Icon(Icons.logout_rounded),
                    label: Text(state.isGuest ? 'Сменить вход' : 'Выйти'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ThemeChoiceCard extends StatefulWidget {
  const _ThemeChoiceCard({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_ThemeChoiceCard> createState() => _ThemeChoiceCardState();
}

class _ThemeChoiceCardState extends State<_ThemeChoiceCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _pressed ? 1.04 : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutBack,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color: widget.selected
                ? scheme.primaryContainer
                : scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(widget.selected ? 16 : 22),
            border: Border.all(
              color: widget.selected ? scheme.primary : Colors.transparent,
              width: 1.4,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                widget.icon,
                size: 20,
                color: widget.selected
                    ? scheme.primary
                    : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Text(
                widget.label,
                style: textTheme.labelLarge?.copyWith(
                  color: widget.selected
                      ? scheme.onPrimaryContainer
                      : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccentSwatchTile extends StatefulWidget {
  const _AccentSwatchTile({
    required this.label,
    required this.swatchColor,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color swatchColor;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_AccentSwatchTile> createState() => _AccentSwatchTileState();
}

class _AccentSwatchTileState extends State<_AccentSwatchTile> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _pressed ? 1.07 : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutBack,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: EdgeInsets.symmetric(
            horizontal: widget.selected ? 14 : 12,
            vertical: 10,
          ),
          decoration: BoxDecoration(
            color: widget.selected
                ? scheme.primaryContainer
                : scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(widget.selected ? 14 : 20),
            border: Border.all(
              color: widget.selected ? scheme.primary : scheme.outlineVariant,
              width: widget.selected ? 1.4 : 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: widget.selected ? 20 : 18,
                height: widget.selected ? 20 : 18,
                decoration: BoxDecoration(
                  color: widget.swatchColor,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: scheme.outline,
                    width: 1,
                  ),
                ),
                alignment: Alignment.center,
                child: widget.selected
                    ? Icon(
                        Icons.check_rounded,
                        size: 13,
                        color: scheme.onPrimary,
                      )
                    : null,
              ),
              const SizedBox(width: 8),
              Text(
                widget.label,
                style: textTheme.labelMedium?.copyWith(
                  color: widget.selected
                      ? scheme.onPrimaryContainer
                      : scheme.onSurface,
                  fontWeight:
                      widget.selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrackTile extends StatelessWidget {
  const _TrackTile({
    super.key,
    required this.bridge,
    required this.track,
    required this.isCurrent,
    required this.isPlaying,
    required this.isFavorite,
    required this.onPlay,
    required this.onToggleFavorite,
  });

  final AziBridgeController bridge;
  final AudioTrackItem track;
  final bool isCurrent;
  final bool isPlaying;
  final bool isFavorite;
  final VoidCallback onPlay;
  final VoidCallback onToggleFavorite;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Material(
        color: isCurrent ? scheme.surfaceContainerHigh : Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPlay,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                ArtworkBox(
                  bridge: bridge,
                  trackKey: track.trackKey,
                  albumArtUri: track.albumArtUri,
                  size: 52,
                  borderRadius: 14,
                  isActive: isCurrent && isPlaying,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodyLarge?.copyWith(
                          color: isCurrent ? scheme.primary : scheme.onSurface,
                          fontWeight:
                              isCurrent ? FontWeight.w600 : FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${track.artist} · ${track.durationLabel}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                AziSpringTap(
                  onTap: onToggleFavorite,
                  child: IconButton(
                    onPressed: onToggleFavorite,
                    tooltip: isFavorite ? 'Убрать из избранного' : 'В избранное',
                    icon: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      transitionBuilder: (child, anim) =>
                          ScaleTransition(scale: anim, child: child),
                      child: Icon(
                        isFavorite
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        key: ValueKey<bool>(isFavorite),
                        size: 20,
                        color: isFavorite
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                    ),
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

class _MiniPlayerBar extends StatelessWidget {
  const _MiniPlayerBar({
    required this.bridge,
    required this.track,
    required this.playback,
    required this.onTap,
  });

  final AziBridgeController bridge;
  final AudioTrackItem track;
  final PlaybackState playback;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final total =
        (playback.durationMs > 0 ? playback.durationMs : track.durationMs)
            .clamp(1, 1 << 30);
    final progress = (playback.positionMs / total).clamp(0.0, 1.0);

    return RepaintBoundary(
      child: GestureDetector(
        onHorizontalDragEnd: (details) {
          final vx = details.primaryVelocity ?? 0.0;
          if (vx < -280) {
            bridge.skipNext();
          } else if (vx > 280) {
            bridge.skipPrevious(forceTrack: true);
          }
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
          child: Material(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(22),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
                    child: Row(
                      children: [
                        ArtworkBox(
                          bridge: bridge,
                          trackKey: track.trackKey,
                          albumArtUri: track.albumArtUri,
                          size: 46,
                          borderRadius: 14,
                          isActive: playback.isPlaying,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 220),
                            switchInCurve: Curves.easeOutCubic,
                            child: Column(
                              key: ValueKey<String>(track.trackKey),
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  track.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.bodyLarge?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  track.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                        AziMorphPlayButton(
                          isPlaying: playback.isPlaying,
                          onTap: bridge.togglePlayPause,
                          compact: true,
                        ),
                        AziSpringTap(
                          onTap: bridge.skipNext,
                          child: IconButton(
                            onPressed: bridge.skipNext,
                            tooltip: 'Следующий трек',
                            icon: const Icon(Icons.skip_next_rounded, size: 26),
                          ),
                        ),
                      ],
                    ),
                  ),
                  LinearProgressIndicator(
                    value: progress,
                    minHeight: 2.5,
                    backgroundColor: Colors.transparent,
                    valueColor: AlwaysStoppedAnimation<Color>(scheme.primary),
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
