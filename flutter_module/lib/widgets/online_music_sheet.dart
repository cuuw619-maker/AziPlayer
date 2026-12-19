import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../bridge/azi_bridge.dart';
import '../theme/azi_studio_theme.dart';
import 'azi_studio_icons.dart';
import 'azi_studio_ui.dart';

/// Clean modal/sheet for legal online streaming (Audius + optional Jamendo)
/// and Spotify Web API OAuth2 PKCE playlist sync.
class OnlineMusicSheet extends StatefulWidget {
  const OnlineMusicSheet({
    super.key,
    required this.bridge,
    required this.state,
    required this.onClose,
  });

  final AziBridgeController bridge;
  final AziPlayerState state;
  final VoidCallback onClose;

  @override
  State<OnlineMusicSheet> createState() => _OnlineMusicSheetState();
}

class _OnlineMusicSheetState extends State<OnlineMusicSheet> {
  int _section = 0; // 0 = Каталог (Audius/Jamendo), 1 = Spotify
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _spotifyIdCtrl = TextEditingController();
  final TextEditingController _jamendoIdCtrl = TextEditingController();

  bool _loadingOnline = false;
  bool _loadingSpotify = false;
  String? _statusMsg;
  List<OnlineTrackItem> _onlineTracks = const <OnlineTrackItem>[];
  List<SpotifyPlaylistItem> _playlists = const <SpotifyPlaylistItem>[];
  List<SpotifyTrackItem> _playlistTracks = const <SpotifyTrackItem>[];
  SpotifyPlaylistItem? _selectedPlaylist;

