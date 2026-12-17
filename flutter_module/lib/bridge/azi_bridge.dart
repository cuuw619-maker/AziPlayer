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
    this.qualityLabel = 'AZI AUDIO',
  });

  final String trackKey;
  final String title;
  final String artist;
  final String album;
  final int durationMs;
  final String durationLabel;
  final String? albumArtUri;
  final String qualityLabel;

  factory AudioTrackItem.fromMap(Map<Object?, Object?> map) {
    return AudioTrackItem(
      trackKey: (map['trackKey'] as String?) ?? '',
      title: (map['title'] as String?) ?? '',
      artist: (map['artist'] as String?) ?? '',
      album: (map['album'] as String?) ?? '',
      durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
      durationLabel: (map['durationLabel'] as String?) ?? '0:00',
      albumArtUri: map['albumArtUri'] as String?,
      qualityLabel: (map['qualityLabel'] as String?) ?? 'AZI AUDIO',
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
    this.disqualifiedBySkip = false,
  });

  final String? currentTrackKey;
  final bool isPlaying;
  final int positionMs;
  final int durationMs;
  final bool shuffleEnabled;
  final int repeatMode;
  final bool hasActiveQueue;
  final bool disqualifiedBySkip;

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
      disqualifiedBySkip: (map['disqualifiedBySkip'] as bool?) ?? false,
    );
  }
}

class BadgeDetail {
  const BadgeDetail({
    required this.badgeId,
    required this.title,
    required this.description,
    required this.iconKey,
    this.grantedAtMs = 0,
  });

  final String badgeId;
  final String title;
  final String description;
  final String iconKey;
  final int grantedAtMs;

