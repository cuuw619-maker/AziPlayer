import 'package:material_ui/material_ui.dart';
import '../bridge/azi_bridge.dart';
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
  bool _searchOpen = false;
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

  void _toggleSearch() {
    setState(() {
      _searchOpen = !_searchOpen;
      if (!_searchOpen) {
        _searchController.clear();
        widget.bridge.setSearchQuery('');
      }
    });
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
    final textTheme = Theme.of(context).textTheme;
    final currentTrack = state.currentTrack;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              children: [
                // Minimalist top bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
                  child: Row(
                    children: [
                      const AziLogoMark(size: 32),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Azi Player',
                          style: textTheme.titleLarge,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        onPressed: _toggleSearch,
                        tooltip: 'Поиск',
                        icon: Icon(
                          _searchOpen
                              ? Icons.close_rounded
                              : Icons.search_rounded,
                          color: _searchOpen
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                      IconButton(
                        onPressed: widget.bridge.toggleFavoritesFilter,
                        tooltip: 'Избранное',
                        icon: Icon(
                          state.favoritesOnly
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          color: state.favoritesOnly
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                      IconButton(
                        onPressed: widget.bridge.toggleTheme,
                        tooltip: state.darkTheme
                            ? 'Светлая тема'
                            : 'Тёмная тема',
                        icon: Icon(
                          state.darkTheme
                              ? Icons.light_mode_rounded
                              : Icons.dark_mode_rounded,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      PopupMenuButton<String>(
                        tooltip: 'Аккаунт',
                        icon: Icon(
                          Icons.account_circle_rounded,
                          color: state.isGuest
                              ? scheme.onSurfaceVariant
                              : scheme.primary,
                        ),
                        onSelected: (value) {
                          if (value == 'google') {
                            widget.bridge.signInWithGoogle();
                          } else if (value == 'signout') {
                            widget.bridge.signOut();
                          }
                        },
                        itemBuilder: (context) => [
                          if (state.isGuest && state.googleSignInAvailable)
                            const PopupMenuItem<String>(
                              value: 'google',
                              child: Text('Войти через Google'),
                            ),
                          PopupMenuItem<String>(
                            value: 'signout',
                            child: Text(
                              state.isGuest ? 'Сменить вход' : 'Выйти',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Smooth expandable search field
                AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  child: _searchOpen
                      ? Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                          child: TextField(
                            controller: _searchController,
                            autofocus: true,
                            onChanged: widget.bridge.setSearchQuery,
                            textInputAction: TextInputAction.search,
                            decoration: InputDecoration(
                              hintText: 'Поиск треков и исполнителей',
                              prefixIcon: const Icon(Icons.search_rounded),
                              suffixIcon: _searchController.text.isEmpty
                                  ? null
                                  : IconButton(
                                      onPressed: () {
                                        _searchController.clear();
                                        widget.bridge.setSearchQuery('');
                                      },
                                      icon: const Icon(Icons.clear_rounded),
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
                        )
                      : const SizedBox.shrink(),
                ),

                // Body content
                Expanded(
                  child: _buildBody(context, state),
                ),

                // Floating Mini-Player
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
                onPressed: widget.bridge.requestAudioPermission,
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
                    : Icons.music_off_rounded,
                size: 46,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(height: 14),
              Text(
                state.favoritesOnly
                    ? 'Нет избранных треков'
                    : 'Локальные треки не найдены',
                style: textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              if (!state.favoritesOnly && state.searchQuery.isEmpty) ...[
                const SizedBox(height: 14),
                OutlinedButton(
                  onPressed: widget.bridge.refreshTracks,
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
      onRefresh: widget.bridge.refreshTracks,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 14),
        itemExtent: 76,
        itemCount: state.tracks.length,
        itemBuilder: (context, index) {
          final track = state.tracks[index];
          final isCurrent =
              state.playback.currentTrackKey == track.trackKey;
          final isFav = state.favoriteTrackKeys.contains(track.trackKey);

          return RepaintBoundary(
            child: _TrackTile(
              bridge: widget.bridge,
              track: track,
              isCurrent: isCurrent,
              isPlaying: isCurrent && state.playback.isPlaying,
              isFavorite: isFav,
              onPlay: () => widget.bridge.playTrack(track.trackKey),
              onToggleFavorite: () =>
                  widget.bridge.toggleFavorite(track.trackKey),
            ),
          );
        },
      ),
    );
  }
}

class _TrackTile extends StatelessWidget {
  const _TrackTile({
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
                IconButton(
                  onPressed: onToggleFavorite,
                  tooltip: isFavorite ? 'Убрать из избранного' : 'В избранное',
                  icon: Icon(
                    isFavorite
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    size: 20,
                    color: isFavorite
                        ? scheme.primary
                        : scheme.onSurfaceVariant,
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
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
        child: Material(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(24),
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
                        albumArtUri: track.albumArtUri,
                        size: 46,
                        borderRadius: 14,
                        isActive: playback.isPlaying,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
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
                      IconButton(
                        onPressed: bridge.togglePlayPause,
                        tooltip:
                            playback.isPlaying ? 'Пауза' : 'Воспроизвести',
                        icon: Icon(
                          playback.isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          size: 28,
                          color: scheme.primary,
                        ),
                      ),
                      IconButton(
                        onPressed: bridge.skipNext,
                        tooltip: 'Следующий трек',
                        icon: const Icon(Icons.skip_next_rounded, size: 26),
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
    );
  }
}