  @override
  void initState() {
    super.initState();
    _loadTrending();
    if (widget.state.spotifyConnected) {
      _loadSpotifyPlaylists();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _spotifyIdCtrl.dispose();
    _jamendoIdCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadTrending() async {
    setState(() {
      _loadingOnline = true;
      _statusMsg = null;
    });
    final list = await widget.bridge.fetchOnlineTrending();
    if (!mounted) return;
    setState(() {
      _onlineTracks = list;
      _loadingOnline = false;
      if (list.isEmpty) {
        _statusMsg = 'Не удалось загрузить каталог. Проверьте сеть.';
      }
    });
  }

  Future<void> _runSearch() async {
    final q = _searchCtrl.text.trim();
    if (q.isEmpty) {
      await _loadTrending();
      return;
    }
    setState(() {
      _loadingOnline = true;
      _statusMsg = null;
    });
    final list = await widget.bridge.searchOnlineTracks(q);
    if (!mounted) return;
    setState(() {
      _onlineTracks = list;
      _loadingOnline = false;
      if (list.isEmpty) {
        _statusMsg = 'По запросу «$q» ничего не найдено.';
      }
    });
  }

  Future<void> _loadSpotifyPlaylists() async {
    setState(() {
      _loadingSpotify = true;
      _selectedPlaylist = null;
      _playlistTracks = const <SpotifyTrackItem>[];
      _statusMsg = null;
    });
    final list = await widget.bridge.getSpotifyPlaylists();
    if (!mounted) return;
    setState(() {
      _playlists = list;
      _loadingSpotify = false;
      if (list.isEmpty) {
        _statusMsg = 'Плейлисты не найдены или требуется повторный вход.';
      }
    });
  }

  Future<void> _openPlaylist(SpotifyPlaylistItem playlist) async {
    setState(() {
      _selectedPlaylist = playlist;
      _loadingSpotify = true;
      _statusMsg = null;
    });
    final tracks = await widget.bridge.getSpotifyPlaylistTracks(playlist.id);
    if (!mounted) return;
    setState(() {
      _playlistTracks = tracks;
      _loadingSpotify = false;
    });
  }

  Future<void> _matchAndPlaySpotifyTrack(SpotifyTrackItem track) async {
    if (track.previewUrl != null && track.previewUrl!.startsWith('https://')) {
      final ok = await widget.bridge.playOnlineTrack(
        OnlineTrackItem(
          trackKey: 'sp_${track.id}',
          onlineId: track.id,
          title: track.title,
          artist: track.artist,
          album: track.album,
          durationMs: 30000,
          durationLabel: '0:30',
          albumArtUri: track.artworkUrl,
          streamUrl: track.previewUrl!,
          source: 'spotify_preview',
          qualityLabel: 'SPOTIFY · PREVIEW',
        ),
      );
      if (ok && mounted) {
        setState(() => _statusMsg = 'Воспроизведение превью: ${track.title}');
      }
      return;
    }
    setState(() => _statusMsg = 'Ищем трек в каталоге Audius…');
    final hits = await widget.bridge.searchOnlineTracks(
      '${track.artist} ${track.title}',
    );
    if (!mounted) return;
    if (hits.isNotEmpty) {
      await widget.bridge.playOnlineTrack(hits.first);
      setState(
        () => _statusMsg = 'Запущен аналог из Audius: ${hits.first.title}',
      );
    } else {
      setState(() => _statusMsg = 'Аудиопоток для «${track.title}» не найден.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);
    final state = widget.state;

    return AziModalFrame(
      title: 'Онлайн и Spotify',
      subtitle: 'Audius, Jamendo и синхронизация плейлистов',
      onClose: widget.onClose,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AziSegmentedRail(
            labels: const <String>['Каталог', 'Spotify'],
            selectedIndex: _section,
            onSelected: (idx) {
              setState(() {
                _section = idx;
                _statusMsg = null;
              });
              if (idx == 1 && state.spotifyConnected && _playlists.isEmpty) {
                _loadSpotifyPlaylists();
              }
            },
          ),
          const SizedBox(height: 12),
          if (_statusMsg != null) ...<Widget>[
            Text(
              _statusMsg!,
              style: type.caption.copyWith(color: colors.accent),
            ),
            const SizedBox(height: 8),
          ],
          if (_section == 0) ...<Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: AziTextField(
                    controller: _searchCtrl,
                    placeholder: 'Поиск в Audius / Jamendo…',
                    leadingIcon: AziIconKind.search,
                  ),
                ),
                const SizedBox(width: 8),
                AziButton(
                  label: 'Найти',
                  compact: true,
                  onPressed: _runSearch,
                ),
              ],
            ),
            if (!state.jamendoConfigured) ...<Widget>[
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: AziTextField(
                      controller: _jamendoIdCtrl,
                      placeholder: 'Jamendo Client ID (необязательно)',
                    ),
                  ),
                  const SizedBox(width: 8),
                  AziButton(
                    label: 'Сохранить',
                    variant: AziButtonVariant.secondary,
                    compact: true,
                    onPressed: () async {
                      final id = _jamendoIdCtrl.text.trim();
                      if (id.isEmpty) return;
                      await widget.bridge.setJamendoClientId(id);
                      if (!mounted) return;
                      setState(() => _statusMsg = 'Jamendo подключён.');
                    },
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            if (_loadingOnline)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: AziSpinner(size: 22, color: colors.accent),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 320),
                child: ListView.separated(
                  shrinkWrap: true,
                  physics: const BouncingScrollPhysics(),
                  itemCount: _onlineTracks.length,
                  separatorBuilder: (_, __) =>
                      Container(height: 1, color: colors.hairline),
                  itemBuilder: (context, i) {
                    final item = _onlineTracks[i];
                    return AziSpringPress(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        widget.bridge.playOnlineTrack(item);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 10,
                          horizontal: 4,
                        ),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    item.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: type.titleSm,
                                  ),
                                  Text(
                                    '${item.artist} · ${item.source.toUpperCase()}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: type.caption,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(item.durationLabel, style: type.monoTimer),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
          ] else ...<Widget>[
            if (!state.spotifyConfigured) ...<Widget>[
              Text(
                'Укажите Spotify Client ID (redirect URI: aziplayer://spotify-callback) для входа через Spotify Web API.',
                style: type.caption,
              ),
              const SizedBox(height: 8),
              AziTextField(
                controller: _spotifyIdCtrl,
                placeholder: 'Spotify Client ID',
              ),
              const SizedBox(height: 10),
              AziButton(
                label: 'Сохранить Client ID',
                expanded: true,
                onPressed: () async {
                  final id = _spotifyIdCtrl.text.trim();
                  if (id.isEmpty) return;
                  await widget.bridge.setSpotifyClientId(id);
                },
              ),
            ] else if (!state.spotifyConnected) ...<Widget>[
              Text(
                'Войдите через Spotify, чтобы синхронизировать ваши плейлисты.',
                style: type.body.copyWith(color: colors.textSecondary),
              ),
              const SizedBox(height: 12),
              AziButton(
                label: 'Войти через Spotify',
                expanded: true,
                onPressed: () async {
                  final ok = await widget.bridge.spotifyLogin();
                  if (!mounted) return;
                  if (!ok) {
                    setState(
                      () => _statusMsg = 'Не удалось открыть окно входа Spotify.',
                    );
                  }
                },
              ),
            ] else ...<Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      state.spotifyDisplayName.isNotEmpty
                          ? 'Аккаунт: ${state.spotifyDisplayName}'
                          : 'Spotify подключён',
                      style: type.titleSm,
                    ),
                  ),
                  AziButton(
                    label: 'Отключить',
                    variant: AziButtonVariant.ghost,
                    compact: true,
                    onPressed: widget.bridge.spotifyDisconnect,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (_selectedPlaylist != null) ...<Widget>[
                AziButton(
                  label: 'Назад к плейлистам',
                  icon: AziIconKind.chevronLeft,
                  variant: AziButtonVariant.ghost,
                  compact: true,
                  onPressed: () => setState(() => _selectedPlaylist = null),
                ),
                const SizedBox(height: 8),
              ],
              if (_loadingSpotify)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: AziSpinner(size: 22, color: colors.accent),
                  ),
                )
              else if (_selectedPlaylist == null)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _playlists.length,
                    separatorBuilder: (_, __) =>
                        Container(height: 1, color: colors.hairline),
                    itemBuilder: (context, i) {
                      final p = _playlists[i];
                      return AziSpringPress(
                        onTap: () => _openPlaylist(p),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 11,
                            horizontal: 4,
                          ),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  p.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: type.titleSm,
                                ),
                              ),
                              Text('${p.trackCount} тр.', style: type.caption),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _playlistTracks.length,
                    separatorBuilder: (_, __) =>
                        Container(height: 1, color: colors.hairline),
                    itemBuilder: (context, i) {
                      final t = _playlistTracks[i];
                      return AziSpringPress(
                        onTap: () => _matchAndPlaySpotifyTrack(t),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 10,
                            horizontal: 4,
                          ),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      t.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: type.titleSm,
                                    ),
                                    Text(
                                      t.artist,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: type.caption,
                                    ),
                                  ],
                                ),
                              ),
                              Text(t.durationLabel, style: type.monoTimer),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ],
        ],
      ),
    );
  }
}
