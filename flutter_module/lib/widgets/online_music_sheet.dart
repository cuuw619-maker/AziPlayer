import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../bridge/azi_bridge.dart';
import '../theme/azi_studio_theme.dart';
import 'azi_studio_icons.dart';
import 'azi_studio_ui.dart';

/// Clean modal/sheet for zero-key online streaming (YouTube/Piped, Audius,
/// optional Jamendo) and zero-key Spotify web playlist/album import.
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
  int _section = 0; // 0 = Поиск (YouTube/Audius/Jamendo), 1 = Spotify
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _spotifyUrlCtrl = TextEditingController();
  final TextEditingController _spotifyIdCtrl = TextEditingController();
  bool _showAdvancedOAuth = false;

  bool _loadingOnline = false;
  bool _loadingSpotify = false;
  bool _importingSpotify = false;
  bool _resolvingTrack = false;
  String? _statusMsg;
  List<OnlineTrackItem> _onlineTracks = const <OnlineTrackItem>[];
  List<SpotifyPlaylistItem> _playlists = const <SpotifyPlaylistItem>[];
  List<SpotifyTrackItem> _playlistTracks = const <SpotifyTrackItem>[];
  SpotifyPlaylistItem? _selectedPlaylist;

  @override
  void initState() {
    super.initState();
    _loadTrending();
    _loadSpotifyPlaylists();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _spotifyUrlCtrl.dispose();
    _spotifyIdCtrl.dispose();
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

  Future<void> _playOnline(OnlineTrackItem item) async {
    HapticFeedback.selectionClick();
    if (item.source == 'youtube') {
      setState(() {
        _resolvingTrack = true;
        _statusMsg = 'Подключаем аудиопоток YouTube…';
      });
    }
    final ok = await widget.bridge.playOnlineTrack(item);
    if (!mounted) return;
    setState(() {
      _resolvingTrack = false;
      _statusMsg = ok
          ? (item.source == 'youtube' ? 'Играет: ${item.title}' : null)
          : 'Не удалось открыть аудиопоток. Попробуйте другой результат.';
    });
  }

  Future<void> _loadSpotifyPlaylists() async {
    setState(() {
      _loadingSpotify = true;
      _selectedPlaylist = null;
      _playlistTracks = const <SpotifyTrackItem>[];
    });
    final list = await widget.bridge.getSpotifyPlaylists();
    if (!mounted) return;
    setState(() {
      _playlists = list;
      _loadingSpotify = false;
    });
  }

  Future<void> _importSpotifyUrl() async {
    final raw = _spotifyUrlCtrl.text.trim();
    if (raw.isEmpty || _importingSpotify) return;
    setState(() {
      _importingSpotify = true;
      _statusMsg = 'Загружаем плейлист из веб-версии Spotify…';
    });
    final (pl, tracks, err) = await widget.bridge.importSpotifyPlaylist(raw);
    if (!mounted) return;
    if (err != null || pl == null) {
      setState(() {
        _importingSpotify = false;
        _statusMsg = err ?? 'Не удалось загрузить плейлист Spotify.';
      });
      return;
    }
    _spotifyUrlCtrl.clear();
    final updated = <SpotifyPlaylistItem>[
      pl,
      ..._playlists.where((e) => e.id != pl.id),
    ];
    setState(() {
      _importingSpotify = false;
      _playlists = updated;
      _selectedPlaylist = pl;
      _playlistTracks = tracks;
      _statusMsg = 'Импортировано: ${pl.name} (${tracks.length} тр.)';
    });
  }

  Future<void> _removePlaylist(SpotifyPlaylistItem pl) async {
    await widget.bridge.removeSpotifyPlaylist(pl.id);
    if (!mounted) return;
    setState(() {
      _playlists = _playlists.where((e) => e.id != pl.id).toList();
      if (_selectedPlaylist?.id == pl.id) {
        _selectedPlaylist = null;
        _playlistTracks = const <SpotifyTrackItem>[];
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
    HapticFeedback.selectionClick();
    setState(() {
      _resolvingTrack = true;
      _statusMsg = 'Подбираем поток YouTube / Audius для «${track.title}»…';
    });
    final (ok, source, err) = await widget.bridge.playSpotifyTrack(track);
    if (!mounted) return;
    if (ok) {
      final srcLabel = (source == 'youtube')
          ? 'YouTube'
          : (source == 'audius' ? 'Audius' : 'поток');
      setState(() {
        _resolvingTrack = false;
        _statusMsg = 'Играет ($srcLabel): ${track.title}';
      });
    } else {
      setState(() {
        _resolvingTrack = false;
        _statusMsg = err ?? 'Аудиопоток для «${track.title}» не найден.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);
    final state = widget.state;

    return AziModalFrame(
      title: 'Онлайн и Spotify',
      subtitle: 'YouTube, Audius и веб-импорт плейлистов без ключей',
      onClose: widget.onClose,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AziSegmentedRail(
            labels: const <String>['YouTube · Audius', 'Spotify'],
            selectedIndex: _section,
            onSelected: (idx) {
              setState(() {
                _section = idx;
                _statusMsg = null;
              });
              if (idx == 1 && _playlists.isEmpty) {
                _loadSpotifyPlaylists();
              }
            },
          ),
          const SizedBox(height: 12),
          if (_statusMsg != null) ...<Widget>[
            Row(
              children: <Widget>[
                if (_resolvingTrack || _importingSpotify) ...<Widget>[
                  AziSpinner(size: 14, strokeWidth: 2, color: colors.accent),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    _statusMsg!,
                    style: type.caption.copyWith(color: colors.accent),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          if (_section == 0) ...<Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: AziTextField(
                    controller: _searchCtrl,
                    placeholder: 'Трек или исполнитель…',
                    leadingIcon: AziIconKind.search,
                    onSubmitted: (_) => _runSearch(),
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
                constraints: const BoxConstraints(maxHeight: 330),
                child: ListView.separated(
                  shrinkWrap: true,
                  physics: const BouncingScrollPhysics(),
                  itemCount: _onlineTracks.length,
                  separatorBuilder: (_, __) =>
                      Container(height: 1, color: colors.hairline),
                  itemBuilder: (context, i) {
                    final item = _onlineTracks[i];
                    return AziSpringPress(
                      onTap: () => _playOnline(item),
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
                                  const SizedBox(height: 2),
                                  Text(
                                    '${item.artist} · ${item.source.toUpperCase()}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: type.caption.copyWith(
                                      color: item.source == 'youtube'
                                          ? colors.accent
                                          : colors.textSecondary,
                                    ),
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
            // Zero-key Spotify web playlist/album import (always first!)
            Text(
              'Вставьте ссылку на плейлист или альбом Spotify — ключи разработчика не нужны.',
              style: type.caption,
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Expanded(
                  child: AziTextField(
                    controller: _spotifyUrlCtrl,
                    placeholder: 'https://open.spotify.com/playlist/…',
                    onSubmitted: (_) => _importSpotifyUrl(),
                  ),
                ),
                const SizedBox(width: 8),
                AziButton(
                  label: _importingSpotify ? 'Загрузка…' : 'Добавить',
                  compact: true,
                  onPressed: _importingSpotify ? null : _importSpotifyUrl,
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_selectedPlaylist != null) ...<Widget>[
              Row(
                children: <Widget>[
                  AziButton(
                    label: 'Плейлисты',
                    icon: AziIconKind.chevronLeft,
                    variant: AziButtonVariant.ghost,
                    compact: true,
                    onPressed: () => setState(() => _selectedPlaylist = null),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _selectedPlaylist!.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type.titleSm,
                    ),
                  ),
                ],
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
            else if (_selectedPlaylist == null) ...<Widget>[
              if (_playlists.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    'Добавьте любой публичный плейлист или альбом по ссылке выше — треки сразу проиграются через YouTube и Audius.',
                    style: type.caption.copyWith(color: colors.textSecondary),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 240),
                  child: ListView.separated(
                    shrinkWrap: true,
                    physics: const BouncingScrollPhysics(),
                    itemCount: _playlists.length,
                    separatorBuilder: (_, __) =>
                        Container(height: 1, color: colors.hairline),
                    itemBuilder: (context, i) {
                      final p = _playlists[i];
                      final isImported = p.id.startsWith('playlist_') ||
                          p.id.startsWith('album_');
                      return Row(
                        children: <Widget>[
                          Expanded(
                            child: AziSpringPress(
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
                                    Text(
                                      '${p.trackCount} тр.',
                                      style: type.caption,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          if (isImported)
                            AziIconButton(
                              icon: AziIconKind.trash,
                              iconSize: 16,
                              color: colors.textMuted,
                              semanticsLabel: 'Удалить плейлист',
                              onPressed: () => _removePlaylist(p),
                            ),
                        ],
                      );
                    },
                  ),
                ),
            ] else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: ListView.separated(
                  shrinkWrap: true,
                  physics: const BouncingScrollPhysics(),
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
            const SizedBox(height: 10),
            AziButton(
              label: _showAdvancedOAuth
                  ? 'Скрыть вход по OAuth (дополнительно)'
                  : 'Вход в личный аккаунт (дополнительно)',
              variant: AziButtonVariant.ghost,
              compact: true,
              onPressed: () =>
                  setState(() => _showAdvancedOAuth = !_showAdvancedOAuth),
            ),
            if (_showAdvancedOAuth) ...<Widget>[
              const SizedBox(height: 6),
              if (!state.spotifyConfigured) ...<Widget>[
                AziTextField(
                  controller: _spotifyIdCtrl,
                  placeholder: 'Spotify Client ID (необязательно)',
                ),
                const SizedBox(height: 6),
                AziButton(
                  label: 'Сохранить Client ID',
                  variant: AziButtonVariant.secondary,
                  compact: true,
                  onPressed: () async {
                    final id = _spotifyIdCtrl.text.trim();
                    if (id.isEmpty) return;
                    await widget.bridge.setSpotifyClientId(id);
                  },
                ),
              ] else if (!state.spotifyConnected) ...<Widget>[
                AziButton(
                  label: 'Войти через Spotify OAuth',
                  variant: AziButtonVariant.secondary,
                  compact: true,
                  onPressed: widget.bridge.spotifyLogin,
                ),
              ] else ...<Widget>[
                AziButton(
                  label: 'Отключить Spotify OAuth',
                  variant: AziButtonVariant.ghost,
                  compact: true,
                  onPressed: widget.bridge.spotifyDisconnect,
                ),
              ],
            ],
          ],
        ],
      ),
    );
  }
}