  factory BadgeDetail.fromMap(Map<Object?, Object?> map) {
    return BadgeDetail(
      badgeId: (map['badgeId'] as String?) ?? '',
      title: (map['title'] as String?) ?? '',
      description: (map['description'] as String?) ?? '',
      iconKey: (map['iconKey'] as String?) ?? 'award',
      grantedAtMs: (map['grantedAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}

class PublicProfileModel {
  const PublicProfileModel({
    required this.uid,
    required this.displayName,
    this.bio = '',
    this.primaryNickname,
    this.extraNicknames = const <String>[],
    this.badges = const <String>[],
    this.badgeDetails = const <BadgeDetail>[],
    this.isAdmin = false,
    this.avatarUpdatedAt = 0,
    this.bannerKind = 'none',
    this.bannerUpdatedAt = 0,
    this.bannerMimeType,
    this.fullListensCount = 0,
    this.avatarBytes,
    this.bannerBytes,
    this.hasVideoBanner = false,
  });

  final String uid;
  final String displayName;
  final String bio;
  final String? primaryNickname;
  final List<String> extraNicknames;
  final List<String> badges;
  final List<BadgeDetail> badgeDetails;
  final bool isAdmin;
  final int avatarUpdatedAt;
  final String bannerKind; // none | image | video
  final int bannerUpdatedAt;
  final String? bannerMimeType;
  final int fullListensCount;
  final Uint8List? avatarBytes;
  final Uint8List? bannerBytes;
  final bool hasVideoBanner;

  String get handleLabel =>
      primaryNickname != null && primaryNickname!.isNotEmpty
          ? '@$primaryNickname'
          : 'Никнейм не закреплён';

  factory PublicProfileModel.fromMap(Map<Object?, Object?> map) {
    final extras = (map['extraNicknames'] as List<Object?>? ?? const [])
        .whereType<String>()
        .toList(growable: false);
    final badgeIds = (map['badges'] as List<Object?>? ?? const [])
        .whereType<String>()
        .toList(growable: false);
    final details = (map['badgeDetails'] as List<Object?>? ?? const [])
        .whereType<Map<Object?, Object?>>()
        .map(BadgeDetail.fromMap)
        .toList(growable: false);

    final rawAvatar = map['avatarBytes'];
    final rawBanner = map['bannerBytes'];

    return PublicProfileModel(
      uid: (map['uid'] as String?) ?? '',
      displayName: (map['displayName'] as String?) ?? 'Слушатель',
      bio: (map['bio'] as String?) ?? '',
      primaryNickname: map['primaryNickname'] as String?,
      extraNicknames: extras,
      badges: badgeIds,
      badgeDetails: details,
      isAdmin: (map['isAdmin'] as bool?) ?? false,
      avatarUpdatedAt: (map['avatarUpdatedAt'] as num?)?.toInt() ?? 0,
      bannerKind: (map['bannerKind'] as String?) ?? 'none',
      bannerUpdatedAt: (map['bannerUpdatedAt'] as num?)?.toInt() ?? 0,
      bannerMimeType: map['bannerMimeType'] as String?,
      fullListensCount: (map['fullListensCount'] as num?)?.toInt() ?? 0,
      avatarBytes: rawAvatar is Uint8List ? rawAvatar : null,
      bannerBytes: rawBanner is Uint8List ? rawBanner : null,
      hasVideoBanner: (map['hasVideoBanner'] as bool?) ?? false,
    );
  }
}

class NicknameRequestItem {
  const NicknameRequestItem({
    required this.id,
    required this.requesterUid,
    required this.requesterDisplayName,
    required this.requestedNickname,
    required this.kind,
    this.requestReason = '',
    required this.status,
    this.rejectionReason = '',
    this.createdAtMs = 0,
  });

  final String id;
  final String requesterUid;
  final String requesterDisplayName;
  final String requestedNickname;
  final String kind; // primary | extra
  final String requestReason;
  final String status; // pending | approved | rejected
  final String rejectionReason;
  final int createdAtMs;

  factory NicknameRequestItem.fromMap(Map<Object?, Object?> map) {
    return NicknameRequestItem(
      id: (map['id'] as String?) ?? '',
      requesterUid: (map['requesterUid'] as String?) ?? '',
      requesterDisplayName: (map['requesterDisplayName'] as String?) ?? '',
      requestedNickname: (map['requestedNickname'] as String?) ?? '',
      kind: (map['kind'] as String?) ?? 'primary',
      requestReason: (map['requestReason'] as String?) ?? '',
      status: (map['status'] as String?) ?? 'pending',
      rejectionReason: (map['rejectionReason'] as String?) ?? '',
      createdAtMs: (map['createdAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}

class ArtworkColorPalette {
  const ArtworkColorPalette({
    required this.dominantArgb,
    required this.deepBottomArgb,
    required this.accentArgb,
  });

  final int dominantArgb;
  final int deepBottomArgb;
  final int accentArgb;

  static const ArtworkColorPalette fallback = ArtworkColorPalette(
    dominantArgb: 0xFF1A1E28,
    deepBottomArgb: 0xFF0D0F14,
    accentArgb: 0xFFC6CCD8,
  );
}

class AziPlayerState {
  const AziPlayerState({
    this.authMode = 'none',
    this.currentUid,
    this.userEmail,
    this.isChiefAdmin = false,
    this.googleSignInAvailable = true,
    this.profileStatus = 'none',
    this.profileError,
    this.isProcessingMedia = false,
    this.lastUnlockedBadgeId,
    this.unlockedBadgeNonce = 0,
    this.myProfile,
    this.myNicknameRequests = const <NicknameRequestItem>[],
    this.adminPendingRequests = const <NicknameRequestItem>[],
    this.badgeCatalog = const <BadgeDetail>[],
    this.darkTheme = true,
    this.accentPalette = 'platinum',
    this.sortOrder = 'title',
    this.hasAudioPermission = false,
    this.isLoadingTracks = false,
    this.searchQuery = '',
    this.favoritesOnly = false,
    this.rustLoaded = false,
    this.volume = 0.5,
    this.favoriteTrackKeys = const <String>{},
    this.tracks = const <AudioTrackItem>[],
    this.currentTrack,
    this.playback = const PlaybackState(),
  });

  final String authMode; // 'none' | 'google' | 'guest'
  final String? currentUid;
  final String? userEmail;
  final bool isChiefAdmin;
  final bool googleSignInAvailable;
  final String profileStatus; // 'none' | 'guest' | 'loading' | 'ready' | 'error'
  final String? profileError;
  final bool isProcessingMedia;
  final String? lastUnlockedBadgeId;
  final int unlockedBadgeNonce;
  final PublicProfileModel? myProfile;
  final List<NicknameRequestItem> myNicknameRequests;
  final List<NicknameRequestItem> adminPendingRequests;
  final List<BadgeDetail> badgeCatalog;
  final bool darkTheme;
  final String accentPalette;
  final String sortOrder;
  final bool hasAudioPermission;
  final bool isLoadingTracks;
  final String searchQuery;
  final bool favoritesOnly;
  final bool rustLoaded;
  final double volume;
  final Set<String> favoriteTrackKeys;
  final List<AudioTrackItem> tracks;
  final AudioTrackItem? currentTrack;
  final PlaybackState playback;

  bool get isAuthenticated => authMode != 'none';
  bool get isGoogleUser => authMode == 'google';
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

    final rawProfile = map['myProfile'] as Map<Object?, Object?>?;
    final myProfile =
        rawProfile != null ? PublicProfileModel.fromMap(rawProfile) : null;

    final myReqs = (map['myNicknameRequests'] as List<Object?>? ?? const [])
        .whereType<Map<Object?, Object?>>()
        .map(NicknameRequestItem.fromMap)
        .toList(growable: false);

    final adminReqs = (map['adminPendingRequests'] as List<Object?>? ?? const [])
        .whereType<Map<Object?, Object?>>()
        .map(NicknameRequestItem.fromMap)
        .toList(growable: false);

    final catalog = (map['badgeCatalog'] as List<Object?>? ?? const [])
        .whereType<Map<Object?, Object?>>()
        .map(BadgeDetail.fromMap)
        .toList(growable: false);

    return AziPlayerState(
      authMode: (map['authMode'] as String?) ?? 'none',
      currentUid: map['currentUid'] as String?,
      userEmail: map['userEmail'] as String?,
      isChiefAdmin: (map['isChiefAdmin'] as bool?) ?? false,
      googleSignInAvailable: (map['googleSignInAvailable'] as bool?) ?? true,
      profileStatus: (map['profileStatus'] as String?) ?? 'none',
      profileError: map['profileError'] as String?,
      isProcessingMedia: (map['isProcessingMedia'] as bool?) ?? false,
      lastUnlockedBadgeId: map['lastUnlockedBadgeId'] as String?,
      unlockedBadgeNonce: (map['unlockedBadgeNonce'] as num?)?.toInt() ?? 0,
      myProfile: myProfile,
      myNicknameRequests: myReqs,
      adminPendingRequests: adminReqs,
      badgeCatalog: catalog,
      darkTheme: (map['darkTheme'] as bool?) ?? true,
      accentPalette: (map['accentPalette'] as String?) ?? 'platinum',
      sortOrder: (map['sortOrder'] as String?) ?? 'title',
      hasAudioPermission: (map['hasAudioPermission'] as bool?) ?? false,
      isLoadingTracks: (map['isLoadingTracks'] as bool?) ?? false,
      searchQuery: (map['searchQuery'] as String?) ?? '',
      favoritesOnly: (map['favoritesOnly'] as bool?) ?? false,
      rustLoaded: (map['rustLoaded'] as bool?) ?? false,
      volume: (map['volume'] as num?)?.toDouble() ?? 0.5,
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

String formatRemainingMs(int positionMs, int totalMs) {
  final remaining = (totalMs - positionMs).clamp(0, 1 << 30);
  return '-${formatDurationMs(remaining)}';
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
  static const int _maxArtCacheEntries = 100;

  StreamSubscription<dynamic>? _eventSub;
  AziPlayerState _state = const AziPlayerState();
  bool _isSigningIn = false;
  String? _authError;
  String? _authHint;

  final LinkedHashMap<String, Uint8List?> _artCache =
      LinkedHashMap<String, Uint8List?>();
  final Map<String, ArtworkColorPalette> _paletteCache =
      <String, ArtworkColorPalette>{};
  final Set<String> _missingArtKeys = <String>{};
  final Map<String, Future<Uint8List?>> _artPending =
      <String, Future<Uint8List?>>{};

  AziPlayerState get state => _state;
  bool get isSigningIn => _isSigningIn;
  String? get authError => _authError;
  String? get authHint => _authHint;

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
      // Widget test without native host.
    } catch (_) {}
  }

  void _onEvent(dynamic raw) {
    if (raw is Map<Object?, Object?>) {
      _state = AziPlayerState.fromMap(raw);
      if (_state.isAuthenticated) {
        _authError = null;
        _authHint = null;
      }
      notifyListeners();
    }
  }

  Future<void> signInWithGoogle() async {
    if (_isSigningIn) return;
    _isSigningIn = true;
    _authError = null;
    _authHint = null;
    notifyListeners();
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'signInWithGoogle',
      );
      final status = res?['status'] as String?;
      if (status == 'error') {
        _authError = (res?['message'] as String?) ?? 'Не удалось выполнить вход';
      } else if (status == 'cancelled') {
        _authHint =
            'Вход отменён. Если окно Google не появилось, добавьте SHA-1 release-ключа в Firebase Console и обновите app/google-services.json.';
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
    _authHint = null;
    await _invokeVoid('continueAsGuest');
  }

  Future<void> signOut() async {
    _authError = null;
    _authHint = null;
    await _invokeVoid('signOut');
  }

  Future<void> retryProfileSync() => _invokeVoid('retryProfileSync');

  Future<String?> updateProfileInfo({
    required String displayName,
    required String bio,
  }) async {
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'updateProfileInfo',
        {'displayName': displayName, 'bio': bio},
      );
      if (res?['status'] == 'error') {
        return (res?['message'] as String?) ?? 'Ошибка обновления профиля';
      }
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> pickProfileMedia({required String target}) async {
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'pickProfileMedia',
        {'target': target},
      );
      final status = res?['status'] as String?;
      if (status == 'error') {
        return (res?['message'] as String?) ?? 'Не удалось загрузить файл';
      }
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<void> clearProfileBanner() => _invokeVoid('clearProfileBanner');

  Future<List<PublicProfileModel>> searchUsers(String query) async {
    try {
      final raw = await _commands.invokeListMethod<Object?>(
        'searchUsers',
        {'query': query},
      );
      if (raw == null) return const [];
      return raw
          .whereType<Map<Object?, Object?>>()
          .map(PublicProfileModel.fromMap)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  Future<PublicProfileModel?> getUserProfileDetail(String uid) async {
    try {
      final raw = await _commands.invokeMapMethod<Object?, Object?>(
        'getUserProfileDetail',
        {'uid': uid},
      );
      if (raw == null) return null;
      return PublicProfileModel.fromMap(raw);
    } catch (_) {
      return null;
    }
  }

  Future<int> createVideoBannerTexture(String uid) async {
    try {
      final id = await _commands.invokeMethod<int>(
        'createVideoBannerTexture',
        {'uid': uid},
      );
      return id ?? -1;
    } catch (_) {
      return -1;
    }
  }

  Future<void> disposeVideoBannerTexture(int textureId) async {
    if (textureId < 0) return;
    try {
      await _commands.invokeMethod<void>(
        'disposeVideoBannerTexture',
        {'textureId': textureId},
      );
    } catch (_) {}
  }

  Future<String?> submitNicknameRequest({
    required String nickname,
    required String kind,
    String? reason,
  }) async {
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'submitNicknameRequest',
        {'nickname': nickname, 'kind': kind, 'reason': reason},
      );
      if (res?['status'] == 'error') {
        return (res?['message'] as String?) ?? 'Ошибка отправки заявки';
      }
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<void> cancelNicknameRequest(String requestId) async {
    try {
      await _commands.invokeMethod<void>(
        'cancelNicknameRequest',
        {'requestId': requestId},
      );
    } catch (_) {}
  }

  Future<String?> claimAdminOwnNickname({
    required String nickname,
    required String kind,
  }) async {
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'claimAdminOwnNickname',
        {'nickname': nickname, 'kind': kind},
      );
      if (res?['status'] == 'error') {
        return (res?['message'] as String?) ?? 'Не удалось закрепить никнейм';
      }
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> approveNicknameRequest(String requestId) async {
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'approveNicknameRequest',
        {'requestId': requestId},
      );
      if (res?['status'] == 'error') {
        return (res?['message'] as String?) ?? 'Не удалось одобрить заявку';
      }
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> rejectNicknameRequest(
    String requestId,
    String rejectionReason,
  ) async {
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'rejectNicknameRequest',
        {'requestId': requestId, 'rejectionReason': rejectionReason},
      );
      if (res?['status'] == 'error') {
        return (res?['message'] as String?) ?? 'Не удалось отклонить заявку';
      }
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> grantBadge({
    required String targetUid,
    required String badgeId,
    String? title,
    String? description,
    String? iconKey,
  }) async {
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'grantBadge',
        {
          'targetUid': targetUid,
          'badgeId': badgeId,
          'title': title,
          'description': description,
          'iconKey': iconKey,
        },
      );
      if (res?['status'] == 'error') {
        return (res?['message'] as String?) ?? 'Не удалось выдать значок';
      }
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> revokeBadge({
    required String targetUid,
    required String badgeId,
  }) async {
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'revokeBadge',
        {'targetUid': targetUid, 'badgeId': badgeId},
      );
      if (res?['status'] == 'error') {
        return (res?['message'] as String?) ?? 'Не удалось отозвать значок';
      }
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<void> ackUnlockedBadge() => _invokeVoid('ackUnlockedBadge');

  Future<void> requestAudioPermission() => _invokeVoid('requestAudioPermission');

  Future<void> refreshTracks() async {
    _missingArtKeys.clear();
    _artCache.clear();
    _paletteCache.clear();
    await _invokeVoid('refreshTracks');
  }

  Future<void> setSearchQuery(String query) async {
    try {
      await _commands.invokeMethod<void>('setSearchQuery', {'query': query});
    } catch (_) {}
  }

  Future<void> setSortOrder(String sortOrder) async {
    try {
      await _commands.invokeMethod<void>(
        'setSortOrder',
        {'sortOrder': sortOrder},
      );
    } catch (_) {}
  }

  Future<void> toggleFavoritesFilter() => _invokeVoid('toggleFavoritesFilter');
  Future<void> toggleTheme() => _invokeVoid('toggleTheme');

  Future<void> setAccentPalette(String accentPalette) async {
    try {
      await _commands.invokeMethod<void>(
        'setAccentPalette',
        {'accentPalette': accentPalette},
      );
    } catch (_) {}
  }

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

  Future<void> skipPrevious({bool forceTrack = false}) async {
    try {
      await _commands.invokeMethod<void>(
        'skipPrevious',
        {'forceTrack': forceTrack},
      );
    } catch (_) {}
  }

  Future<void> toggleShuffle() => _invokeVoid('toggleShuffle');
  Future<void> cycleRepeatMode() => _invokeVoid('cycleRepeatMode');

  Future<void> setVolume(double volume) async {
    try {
      await _commands.invokeMethod<void>('setVolume', {'volume': volume});
    } catch (_) {}
  }

  String? _cacheKeyFor(String? trackKey, String? fallbackUri) {
    if (trackKey != null && trackKey.isNotEmpty) return trackKey;
    if (fallbackUri != null && fallbackUri.isNotEmpty) return fallbackUri;
    return null;
  }

  Uint8List? getCachedArt(String? trackKey, String? fallbackUri) {
    final key = _cacheKeyFor(trackKey, fallbackUri);
    if (key == null || _missingArtKeys.contains(key)) return null;
    final bytes = _artCache.remove(key);
    if (bytes != null) {
      _artCache[key] = bytes;
    }
    return bytes;
  }

  Future<Uint8List?> loadAlbumArt(String? trackKey, String? fallbackUri) {
    final key = _cacheKeyFor(trackKey, fallbackUri);
    if (key == null || _missingArtKeys.contains(key)) {
      return Future<Uint8List?>.value(null);
    }
    if (_artCache.containsKey(key)) {
      final cached = _artCache.remove(key);
      _artCache[key] = cached;
      return Future<Uint8List?>.value(cached);
    }
    final existing = _artPending[key];
    if (existing != null) return existing;

    final future = _fetchAlbumArt(key, trackKey, fallbackUri);
    _artPending[key] = future;
    return future;
  }

  Future<ArtworkColorPalette> loadAlbumArtPalette(
    String? trackKey,
    String? fallbackUri,
  ) async {
    final key = _cacheKeyFor(trackKey, fallbackUri);
    if (key == null) return ArtworkColorPalette.fallback;
    final cached = _paletteCache[key];
    if (cached != null) return cached;
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'getAlbumArtPalette',
        {'trackKey': trackKey, 'albumArtUri': fallbackUri},
      );
      if (res == null) return ArtworkColorPalette.fallback;
      final pal = ArtworkColorPalette(
        dominantArgb: (res['dominantArgb'] as num?)?.toInt() ??
            ArtworkColorPalette.fallback.dominantArgb,
        deepBottomArgb: (res['deepBottomArgb'] as num?)?.toInt() ??
            ArtworkColorPalette.fallback.deepBottomArgb,
        accentArgb: (res['accentArgb'] as num?)?.toInt() ??
            ArtworkColorPalette.fallback.accentArgb,
      );
      _paletteCache[key] = pal;
      return pal;
    } catch (_) {
      return ArtworkColorPalette.fallback;
    }
  }

  Future<Uint8List?> _fetchAlbumArt(
    String cacheKey,
    String? trackKey,
    String? fallbackUri,
  ) async {
    try {
      final bytes = await _commands.invokeMethod<Uint8List>(
        'getAlbumArt',
        {
          'trackKey': trackKey,
          'albumArtUri': fallbackUri,
        },
      );
      if (bytes == null || bytes.isEmpty) {
        _missingArtKeys.add(cacheKey);
        return null;
      }
      if (_artCache.length >= _maxArtCacheEntries) {
        _artCache.remove(_artCache.keys.first);
      }
      _artCache[cacheKey] = bytes;
      return bytes;
    } catch (_) {
      return null;
    } finally {
      _artPending.remove(cacheKey);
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
