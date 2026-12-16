import 'dart:async';
import 'dart:collection';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class AudioTrackItem {
  const AudioTrackItem({
    required this.trackKey,
    required this.title,
    required this.artist,
    required this.album,
    required this.durationMs,
    required this.durationLabel,
    this.albumArtUri,
  });

  final String trackKey;
  final String title;
  final String artist;
  final String album;
  final int durationMs;
  final String durationLabel;
  final String? albumArtUri;

  factory AudioTrackItem.fromMap(Map<Object?, Object?> map) {
    return AudioTrackItem(
      trackKey: (map['trackKey'] as String?) ?? '',
      title: (map['title'] as String?) ?? '',
      artist: (map['artist'] as String?) ?? '',
      album: (map['album'] as String?) ?? '',
      durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
      durationLabel: (map['durationLabel'] as String?) ?? '0:00',
      albumArtUri: map['albumArtUri'] as String?,
    );
  }
}

class PlaybackState {
  const PlaybackState({
    this.currentTrackKey,
    this.isPlaying = false,
    this.positionMs = 0,
    this.durationMs = 0,
    this.shuffleEnabled = false,
    this.repeatMode = 0,
    this.hasActiveQueue = false,
  });

  final String? currentTrackKey;
  final bool isPlaying;
  final int positionMs;
  final int durationMs;
  final bool shuffleEnabled;
  final int repeatMode;
  final bool hasActiveQueue;

  factory PlaybackState.fromMap(Map<Object?, Object?>? map) {
    if (map == null) return const PlaybackState();
    return PlaybackState(
      currentTrackKey: map['currentTrackKey'] as String?,
      isPlaying: (map['isPlaying'] as bool?) ?? false,
      positionMs: (map['positionMs'] as num?)?.toInt() ?? 0,
      durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
      shuffleEnabled: (map['shuffleEnabled'] as bool?) ?? false,
      repeatMode: (map['repeatMode'] as num?)?.toInt() ?? 0,
      hasActiveQueue: (map['hasActiveQueue'] as bool?) ?? false,
    );
  }
}

class AziPlayerState {
  const AziPlayerState({
    this.authMode = 'none',
    this.userEmail,
    this.googleSignInAvailable = true,
    this.darkTheme = true,
    this.hasAudioPermission = false,
    this.isLoadingTracks = false,
    this.searchQuery = '',
    this.favoritesOnly = false,
    this.rustLoaded = false,
    this.favoriteTrackKeys = const <String>{},
    this.tracks = const <AudioTrackItem>[],
    this.currentTrack,
    this.playback = const PlaybackState(),
  });

  final String authMode; // 'none' | 'google' | 'guest'
  final String? userEmail;
  final bool googleSignInAvailable;
  final bool darkTheme;
  final bool hasAudioPermission;
  final bool isLoadingTracks;
  final String searchQuery;
  final bool favoritesOnly;
  final bool rustLoaded;
  final Set<String> favoriteTrackKeys;
  final List<AudioTrackItem> tracks;
  final AudioTrackItem? currentTrack;
  final PlaybackState playback;

  bool get isAuthenticated => authMode != 'none';
  bool get isGuest => authMode == 'guest';

  factory AziPlayerState.fromMap(Map<Object?, Object?> map) {
    final rawFavs = map['favoriteTrackKeys'] as List<Object?>? ?? const [];
    final favs = rawFavs.whereType<String>().toSet();

    final rawTracks = map['tracks'] as List<Object?>? ?? const [];
    final tracks = rawTracks
        .whereType<Map<Object?, Object?>>()
        .map(AudioTrackItem.fromMap)
        .toList(growable: false);

    final rawCurrent = map['currentTrack'] as Map<Object?, Object?>?;
    final currentTrack =
        rawCurrent != null ? AudioTrackItem.fromMap(rawCurrent) : null;

    return AziPlayerState(
      authMode: (map['authMode'] as String?) ?? 'none',
      userEmail: map['userEmail'] as String?,
      googleSignInAvailable: (map['googleSignInAvailable'] as bool?) ?? true,
      darkTheme: (map['darkTheme'] as bool?) ?? true,
      hasAudioPermission: (map['hasAudioPermission'] as bool?) ?? false,
      isLoadingTracks: (map['isLoadingTracks'] as bool?) ?? false,
      searchQuery: (map['searchQuery'] as String?) ?? '',
      favoritesOnly: (map['favoritesOnly'] as bool?) ?? false,
      rustLoaded: (map['rustLoaded'] as bool?) ?? false,
      favoriteTrackKeys: favs,
      tracks: tracks,
      currentTrack: currentTrack,
      playback: PlaybackState.fromMap(
        map['playback'] as Map<Object?, Object?>?,
      ),
    );
  }
}

String formatDurationMs(int ms) {
  final totalSeconds = (ms < 0 ? 0 : ms) ~/ 1000;
  final minutes = totalSeconds ~/ 60;
  final seconds = totalSeconds % 60;
  return '$minutes:${seconds.toString().padLeft(2, '0')}';
}

class AziBridgeController extends ChangeNotifier {
  AziBridgeController() {
    _eventSub = _events.receiveBroadcastStream().listen(
      _onEvent,
      onError: (_) {},
    );
    _bootstrap();
  }

