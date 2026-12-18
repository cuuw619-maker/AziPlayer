import 'package:material_ui/material_ui.dart';
import '../bridge/azi_bridge.dart';
import '../screens/call_screen.dart';
import '../screens/chat_tab.dart';
import '../screens/profile_tab.dart';
import '../widgets/azi_logo.dart';
import '../widgets/azi_svg_icons.dart';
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
  final GlobalKey _miniPlayerKey = GlobalKey();
  final GlobalKey _miniArtworkKey = GlobalKey();
  int _lastCelebratedNonce = 0;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: widget.bridge.state.searchQuery,
    );
    _lastCelebratedNonce = widget.bridge.state.unlockedBadgeNonce;
    widget.bridge.addListener(_checkBadgeCelebration);
  }

  @override
  void dispose() {
    widget.bridge.removeListener(_checkBadgeCelebration);
    _searchController.dispose();
    super.dispose();
  }

  void _checkBadgeCelebration() {
    final st = widget.bridge.state;
    if (st.lastUnlockedBadgeId != null &&
        st.unlockedBadgeNonce != _lastCelebratedNonce) {
      _lastCelebratedNonce = st.unlockedBadgeNonce;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _showUnlockedBadgeDialog(st.lastUnlockedBadgeId!);
      });
    }
  }

  void _showUnlockedBadgeDialog(String badgeId) {
    final badge = widget.bridge.state.badgeCatalog.firstWhere(
      (b) => b.badgeId == badgeId,
      orElse: () => BadgeDetail(
        badgeId: badgeId,
        title: 'Новый значок',
        description: 'Достижение открыто и закреплено в вашем профиле.',
        iconKey: badgeId == 'listener_100' ? 'headphones_100' : 'award',
      ),
    );
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Закрыть',
      transitionDuration: const Duration(milliseconds: 340),
      transitionBuilder: (ctx, anim, _, child) {
        final scale = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutBack,
        );
        return FadeTransition(
          opacity: anim,
          child: ScaleTransition(scale: scale, child: child),
        );
      },
      pageBuilder: (ctx, _, __) {
        final scheme = Theme.of(ctx).colorScheme;
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          title: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: AziBadgeGlyph(
                  iconKey: badge.iconKey,
                  size: 24,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(badge.title)),
            ],
          ),
          content: Text(badge.description),
          actions: [
            FilledButton(
              onPressed: () {
                widget.bridge.ackUnlockedBadge();
                Navigator.of(ctx).pop();
              },
              child: const Text('Отлично'),
            ),
          ],
        );
      },
    );
  }

  void _openNowPlaying() {
    openFullscreenHeroPlayer(
      context: context,
      bridge: widget.bridge,
      miniPlayerKey: _miniPlayerKey,
      miniArtworkKey: _miniArtworkKey,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.bridge.state;
    final scheme = Theme.of(context).colorScheme;
    final currentTrack = state.currentTrack;
    final chatBadgeCount = state.incomingChatRequests.length;
    final adminBadgeCount = state.isChiefAdmin ? state.totalAdminPendingCount : 0;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 80;
    final hasCallBanner = state.incomingCall != null || state.activeCall != null;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              children: [
                if (hasCallBanner)
                  _CallStatusBanner(
                    bridge: widget.bridge,
                    state: state,
                    onOpenCallScreen: () {
                      if (!mounted) return;
                      final call = state.activeCall ?? state.incomingCall;
                      Navigator.of(context).push(
                        AziSlidePageRoute<void>(
                          builder: (_) => CallScreen(
                            bridge: widget.bridge,
                            initialPeerName: call?.peerDisplayName,
                            initialPeerNickname: call?.peerNickname,
                          ),
                        ),
                      );
                    },
                  ),
                Expanded(
                  child: _SmoothTabDeck(
                    activeIndex: _tabIndex,
                    children: [
                      _SongsTab(
                        bridge: widget.bridge,
                        state: state,
                        searchController: _searchController,
                      ),
                      ChatTab(
                        bridge: widget.bridge,
                        state: state,
                      ),
                      ProfileTab(
                        bridge: widget.bridge,
                        state: state,
                      ),
                    ],
                  ),
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  child: (currentTrack == null || keyboardOpen)
                      ? const SizedBox.shrink()
                      : _MiniPlayerBar(
                          barKey: _miniPlayerKey,
                          artworkKey: _miniArtworkKey,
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
              icon: Badge(
                isLabelVisible: chatBadgeCount > 0,
                label: Text('$chatBadgeCount'),
                child: const Icon(Icons.chat_bubble_outline_rounded),
              ),
              selectedIcon: Badge(
                isLabelVisible: chatBadgeCount > 0,
                label: Text('$chatBadgeCount'),
                child: Icon(
                  Icons.chat_bubble_rounded,
                  color: scheme.primary,
                ),
              ),
              label: 'Чат',
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: adminBadgeCount > 0,
                label: Text('$adminBadgeCount'),
                child: const Icon(Icons.person_outline_rounded),
              ),
              selectedIcon: Badge(
                isLabelVisible: adminBadgeCount > 0,
                label: Text('$adminBadgeCount'),
                child: Icon(
                  Icons.person_rounded,
                  color: scheme.primary,
                ),
              ),
              label: 'Профиль',
            ),
          ],
        ),
      ),
    );
  }
}

