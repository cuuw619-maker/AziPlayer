import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../services/azi_crash_shield.dart';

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
    this.playbackSpeed = 1.0,
    this.playbackPitch = 1.0,
  });

  final String? currentTrackKey;
  final bool isPlaying;
  final int positionMs;
  final int durationMs;
  final bool shuffleEnabled;
  final int repeatMode;
  final bool hasActiveQueue;
  final bool disqualifiedBySkip;
  final double playbackSpeed;
  final double playbackPitch;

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
      playbackSpeed:
          ((map['playbackSpeed'] as num?)?.toDouble() ?? 1.0).clamp(0.5, 2.0),
      playbackPitch:
          ((map['playbackPitch'] as num?)?.toDouble() ?? 1.0).clamp(0.5, 2.0),
    );
  }
}

class TrackPlayStatModel {
  const TrackPlayStatModel({
    this.lastPlayedMs = 0,
    this.playCount = 0,
  });

  final int lastPlayedMs;
  final int playCount;

  factory TrackPlayStatModel.fromMap(Map<Object?, Object?> map) {
    return TrackPlayStatModel(
      lastPlayedMs: (map['lastPlayedMs'] as num?)?.toInt() ?? 0,
      playCount: (map['playCount'] as num?)?.toInt() ?? 0,
    );
  }
}

class AziEqPresetInfo {
  const AziEqPresetInfo({
    required this.id,
    required this.label,
    required this.bandsDb,
    required this.bassBoost,
  });

  final String id;
  final String label;
  final List<double> bandsDb;
  final int bassBoost;