  static const MethodChannel _commands =
      MethodChannel('com.azi.player/commands');
  static const EventChannel _events = EventChannel('com.azi.player/events');
  static const int _maxArtCacheEntries = 80;

  StreamSubscription<dynamic>? _eventSub;
  AziPlayerState _state = const AziPlayerState();
  bool _isSigningIn = false;
  String? _authError;

  final LinkedHashMap<String, Uint8List?> _artCache =
      LinkedHashMap<String, Uint8List?>();
  final Map<String, Future<Uint8List?>> _artPending =
      <String, Future<Uint8List?>>{};

  AziPlayerState get state => _state;
  bool get isSigningIn => _isSigningIn;
  String? get authError => _authError;

  Future<void> _bootstrap() async {
    try {
      final initial = await _commands.invokeMapMethod<Object?, Object?>(
        'getInitialState',
      );
      if (initial != null) {
        _state = AziPlayerState.fromMap(initial);
        notifyListeners();
      }
      if (!_state.isAuthenticated) {
        await _commands.invokeMethod<void>('attemptAutoSignIn');
      }
    } on MissingPluginException {
      // Allows widget tests to run without a live Android host.
    } catch (_) {}
  }

  void _onEvent(dynamic raw) {
    if (raw is Map<Object?, Object?>) {
      _state = AziPlayerState.fromMap(raw);
      notifyListeners();
    }
  }

  Future<void> signInWithGoogle() async {
    if (_isSigningIn) return;
    _isSigningIn = true;
    _authError = null;
    notifyListeners();
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'signInWithGoogle',
      );
      final status = res?['status'] as String?;
      if (status == 'error') {
        _authError = (res?['message'] as String?) ?? 'Не удалось выполнить вход';
      }
    } on PlatformException catch (e) {
      _authError = e.message ?? 'Не удалось выполнить вход';
    } finally {
      _isSigningIn = false;
      notifyListeners();
    }
  }

  Future<void> continueAsGuest() async {
    _authError = null;
    await _invokeVoid('continueAsGuest');
  }

  Future<void> signOut() async {
    _authError = null;
    await _invokeVoid('signOut');
  }

  Future<void> requestAudioPermission() => _invokeVoid('requestAudioPermission');
  Future<void> refreshTracks() => _invokeVoid('refreshTracks');

  Future<void> setSearchQuery(String query) async {
    try {
      await _commands.invokeMethod<void>('setSearchQuery', {'query': query});
    } catch (_) {}
  }

  Future<void> toggleFavoritesFilter() => _invokeVoid('toggleFavoritesFilter');
  Future<void> toggleTheme() => _invokeVoid('toggleTheme');

  Future<void> toggleFavorite(String trackKey) async {
    try {
      await _commands.invokeMethod<void>(
        'toggleFavorite',
        {'trackKey': trackKey},
      );
    } catch (_) {}
  }

  Future<void> playTrack(String trackKey) async {
    try {
      await _commands.invokeMethod<void>('playTrack', {'trackKey': trackKey});
    } catch (_) {}
  }

  Future<void> togglePlayPause() => _invokeVoid('togglePlayPause');

  Future<void> seekTo(int positionMs) async {
    try {
      await _commands.invokeMethod<void>('seekTo', {'positionMs': positionMs});
    } catch (_) {}
  }

  Future<void> skipNext() => _invokeVoid('skipNext');
  Future<void> skipPrevious() => _invokeVoid('skipPrevious');
  Future<void> toggleShuffle() => _invokeVoid('toggleShuffle');
  Future<void> cycleRepeatMode() => _invokeVoid('cycleRepeatMode');

  Uint8List? getCachedArt(String? uri) {
    if (uri == null || uri.isEmpty) return null;
    final bytes = _artCache.remove(uri);
    if (bytes != null) {
      _artCache[uri] = bytes;
    }
    return bytes;
  }

  Future<Uint8List?> loadAlbumArt(String? uri) {
    if (uri == null || uri.isEmpty) {
      return Future<Uint8List?>.value(null);
    }
    if (_artCache.containsKey(uri)) {
      final cached = _artCache.remove(uri);
      _artCache[uri] = cached;
      return Future<Uint8List?>.value(cached);
    }
    final existing = _artPending[uri];
    if (existing != null) return existing;

    final future = _fetchAlbumArt(uri);
    _artPending[uri] = future;
    return future;
  }

  Future<Uint8List?> _fetchAlbumArt(String uri) async {
    try {
      final bytes = await _commands.invokeMethod<Uint8List>(
        'getAlbumArt',
        {'albumArtUri': uri},
      );
      if (_artCache.length >= _maxArtCacheEntries) {
        _artCache.remove(_artCache.keys.first);
      }
      _artCache[uri] = bytes;
      return bytes;
    } catch (_) {
      return null;
    } finally {
      _artPending.remove(uri);
    }
  }

  Future<void> _invokeVoid(String method) async {
    try {
      await _commands.invokeMethod<void>(method);
    } catch (_) {}
  }

  @override
  void dispose() {
    _eventSub?.cancel();
    super.dispose();
  }
}