/// Preserves scroll position & child state across tabs while guaranteeing only one opaque tab paints at a time.
class _SmoothTabDeck extends StatelessWidget {
  const _SmoothTabDeck({
    required this.activeIndex,
    required this.children,
  });

  final int activeIndex;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final surfaceColor = Theme.of(context).colorScheme.surface;
    return ColoredBox(
      color: surfaceColor,
      child: Stack(
        fit: StackFit.expand,
        children: List.generate(children.length, (i) {
          final active = i == activeIndex;
          return Offstage(
            offstage: !active,
            child: TickerMode(
              enabled: active,
              child: ColoredBox(
                color: surfaceColor,
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0.0, end: active ? 1.0 : 0.0),
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  child: children[i],
                  builder: (context, t, child) {
                    return Opacity(
                      opacity: t.clamp(0.0, 1.0),
                      child: Transform.translate(
                        offset: Offset(0, (1.0 - t) * 8.0),
                        child: child,
                      ),
                    );
                  },
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _CallStatusBanner extends StatelessWidget {
  const _CallStatusBanner({
    required this.bridge,
    required this.state,
    required this.onOpenCallScreen,
  });

  final AziBridgeController bridge;
  final AziPlayerState state;
  final VoidCallback onOpenCallScreen;

  String _formatSecs(int secs) {
    final m = secs ~/ 60;
    final s = secs % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final incoming = state.incomingCall;
    final active = state.activeCall;

    final isRingingIncoming =
        incoming != null && (active == null || !active.isActive);
    final call = isRingingIncoming ? incoming : active;
    if (call == null) return const SizedBox.shrink();

    final subtitle = isRingingIncoming
        ? 'Входящий звонок (E2EE)'
        : active?.isActive == true
            ? 'Звонок · ${_formatSecs(state.callDurationSec)}'
            : 'Вызов друга...';

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Material(
        color: isRingingIncoming
            ? scheme.primaryContainer
            : scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpenCallScreen,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                Icon(
                  isRingingIncoming
                      ? Icons.ring_volume_rounded
                      : Icons.call_rounded,
                  color: isRingingIncoming
                      ? scheme.onPrimaryContainer
                      : scheme.onSecondaryContainer,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        call.peerDisplayName.isNotEmpty
                            ? call.peerDisplayName
                            : 'Друг',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleSmall?.copyWith(
                          color: isRingingIncoming
                              ? scheme.onPrimaryContainer
                              : scheme.onSecondaryContainer,
                        ),
                      ),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelSmall?.copyWith(
                          color: isRingingIncoming
                              ? scheme.onPrimaryContainer
                              : scheme.onSecondaryContainer,
                        ),
                      ),
                    ],
                  ),
                ),
                if (isRingingIncoming) ...[
                  IconButton(
                    tooltip: 'Отклонить',
                    onPressed: () =>
                        bridge.declineIncomingCall(callId: incoming.callId),
                    icon: Icon(Icons.call_end_rounded, color: scheme.error),
                  ),
                  IconButton(
                    tooltip: 'Принять',
                    onPressed: () async {
                      final (_, err) = await bridge.acceptIncomingCall(
                        callId: incoming.callId,
                      );
                      if (err == null) {
                        onOpenCallScreen();
                      }
                    },
                    icon: Icon(Icons.call_rounded, color: scheme.primary),
                  ),
                ] else ...[
                  IconButton(
                    tooltip: 'Завершить звонок',
                    onPressed: () => bridge.endActiveCall(callId: call.callId),
                    icon: Icon(Icons.call_end_rounded, color: scheme.error),
                  ),
                ],
              ],
            ),
          ),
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
                Container(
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
                  return IconButton(
                    onPressed: () {
                      searchController.clear();
                      bridge.setSearchQuery('');
                    },
                    tooltip: 'Очистить',
                    icon: const Icon(Icons.clear_rounded),
                  );
                },
              ),
              filled: true,
              fillColor: scheme.surfaceContainer,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
            ),
          ),
        ),

        // Filter & Sort pills
        if (state.hasAudioPermission)
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _EditorialFilterChip(
                  label: 'Избранное',
                  icon: state.favoritesOnly
                      ? Icons.star_rounded
                      : Icons.star_outline_rounded,
                  selected: state.favoritesOnly,
                  onTap: bridge.toggleFavoritesFilter,
                ),
                const SizedBox(width: 8),
                _EditorialFilterChip(
                  label: 'Название',
                  selected: state.sortOrder == 'title',
                  onTap: () => bridge.setSortOrder('title'),
                ),
                const SizedBox(width: 8),
                _EditorialFilterChip(
                  label: 'Исполнитель',
                  selected: state.sortOrder == 'artist',
                  onTap: () => bridge.setSortOrder('artist'),
                ),
                const SizedBox(width: 8),
                _EditorialFilterChip(
                  label: 'Время',
                  selected: state.sortOrder == 'duration',
                  onTap: () => bridge.setSortOrder('duration'),
                ),
                const SizedBox(width: 8),
                _EditorialFilterChip(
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
                    ? Icons.star_outline_rounded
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
        key: const PageStorageKey<String>('songs_tab_list'),
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        scrollCacheExtent: const ScrollCacheExtent.pixels(960),
        padding: const EdgeInsets.fromLTRB(12, 2, 12, 14),
        itemExtent: 74,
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

class _EditorialFilterChip extends StatelessWidget {
  const _EditorialFilterChip({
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
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return AziSpringTap(
      pressedScale: 0.96,
      onTap: onTap,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? scheme.primaryContainer : scheme.surfaceContainer,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? scheme.primary : scheme.outlineVariant,
              width: selected ? 1.2 : 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 16,
                  color: selected ? scheme.primary : scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: textTheme.labelMedium?.copyWith(
                  color: selected
                      ? scheme.onPrimaryContainer
                      : scheme.onSurfaceVariant,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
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
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: isCurrent ? scheme.surfaceContainerHigh : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPlay,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                ArtworkBox(
                  bridge: bridge,
                  trackKey: track.trackKey,
                  albumArtUri: track.albumArtUri,
                  size: 50,
                  borderRadius: 12,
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
                if (isCurrent) ...[
                  AziEqualizerWave(
                    isPlaying: isPlaying,
                    color: scheme.primary,
                    height: 14,
                    barCount: 3,
                  ),
                  const SizedBox(width: 4),
                ],
                IconButton(
                  onPressed: onToggleFavorite,
                  tooltip: isFavorite ? 'Убрать из избранного' : 'В избранное',
                  icon: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    transitionBuilder: (child, anim) =>
                        ScaleTransition(scale: anim, child: child),
                    child: Icon(
                      isFavorite
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      key: ValueKey<bool>(isFavorite),
                      size: 20,
                      color: isFavorite
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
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
    required this.barKey,
    required this.artworkKey,
    required this.bridge,
    required this.track,
    required this.playback,
    required this.onTap,
  });

  final GlobalKey barKey;
  final GlobalKey artworkKey;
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
            key: barKey,
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(20),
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
                        Container(
                          key: artworkKey,
                          child: ArtworkBox(
                            bridge: bridge,
                            trackKey: track.trackKey,
                            albumArtUri: track.albumArtUri,
                            size: 46,
                            borderRadius: 10,
                            isActive: playback.isPlaying,
                          ),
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
                        AziSpringTap(
                          pressedScale: 0.90,
                          onTap: bridge.togglePlayPause,
                          child: IconButton(
                            onPressed: bridge.togglePlayPause,
                            tooltip: playback.isPlaying ? 'Пауза' : 'Играть',
                            icon: AziPlayPauseVectorIcon(
                              isPlaying: playback.isPlaying,
                              color: scheme.onSurface,
                              size: 26,
                            ),
                          ),
                        ),
                        AziSkipTransportButton(
                          isNext: true,
                          color: scheme.onSurface,
                          size: 24,
                          tooltip: 'Следующий трек',
                          onTap: bridge.skipNext,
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