  static const List<AziEqPresetInfo> presets = <AziEqPresetInfo>[
    AziEqPresetInfo(
      id: 'flat',
      label: 'Ровный',
      bandsDb: <double>[0.0, 0.0, 0.0, 0.0, 0.0],
      bassBoost: 0,
    ),
    AziEqPresetInfo(
      id: 'bass',
      label: 'Бас',
      bandsDb: <double>[6.0, 3.5, 0.0, -0.5, 0.5],
      bassBoost: 650,
    ),
    AziEqPresetInfo(
      id: 'vocal',
      label: 'Вокал',
      bandsDb: <double>[-1.5, 1.0, 4.5, 3.0, 0.5],
      bassBoost: 100,
    ),
    AziEqPresetInfo(
      id: 'electronic',
      label: 'Электро',
      bandsDb: <double>[5.0, 2.0, -1.5, 2.5, 4.5],
      bassBoost: 500,
    ),
    AziEqPresetInfo(
      id: 'rock',
      label: 'Рок',
      bandsDb: <double>[4.5, 1.5, -1.0, 2.5, 4.0],
      bassBoost: 320,
    ),
    AziEqPresetInfo(
      id: 'acoustic',
      label: 'Акустика',
      bandsDb: <double>[2.0, 1.5, 1.0, 2.5, 3.5],
      bassBoost: 160,
    ),
    AziEqPresetInfo(
      id: 'pop',
      label: 'Поп',
      bandsDb: <double>[1.5, 3.0, 2.0, 1.5, 3.5],
      bassBoost: 220,
    ),
    AziEqPresetInfo(
      id: 'night',
      label: 'Ночь',
      bandsDb: <double>[3.5, 1.5, -0.5, -1.5, -2.5],
      bassBoost: 280,
    ),
  ];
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
    this.verified = false,
    this.shortNicknameAllowed = false,
    this.hasPendingMedia = false,
    this.pendingMediaType = 'none',
    this.pendingMediaRejectedReason = '',
    this.avatarUpdatedAt = 0,
    this.bannerKind = 'none',
    this.bannerUpdatedAt = 0,
    this.bannerMimeType,
    this.fullListensCount = 0,
    this.avatarBytes,
    this.bannerBytes,
    this.hasVideoBanner = false,
    this.pendingAvatarBytes,
    this.pendingBannerBytes,
    this.pendingBannerKind = 'none',
  });

  final String uid;
  final String displayName;
  final String bio;
  final String? primaryNickname;
  final List<String> extraNicknames;
  final List<String> badges;
  final List<BadgeDetail> badgeDetails;
  final bool isAdmin;
  final bool verified;
  final bool shortNicknameAllowed;
  final bool hasPendingMedia;
  final String pendingMediaType;
  final String pendingMediaRejectedReason;
  final int avatarUpdatedAt;
  final String bannerKind; // none | image | video
  final int bannerUpdatedAt;
  final String? bannerMimeType;
  final int fullListensCount;
  final Uint8List? avatarBytes;
  final Uint8List? bannerBytes;
  final bool hasVideoBanner;
  final Uint8List? pendingAvatarBytes;
  final Uint8List? pendingBannerBytes;
  final String pendingBannerKind;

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
    final rawPendingAvatar = map['pendingAvatarBytes'];
    final rawPendingBanner = map['pendingBannerBytes'];

    return PublicProfileModel(
      uid: (map['uid'] as String?) ?? '',
      displayName: (map['displayName'] as String?) ?? 'Слушатель',
      bio: (map['bio'] as String?) ?? '',
      primaryNickname: map['primaryNickname'] as String?,
      extraNicknames: extras,
      badges: badgeIds,
      badgeDetails: details,
      isAdmin: (map['isAdmin'] as bool?) ?? false,
      verified: (map['verified'] as bool?) ?? ((map['isAdmin'] as bool?) ?? false),
      shortNicknameAllowed:
          (map['shortNicknameAllowed'] as bool?) ?? ((map['isAdmin'] as bool?) ?? false),
      hasPendingMedia: (map['hasPendingMedia'] as bool?) ?? false,
      pendingMediaType: (map['pendingMediaType'] as String?) ?? 'none',
      pendingMediaRejectedReason:
          (map['pendingMediaRejectedReason'] as String?) ?? '',
      avatarUpdatedAt: (map['avatarUpdatedAt'] as num?)?.toInt() ?? 0,
      bannerKind: (map['bannerKind'] as String?) ?? 'none',
      bannerUpdatedAt: (map['bannerUpdatedAt'] as num?)?.toInt() ?? 0,
      bannerMimeType: map['bannerMimeType'] as String?,
      fullListensCount: (map['fullListensCount'] as num?)?.toInt() ?? 0,
      avatarBytes: rawAvatar is Uint8List ? rawAvatar : null,
      bannerBytes: rawBanner is Uint8List ? rawBanner : null,
      hasVideoBanner: (map['hasVideoBanner'] as bool?) ?? false,
      pendingAvatarBytes: rawPendingAvatar is Uint8List ? rawPendingAvatar : null,
      pendingBannerBytes: rawPendingBanner is Uint8List ? rawPendingBanner : null,
      pendingBannerKind: (map['pendingBannerKind'] as String?) ?? 'none',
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

class ShortNickAccessRequestItem {
  const ShortNickAccessRequestItem({
    required this.id,
    required this.requesterUid,
    required this.requesterDisplayName,
    required this.reason,
    required this.status,
    this.rejectionReason = '',
    this.createdAtMs = 0,
  });

  final String id;
  final String requesterUid;
  final String requesterDisplayName;
  final String reason;
  final String status;
  final String rejectionReason;
  final int createdAtMs;

  factory ShortNickAccessRequestItem.fromMap(Map<Object?, Object?> map) {
    return ShortNickAccessRequestItem(
      id: (map['id'] as String?) ?? '',
      requesterUid: (map['requesterUid'] as String?) ?? '',
      requesterDisplayName: (map['requesterDisplayName'] as String?) ?? '',
      reason: (map['reason'] as String?) ?? '',
      status: (map['status'] as String?) ?? 'pending',
      rejectionReason: (map['rejectionReason'] as String?) ?? '',
      createdAtMs: (map['createdAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}

class PendingProfileMediaItem {
  const PendingProfileMediaItem({
    required this.uid,
    required this.requesterDisplayName,
    required this.hasAvatar,
    this.avatarBytes,
    required this.hasBanner,
    required this.bannerKind,
    this.bannerBytes,
    this.bannerMimeType,
    this.updatedAtMs = 0,
  });

  final String uid;
  final String requesterDisplayName;
  final bool hasAvatar;
  final Uint8List? avatarBytes;
  final bool hasBanner;
  final String bannerKind;
  final Uint8List? bannerBytes;
  final String? bannerMimeType;
  final int updatedAtMs;

  factory PendingProfileMediaItem.fromMap(Map<Object?, Object?> map) {
    final rawAv = map['avatarBytes'];
    final rawBn = map['bannerBytes'];
    return PendingProfileMediaItem(
      uid: (map['uid'] as String?) ?? '',
      requesterDisplayName: (map['requesterDisplayName'] as String?) ?? 'Слушатель',
      hasAvatar: (map['hasAvatar'] as bool?) ?? false,
      avatarBytes: rawAv is Uint8List ? rawAv : null,
      hasBanner: (map['hasBanner'] as bool?) ?? false,
      bannerKind: (map['bannerKind'] as String?) ?? 'none',
      bannerBytes: rawBn is Uint8List ? rawBn : null,
      bannerMimeType: map['bannerMimeType'] as String?,
      updatedAtMs: (map['updatedAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}

class LyricWord {
  const LyricWord({
    required this.text,
    required this.startMs,
    required this.endMs,
    this.spaceBefore = true,
    this.isBackground = false,
  });

  final String text;
  final int startMs;
  final int endMs;
  final bool spaceBefore;
  final bool isBackground;

  factory LyricWord.fromJson(Map<String, dynamic> map) {
    final txt = (map['text'] as String?) ?? '';
    return LyricWord(
      text: txt,
      startMs: (map['startMs'] as num?)?.toInt() ?? 0,
      endMs: (map['endMs'] as num?)?.toInt() ?? 0,
      spaceBefore: (map['spaceBefore'] as bool?) ?? true,
      isBackground: (map['isBackground'] as bool?) ??
          (txt.startsWith('(') || txt.endsWith(')')),
    );
  }
}

class LyricLine {
  const LyricLine({
    required this.startMs,
    required this.endMs,
    required this.text,
    required this.words,
    this.isBackground = false,
  });

  final int startMs;
  final int endMs;
  final String text;
  final List<LyricWord> words;
  final bool isBackground;

  factory LyricLine.fromJson(Map<String, dynamic> map) {
    final rawWords = map['words'] as List<dynamic>? ?? const [];
    final words = rawWords
        .whereType<Map<String, dynamic>>()
        .map(LyricWord.fromJson)
        .toList(growable: false);
    final txt = (map['text'] as String?) ?? '';
    final trimmed = txt.trim();
    final pureBg =
        trimmed.length >= 3 && trimmed.startsWith('(') && trimmed.endsWith(')');
    return LyricLine(
      startMs: (map['startMs'] as num?)?.toInt() ?? 0,
      endMs: (map['endMs'] as num?)?.toInt() ?? 0,
      text: txt,
      words: words,
      isBackground: (map['isBackground'] as bool?) ?? pureBg,
    );
  }
}

class SyncLrcLyrics {
  const SyncLrcLyrics({
    required this.ok,
    required this.mode,
    required this.lines,
    this.sourceTrack = '',
    this.sourceArtist = '',
    this.sourceName = '',
    this.error,
  });

  final bool ok;
  final String mode; // karaoke | synced | plain
  final List<LyricLine> lines;
  final String sourceTrack;
  final String sourceArtist;
  final String sourceName;
  final String? error;

  factory SyncLrcLyrics.fromBridgeMap(Map<Object?, Object?> map) {
    final ok = (map['ok'] as bool?) ?? false;
    final parsedJson = (map['parsedJson'] as String?) ?? '';
    final rawFallback = (map['rawLyrics'] as String?) ?? '';
    final trackDurMs = (map['trackDurationMs'] as num?)?.toInt() ?? 0;
    String mode = 'plain';
    List<LyricLine> lines = const [];
    if (parsedJson.isNotEmpty) {
      try {
        final decoded = jsonDecode(parsedJson);
        if (decoded is Map<String, dynamic>) {
          mode = (decoded['mode'] as String?) ?? 'plain';
          final rawLines = decoded['lines'] as List<dynamic>? ?? const [];
          lines = rawLines
              .whereType<Map<String, dynamic>>()
              .map(LyricLine.fromJson)
              .toList(growable: false);
        }
      } catch (_) {}
    }
    if (lines.isEmpty && rawFallback.trim().isNotEmpty) {
      final reparsed = SyncLrcLyrics.fromRawText(
        rawFallback,
        trackDurationMs: trackDurMs,
      );
      mode = reparsed.mode;
      lines = reparsed.lines;
    }
    return SyncLrcLyrics(
      ok: ok && lines.isNotEmpty,
      mode: mode,
      lines: lines,
      sourceTrack: (map['sourceTrack'] as String?) ?? '',
      sourceArtist: (map['sourceArtist'] as String?) ?? '',
      sourceName: (map['sourceName'] as String?) ?? '',
      error: map['error'] as String?,
    );
  }

  /// Resilient multi-format Dart fallback parser (JSON word-level, SRT, WebVTT,
  /// Enhanced/syllable LRC, standard LRC, and plain lyrics).
  factory SyncLrcLyrics.fromRawText(
    String rawText, {
    int trackDurationMs = 0,
  }) {
    final clean = rawText
        .replaceFirst('\uFEFF', '')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .trim();
    if (clean.isEmpty) {
      return const SyncLrcLyrics(
        ok: false,
        mode: 'plain',
        lines: <LyricLine>[],
      );
    }

    // 1. JSON word-level, line-level, synced-string, or plain-string payload
    if (clean.startsWith('{') || clean.startsWith('[') || clean.startsWith('"')) {
      final parsedJson = _tryParseJsonPayload(
        clean,
        trackDurationMs: trackDurationMs,
      );
      if (parsedJson != null) {
        return parsedJson;
      }
      final recovered = _recoverMalformedJsonText(clean);
      if (recovered != null && recovered.trim().isNotEmpty) {
        return SyncLrcLyrics.fromRawText(
          recovered,
          trackDurationMs: trackDurationMs,
        );
      }
    }

    // 2. SRT / WebVTT cue blocks
    if (clean.contains('-->')) {
      final cues = _parseTimedCues(clean);
      if (cues.isNotEmpty) {
        return SyncLrcLyrics(ok: true, mode: 'synced', lines: cues);
      }
    }

    // 3. LRC / Enhanced LRC (with [offset:], multi-timestamps, <...>/{...} syllables)
    final offsetReg = RegExp(r'\[offset:\s*([+-]?\d+)\s*\]', caseSensitive: false);
    final offsetMatch = offsetReg.firstMatch(clean);
    final offsetMs = int.tryParse(offsetMatch?.group(1) ?? '0') ?? 0;
    final tagReg = RegExp(r'\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]');
    final syllableReg = RegExp(r'[<\{](\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?[>\}]');
    final entries = <LyricLine>[];
    var sawSyllables = false;

    for (final rawLine in clean.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final matches = tagReg.allMatches(line).toList(growable: false);
      if (matches.isEmpty) continue;
      var body = line;
      for (final m in matches.reversed) {
        if (m.start == 0 || line.substring(0, m.start).trim().isEmpty) {
          body = body.replaceRange(m.start, m.end, '');
        }
      }
      body = body.trim();
      if (body.isEmpty) continue;

      final inlineSyllables = syllableReg.allMatches(body).toList(growable: false);
      final lineWords = <LyricWord>[];
      var plainText = body;
      if (inlineSyllables.isNotEmpty) {
        sawSyllables = true;
        final sb = StringBuffer();
        var prevEndedWithSpace = false;
        for (int i = 0; i < inlineSyllables.length; i++) {
          final cur = inlineSyllables[i];
          final startMs =
              _toMs(cur.group(1), cur.group(2), cur.group(3)) + offsetMs;
          final nextStart = i + 1 < inlineSyllables.length
              ? _toMs(
                    inlineSyllables[i + 1].group(1),
                    inlineSyllables[i + 1].group(2),
                    inlineSyllables[i + 1].group(3),
                  ) +
                  offsetMs
              : startMs + 600;
          final sliceEnd = i + 1 < inlineSyllables.length
              ? inlineSyllables[i + 1].start
              : body.length;
          final rawToken = body.substring(cur.end, sliceEnd);
          final startsWithSpace =
              rawToken.isNotEmpty && RegExp(r'^\s').hasMatch(rawToken);
          final endsWithSpace =
              rawToken.isNotEmpty && RegExp(r'\s$').hasMatch(rawToken);
          final segSpaceBefore =
              lineWords.isNotEmpty && (prevEndedWithSpace || startsWithSpace);
          final trimmed = rawToken.trim();
          if (trimmed.isEmpty) {
            prevEndedWithSpace =
                prevEndedWithSpace || startsWithSpace || endsWithSpace;
            continue;
          }
          prevEndedWithSpace = endsWithSpace;

          final subTokens = trimmed.split(RegExp(r'\s+'));
          final safeStart = startMs < 0 ? 0 : startMs;
          final safeEnd = nextStart <= safeStart ? safeStart + 350 : nextStart;
          final totalSpan = (safeEnd - safeStart).clamp(subTokens.length * 55, 1 << 30);
          final step = totalSpan ~/ subTokens.length;
          for (int w = 0; w < subTokens.length; w++) {
            final wordText = subTokens[w];
            final spaceBefore = w == 0 ? segSpaceBefore : true;
            if (spaceBefore && sb.isNotEmpty) sb.write(' ');
            sb.write(wordText);
            final ws = safeStart + w * step;
            final we = w + 1 == subTokens.length
                ? (safeEnd > ws ? safeEnd : ws + 55)
                : (ws + step);
            lineWords.add(
              LyricWord(
                text: wordText,
                startMs: ws,
                endMs: we <= ws ? ws + 55 : we,
                spaceBefore: spaceBefore,
              ),
            );
          }
        }
        // Mark parenthesized (текст) tokens as background vocals
        var bgDepth = 0;
        for (int wi = 0; wi < lineWords.length; wi++) {
          final w = lineWords[wi];
          var opens = 0;
          var closes = 0;
          for (final ch in w.text.runes) {
            if (ch == 40) opens++; // (
            if (ch == 41) closes++; // )
          }
          final inBg = bgDepth > 0 || opens > 0;
          if (inBg) {
            lineWords[wi] = LyricWord(
              text: w.text,
              startMs: w.startMs,
              endMs: w.endMs,
              spaceBefore: w.spaceBefore,
              isBackground: true,
            );
          }
          bgDepth = (bgDepth + opens - closes).clamp(0, 16);
        }
        plainText = sb.toString().trim();
      }

      for (final m in matches) {
        if (m.start > 0 && line.substring(0, m.start).trim().isNotEmpty) continue;
        final startMs = (_toMs(m.group(1), m.group(2), m.group(3)) + offsetMs)
            .clamp(0, 1 << 30);
        entries.add(
          LyricLine(
            startMs: startMs,
            endMs: startMs + 3200,
            text: plainText,
            words: lineWords,
          ),
        );
      }
    }

    if (entries.isNotEmpty) {
      entries.sort((a, b) => a.startMs.compareTo(b.startMs));
      final normalized = <LyricLine>[];
      for (int i = 0; i < entries.length; i++) {
        final cur = entries[i];
        final nextStart = i + 1 < entries.length
            ? entries[i + 1].startMs
            : (trackDurationMs > cur.startMs ? trackDurationMs : cur.startMs + 4000);
        final cappedEnd = (nextStart - cur.startMs) > 6800
            ? cur.startMs + 4200
            : nextStart.clamp(cur.startMs + 450, cur.startMs + 6800);
        final trimmedBg = cur.text.trim();
        final pureBg = trimmedBg.length >= 3 &&
            trimmedBg.startsWith('(') &&
            trimmedBg.endsWith(')');
        normalized.add(
          LyricLine(
            startMs: cur.startMs,
            endMs: cappedEnd,
            text: cur.text,
            words: cur.words,
            isBackground: pureBg,
          ),
        );
      }
      return SyncLrcLyrics(
        ok: true,
        mode: sawSyllables ? 'karaoke' : 'synced',
        lines: normalized,
      );
    }

    // 4. Plain text fallback
    final plainLines = clean
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty && !RegExp(r'^\[[a-zA-Z]+:.*\]$').hasMatch(e))
        .toList(growable: false);
    if (plainLines.isEmpty) {
      return const SyncLrcLyrics(
        ok: false,
        mode: 'plain',
        lines: <LyricLine>[],
      );
    }
    return SyncLrcLyrics(
      ok: true,
      mode: 'plain',
      lines: plainLines
          .map(
            (text) {
              final trimmed = text.trim();
              final pureBg = trimmed.length >= 3 &&
                  trimmed.startsWith('(') &&
                  trimmed.endsWith(')');
              return LyricLine(
                startMs: 0,
                endMs: 0,
                text: text,
                words: const <LyricWord>[],
                isBackground: pureBg,
              );
            },
          )
          .toList(growable: false),
    );
  }

  static String _unescapeLiteralNewlines(String input) {
    return input
        .replaceAll(r'\r\n', '\n')
        .replaceAll(r'\n', '\n')
        .replaceAll(r'\r', '\n')
        .replaceAll(r'\t', ' ')
        .replaceAll(r'\"', '"')
        .replaceAll(r'\\', r'\');
  }

  static SyncLrcLyrics? _tryParseJsonPayload(
    String raw, {
    required int trackDurationMs,
    int depth = 0,
  }) {
    if (depth > 3) return null;
    try {
      final decoded = jsonDecode(raw);
      return _tryParseJsonValue(
        decoded,
        trackDurationMs: trackDurationMs,
        depth: depth,
      );
    } catch (_) {
      return null;
    }
  }

  static SyncLrcLyrics? _tryParseJsonValue(
    dynamic decoded, {
    required int trackDurationMs,
    int depth = 0,
  }) {
    if (depth > 3) return null;
    if (decoded is String) {
      final unescaped = _unescapeLiteralNewlines(decoded).trim();
      if (unescaped.isEmpty) return null;
      if (unescaped.startsWith('{') ||
          unescaped.startsWith('[') ||
          unescaped.startsWith('"')) {
        return _tryParseJsonPayload(
          unescaped,
          trackDurationMs: trackDurationMs,
          depth: depth + 1,
        );
      }
      return SyncLrcLyrics.fromRawText(
        unescaped,
        trackDurationMs: trackDurationMs,
      );
    }

    if (decoded is Map<String, dynamic>) {
      // Prefer synced string fields first when present.
      for (final key in const <String>['syncedLyrics', 'synced', 'lrc']) {
        final v = decoded[key];
        if (v is String && v.trim().isNotEmpty) {
          final parsed = SyncLrcLyrics.fromRawText(
            _unescapeLiteralNewlines(v),
            trackDurationMs: trackDurationMs,
          );
          if (parsed.lines.isNotEmpty) return parsed;
        }
      }

      // Structured line/word arrays (`lines`, `lyrics`, `items`).
      for (final key in const <String>['lines', 'lyrics', 'items']) {
        final rawList = decoded[key];
        if (rawList is List<dynamic>) {
          final lines = rawList
              .whereType<Map<String, dynamic>>()
              .map(LyricLine.fromJson)
              .where((l) => l.text.trim().isNotEmpty)
              .toList(growable: false);
          if (lines.isNotEmpty) {
            final hasWords = lines.any((l) => l.words.isNotEmpty);
            return SyncLrcLyrics(
              ok: true,
              mode: hasWords ? 'karaoke' : 'synced',
              lines: lines,
            );
          }
        }
      }

      // Plain / generic string fields (`plainLyrics`, `plain`, `lyrics`, `text`, `content`).
      for (final key in const <String>[
        'plainLyrics',
        'plain',
        'lyrics',
        'text',
        'content',
      ]) {
        final v = decoded[key];
        if (v is String && v.trim().isNotEmpty) {
          final parsed = SyncLrcLyrics.fromRawText(
            _unescapeLiteralNewlines(v),
            trackDurationMs: trackDurationMs,
          );
          if (parsed.lines.isNotEmpty) return parsed;
        }
      }

      // Nested envelope objects (`data`, `result`, `payload`).
      for (final key in const <String>['data', 'result', 'payload']) {
        if (decoded.containsKey(key) && decoded[key] != null) {
          final nested = _tryParseJsonValue(
            decoded[key],
            trackDurationMs: trackDurationMs,
            depth: depth + 1,
          );
          if (nested != null && nested.lines.isNotEmpty) return nested;
        }
      }
      return null;
    }

    if (decoded is List<dynamic>) {
      final lines = decoded
          .whereType<Map<String, dynamic>>()
          .map(LyricLine.fromJson)
          .where((l) => l.text.trim().isNotEmpty)
          .toList(growable: false);
      if (lines.isNotEmpty) {
        final hasWords = lines.any((l) => l.words.isNotEmpty);
        return SyncLrcLyrics(
          ok: true,
          mode: hasWords ? 'karaoke' : 'synced',
          lines: lines,
        );
      }
    }
    return null;
  }

  static String? _recoverMalformedJsonText(String raw) {
    const keys = <String>[
      'syncedLyrics',
      'synced',
      'lrc',
      'plainLyrics',
      'plain',
      'lyrics',
      'text',
      'content',
    ];
    for (final key in keys) {
      final match = RegExp('"$key"\\s*:\\s*"').firstMatch(raw);
      if (match == null) continue;
      final sb = StringBuffer();
      var i = match.end;
      while (i < raw.length) {
        final ch = raw[i];
        if (ch == r'\' && i + 1 < raw.length) {
          final next = raw[i + 1];
          if (next == 'n') {
            sb.write('\n');
            i += 2;
          } else if (next == 'r') {
            sb.write('\r');
            i += 2;
          } else if (next == 't') {
            sb.write(' ');
            i += 2;
          } else if (next == '"' || next == r'\' || next == '/') {
            sb.write(next);
            i += 2;
          } else if (next == 'u' && i + 5 < raw.length) {
            final hex = raw.substring(i + 2, i + 6);
            final code = int.tryParse(hex, radix: 16);
            if (code != null) {
              sb.writeCharCode(code);
              i += 6;
            } else {
              sb.write('\n');
              sb.write(next);
              i += 2;
            }
          } else {
            // Gracefully recover stray escapes like `\п` from pasted JSON.
            sb.write('\n');
            sb.write(next);
            i += 2;
          }
        } else if (ch == '"') {
          final tail = raw.substring(i + 1).trimLeft();
          if (tail.isEmpty || tail.startsWith('}') || tail.startsWith(',')) {
            break;
          }
          sb.write('"');
          i++;
        } else {
          sb.write(ch);
          i++;
        }
      }
      final result = sb.toString().trim();
      if (result.isNotEmpty) return result;
    }
    return null;
  }

  static int _toMs(String? minStr, String? secStr, String? fracStr) {
    final m = int.tryParse(minStr ?? '0') ?? 0;
    final s = int.tryParse(secStr ?? '0') ?? 0;
    var ms = 0;
    if (fracStr != null && fracStr.isNotEmpty) {
      final padded = fracStr.padRight(3, '0');
      ms = int.tryParse(padded.substring(0, 3)) ?? 0;
    }
    return (m * 60 + s) * 1000 + ms;
  }

  static List<LyricLine> _parseTimedCues(String text) {
    final arrowReg = RegExp(
      r'(?:(\d{1,2}):)?(\d{1,2}):(\d{2})[.,](\d{1,3})\s*-->\s*(?:(\d{1,2}):)?(\d{1,2}):(\d{2})[.,](\d{1,3})',
    );
    final lines = text.split('\n');
    final out = <LyricLine>[];
    var i = 0;
    while (i < lines.length) {
      final match = arrowReg.firstMatch(lines[i]);
      if (match == null) {
        i++;
        continue;
      }
      final startMs = (int.tryParse(match.group(1) ?? '0') ?? 0) * 3600000 +
          _toMs(match.group(2), match.group(3), match.group(4));
      final endMs = (int.tryParse(match.group(5) ?? '0') ?? 0) * 3600000 +
          _toMs(match.group(6), match.group(7), match.group(8));
      i++;
      final buf = <String>[];
      while (i < lines.length && lines[i].trim().isNotEmpty) {
        final cleaned = lines[i].replaceAll(RegExp(r'<[^>]+>'), '').trim();
        if (cleaned.isNotEmpty) buf.add(cleaned);
        i++;
      }
      final cueText = buf.join(' ').trim();
      if (cueText.isNotEmpty) {
        out.add(
          LyricLine(
            startMs: startMs,
            endMs: endMs > startMs ? endMs : startMs + 3000,
            text: cueText,
            words: const <LyricWord>[],
          ),
        );
      }
    }
    out.sort((a, b) => a.startMs.compareTo(b.startMs));
    return out;
  }
}

class ChatRequestItem {
  const ChatRequestItem({
    required this.id,
    required this.fromUid,
    required this.toUid,
    required this.fromDisplayName,
    required this.fromNickname,
    required this.toDisplayName,
    required this.toNickname,
    required this.chatId,
    required this.status,
    this.createdAtMs = 0,
  });

  final String id;
  final String fromUid;
  final String toUid;
  final String fromDisplayName;
  final String fromNickname;
  final String toDisplayName;
  final String toNickname;
  final String chatId;
  final String status;
  final int createdAtMs;

  factory ChatRequestItem.fromMap(Map<Object?, Object?> map) {
    return ChatRequestItem(
      id: (map['id'] as String?) ?? '',
      fromUid: (map['fromUid'] as String?) ?? '',
      toUid: (map['toUid'] as String?) ?? '',
      fromDisplayName: (map['fromDisplayName'] as String?) ?? 'Слушатель',
      fromNickname: (map['fromNickname'] as String?) ?? '',
      toDisplayName: (map['toDisplayName'] as String?) ?? 'Слушатель',
      toNickname: (map['toNickname'] as String?) ?? '',
      chatId: (map['chatId'] as String?) ?? '',
      status: (map['status'] as String?) ?? 'pending',
      createdAtMs: (map['createdAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}

class ChatThreadItem {
  const ChatThreadItem({
    required this.chatId,
    required this.peerUid,
    required this.peerDisplayName,
    this.peerNickname,
    this.peerVerified = false,
    this.peerIsAdmin = false,
    this.peerAvatarBytes,
    this.lastMessageAtMs = 0,
    this.lastMessageSenderUid,
    this.lastMessageKind,
  });

  final String chatId;
  final String peerUid;
  final String peerDisplayName;
  final String? peerNickname;
  final bool peerVerified;
  final bool peerIsAdmin;
  final Uint8List? peerAvatarBytes;
  final int lastMessageAtMs;
  final String? lastMessageSenderUid;
  final String? lastMessageKind;

  factory ChatThreadItem.fromMap(Map<Object?, Object?> map) {
    final rawAv = map['peerAvatarBytes'];
    return ChatThreadItem(
      chatId: (map['chatId'] as String?) ?? '',
      peerUid: (map['peerUid'] as String?) ?? '',
      peerDisplayName: (map['peerDisplayName'] as String?) ?? 'Собеседник',
      peerNickname: map['peerNickname'] as String?,
      peerVerified: (map['peerVerified'] as bool?) ?? false,
      peerIsAdmin: (map['peerIsAdmin'] as bool?) ?? false,
      peerAvatarBytes: rawAv is Uint8List ? rawAv : null,
      lastMessageAtMs: (map['lastMessageAtMs'] as num?)?.toInt() ?? 0,
      lastMessageSenderUid: map['lastMessageSenderUid'] as String?,
      lastMessageKind: map['lastMessageKind'] as String?,
    );
  }
}

class ChatMessageItem {
  const ChatMessageItem({
    required this.messageId,
    required this.senderUid,
    required this.kind,
    required this.text,
    this.mediaB64 = '',
    this.mediaBytes,
    this.mediaMimeType = '',
    this.mediaDurationMs = 0,
    this.decrypted = false,
    this.createdAtMs = 0,
    this.reactions = const <String, String>{},
  });

  final String messageId;
  final String senderUid;
  final String kind; // text | voice | video
  final String text;
  final String mediaB64;
  final Uint8List? mediaBytes;
  final String mediaMimeType;
  final int mediaDurationMs;
  final bool decrypted;
  final int createdAtMs;
  final Map<String, String> reactions;

  factory ChatMessageItem.fromMap(Map<Object?, Object?> map) {
    final b64 = (map['mediaB64'] as String?) ?? '';
    Uint8List? decoded;
    if (b64.isNotEmpty) {
      try {
        decoded = base64Decode(b64);
      } catch (_) {}
    }
    final rawReact = map['reactions'] as Map<Object?, Object?>? ?? const {};
    final react = <String, String>{};
    rawReact.forEach((k, v) {
      if (k is String && v is String && v.isNotEmpty) {
        react[k] = v;
      }
    });
    return ChatMessageItem(
      messageId: (map['messageId'] as String?) ?? '',
      senderUid: (map['senderUid'] as String?) ?? '',
      kind: (map['kind'] as String?) ?? 'text',
      text: (map['text'] as String?) ?? '',
      mediaB64: b64,
      mediaBytes: decoded,
      mediaMimeType: (map['mediaMimeType'] as String?) ?? '',
      mediaDurationMs: (map['mediaDurationMs'] as num?)?.toInt() ?? 0,
      decrypted: (map['decrypted'] as bool?) ?? false,
      createdAtMs: (map['createdAtMs'] as num?)?.toInt() ?? 0,
      reactions: react,
    );
  }
}

class CustomEmojiItem {
  const CustomEmojiItem({
    required this.emojiId,
    required this.creatorUid,
    required this.creatorDisplayName,
    required this.title,
    required this.mediaKind,
    required this.mimeType,
    required this.mediaBytes,
    required this.status,
    this.rejectionReason = '',
    this.createdAtMs = 0,
  });

  final String emojiId;
  final String creatorUid;
  final String creatorDisplayName;
  final String title;
  final String mediaKind; // image | gif | video
  final String mimeType;
  final Uint8List? mediaBytes;
  final String status; // pending | approved | rejected
  final String rejectionReason;
  final int createdAtMs;

  String get reactionToken => 'custom:$emojiId';

  factory CustomEmojiItem.fromMap(Map<Object?, Object?> map) {
    final rawBytes = map['mediaBytes'];
    return CustomEmojiItem(
      emojiId: (map['emojiId'] as String?) ?? '',
      creatorUid: (map['creatorUid'] as String?) ?? '',
      creatorDisplayName: (map['creatorDisplayName'] as String?) ?? 'Слушатель',
      title: (map['title'] as String?) ?? 'Эмодзи',
      mediaKind: (map['mediaKind'] as String?) ?? 'image',
      mimeType: (map['mimeType'] as String?) ?? 'image/webp',
      mediaBytes: rawBytes is Uint8List ? rawBytes : null,
      status: (map['status'] as String?) ?? 'pending',
      rejectionReason: (map['rejectionReason'] as String?) ?? '',
      createdAtMs: (map['createdAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}

class MessageReportItem {
  const MessageReportItem({
    required this.reportId,
    required this.chatId,
    required this.messageId,
    required this.reporterUid,
    required this.reportedUid,
    required this.reason,
    required this.messageKind,
    required this.reportedContentPreview,
    required this.status,
    this.adminNote = '',
    this.createdAtMs = 0,
  });

  final String reportId;
  final String chatId;
  final String messageId;
  final String reporterUid;
  final String reportedUid;
  final String reason;
  final String messageKind;
  final String reportedContentPreview;
  final String status;
  final String adminNote;
  final int createdAtMs;

  factory MessageReportItem.fromMap(Map<Object?, Object?> map) {
    return MessageReportItem(
      reportId: (map['reportId'] as String?) ?? '',
      chatId: (map['chatId'] as String?) ?? '',
      messageId: (map['messageId'] as String?) ?? '',
      reporterUid: (map['reporterUid'] as String?) ?? '',
      reportedUid: (map['reportedUid'] as String?) ?? '',
      reason: (map['reason'] as String?) ?? '',
      messageKind: (map['messageKind'] as String?) ?? 'text',
      reportedContentPreview: (map['reportedContentPreview'] as String?) ?? '',
      status: (map['status'] as String?) ?? 'pending',
      adminNote: (map['adminNote'] as String?) ?? '',
      createdAtMs: (map['createdAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}

class VoiceCallItem {
  const VoiceCallItem({
    required this.callId,
    required this.chatId,
    required this.callerUid,
    required this.calleeUid,
    required this.peerUid,
    required this.peerDisplayName,
    this.peerNickname,
    this.peerVerified = false,
    this.peerIsAdmin = false,
    this.peerAvatarBytes,
    this.isCaller = true,
    this.callKind = 'voice',
    this.status = 'ringing',
    this.callerMuted = false,
    this.calleeMuted = false,
    this.myMuted = false,
    this.peerMuted = false,
    this.endedByUid,
    this.startedAtMs = 0,
    this.endedAtMs = 0,
    this.createdAtMs = 0,
    this.fingerprint = '',
  });

  final String callId;
  final String chatId;
  final String callerUid;
  final String calleeUid;
  final String peerUid;
  final String peerDisplayName;
  final String? peerNickname;
  final bool peerVerified;
  final bool peerIsAdmin;
  final Uint8List? peerAvatarBytes;
  final bool isCaller;
  final String callKind;
  final String status;
  final bool callerMuted;
  final bool calleeMuted;
  final bool myMuted;
  final bool peerMuted;
  final String? endedByUid;
  final int startedAtMs;
  final int endedAtMs;
  final int createdAtMs;
  final String fingerprint;

  bool get isActive => status == 'active';
  bool get isRinging => status == 'ringing';
  bool get isEnded =>
      status == 'ended' || status == 'declined' || status == 'missed';

  factory VoiceCallItem.fromMap(Map<Object?, Object?> map) {
    final rawAvatar = map['peerAvatarBytes'];
    return VoiceCallItem(
      callId: (map['callId'] as String?) ?? '',
      chatId: (map['chatId'] as String?) ?? '',
      callerUid: (map['callerUid'] as String?) ?? '',
      calleeUid: (map['calleeUid'] as String?) ?? '',
      peerUid: (map['peerUid'] as String?) ?? '',
      peerDisplayName: (map['peerDisplayName'] as String?) ?? 'Друг',
      peerNickname: map['peerNickname'] as String?,
      peerVerified: (map['peerVerified'] as bool?) ?? false,
      peerIsAdmin: (map['peerIsAdmin'] as bool?) ?? false,
      peerAvatarBytes: rawAvatar is Uint8List ? rawAvatar : null,
      isCaller: (map['isCaller'] as bool?) ?? true,
      callKind: (map['callKind'] as String?) ?? 'voice',
      status: (map['status'] as String?) ?? 'ringing',
      callerMuted: (map['callerMuted'] as bool?) ?? false,
      calleeMuted: (map['calleeMuted'] as bool?) ?? false,
      myMuted: (map['myMuted'] as bool?) ?? false,
      peerMuted: (map['peerMuted'] as bool?) ?? false,
      endedByUid: map['endedByUid'] as String?,
      startedAtMs: (map['startedAtMs'] as num?)?.toInt() ?? 0,
      endedAtMs: (map['endedAtMs'] as num?)?.toInt() ?? 0,
      createdAtMs: (map['createdAtMs'] as num?)?.toInt() ?? 0,
      fingerprint: (map['fingerprint'] as String?) ?? '',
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

class PluginItem {
  const PluginItem({
    required this.id,
    required this.name,
    required this.version,
    required this.author,
    required this.category,
    required this.enabled,
    required this.description,
    required this.configJson,
    this.builtIn = false,
  });

  final String id;
  final String name;
  final String version;
  final String author;
  final String category; // shader | audio | lyrics | filter
  final bool enabled;
  final String description;
  final String configJson;
  final bool builtIn;

  String get categoryLabel {
    switch (category) {
      case 'shader':
        return 'Шейдер';
      case 'audio':
        return 'Аудио / EQ';
      case 'lyrics':
        return 'SyncLRC';
      case 'filter':
        return 'Фильтр';
      default:
        return category;
    }
  }

  Map<String, Object?> toJsonMap() => <String, Object?>{
        'id': id,
        'name': name,
        'version': version,
        'author': author,
        'category': category,
        'enabled': enabled,
        'description': description,
        'configJson': configJson,
        'builtIn': builtIn,
      };

  String toPrettyJson() => const JsonEncoder.withIndent('  ').convert(toJsonMap());

  factory PluginItem.fromJsonMap(Map<Object?, Object?> map) {
    return PluginItem(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? 'Плагин',
      version: map['version']?.toString() ?? '1.0.0',
      author: map['author']?.toString() ?? 'Пользователь',
      category: map['category']?.toString() ?? 'shader',
      enabled: map['enabled'] == true,
      description: map['description']?.toString() ?? '',
      configJson: map['configJson']?.toString() ?? '{}',
      builtIn: map['builtIn'] == true,
    );
  }

  static List<PluginItem> parseListJson(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const <PluginItem>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List<Object?>) {
        final out = <PluginItem>[];
        for (final entry in decoded) {
          if (entry is Map<Object?, Object?>) {
            final item = PluginItem.fromJsonMap(entry);
            if (!item.builtIn) {
              out.add(item);
            }
          }
        }
        return out;
      }
    } catch (_) {}
    return const <PluginItem>[];
  }

  static const List<PluginItem> defaultTemplates = <PluginItem>[];
}

class ShaderPluginOverrides {
  const ShaderPluginOverrides({
    this.glowIntensity = 0.78,
    this.speedMultiplier = 1.0,
    this.vignetteStrength = 0.52,
  });

  final double glowIntensity;
  final double speedMultiplier;
  final double vignetteStrength;

  static const ShaderPluginOverrides defaults = ShaderPluginOverrides();

  factory ShaderPluginOverrides.fromJson(String? raw) {
    if (raw == null || raw.trim().isEmpty || raw == '{}') return defaults;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<Object?, Object?>) {
        return ShaderPluginOverrides(
          glowIntensity: (decoded['glowIntensity'] as num?)?.toDouble() ?? 0.78,
          speedMultiplier: (decoded['speedMultiplier'] as num?)?.toDouble() ?? 1.0,
          vignetteStrength: (decoded['vignetteStrength'] as num?)?.toDouble() ?? 0.52,
        );
      }
    } catch (_) {}
    return defaults;
  }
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
    this.myShortNickAccessRequests = const <ShortNickAccessRequestItem>[],
    this.adminPendingRequests = const <NicknameRequestItem>[],
    this.adminPendingShortNickRequests = const <ShortNickAccessRequestItem>[],
    this.adminPendingMedia = const <PendingProfileMediaItem>[],
    this.chatKeysReady = false,
    this.incomingChatRequests = const <ChatRequestItem>[],
    this.outgoingChatRequests = const <ChatRequestItem>[],
    this.chats = const <ChatThreadItem>[],
    this.activeChatId,
    this.activeChatPeerUid,
    this.activeChatFingerprint = '',
    this.activeChatMessages = const <ChatMessageItem>[],
    this.approvedCustomEmojis = const <CustomEmojiItem>[],
    this.myCustomEmojis = const <CustomEmojiItem>[],
    this.adminPendingCustomEmojis = const <CustomEmojiItem>[],
    this.adminMessageReports = const <MessageReportItem>[],
    this.isRecordingVoice = false,
    this.recordingElapsedMs = 0,
    this.playingVoiceMessageId,
    this.voicePlaybackPosMs = 0,
    this.voicePlaybackDurMs = 0,
    this.isVoicePlaying = false,
    this.activeCall,
    this.incomingCall,
    this.callMuted = false,
    this.callSpeaker = false,
    this.callFingerprint = '',
    this.callDurationSec = 0,
    this.badgeCatalog = const <BadgeDetail>[],
    this.darkTheme = true,
    this.accentPalette = 'platinum',
    this.sortOrder = 'title',
    this.hasAudioPermission = false,
    this.isLoadingTracks = false,
    this.searchQuery = '',
    this.favoritesOnly = false,
    this.rustLoaded = false,
    this.safeModeEnabled = false,
    this.lastCrash,
    this.plugins = const <PluginItem>[],
    this.shaderOverrides = ShaderPluginOverrides.defaults,
    this.shaderMode = 'auto',
    this.eqEnabled = false,
    this.eqPresetId = 'flat',
    this.eqBandsDb = const <double>[0.0, 0.0, 0.0, 0.0, 0.0],
    this.bassBoostStrength = 0,
    this.audioFxSupported = true,
    this.loudnessNormEnabled = false,
    this.skipSilenceEnabled = false,
    this.crossfadeSec = 0,
    this.virtualizerStrength = 0,
    this.reverbPreset = 0,
    this.sleepFadeSec = 10,
    this.visualizerEnabled = true,
    this.reactiveCoverEnabled = true,
    this.lyricsOffsetMs = 0,
    this.lyricsFontScale = 1.0,
    this.lyricsCacheBytes = 0,
    this.appVersion = '0.3 alpha',
    this.appVersionCode = 3,
    this.githubRepo = '',
    this.spotifyConnected = false,
    this.spotifyDisplayName = '',
    this.spotifyConfigured = false,
    this.jamendoConfigured = false,
    this.callScreenSharing = false,
    this.remoteScreenActive = false,
    this.sleepTimerRemainingSec = 0,
    this.sleepTimerEndOfTrack = false,
    this.trackStats = const <String, TrackPlayStatModel>{},
    this.volume = 0.5,
    this.favoriteTrackKeys = const <String>{},
    this.tracks = const <AudioTrackItem>[],
    this.currentTrack,
    this.playback = const PlaybackState(),
  });

  final String authMode;
  final String? currentUid;
  final String? userEmail;
  final bool isChiefAdmin;
  final bool googleSignInAvailable;
  final String profileStatus;
  final String? profileError;
  final bool isProcessingMedia;
  final String? lastUnlockedBadgeId;
  final int unlockedBadgeNonce;
  final PublicProfileModel? myProfile;
  final List<NicknameRequestItem> myNicknameRequests;
  final List<ShortNickAccessRequestItem> myShortNickAccessRequests;
  final List<NicknameRequestItem> adminPendingRequests;
  final List<ShortNickAccessRequestItem> adminPendingShortNickRequests;
  final List<PendingProfileMediaItem> adminPendingMedia;
  final bool chatKeysReady;
  final List<ChatRequestItem> incomingChatRequests;
  final List<ChatRequestItem> outgoingChatRequests;
  final List<ChatThreadItem> chats;
  final String? activeChatId;
  final String? activeChatPeerUid;
  final String activeChatFingerprint;
  final List<ChatMessageItem> activeChatMessages;
  final List<CustomEmojiItem> approvedCustomEmojis;
  final List<CustomEmojiItem> myCustomEmojis;
  final List<CustomEmojiItem> adminPendingCustomEmojis;
  final List<MessageReportItem> adminMessageReports;
  final bool isRecordingVoice;
  final int recordingElapsedMs;
  final String? playingVoiceMessageId;
  final int voicePlaybackPosMs;
  final int voicePlaybackDurMs;
  final bool isVoicePlaying;
  final VoiceCallItem? activeCall;
  final VoiceCallItem? incomingCall;
  final bool callMuted;
  final bool callSpeaker;
  final String callFingerprint;
  final int callDurationSec;
  final List<BadgeDetail> badgeCatalog;
  final bool darkTheme;
  final String accentPalette;
  final String sortOrder;
  final bool hasAudioPermission;
  final bool isLoadingTracks;
  final String searchQuery;
  final bool favoritesOnly;
  final bool rustLoaded;
  final bool safeModeEnabled;
  final AziCrashReport? lastCrash;
  final List<PluginItem> plugins;
  final ShaderPluginOverrides shaderOverrides;
  final String shaderMode; // auto | wgsl | impeller | minimal
  final bool eqEnabled;
  final String eqPresetId;
  final List<double> eqBandsDb;
  final int bassBoostStrength;
  final bool audioFxSupported;
  final bool loudnessNormEnabled;
  final bool skipSilenceEnabled;
  final int crossfadeSec;
  final int virtualizerStrength;
  final int reverbPreset;
  final int sleepFadeSec;
  final bool visualizerEnabled;
  final bool reactiveCoverEnabled;
  final int lyricsOffsetMs;
  final double lyricsFontScale;
  final int lyricsCacheBytes;
  final String appVersion;
  final int appVersionCode;
  final String githubRepo;
  final bool spotifyConnected;
  final String spotifyDisplayName;
  final bool spotifyConfigured;
  final bool jamendoConfigured;
  final bool callScreenSharing;
  final bool remoteScreenActive;
  final int sleepTimerRemainingSec;
  final bool sleepTimerEndOfTrack;
  final Map<String, TrackPlayStatModel> trackStats;
  final double volume;
  final Set<String> favoriteTrackKeys;
  final List<AudioTrackItem> tracks;
  final AudioTrackItem? currentTrack;
  final PlaybackState playback;

  bool get isAuthenticated => authMode != 'none';
  bool get isGoogleUser => authMode == 'google';
  bool get isGuest => authMode == 'guest';

  int get totalAdminPendingCount =>
      adminPendingRequests.length +
      adminPendingShortNickRequests.length +
      adminPendingMedia.length +
      adminPendingCustomEmojis.length +
      adminMessageReports.length;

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

    final rawActiveCall = map['activeCall'] as Map<Object?, Object?>?;
    final activeCall =
        rawActiveCall != null ? VoiceCallItem.fromMap(rawActiveCall) : null;

    final rawIncomingCall = map['incomingCall'] as Map<Object?, Object?>?;
    final incomingCall = rawIncomingCall != null
        ? VoiceCallItem.fromMap(rawIncomingCall)
        : null;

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
      myNicknameRequests: (map['myNicknameRequests'] as List<Object?>? ?? const [])
          .whereType<Map<Object?, Object?>>()
          .map(NicknameRequestItem.fromMap)
          .toList(growable: false),
      myShortNickAccessRequests:
          (map['myShortNickAccessRequests'] as List<Object?>? ?? const [])
              .whereType<Map<Object?, Object?>>()
              .map(ShortNickAccessRequestItem.fromMap)
              .toList(growable: false),
      adminPendingRequests:
          (map['adminPendingRequests'] as List<Object?>? ?? const [])
              .whereType<Map<Object?, Object?>>()
              .map(NicknameRequestItem.fromMap)
              .toList(growable: false),
      adminPendingShortNickRequests:
          (map['adminPendingShortNickRequests'] as List<Object?>? ?? const [])
              .whereType<Map<Object?, Object?>>()
              .map(ShortNickAccessRequestItem.fromMap)
              .toList(growable: false),
      adminPendingMedia:
          (map['adminPendingMedia'] as List<Object?>? ?? const [])
              .whereType<Map<Object?, Object?>>()
              .map(PendingProfileMediaItem.fromMap)
              .toList(growable: false),
      chatKeysReady: (map['chatKeysReady'] as bool?) ?? false,
      incomingChatRequests:
          (map['incomingChatRequests'] as List<Object?>? ?? const [])
              .whereType<Map<Object?, Object?>>()
              .map(ChatRequestItem.fromMap)
              .toList(growable: false),
      outgoingChatRequests:
          (map['outgoingChatRequests'] as List<Object?>? ?? const [])
              .whereType<Map<Object?, Object?>>()
              .map(ChatRequestItem.fromMap)
              .toList(growable: false),
      chats: (map['chats'] as List<Object?>? ?? const [])
          .whereType<Map<Object?, Object?>>()
          .map(ChatThreadItem.fromMap)
          .toList(growable: false),
      activeChatId: map['activeChatId'] as String?,
      activeChatPeerUid: map['activeChatPeerUid'] as String?,
      activeChatFingerprint: (map['activeChatFingerprint'] as String?) ?? '',
      activeChatMessages:
          (map['activeChatMessages'] as List<Object?>? ?? const [])
              .whereType<Map<Object?, Object?>>()
              .map(ChatMessageItem.fromMap)
              .toList(growable: false),
      approvedCustomEmojis:
          (map['approvedCustomEmojis'] as List<Object?>? ?? const [])
              .whereType<Map<Object?, Object?>>()
              .map(CustomEmojiItem.fromMap)
              .toList(growable: false),
      myCustomEmojis:
          (map['myCustomEmojis'] as List<Object?>? ?? const [])
              .whereType<Map<Object?, Object?>>()
              .map(CustomEmojiItem.fromMap)
              .toList(growable: false),
      adminPendingCustomEmojis:
          (map['adminPendingCustomEmojis'] as List<Object?>? ?? const [])
              .whereType<Map<Object?, Object?>>()
              .map(CustomEmojiItem.fromMap)
              .toList(growable: false),
      adminMessageReports:
          (map['adminMessageReports'] as List<Object?>? ?? const [])
              .whereType<Map<Object?, Object?>>()
              .map(MessageReportItem.fromMap)
              .toList(growable: false),
      isRecordingVoice: (map['isRecordingVoice'] as bool?) ?? false,
      recordingElapsedMs: (map['recordingElapsedMs'] as num?)?.toInt() ?? 0,
      playingVoiceMessageId: map['playingVoiceMessageId'] as String?,
      voicePlaybackPosMs: (map['voicePlaybackPosMs'] as num?)?.toInt() ?? 0,
      voicePlaybackDurMs: (map['voicePlaybackDurMs'] as num?)?.toInt() ?? 0,
      isVoicePlaying: (map['isVoicePlaying'] as bool?) ?? false,
      activeCall: activeCall,
      incomingCall: incomingCall,
      callMuted: (map['callMuted'] as bool?) ?? false,
      callSpeaker: (map['callSpeaker'] as bool?) ?? false,
      callFingerprint: (map['callFingerprint'] as String?) ?? '',
      callDurationSec: (map['callDurationSec'] as num?)?.toInt() ?? 0,
      badgeCatalog: (map['badgeCatalog'] as List<Object?>? ?? const [])
          .whereType<Map<Object?, Object?>>()
          .map(BadgeDetail.fromMap)
          .toList(growable: false),
      darkTheme: (map['darkTheme'] as bool?) ?? true,
      accentPalette: (map['accentPalette'] as String?) ?? 'platinum',
      sortOrder: (map['sortOrder'] as String?) ?? 'title',
      hasAudioPermission: (map['hasAudioPermission'] as bool?) ?? false,
      isLoadingTracks: (map['isLoadingTracks'] as bool?) ?? false,
      searchQuery: (map['searchQuery'] as String?) ?? '',
      favoritesOnly: (map['favoritesOnly'] as bool?) ?? false,
      rustLoaded: (map['rustLoaded'] as bool?) ?? false,
      safeModeEnabled: (map['safeModeEnabled'] as bool?) ?? false,
      lastCrash: (map['lastCrash'] is Map<Object?, Object?>)
          ? AziCrashReport.fromMap(map['lastCrash'] as Map<Object?, Object?>)
          : null,
      plugins: PluginItem.parseListJson(map['pluginsJson'] as String?),
      shaderOverrides: ShaderPluginOverrides.fromJson(
        map['shaderOverridesJson'] as String?,
      ),
      shaderMode: (map['shaderMode'] as String?) ?? 'auto',
      eqEnabled: (map['eqEnabled'] as bool?) ?? false,
      eqPresetId: (map['eqPresetId'] as String?) ?? 'flat',
      eqBandsDb: ((map['eqBandsDb'] as List<Object?>?) ?? const <Object?>[])
              .whereType<num>()
              .map((n) => n.toDouble().clamp(-12.0, 12.0))
              .toList(growable: false)
              .length ==
          5
          ? (map['eqBandsDb'] as List<Object?>)
              .whereType<num>()
              .map((n) => n.toDouble().clamp(-12.0, 12.0))
              .toList(growable: false)
          : const <double>[0.0, 0.0, 0.0, 0.0, 0.0],
      bassBoostStrength:
          ((map['bassBoostStrength'] as num?)?.toInt() ?? 0).clamp(0, 1000),
      audioFxSupported: (map['audioFxSupported'] as bool?) ?? true,
      loudnessNormEnabled: (map['loudnessNormEnabled'] as bool?) ?? false,
      skipSilenceEnabled: (map['skipSilenceEnabled'] as bool?) ?? false,
      crossfadeSec: ((map['crossfadeSec'] as num?)?.toInt() ?? 0).clamp(0, 12),
      virtualizerStrength:
          ((map['virtualizerStrength'] as num?)?.toInt() ?? 0).clamp(0, 1000),
      reverbPreset: ((map['reverbPreset'] as num?)?.toInt() ?? 0).clamp(0, 6),
      sleepFadeSec: ((map['sleepFadeSec'] as num?)?.toInt() ?? 10).clamp(5, 30),
      visualizerEnabled: (map['visualizerEnabled'] as bool?) ?? true,
      reactiveCoverEnabled: (map['reactiveCoverEnabled'] as bool?) ?? true,
      lyricsOffsetMs:
          ((map['lyricsOffsetMs'] as num?)?.toInt() ?? 0).clamp(-5000, 5000),
      lyricsFontScale:
          ((map['lyricsFontScale'] as num?)?.toDouble() ?? 1.0).clamp(0.8, 1.35),
      lyricsCacheBytes: (map['lyricsCacheBytes'] as num?)?.toInt() ?? 0,
      appVersion: (map['appVersion'] as String?) ?? '0.3 alpha',
      appVersionCode: (map['appVersionCode'] as num?)?.toInt() ?? 3,
      githubRepo: (map['githubRepo'] as String?) ?? '',
      spotifyConnected: (map['spotifyConnected'] as bool?) ?? false,
      spotifyDisplayName: (map['spotifyDisplayName'] as String?) ?? '',
      spotifyConfigured: (map['spotifyConfigured'] as bool?) ?? false,
      jamendoConfigured: (map['jamendoConfigured'] as bool?) ?? false,
      callScreenSharing: (map['callScreenSharing'] as bool?) ?? false,
      remoteScreenActive: (map['remoteScreenActive'] as bool?) ?? false,
      sleepTimerRemainingSec:
          (map['sleepTimerRemainingSec'] as num?)?.toInt() ?? 0,
      sleepTimerEndOfTrack: (map['sleepTimerEndOfTrack'] as bool?) ?? false,
      trackStats: _parseTrackStats(map['trackStats']),
      volume: (map['volume'] as num?)?.toDouble() ?? 0.5,
      favoriteTrackKeys: favs,
      tracks: tracks,
      currentTrack: currentTrack,
      playback: PlaybackState.fromMap(
        map['playback'] as Map<Object?, Object?>?,
      ),
    );
  }

  static Map<String, TrackPlayStatModel> _parseTrackStats(Object? raw) {
    if (raw is! Map<Object?, Object?>) {
      return const <String, TrackPlayStatModel>{};
    }
    final out = <String, TrackPlayStatModel>{};
    raw.forEach((k, v) {
      if (k is String && v is Map<Object?, Object?>) {
        out[k] = TrackPlayStatModel.fromMap(v);
      }
    });
    return out;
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
    AziCrashShield.instance.onForwardToNative = (report) {
      unawaited(recordCrashEvent(report));
    };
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
  static const int _maxLyricsCacheEntries = 48;
  static const int _lyricsMissCooldownMs = 60000;

  final LinkedHashMap<String, SyncLrcLyrics> _lyricsCache =
      LinkedHashMap<String, SyncLrcLyrics>();
  final Map<String, Future<SyncLrcLyrics>> _lyricsInFlight =
      <String, Future<SyncLrcLyrics>>{};
  final Map<String, int> _lyricsMissAtMs = <String, int>{};
  String? _lastPrefetchedTrackKey;

  /// Isolated high-frequency playback notifiers so position ticks never rebuild
  /// the entire app shell, library list, chat, plugins, or profile screens.
  final ValueNotifier<PlaybackState> playbackNotifier =
      ValueNotifier<PlaybackState>(const PlaybackState());
  final ValueNotifier<int> positionMsNotifier = ValueNotifier<int>(0);
  final ValueNotifier<bool> isPlayingNotifier = ValueNotifier<bool>(false);

  String? _lastPluginsJson;
  String? _lastShaderOverridesJson;

  AziPlayerState get state => _state;
  bool get isSigningIn => _isSigningIn;
  String? get authError => _authError;
  String? get authHint => _authHint;

  void _syncPlaybackNotifiers(PlaybackState next) {
    final prev = playbackNotifier.value;
    if (prev.currentTrackKey != next.currentTrackKey ||
        prev.isPlaying != next.isPlaying ||
        prev.positionMs != next.positionMs ||
        prev.durationMs != next.durationMs ||
        prev.shuffleEnabled != next.shuffleEnabled ||
        prev.repeatMode != next.repeatMode ||
        prev.hasActiveQueue != next.hasActiveQueue ||
        prev.disqualifiedBySkip != next.disqualifiedBySkip ||
        prev.playbackSpeed != next.playbackSpeed ||
        prev.playbackPitch != next.playbackPitch) {
      playbackNotifier.value = next;
    }
    if (positionMsNotifier.value != next.positionMs) {
      positionMsNotifier.value = next.positionMs;
    }
    if (isPlayingNotifier.value != next.isPlaying) {
      isPlayingNotifier.value = next.isPlaying;
    }
  }

  bool _isOnlyPlaybackPositionTick(
    AziPlayerState prev,
    AziPlayerState next,
    String? prevPluginsJson,
    String? nextPluginsJson,
    String? prevShaderJson,
    String? nextShaderJson,
  ) {
    if (prev.authMode != next.authMode ||
        prev.currentUid != next.currentUid ||
        prev.userEmail != next.userEmail ||
        prev.isChiefAdmin != next.isChiefAdmin ||
        prev.googleSignInAvailable != next.googleSignInAvailable ||
        prev.profileStatus != next.profileStatus ||
        prev.profileError != next.profileError ||
        prev.isProcessingMedia != next.isProcessingMedia ||
        prev.lastUnlockedBadgeId != next.lastUnlockedBadgeId ||
        prev.unlockedBadgeNonce != next.unlockedBadgeNonce ||
        prev.darkTheme != next.darkTheme ||
        prev.accentPalette != next.accentPalette ||
        prev.sortOrder != next.sortOrder ||
        prev.hasAudioPermission != next.hasAudioPermission ||
        prev.isLoadingTracks != next.isLoadingTracks ||
        prev.searchQuery != next.searchQuery ||
        prev.favoritesOnly != next.favoritesOnly ||
        prev.rustLoaded != next.rustLoaded ||
        prev.safeModeEnabled != next.safeModeEnabled ||
        prev.lastCrash?.message != next.lastCrash?.message ||
        prev.lastCrash?.timestampMs != next.lastCrash?.timestampMs ||
        prevPluginsJson != nextPluginsJson ||
        prevShaderJson != nextShaderJson ||
        prev.volume != next.volume ||
        prev.currentTrack?.trackKey != next.currentTrack?.trackKey ||
        prev.currentTrack?.title != next.currentTrack?.title ||
        prev.currentTrack?.artist != next.currentTrack?.artist ||
        prev.currentTrack?.qualityLabel != next.currentTrack?.qualityLabel ||
        prev.playback.currentTrackKey != next.playback.currentTrackKey ||
        prev.playback.isPlaying != next.playback.isPlaying ||
        prev.playback.shuffleEnabled != next.playback.shuffleEnabled ||
        prev.playback.repeatMode != next.playback.repeatMode ||
        prev.playback.hasActiveQueue != next.playback.hasActiveQueue ||
        prev.playback.disqualifiedBySkip != next.playback.disqualifiedBySkip ||
        prev.playback.playbackSpeed != next.playback.playbackSpeed ||
        prev.playback.playbackPitch != next.playback.playbackPitch ||
        prev.shaderMode != next.shaderMode ||
        prev.eqEnabled != next.eqEnabled ||
        prev.eqPresetId != next.eqPresetId ||
        prev.bassBoostStrength != next.bassBoostStrength ||
        prev.audioFxSupported != next.audioFxSupported ||
        prev.loudnessNormEnabled != next.loudnessNormEnabled ||
        prev.skipSilenceEnabled != next.skipSilenceEnabled ||
        prev.crossfadeSec != next.crossfadeSec ||
        prev.virtualizerStrength != next.virtualizerStrength ||
        prev.reverbPreset != next.reverbPreset ||
        prev.sleepFadeSec != next.sleepFadeSec ||
        prev.visualizerEnabled != next.visualizerEnabled ||
        prev.reactiveCoverEnabled != next.reactiveCoverEnabled ||
        prev.lyricsOffsetMs != next.lyricsOffsetMs ||
        (prev.lyricsFontScale - next.lyricsFontScale).abs() > 0.005 ||
        prev.lyricsCacheBytes != next.lyricsCacheBytes ||
        prev.appVersion != next.appVersion ||
        prev.githubRepo != next.githubRepo ||
        prev.spotifyConnected != next.spotifyConnected ||
        prev.spotifyDisplayName != next.spotifyDisplayName ||
        prev.spotifyConfigured != next.spotifyConfigured ||
        prev.jamendoConfigured != next.jamendoConfigured ||
        prev.callScreenSharing != next.callScreenSharing ||
        prev.remoteScreenActive != next.remoteScreenActive ||
        prev.sleepTimerRemainingSec != next.sleepTimerRemainingSec ||
        prev.sleepTimerEndOfTrack != next.sleepTimerEndOfTrack ||
        !listEquals(prev.eqBandsDb, next.eqBandsDb) ||
        prev.trackStats.length != next.trackStats.length ||
        prev.chatKeysReady != next.chatKeysReady ||
        prev.activeChatId != next.activeChatId ||
        prev.activeChatPeerUid != next.activeChatPeerUid ||
        prev.activeChatFingerprint != next.activeChatFingerprint ||
        prev.isRecordingVoice != next.isRecordingVoice ||
        prev.recordingElapsedMs != next.recordingElapsedMs ||
        prev.playingVoiceMessageId != next.playingVoiceMessageId ||
        prev.voicePlaybackPosMs != next.voicePlaybackPosMs ||
        prev.voicePlaybackDurMs != next.voicePlaybackDurMs ||
        prev.isVoicePlaying != next.isVoicePlaying ||
        prev.activeCall?.callId != next.activeCall?.callId ||
        prev.activeCall?.status != next.activeCall?.status ||
        prev.incomingCall?.callId != next.incomingCall?.callId ||
        prev.incomingCall?.status != next.incomingCall?.status ||
        prev.callMuted != next.callMuted ||
        prev.callSpeaker != next.callSpeaker ||
        prev.callFingerprint != next.callFingerprint ||
        prev.callDurationSec != next.callDurationSec) {
      return false;
    }

    if (prev.tracks.length != next.tracks.length ||
        prev.favoriteTrackKeys.length != next.favoriteTrackKeys.length ||
        !setEquals(prev.favoriteTrackKeys, next.favoriteTrackKeys) ||
        prev.myNicknameRequests.length != next.myNicknameRequests.length ||
        prev.myShortNickAccessRequests.length !=
            next.myShortNickAccessRequests.length ||
        prev.adminPendingRequests.length != next.adminPendingRequests.length ||
        prev.adminPendingShortNickRequests.length !=
            next.adminPendingShortNickRequests.length ||
        prev.adminPendingMedia.length != next.adminPendingMedia.length ||
        prev.incomingChatRequests.length != next.incomingChatRequests.length ||
        prev.outgoingChatRequests.length != next.outgoingChatRequests.length ||
        prev.chats.length != next.chats.length ||
        prev.activeChatMessages.length != next.activeChatMessages.length ||
        prev.approvedCustomEmojis.length != next.approvedCustomEmojis.length ||
        prev.myCustomEmojis.length != next.myCustomEmojis.length ||
        prev.adminPendingCustomEmojis.length !=
            next.adminPendingCustomEmojis.length ||
        prev.adminMessageReports.length != next.adminMessageReports.length ||
        prev.badgeCatalog.length != next.badgeCatalog.length) {
      return false;
    }

    final pm = prev.myProfile;
    final nm = next.myProfile;
    if ((pm == null) != (nm == null)) return false;
    if (pm != null && nm != null) {
      if (pm.uid != nm.uid ||
          pm.displayName != nm.displayName ||
          pm.bio != nm.bio ||
          pm.primaryNickname != nm.primaryNickname ||
          pm.extraNicknames.length != nm.extraNicknames.length ||
          pm.badges.length != nm.badges.length ||
          pm.isAdmin != nm.isAdmin ||
          pm.verified != nm.verified ||
          pm.shortNicknameAllowed != nm.shortNicknameAllowed ||
          pm.hasPendingMedia != nm.hasPendingMedia ||
          pm.pendingMediaRejectedReason != nm.pendingMediaRejectedReason ||
          pm.avatarUpdatedAt != nm.avatarUpdatedAt ||
          pm.bannerUpdatedAt != nm.bannerUpdatedAt ||
          pm.bannerKind != nm.bannerKind ||
          pm.fullListensCount != nm.fullListensCount) {
        return false;
      }
    }

    if (prev.chats.isNotEmpty) {
      for (int i = 0; i < prev.chats.length; i++) {
        if (prev.chats[i].chatId != next.chats[i].chatId ||
            prev.chats[i].lastMessageAtMs != next.chats[i].lastMessageAtMs ||
            prev.chats[i].peerDisplayName != next.chats[i].peerDisplayName) {
          return false;
        }
      }
    }

    if (prev.activeChatMessages.isNotEmpty) {
      final a = prev.activeChatMessages.last;
      final b = next.activeChatMessages.last;
      if (a.messageId != b.messageId ||
          a.decrypted != b.decrypted ||
          a.reactions.length != b.reactions.length) {
        return false;
      }
    }

    if (prev.tracks.isNotEmpty) {
      if (prev.tracks.first.trackKey != next.tracks.first.trackKey ||
          prev.tracks.last.trackKey != next.tracks.last.trackKey) {
        return false;
      }
    }

    return true;
  }

  Future<void> _bootstrap() async {
    try {
      final initial = await _commands.invokeMapMethod<Object?, Object?>(
        'getInitialState',
      );
      if (initial != null) {
        _lastPluginsJson = initial['pluginsJson'] as String?;
        _lastShaderOverridesJson = initial['shaderOverridesJson'] as String?;
        _state = AziPlayerState.fromMap(initial);
        _syncPlaybackNotifiers(_state.playback);
        AziCrashShield.instance.syncFromNative(
          safeModeEnabled: _state.safeModeEnabled,
          lastNativeCrash: _state.lastCrash,
        );
        notifyListeners();
        prefetchLyricsAround(_state.currentTrack);
      }
      // Never re-run Google Credential Manager check if user is already signed in
      if (!_state.isAuthenticated) {
        await _commands.invokeMethod<void>('attemptAutoSignIn');
      }
    } on MissingPluginException {
      // Widget test without native host.
    } catch (_) {}
  }

  void _onEvent(dynamic raw) {
    if (raw is Map<Object?, Object?>) {
      final prevState = _state;
      final prevPluginsJson = _lastPluginsJson;
      final prevShaderJson = _lastShaderOverridesJson;
      final nextPluginsJson = raw['pluginsJson'] as String?;
      final nextShaderJson = raw['shaderOverridesJson'] as String?;

      final nextState = AziPlayerState.fromMap(raw);
      _state = nextState;
      _lastPluginsJson = nextPluginsJson;
      _lastShaderOverridesJson = nextShaderJson;

      _syncPlaybackNotifiers(nextState.playback);

      if (_isOnlyPlaybackPositionTick(
        prevState,
        nextState,
        prevPluginsJson,
        nextPluginsJson,
        prevShaderJson,
        nextShaderJson,
      )) {
        return;
      }

      AziCrashShield.instance.syncFromNative(
        safeModeEnabled: _state.safeModeEnabled,
        lastNativeCrash: _state.lastCrash,
      );
      if (_state.isAuthenticated) {
        _authError = null;
        _authHint = null;
      }
      final activeTrack = _state.currentTrack;
      if (activeTrack != null &&
          activeTrack.trackKey != _lastPrefetchedTrackKey) {
        prefetchLyricsAround(activeTrack);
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
            'Вход отменён. Проверьте, что SHA-1 сборки добавлен в Firebase Console и app/json/json.json актуален.';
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

  Future<(String status, String? message)> pickProfileMediaWithStatus({
    required String target,
  }) async {
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'pickProfileMedia',
        {'target': target},
      );
      final status = (res?['status'] as String?) ?? 'cancelled';
      final msg = res?['message'] as String?;
      return (status, msg);
    } catch (e) {
      return ('error', e.toString());
    }
  }

  Future<void> clearProfileBanner() => _invokeVoid('clearProfileBanner');

  Future<String?> approvePendingProfileMedia(String targetUid) async {
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'approvePendingProfileMedia',
        {'targetUid': targetUid},
      );
      if (res?['status'] == 'error') {
        return (res?['message'] as String?) ?? 'Не удалось одобрить медиа';
      }
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> rejectPendingProfileMedia(
    String targetUid,
    String rejectionReason,
  ) async {
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'rejectPendingProfileMedia',
        {'targetUid': targetUid, 'rejectionReason': rejectionReason},
      );
      if (res?['status'] == 'error') {
        return (res?['message'] as String?) ?? 'Не удалось отклонить медиа';
      }
      return null;
    } catch (e) {
      return e.toString();
    }
  }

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

  Future<int> createChatMediaTexture({
    required String cacheKey,
    required String mediaB64,
    bool muted = false,
    bool looping = false,
  }) async {
    try {
      final id = await _commands.invokeMethod<int>(
        'createChatMediaTexture',
        {
          'cacheKey': cacheKey,
          'mediaB64': mediaB64,
          'muted': muted,
          'looping': looping,
        },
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

  Future<String?> submitShortNicknameAccessRequest(String reason) async {
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'submitShortNicknameAccessRequest',
        {'reason': reason},
      );
      if (res?['status'] == 'error') {
        return (res?['message'] as String?) ?? 'Ошибка отправки запроса';
      }
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<void> cancelShortNickAccessRequest(String requestId) async {
    try {
      await _commands.invokeMethod<void>(
        'cancelShortNickAccessRequest',
        {'requestId': requestId},
      );
    } catch (_) {}
  }

  Future<String?> approveShortNickAccessRequest(String requestId) async {
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'approveShortNickAccessRequest',
        {'requestId': requestId},
      );
      if (res?['status'] == 'error') {
        return (res?['message'] as String?) ?? 'Не удалось одобрить доступ';
      }
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> rejectShortNickAccessRequest(
    String requestId,
    String rejectionReason,
  ) async {
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'rejectShortNickAccessRequest',
        {'requestId': requestId, 'rejectionReason': rejectionReason},
      );
      if (res?['status'] == 'error') {
        return (res?['message'] as String?) ?? 'Не удалось отклонить запрос';
      }
      return null;
    } catch (e) {
      return e.toString();
    }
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

  Future<String?> setUserVerified({
    required String targetUid,
    required bool verified,
  }) async {
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'setUserVerified',
        {'targetUid': targetUid, 'verified': verified},
      );
      if (res?['status'] == 'error') {
        return (res?['message'] as String?) ?? 'Ошибка обновления верификации';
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

  // === Lyrics Cache & Parallel Prefetch ===
  SyncLrcLyrics? peekCachedLyrics(String trackKey) {
    final hit = _lyricsCache.remove(trackKey);
    if (hit != null) {
      _lyricsCache[trackKey] = hit;
    }
    return hit;
  }

  void _storeLyricsCache(String trackKey, SyncLrcLyrics parsed) {
    _lyricsCache.remove(trackKey);
    _lyricsCache[trackKey] = parsed;
    while (_lyricsCache.length > _maxLyricsCacheEntries) {
      _lyricsCache.remove(_lyricsCache.keys.first);
    }
  }

  /// Fetches lyrics for [track] using the LRU cache and in-flight deduplication
  /// so concurrent prefetch and UI calls share one network request.
  Future<SyncLrcLyrics> fetchTrackLyrics(AudioTrackItem track) {
    final cached = peekCachedLyrics(track.trackKey);
    if (cached != null) return Future<SyncLrcLyrics>.value(cached);

    final pending = _lyricsInFlight[track.trackKey];
    if (pending != null) return pending;

    final future = _fetchTrackLyricsNetwork(track);
    _lyricsInFlight[track.trackKey] = future;
    future.whenComplete(() {
      if (identical(_lyricsInFlight[track.trackKey], future)) {
        _lyricsInFlight.remove(track.trackKey);
      }
    });
    return future;
  }

  Future<SyncLrcLyrics> _fetchTrackLyricsNetwork(AudioTrackItem track) async {
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'fetchTrackLyrics',
        {
          'title': track.title,
          'artist': track.artist,
          'album': track.album,
          'durationMs': track.durationMs,
        },
      );
      if (res == null) {
        _lyricsMissAtMs[track.trackKey] = DateTime.now().millisecondsSinceEpoch;
        return const SyncLrcLyrics(
          ok: false,
          mode: 'plain',
          lines: [],
          error: 'Текст пока недоступен.',
        );
      }
      final parsed = SyncLrcLyrics.fromBridgeMap(res);
      if (parsed.ok) {
        _lyricsMissAtMs.remove(track.trackKey);
        _storeLyricsCache(track.trackKey, parsed);
      } else {
        _lyricsMissAtMs[track.trackKey] = DateTime.now().millisecondsSinceEpoch;
      }
      return parsed;
    } catch (e) {
      _lyricsMissAtMs[track.trackKey] = DateTime.now().millisecondsSinceEpoch;
      return SyncLrcLyrics(
        ok: false,
        mode: 'plain',
        lines: const [],
        error: e.toString(),
      );
    }
  }

  /// Concurrently preloads lyrics for the window [current - 1, current, +1, +2]
  /// so skipping forward or backward shows lyrics instantaneously.
  void prefetchLyricsAround(
    AudioTrackItem? current, {
    List<AudioTrackItem>? queue,
  }) {
    if (current == null) return;
    _lastPrefetchedTrackKey = current.trackKey;

    final list = (queue != null && queue.isNotEmpty) ? queue : _state.tracks;
    final candidates = <AudioTrackItem>[current];

    if (list.isNotEmpty) {
      final idx = list.indexWhere((t) => t.trackKey == current.trackKey);
      if (idx >= 0) {
        for (final offset in const <int>[1, 2, -1]) {
          final target = idx + offset;
          if (target >= 0 && target < list.length) {
            candidates.add(list[target]);
          }
        }
      } else {
        for (int i = 0; i < list.length && candidates.length < 3; i++) {
          if (list[i].trackKey != current.trackKey) {
            candidates.add(list[i]);
          }
        }
      }
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    for (final track in candidates) {
      if (_lyricsCache.containsKey(track.trackKey)) continue;
      if (_lyricsInFlight.containsKey(track.trackKey)) continue;
      final missAt = _lyricsMissAtMs[track.trackKey];
      if (missAt != null && nowMs - missAt < _lyricsMissCooldownMs) continue;
      unawaited(fetchTrackLyrics(track));
    }
  }

  // === E2EE Chat & Custom Emojis ===
  Future<(String? chatId, String? error)> sendChatRequest(String targetUid) async {
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'sendChatRequest',
        {'targetUid': targetUid},
      );
      if (res?['status'] == 'error') {
        return (null, (res?['message'] as String?) ?? 'Ошибка отправки заявки');
      }
      return (res?['chatId'] as String?, null);
    } catch (e) {
      return (null, e.toString());
    }
  }

  Future<(String? chatId, String? error)> acceptChatRequest(String requestId) async {
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'acceptChatRequest',
        {'requestId': requestId},
      );
      if (res?['status'] == 'error') {
        return (null, (res?['message'] as String?) ?? 'Не удалось принять заявку');
      }
      return (res?['chatId'] as String?, null);
    } catch (e) {
      return (null, e.toString());
    }
  }

  Future<void> rejectChatRequest(String requestId) async {
    try {
      await _commands.invokeMethod<void>(
        'rejectChatRequest',
        {'requestId': requestId},
      );
    } catch (_) {}
  }

  Future<void> openChatRoom({
    required String chatId,
    required String peerUid,
  }) async {
    try {
      await _commands.invokeMethod<void>(
        'openChatRoom',
        {'chatId': chatId, 'peerUid': peerUid},
      );
    } catch (_) {}
  }

  Future<void> closeChatRoom() => _invokeVoid('closeChatRoom');

  Future<String?> sendChatTextMessage({
    required String chatId,
    required String peerUid,
    required String text,
  }) async {
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'sendChatTextMessage',
        {'chatId': chatId, 'peerUid': peerUid, 'text': text},
      );
      if (res?['status'] == 'error') {
        return (res?['message'] as String?) ?? 'Не удалось отправить сообщение';
      }
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<(String status, String? message)> startVoiceRecording() async {
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'startVoiceRecording',
      );
      return (
        (res?['status'] as String?) ?? 'error',
        res?['message'] as String?,
      );
    } catch (e) {
      return ('error', e.toString());
    }
  }

  Future<String?> stopAndSendVoiceMessage({
    required String chatId,
    required String peerUid,
  }) async {
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'stopAndSendVoiceMessage',
        {'chatId': chatId, 'peerUid': peerUid},
      );
      if (res?['status'] == 'error') {
        return (res?['message'] as String?) ?? 'Не удалось отправить голосовое';
      }
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<void> cancelVoiceRecording() => _invokeVoid('cancelVoiceRecording');

  Future<(String status, String? message)> pickAndSendChatVideo({
    required String chatId,
    required String peerUid,
  }) async {
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'pickAndSendChatVideo',
        {'chatId': chatId, 'peerUid': peerUid},
      );
      return (
        (res?['status'] as String?) ?? 'cancelled',
        res?['message'] as String?,
      );
    } catch (e) {
      return ('error', e.toString());
    }
  }

  Future<void> playChatVoiceMessage({
    required String messageId,
    required String mediaB64,
  }) async {
    try {
      await _commands.invokeMethod<void>(
        'playChatVoiceMessage',
        {'messageId': messageId, 'mediaB64': mediaB64},
      );
    } catch (_) {}
  }

  Future<void> stopChatVoiceMessage() => _invokeVoid('stopChatVoiceMessage');

  Future<void> toggleChatReaction({
    required String chatId,
    required String messageId,
    String? reactionValue,
  }) async {
    try {
      await _commands.invokeMethod<void>(
        'toggleChatReaction',
        {
          'chatId': chatId,
          'messageId': messageId,
          'reactionValue': reactionValue,
        },
      );
    } catch (_) {}
  }

  Future<(String status, String? message)> pickAndSubmitCustomEmoji(
    String title,
  ) async {
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'pickAndSubmitCustomEmoji',
        {'title': title},
      );
      return (
        (res?['status'] as String?) ?? 'cancelled',
        res?['message'] as String?,
      );
    } catch (e) {
      return ('error', e.toString());
    }
  }

  Future<String?> approveCustomEmoji(String emojiId) async {
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'approveCustomEmoji',
        {'emojiId': emojiId},
      );
      if (res?['status'] == 'error') {
        return (res?['message'] as String?) ?? 'Ошибка одобрения';
      }
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> rejectCustomEmoji(
    String emojiId,
    String rejectionReason,
  ) async {
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'rejectCustomEmoji',
        {'emojiId': emojiId, 'rejectionReason': rejectionReason},
      );
      if (res?['status'] == 'error') {
        return (res?['message'] as String?) ?? 'Ошибка отклонения';
      }
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> reportChatMessage({
    required String chatId,
    required String messageId,
    required String reportedUid,
    required String messageKind,
    required String disclosedContentPreview,
    required String reason,
  }) async {
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'reportChatMessage',
        {
          'chatId': chatId,
          'messageId': messageId,
          'reportedUid': reportedUid,
          'messageKind': messageKind,
          'disclosedContentPreview': disclosedContentPreview,
          'reason': reason,
        },
      );
      if (res?['status'] == 'error') {
        return (res?['message'] as String?) ?? 'Не удалось отправить жалобу';
      }
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> resolveMessageReport({
    required String reportId,
    required String status,
    String adminNote = '',
  }) async {
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'resolveMessageReport',
        {'reportId': reportId, 'status': status, 'adminNote': adminNote},
      );
      if (res?['status'] == 'error') {
        return (res?['message'] as String?) ?? 'Ошибка обработки жалобы';
      }
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  // === Friend-to-Friend E2EE Voice Calls ===
  Future<(String? callId, String? error)> startFriendCall({
    required String peerUid,
    required String peerDisplayName,
    String chatId = '',
  }) async {
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'startFriendCall',
        {
          'peerUid': peerUid,
          'peerDisplayName': peerDisplayName,
          'chatId': chatId,
        },
      );
      if (res?['status'] == 'error' || res?['status'] == 'denied') {
        return (null, (res?['message'] as String?) ?? 'Не удалось начать звонок');
      }
      return (res?['callId'] as String?, null);
    } catch (e) {
      return (null, e.toString());
    }
  }

  Future<(String? callId, String? error)> acceptIncomingCall({
    String? callId,
  }) async {
    try {
      final res = await _commands.invokeMapMethod<Object?, Object?>(
        'acceptIncomingCall',
        {'callId': callId},
      );
      if (res?['status'] == 'error' || res?['status'] == 'denied') {
        return (null, (res?['message'] as String?) ?? 'Не удалось принять звонок');
      }
      return (res?['callId'] as String?, null);
    } catch (e) {
      return (null, e.toString());
    }
  }

  Future<void> declineIncomingCall({String? callId}) async {
    try {
      await _commands.invokeMethod<void>(
        'declineIncomingCall',
        {'callId': callId},
      );
    } catch (_) {}
  }

  Future<void> endActiveCall({String? callId}) async {
    try {
      await _commands.invokeMethod<void>(
        'endActiveCall',
        {'callId': callId},
      );
    } catch (_) {}
  }

  Future<void> toggleCallMute() => _invokeVoid('toggleCallMute');
  Future<void> toggleCallSpeaker() => _invokeVoid('toggleCallSpeaker');

  // === Library & Audio ===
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

  // --- Declarative Plugin Sandbox & Crash Shield Bridge ---

  Future<String?> savePluginJson(String rawJson) async {
    try {
      final res = await _commands.invokeMethod<String>(
        'savePluginJson',
        <String, Object?>{'rawJson': rawJson},
      );
      if (res != null && res.isNotEmpty) {
        final decoded = jsonDecode(res);
        if (decoded is Map<Object?, Object?> && decoded['ok'] != true) {
          return decoded['error']?.toString() ?? 'Ошибка сохранения плагина.';
        }
      }
      return null;
    } on MissingPluginException {
      return null;
    } catch (e) {
      return 'Ошибка проверки JSON: $e';
    }
  }

  Future<String?> togglePlugin(String id, bool enabled) async {
    try {
      final res = await _commands.invokeMethod<String>(
        'togglePlugin',
        <String, Object?>{'id': id, 'enabled': enabled},
      );
      if (res != null && res.isNotEmpty) {
        final decoded = jsonDecode(res);
        if (decoded is Map<Object?, Object?> && decoded['ok'] != true) {
          return decoded['error']?.toString() ?? 'Ошибка переключения плагина.';
        }
      }
      return null;
    } on MissingPluginException {
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> deletePlugin(String id) async {
    try {
      final res = await _commands.invokeMethod<String>(
        'deletePlugin',
        <String, Object?>{'id': id},
      );
      if (res != null && res.isNotEmpty) {
        final decoded = jsonDecode(res);
        if (decoded is Map<Object?, Object?> && decoded['ok'] != true) {
          return decoded['error']?.toString() ?? 'Ошибка удаления плагина.';
        }
      }
      return null;
    } on MissingPluginException {
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<void> disableAllPlugins() async {
    AziCrashShield.instance.setSafeMode(true);
    await _invokeVoid('disableAllPlugins');
  }

  Future<String?> importPluginsJson(String rawJson) async {
    try {
      final res = await _commands.invokeMethod<String>(
        'importPluginsJson',
        <String, Object?>{'rawJson': rawJson},
      );
      if (res != null && res.isNotEmpty) {
        final decoded = jsonDecode(res);
        if (decoded is Map<Object?, Object?> && decoded['ok'] != true) {
          return decoded['error']?.toString() ?? 'Ошибка импорта плагинов.';
        }
      }
      return null;
    } on MissingPluginException {
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<String> exportPluginsJson() async {
    try {
      final res = await _commands.invokeMethod<String>('exportPluginsJson');
      if (res != null && res.isNotEmpty) return res;
    } catch (_) {}
    final list = _state.plugins.map((e) => e.toJsonMap()).toList();
    return const JsonEncoder.withIndent('  ').convert(list);
  }

  Future<void> setSafeModeEnabled(bool enabled) async {
    AziCrashShield.instance.setSafeMode(enabled);
    try {
      await _commands.invokeMethod<void>(
        'setSafeModeEnabled',
        <String, Object?>{'enabled': enabled},
      );
    } catch (_) {}
  }

  Future<void> clearLastCrashReport() async {
    AziCrashShield.instance.dismiss();
    await _invokeVoid('clearLastCrashReport');
  }

  Future<void> recordCrashEvent(AziCrashReport report) async {
    try {
      await _commands.invokeMethod<void>(
        'recordCrashEvent',
        <String, Object?>{
          'source': report.source,
          'message': report.message,
          'stackTrace': report.stackTrace,
          'fatal': report.fatal,
        },
      );
    } catch (_) {}
  }

  Future<void> setPlaybackSpeed(double speed) async {
    final safe = speed.clamp(0.5, 2.0);
    try {
      await _commands.invokeMethod<void>(
        'setPlaybackSpeed',
        <String, Object?>{'speed': safe},
      );
    } catch (_) {}
  }

  Future<void> setPlaybackPitch(double pitch) async {
    final safe = pitch.clamp(0.5, 2.0);
    try {
      await _commands.invokeMethod<void>(
        'setPlaybackPitch',
        <String, Object?>{'pitch': safe},
      );
    } catch (_) {}
  }

  Future<void> setEqEnabled(bool enabled) async {
    try {
      await _commands.invokeMethod<void>(
        'setEqEnabled',
        <String, Object?>{'enabled': enabled},
      );
    } catch (_) {}
  }

  Future<void> setEqPreset(String presetId) async {
    try {
      await _commands.invokeMethod<void>(
        'setEqPreset',
        <String, Object?>{'presetId': presetId},
      );
    } catch (_) {}
  }

  Future<void> setEqBand(int bandIndex, double gainDb) async {
    try {
      await _commands.invokeMethod<void>(
        'setEqBand',
        <String, Object?>{
          'bandIndex': bandIndex,
          'gainDb': gainDb.clamp(-12.0, 12.0),
        },
      );
    } catch (_) {}
  }

  Future<void> setBassBoost(int strength) async {
    try {
      await _commands.invokeMethod<void>(
        'setBassBoost',
        <String, Object?>{'strength': strength.clamp(0, 1000)},
      );
    } catch (_) {}
  }

  Future<void> setSleepTimer({int minutes = 0, bool endOfTrack = false}) async {
    try {
      await _commands.invokeMethod<void>(
        'setSleepTimer',
        <String, Object?>{
          'minutes': minutes,
          'endOfTrack': endOfTrack,
        },
      );
    } catch (_) {}
  }

  Future<void> cancelSleepTimer() async {
    await _invokeVoid('cancelSleepTimer');
  }

  Future<void> setShaderMode(String mode) async {
    try {
      await _commands.invokeMethod<void>(
        'setShaderMode',
        <String, Object?>{'mode': mode},
      );
    } catch (_) {}
  }

  Future<String> getWgslStatus() async {
    try {
      final res = await _commands.invokeMethod<String>('getWgslStatus');
      if (res != null && res.isNotEmpty) return res;
    } catch (_) {}
    return '{"wgslLoaded":false,"mode":"impeller-fallback"}';
  }

  Future<Uint8List?> renderWgslGlowFrame({
    required int width,
    required int height,
    required double timeSec,
    required double energy,
    required double intensity,
    required bool isDark,
    required int colorA,
    required int colorB,
    required int colorC,
  }) async {
    try {
      return await _commands.invokeMethod<Uint8List>(
        'renderWgslGlowFrame',
        <String, Object?>{
          'width': width,
          'height': height,
          'timeSec': timeSec,
          'energy': energy,
          'intensity': intensity,
          'isDark': isDark,
          'colorA': colorA,
          'colorB': colorB,
          'colorC': colorC,
        },
      );
    } catch (_) {
      return null;
    }
  }

  // === Audio DSP & Features Lab ===
  Future<void> setLoudnessNormEnabled(bool enabled) async {
    try {
      await _commands.invokeMethod<void>(
        'setLoudnessNormEnabled',
        <String, Object?>{'enabled': enabled},
      );
    } catch (_) {}
  }

  Future<void> setSkipSilenceEnabled(bool enabled) async {
    try {
      await _commands.invokeMethod<void>(
        'setSkipSilenceEnabled',
        <String, Object?>{'enabled': enabled},
      );
    } catch (_) {}
  }

  Future<void> setCrossfadeSec(int sec) async {
    try {
      await _commands.invokeMethod<void>(
        'setCrossfadeSec',
        <String, Object?>{'sec': sec.clamp(0, 12)},
      );
    } catch (_) {}
  }

  Future<void> setVirtualizerStrength(int strength) async {
    try {
      await _commands.invokeMethod<void>(
        'setVirtualizerStrength',
        <String, Object?>{'strength': strength.clamp(0, 1000)},
      );
    } catch (_) {}
  }

  Future<void> setReverbPreset(int preset) async {
    try {
      await _commands.invokeMethod<void>(
        'setReverbPreset',
        <String, Object?>{'preset': preset.clamp(0, 6)},
      );
    } catch (_) {}
  }

  Future<void> setSleepFadeSec(int sec) async {
    try {
      await _commands.invokeMethod<void>(
        'setSleepFadeSec',
        <String, Object?>{'sec': sec.clamp(5, 30)},
      );
    } catch (_) {}
  }

  Future<void> setVisualizerEnabled(bool enabled) async {
    try {
      await _commands.invokeMethod<void>(
        'setVisualizerEnabled',
        <String, Object?>{'enabled': enabled},
      );
    } catch (_) {}
  }

  Future<void> setReactiveCoverEnabled(bool enabled) async {
    try {
      await _commands.invokeMethod<void>(
        'setReactiveCoverEnabled',
        <String, Object?>{'enabled': enabled},
      );
    } catch (_) {}
  }

  Future<void> setLyricsOffsetMs(int offsetMs) async {
    try {
      await _commands.invokeMethod<void>(
        'setLyricsOffsetMs',
        <String, Object?>{'offsetMs': offsetMs.clamp(-5000, 5000)},
      );
    } catch (_) {}
  }

  Future<void> setLyricsFontScale(double scale) async {
    try {
      await _commands.invokeMethod<void>(
        'setLyricsFontScale',
        <String, Object?>{'scale': scale.clamp(0.8, 1.35)},
      );
    } catch (_) {}
  }

  Future<void> clearLyricsCache() async {
    _lyricsCache.clear();
    _lyricsMissAtMs.clear();
    try {
      await _commands.invokeMethod<void>('clearLyricsCache');
    } catch (_) {}
  }

  // === GitHub Releases Updater ===
  Future<void> setGithubReleasesRepo(String repo) async {
    try {
      await _commands.invokeMethod<void>(
        'setGithubReleasesRepo',
        <String, Object?>{'repo': repo.trim()},
      );
    } catch (_) {}
  }

  Future<AppUpdateInfo?> checkForUpdates() async {
    try {
      final raw = await _commands.invokeMethod<Object?>('checkForUpdates');
      if (raw is Map<Object?, Object?>) {
        return AppUpdateInfo.fromMap(raw);
      }
    } catch (_) {}
    return null;
  }

  Future<bool> downloadUpdateApk(String url, String version) async {
    try {
      return (await _commands.invokeMethod<bool>(
            'downloadUpdateApk',
            <String, Object?>{'url': url, 'version': version},
          )) ??
          false;
    } catch (_) {
      return false;
    }
  }

  // === Online Music (Audius + Jamendo) ===
  Future<bool> setJamendoClientId(String clientId) async {
    try {
      return (await _commands.invokeMethod<bool>(
            'setJamendoClientId',
            <String, Object?>{'clientId': clientId.trim()},
          )) ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<List<OnlineTrackItem>> fetchOnlineTrending() async {
    try {
      final raw = await _commands.invokeMethod<List<Object?>>(
        'fetchOnlineTrending',
      );
      if (raw == null) return const <OnlineTrackItem>[];
      return raw
          .whereType<Map<Object?, Object?>>()
          .map(OnlineTrackItem.fromMap)
          .toList(growable: false);
    } catch (_) {
      return const <OnlineTrackItem>[];
    }
  }

  Future<List<OnlineTrackItem>> searchOnlineTracks(String query) async {
    try {
      final raw = await _commands.invokeMethod<List<Object?>>(
        'searchOnlineTracks',
        <String, Object?>{'query': query},
      );
      if (raw == null) return const <OnlineTrackItem>[];
      return raw
          .whereType<Map<Object?, Object?>>()
          .map(OnlineTrackItem.fromMap)
          .toList(growable: false);
    } catch (_) {
      return const <OnlineTrackItem>[];
    }
  }

  Future<bool> playOnlineTrack(OnlineTrackItem track) async {
    try {
      return (await _commands.invokeMethod<bool>(
            'playOnlineTrack',
            <String, Object?>{
              'onlineId': track.onlineId,
              'source': track.source,
              'streamUrl': track.streamUrl,
              'title': track.title,
              'artist': track.artist,
              'album': track.album,
              'durationMs': track.durationMs,
              'albumArtUri': track.albumArtUri,
            },
          )) ??
          false;
    } catch (_) {
      return false;
    }
  }

  // === Spotify Web API OAuth2 PKCE ===
  Future<bool> setSpotifyClientId(String clientId) async {
    try {
      return (await _commands.invokeMethod<bool>(
            'setSpotifyClientId',
            <String, Object?>{'clientId': clientId.trim()},
          )) ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> spotifyLogin() async {
    try {
      return (await _commands.invokeMethod<bool>('spotifyLogin')) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> spotifyDisconnect() async {
    try {
      await _commands.invokeMethod<void>('spotifyDisconnect');
    } catch (_) {}
  }

  Future<List<SpotifyPlaylistItem>> getSpotifyPlaylists() async {
    try {
      final raw = await _commands.invokeMethod<List<Object?>>(
        'getSpotifyPlaylists',
      );
      if (raw == null) return const <SpotifyPlaylistItem>[];
      return raw
          .whereType<Map<Object?, Object?>>()
          .map(SpotifyPlaylistItem.fromMap)
          .toList(growable: false);
    } catch (_) {
      return const <SpotifyPlaylistItem>[];
    }
  }

  Future<List<SpotifyTrackItem>> getSpotifyPlaylistTracks(
    String playlistId,
  ) async {
    try {
      final raw = await _commands.invokeMethod<List<Object?>>(
        'getSpotifyPlaylistTracks',
        <String, Object?>{'playlistId': playlistId},
      );
      if (raw == null) return const <SpotifyTrackItem>[];
      return raw
          .whereType<Map<Object?, Object?>>()
          .map(SpotifyTrackItem.fromMap)
          .toList(growable: false);
    } catch (_) {
      return const <SpotifyTrackItem>[];
    }
  }

  Future<(SpotifyPlaylistItem?, List<SpotifyTrackItem>, String?)>
  importSpotifyPlaylist(String urlOrId) async {
    try {
      final res = await _commands.invokeMethod<Map<Object?, Object?>>(
        'importSpotifyPlaylist',
        <String, Object?>{'url': urlOrId},
      );
      if (res == null) {
        return (null, const <SpotifyTrackItem>[], 'Пустой ответ от Spotify.');
      }
      if (res['status'] == 'success') {
        final plRaw = res['playlist'];
        final pl = plRaw is Map<Object?, Object?>
            ? SpotifyPlaylistItem.fromMap(plRaw)
            : null;
        final tracksRaw = res['tracks'];
        final tracks = tracksRaw is List<Object?>
            ? tracksRaw
                .whereType<Map<Object?, Object?>>()
                .map(SpotifyTrackItem.fromMap)
                .toList(growable: false)
            : const <SpotifyTrackItem>[];
        return (pl, tracks, null);
      }
      return (
        null,
        const <SpotifyTrackItem>[],
        res['message']?.toString() ?? 'Не удалось импортировать плейлист.',
      );
    } catch (e) {
      return (null, const <SpotifyTrackItem>[], 'Ошибка импорта Spotify.');
    }
  }

  Future<bool> removeSpotifyPlaylist(String playlistId) async {
    try {
      return (await _commands.invokeMethod<bool>(
            'removeSpotifyPlaylist',
            <String, Object?>{'playlistId': playlistId},
          )) ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<(bool, String?, String?)> playSpotifyTrack(
    SpotifyTrackItem track,
  ) async {
    try {
      final res = await _commands.invokeMethod<Map<Object?, Object?>>(
        'playSpotifyTrack',
        <String, Object?>{
          'title': track.title,
          'artist': track.artist,
          'durationMs': track.durationMs,
          'artworkUrl': track.artworkUrl,
        },
      );
      if (res != null && res['status'] == 'success') {
        return (true, res['source']?.toString(), null);
      }
      return (
        false,
        null,
        res?['message']?.toString() ?? 'Аудиопоток не найден.',
      );
    } catch (_) {
      return (false, null, 'Ошибка поиска аудиопотока.');
    }
  }

  // === Real MediaProjection Screen Sharing ===
  Future<bool> startScreenShare() async {
    try {
      return (await _commands.invokeMethod<bool>('startScreenShare')) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> stopScreenShare() async {
    try {
      await _commands.invokeMethod<void>('stopScreenShare');
    } catch (_) {}
  }

  Future<Uint8List?> getRemoteScreenFrame() async {
    try {
      return await _commands.invokeMethod<Uint8List>('getRemoteScreenFrame');
    } catch (_) {
      return null;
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
    playbackNotifier.dispose();
    positionMsNotifier.dispose();
    isPlayingNotifier.dispose();
    super.dispose();
  }
}

class AppUpdateInfo {
  const AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.tagName,
    required this.releaseNotes,
    this.downloadUrl,
    required this.htmlUrl,
    required this.hasUpdate,
  });

  final String currentVersion;
  final String latestVersion;
  final String tagName;
  final String releaseNotes;
  final String? downloadUrl;
  final String htmlUrl;
  final bool hasUpdate;

  factory AppUpdateInfo.fromMap(Map<Object?, Object?> map) {
    return AppUpdateInfo(
      currentVersion: (map['currentVersion'] as String?) ?? '0.3 alpha',
      latestVersion: (map['latestVersion'] as String?) ?? '',
      tagName: (map['tagName'] as String?) ?? '',
      releaseNotes: (map['releaseNotes'] as String?) ?? '',
      downloadUrl: map['downloadUrl'] as String?,
      htmlUrl: (map['htmlUrl'] as String?) ?? '',
      hasUpdate: (map['hasUpdate'] as bool?) ?? false,
    );
  }
}

class OnlineTrackItem {
  const OnlineTrackItem({
    required this.trackKey,
    required this.onlineId,
    required this.title,
    required this.artist,
    required this.album,
    required this.durationMs,
    required this.durationLabel,
    this.albumArtUri,
    required this.streamUrl,
    required this.source,
    required this.qualityLabel,
  });

  final String trackKey;
  final String onlineId;
  final String title;
  final String artist;
  final String album;
  final int durationMs;
  final String durationLabel;
  final String? albumArtUri;
  final String streamUrl;
  final String source;
  final String qualityLabel;

  factory OnlineTrackItem.fromMap(Map<Object?, Object?> map) {
    return OnlineTrackItem(
      trackKey: (map['trackKey'] as String?) ?? '',
      onlineId: (map['onlineId'] as String?) ?? '',
      title: (map['title'] as String?) ?? '',
      artist: (map['artist'] as String?) ?? '',
      album: (map['album'] as String?) ?? '',
      durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
      durationLabel: (map['durationLabel'] as String?) ?? '0:00',
      albumArtUri: map['albumArtUri'] as String?,
      streamUrl: (map['streamUrl'] as String?) ?? '',
      source: (map['source'] as String?) ?? 'audius',
      qualityLabel: (map['qualityLabel'] as String?) ?? 'AUDIUS · STREAM',
    );
  }
}

class SpotifyPlaylistItem {
  const SpotifyPlaylistItem({
    required this.id,
    required this.name,
    required this.trackCount,
    this.imageUrl,
  });

  final String id;
  final String name;
  final int trackCount;
  final String? imageUrl;

  factory SpotifyPlaylistItem.fromMap(Map<Object?, Object?> map) {
    return SpotifyPlaylistItem(
      id: (map['id'] as String?) ?? '',
      name: (map['name'] as String?) ?? '',
      trackCount: (map['trackCount'] as num?)?.toInt() ?? 0,
      imageUrl: map['imageUrl'] as String?,
    );
  }
}

class SpotifyTrackItem {
  const SpotifyTrackItem({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.durationMs,
    required this.durationLabel,
    this.artworkUrl,
    this.previewUrl,
  });

  final String id;
  final String title;
  final String artist;
  final String album;
  final int durationMs;
  final String durationLabel;
  final String? artworkUrl;
  final String? previewUrl;

  factory SpotifyTrackItem.fromMap(Map<Object?, Object?> map) {
    return SpotifyTrackItem(
      id: (map['id'] as String?) ?? '',
      title: (map['title'] as String?) ?? '',
      artist: (map['artist'] as String?) ?? '',
      album: (map['album'] as String?) ?? '',
      durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
      durationLabel: (map['durationLabel'] as String?) ?? '0:00',
      artworkUrl: map['artworkUrl'] as String?,
      previewUrl: map['previewUrl'] as String?,
    );
  }
}
