import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:azi_flutter_module/bridge/azi_bridge.dart';
import 'package:azi_flutter_module/main.dart';
import 'package:azi_flutter_module/services/azi_crash_shield.dart';
import 'package:azi_flutter_module/theme/azi_studio_theme.dart';
import 'package:azi_flutter_module/theme/azi_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel commandsChannel = MethodChannel('com.azi.player/commands');
  const MethodChannel eventsChannel = MethodChannel('com.azi.player/events');

  setUp(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(commandsChannel, (call) async {
      if (call.method == 'getInitialState') {
        return <String, Object?>{
          'authMode': 'none',
          'darkTheme': true,
          'accentPalette': 'platinum',
          'sortOrder': 'title',
          'hasAudioPermission': false,
          'favoriteTrackKeys': <String>[],
          'tracks': <Object?>[],
        };
      }
      return true;
    });
    messenger.setMockMethodCallHandler(eventsChannel, (call) async => null);
  });

  tearDown(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(commandsChannel, null);
    messenger.setMockMethodCallHandler(eventsChannel, null);
  });

  test('formatDurationMs and formatRemainingMs format track timers cleanly', () {
    expect(formatDurationMs(0), '0:00');
    expect(formatDurationMs(65000), '1:05');
    expect(formatDurationMs(195000), '3:15');
    expect(formatRemainingMs(113000, 160000), '-0:47');
  });

  test('AziPlayerState parses profile, badges, admin flag, and track quality', () {
    final state = AziPlayerState.fromMap({
      'authMode': 'google',
      'currentUid': 'u_1',
      'userEmail': 'leonidleon582@gmail.com',
      'isChiefAdmin': true,
      'profileStatus': 'ready',
      'darkTheme': true,
      'accentPalette': 'cobalt',
      'sortOrder': 'artist',
      'hasAudioPermission': true,
      'favoriteTrackKeys': ['10'],
      'myProfile': {
        'uid': 'u_1',
        'displayName': 'Leonid',
        'primaryNickname': 'leonid_azi',
        'extraNicknames': ['azi_boss'],
        'badges': ['admin', 'listener_100'],
        'badgeDetails': [
          {
            'badgeId': 'admin',
            'title': 'Главный администратор',
            'description': 'Создатель и модератор',
            'iconKey': 'shield_crown',
          },
        ],
        'isAdmin': true,
        'bannerKind': 'none',
        'fullListensCount': 100,
      },
      'tracks': [
        {
          'trackKey': '10',
          'title': 'herons',
          'artist': 'ONDA ANDAR',
          'album': 'Тюль на лице, мишень пробита',
          'durationMs': 160000,
          'durationLabel': '2:40',
          'albumArtUri': null,
          'qualityLabel': 'FLAC · 980 kbps',
        }
      ],
      'playback': {
        'currentTrackKey': '10',
        'isPlaying': true,
        'positionMs': 113000,
        'durationMs': 160000,
        'shuffleEnabled': false,
        'repeatMode': 0,
        'hasActiveQueue': true,
        'disqualifiedBySkip': false,
      },
    });

    expect(state.isAuthenticated, isTrue);
    expect(state.isGoogleUser, isTrue);
    expect(state.isChiefAdmin, isTrue);
    expect(state.myProfile?.handleLabel, '@leonid_azi');
    expect(state.myProfile?.fullListensCount, 100);
    expect(state.accentPalette, 'cobalt');
    expect(state.sortOrder, 'artist');
    expect(state.tracks.first.qualityLabel, 'FLAC · 980 kbps');
    expect(state.favoriteTrackKeys.contains('10'), isTrue);
  });

  test('AziAccentPalette maps 7 muted presets and legacy ids with platinum fallback', () {
    expect(AziAccentPalette.values.length, 7);
    expect(AziAccentPalette.fromId('platinum'), AziAccentPalette.platinum);
    expect(AziAccentPalette.fromId('champagne'), AziAccentPalette.champagne);
    expect(AziAccentPalette.fromId('rosewood'), AziAccentPalette.rosewood);
    expect(AziAccentPalette.fromId('indigo'), AziAccentPalette.indigo);
    expect(AziAccentPalette.fromId('slate'), AziAccentPalette.slate);
    expect(AziAccentPalette.fromId('sage'), AziAccentPalette.sage);
    expect(AziAccentPalette.fromId('emerald'), AziAccentPalette.emerald);
    expect(AziAccentPalette.fromId('amber'), AziAccentPalette.champagne);
    expect(AziAccentPalette.fromId('crimson'), AziAccentPalette.rosewood);
    expect(AziAccentPalette.fromId('fuchsia'), AziAccentPalette.rosewood);
    expect(AziAccentPalette.fromId('lavender'), AziAccentPalette.indigo);
    expect(AziAccentPalette.fromId('cobalt'), AziAccentPalette.slate);
    expect(AziAccentPalette.fromId('azure'), AziAccentPalette.slate);
    expect(AziAccentPalette.fromId('mint'), AziAccentPalette.emerald);
    expect(AziAccentPalette.fromId('unknown'), AziAccentPalette.platinum);
  });

  testWidgets('AziPlayerApp shows AuthScreen initially', (tester) async {
    final controller = AziBridgeController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(AziPlayerApp(controller: controller));
    await tester.pump();

    expect(find.text('Azi Player'), findsOneWidget);
    expect(find.text('Войти через Google'), findsOneWidget);
    expect(find.text('Продолжить без аккаунта'), findsOneWidget);
  });

  testWidgets('Guest Library shows 4 tabs, working Functions lab, and 7+1 color circles', (tester) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(commandsChannel, (call) async {
      if (call.method == 'getInitialState') {
        return <String, Object?>{
          'authMode': 'guest',
          'profileStatus': 'guest',
          'darkTheme': true,
          'accentPalette': 'platinum',
          'sortOrder': 'title',
          'hasAudioPermission': true,
          'rustLoaded': true,
          'favoriteTrackKeys': <String>[],
          'pluginsJson': '[]',
          'tracks': <Object?>[
            {
              'trackKey': '1',
              'title': 'Monochrome Pulse',
              'artist': 'Azi',
              'album': 'Core',
              'durationMs': 180000,
              'durationLabel': '3:00',
              'albumArtUri': null,
              'qualityLabel': 'MP3 · 320 kbps',
            }
          ],
        };
      }
      return true;
    });

    final controller = AziBridgeController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(AziPlayerApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('Песни'), findsWidgets);
    expect(find.text('Чат'), findsWidgets);
    expect(find.text('Профиль'), findsWidgets);
    expect(find.text('Настройки'), findsWidgets);
    expect(find.text('Monochrome Pulse'), findsOneWidget);

    await tester.tap(find.text('Чат').last);
    await tester.pumpAndSettle();

    expect(find.text('Защищённый мессенджер'), findsOneWidget);

    await tester.tap(find.text('Профиль').last);
    await tester.pumpAndSettle();

    expect(find.text('Гостевой режим'), findsOneWidget);

    await tester.tap(find.text('Настройки').last);
    await tester.pumpAndSettle();

    expect(find.text('Функции'), findsOneWidget);
    expect(find.text('Нормализация громкости'), findsOneWidget);
    expect(find.text('Пропуск тишины'), findsOneWidget);

    final settingsScroll = find
        .descendant(
          of: find.byKey(const PageStorageKey<String>('settings_tab_list')),
          matching: find.byType(Scrollable),
        )
        .first;
    expect(
      tester.widget<Scrollable>(settingsScroll).axisDirection,
      AxisDirection.down,
    );

    final settingsGutter = Offset(
      tester.getTopLeft(settingsScroll).dx + 10,
      tester.getCenter(settingsScroll).dy,
    );
    final viewportTop = tester.getTopLeft(settingsScroll).dy;
    final viewportBottom = tester.getBottomLeft(settingsScroll).dy;
    Future<void> scrollSettingsTo(Finder target) async {
      for (var step = 0; step < 30; step++) {
        if (target.evaluate().isNotEmpty) {
          final rect = tester.getRect(target.first);
          if (rect.top >= viewportTop && rect.bottom <= viewportBottom) {
            return;
          }
        }
        await tester.dragFrom(settingsGutter, const Offset(0, -240));
        await tester.pumpAndSettle();
      }
    }

    await scrollSettingsTo(find.text('Визуализатор спектра'));
    expect(find.text('Визуализатор спектра'), findsOneWidget);

    await scrollSettingsTo(find.text('Сдвиг таймингов текста'));
    expect(find.text('Сдвиг таймингов текста'), findsOneWidget);

    await scrollSettingsTo(find.text('Звук и эквалайзер'));
    expect(find.text('Звук и эквалайзер'), findsOneWidget);

    await scrollSettingsTo(find.text('Таймер сна'));
    expect(find.text('Таймер сна'), findsOneWidget);

    await scrollSettingsTo(find.text('Цвет акцента'));
    expect(find.text('Цвет акцента'), findsOneWidget);
    // 7 cohesive muted preset circles + 8th pencil custom color button, with no visible text names.
    expect(AziAccentPalette.values.length, 7);
    await scrollSettingsTo(find.bySemanticsLabel('Свой цвет акцента'));
    for (final palette in AziAccentPalette.values) {
      expect(find.text(palette.label), findsNothing);
      expect(find.bySemanticsLabel(palette.label), findsOneWidget);
    }
    expect(find.bySemanticsLabel('Свой цвет акцента'), findsOneWidget);
  });

  test('prefetchLyricsAround preloads [-1, 0, +1, +2] window with LRU cache', () async {
    final requestedTitles = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(commandsChannel, (call) async {
      if (call.method == 'fetchTrackLyrics') {
        final args = call.arguments as Map<Object?, Object?>;
        final title = (args['title'] as String?) ?? '';
        requestedTitles.add(title);
        return <String, Object?>{
          'ok': true,
          'sourceTrack': title,
          'sourceArtist': 'Artist',
          'parsedJson':
              '{"mode":"line","lines":[{"startMs":1000,"endMs":3000,"text":"Line $title","words":[]}]}',
        };
      }
      return true;
    });

    final controller = AziBridgeController();
    addTearDown(controller.dispose);

    const queue = <AudioTrackItem>[
      AudioTrackItem(trackKey: 't0', title: 'T0', artist: 'A', album: '', durationMs: 100000, durationLabel: '1:40'),
      AudioTrackItem(trackKey: 't1', title: 'T1', artist: 'A', album: '', durationMs: 100000, durationLabel: '1:40'),
      AudioTrackItem(trackKey: 't2', title: 'T2', artist: 'A', album: '', durationMs: 100000, durationLabel: '1:40'),
      AudioTrackItem(trackKey: 't3', title: 'T3', artist: 'A', album: '', durationMs: 100000, durationLabel: '1:40'),
      AudioTrackItem(trackKey: 't4', title: 'T4', artist: 'A', album: '', durationMs: 100000, durationLabel: '1:40'),
    ];

    controller.prefetchLyricsAround(queue[1], queue: queue);
    await Future<void>.delayed(Duration.zero);

    expect(requestedTitles.toSet(), <String>{'T0', 'T1', 'T2', 'T3'});
    expect(controller.peekCachedLyrics('t2')?.lines.first.text, 'Line T2');

    // Second call hits cache with zero extra network calls.
    controller.prefetchLyricsAround(queue[1], queue: queue);
    await Future<void>.delayed(Duration.zero);
    expect(requestedTitles.length, 4);
  });

  test('AziPlayerState reads googleSignInAvailable flag and SyncLRC lyrics', () {
    final disabled = AziPlayerState.fromMap({
      'authMode': 'none',
      'googleSignInAvailable': false,
    });
    expect(disabled.googleSignInAvailable, isFalse);

    final lyrics = SyncLrcLyrics.fromBridgeMap({
      'ok': true,
      'sourceTrack': 'herons',
      'sourceArtist': 'ONDA ANDAR',
      'parsedJson':
          '{"mode":"karaoke","lines":[{"startMs":1000,"endMs":2500,"text":"hello world","words":[{"text":"hello","startMs":1000,"endMs":1600},{"text":"world","startMs":1600,"endMs":2500}]}]}',
    });
    expect(lyrics.ok, isTrue);
    expect(lyrics.mode, 'karaoke');
    expect(lyrics.lines.first.words.length, 2);
    expect(lyrics.lines.first.words.last.text, 'world');
  });

  test('AziPlayerState parses active and incoming E2EE voice calls', () {
    final state = AziPlayerState.fromMap({
      'authMode': 'google',
      'currentUid': 'u_1',
      'callMuted': true,
      'callSpeaker': true,
      'callFingerprint': '112233-445566-778899',
      'callDurationSec': 42,
      'activeCall': {
        'callId': 'call_123',
        'chatId': 'chat_1',
        'callerUid': 'u_1',
        'calleeUid': 'u_2',
        'peerUid': 'u_2',
        'peerDisplayName': 'Alex',
        'peerNickname': 'alex',
        'status': 'active',
        'isCaller': true,
      },
      'incomingCall': {
        'callId': 'call_999',
        'chatId': 'chat_2',
        'callerUid': 'u_3',
        'calleeUid': 'u_1',
        'peerUid': 'u_3',
        'peerDisplayName': 'Maria',
        'status': 'ringing',
        'isCaller': false,
      },
    });

    expect(state.callMuted, isTrue);
    expect(state.callSpeaker, isTrue);
    expect(state.callFingerprint, '112233-445566-778899');
    expect(state.callDurationSec, 42);
    expect(state.activeCall?.callId, 'call_123');
    expect(state.activeCall?.isActive, isTrue);
    expect(state.activeCall?.isRinging, isFalse);
    expect(state.activeCall?.isEnded, isFalse);
    expect(state.activeCall?.peerNickname, 'alex');
    expect(state.incomingCall?.callId, 'call_999');
    expect(state.incomingCall?.isRinging, isTrue);
    expect(state.incomingCall?.isActive, isFalse);

    final endedCall = VoiceCallItem.fromMap({
      'callId': 'call_ended',
      'chatId': 'chat_1',
      'callerUid': 'u_1',
      'calleeUid': 'u_2',
      'peerUid': 'u_2',
      'peerDisplayName': 'Alex',
      'status': 'ended',
    });
    expect(endedCall.isEnded, isTrue);
    expect(endedCall.isActive, isFalse);
    expect(endedCall.isRinging, isFalse);
  });

  test('PluginItem and ShaderPluginOverrides parse declarative JSON safely', () {
    final parsed = PluginItem.parseListJson(
      '[{"id":"neon_glow","name":"Неон","version":"1.0.0","author":"User","category":"shader","enabled":true,"description":"GLSL preset","configJson":"{\\"glowIntensity\\":1.2}"}]',
    );
    expect(parsed.length, 1);
    expect(parsed.first.id, 'neon_glow');
    expect(parsed.first.categoryLabel, 'Шейдер');
    expect(parsed.first.enabled, isTrue);

    final shader = ShaderPluginOverrides.fromJson(
      '{"glowIntensity":1.15,"speedMultiplier":0.7,"vignetteStrength":0.4}',
    );
    expect(shader.glowIntensity, closeTo(1.15, 0.001));
    expect(shader.speedMultiplier, closeTo(0.7, 0.001));
    expect(shader.vignetteStrength, closeTo(0.4, 0.001));

    expect(PluginItem.parseListJson(null), isEmpty);
    expect(PluginItem.parseListJson('[]'), isEmpty);
    expect(PluginItem.defaultTemplates, isEmpty);
    final filtered = PluginItem.parseListJson(
      '[{"id":"legacy","name":"Old","category":"shader","builtIn":true,"configJson":"{}"},{"id":"user_1","name":"Custom","category":"audio","builtIn":false,"configJson":"{}"}]',
    );
    expect(filtered.length, 1);
    expect(filtered.first.id, 'user_1');
  });

  test('SyncLrcLyrics.fromRawText parses enhanced LRC, SRT, WebVTT, and JSON', () {
    final lrc = SyncLrcLyrics.fromRawText(
      '[00:01.00]<00:01.00>hel<00:01.30>lo <00:01.60>world',
    );
    expect(lrc.ok, isTrue);
    expect(lrc.lines.length, 1);
    expect(lrc.lines.first.words.length, 3);
    expect(lrc.lines.first.words[0].text, 'hel');
    expect(lrc.lines.first.words[1].text, 'lo');
    expect(lrc.lines.first.words[1].spaceBefore, isFalse);
    expect(lrc.lines.first.words[2].text, 'world');
    expect(lrc.lines.first.words[2].spaceBefore, isTrue);

    final srt = SyncLrcLyrics.fromRawText(
      '1\n00:00:02,000 --> 00:00:05,500\nFirst line\n\n2\n00:00:06,000 --> 00:00:09,000\nSecond line',
    );
    expect(srt.lines.length, 2);
    expect(srt.lines.first.startMs, 2000);
    expect(srt.lines.first.endMs, 5500);
    expect(srt.lines.last.text, 'Second line');

    final vtt = SyncLrcLyrics.fromRawText(
      'WEBVTT\n\n00:00:01.250 --> 00:00:03.750\nCaption one',
    );
    expect(vtt.lines.length, 1);
    expect(vtt.lines.first.startMs, 1250);
    expect(vtt.lines.first.endMs, 3750);
    expect(vtt.lines.first.text, 'Caption one');

    final jsonLyrics = SyncLrcLyrics.fromRawText(
      '{"mode":"karaoke","lines":[{"startMs":500,"endMs":1500,"text":"hi there","words":[{"text":"hi","startMs":500,"endMs":900,"spaceBefore":false},{"text":"there","startMs":900,"endMs":1500,"spaceBefore":true}]}]}',
    );
    expect(jsonLyrics.mode, 'karaoke');
    expect(jsonLyrics.lines.first.words.length, 2);
    expect(jsonLyrics.lines.first.words.last.spaceBefore, isTrue);
  });

  test('SyncLrcLyrics.fromRawText handles plain, syncedLyrics, nested, and malformed JSON', () {
    final plainJson = SyncLrcLyrics.fromRawText(
      r'{"plain":"(ken)\n\nАляска куртка, мы выглядим так круто\nНа ней норковая шуба"}',
    );
    expect(plainJson.ok, isTrue);
    expect(plainJson.mode, 'plain');
    expect(plainJson.lines.length, 3);
    expect(plainJson.lines.first.text, '(ken)');
    expect(plainJson.lines[1].text, 'Аляска куртка, мы выглядим так круто');
    expect(plainJson.lines.every((l) => l.words.isEmpty), isTrue);

    final nestedJson = SyncLrcLyrics.fromRawText(
      r'{"data":{"plainLyrics":"First verse\nSecond verse"}}',
    );
    expect(nestedJson.ok, isTrue);
    expect(nestedJson.mode, 'plain');
    expect(nestedJson.lines.length, 2);

    final syncedInsideJson = SyncLrcLyrics.fromRawText(
      r'{"syncedLyrics":"[00:02.00]Line A\n[00:05.00]Line B","plain":"Line A\nLine B"}',
    );
    expect(syncedInsideJson.ok, isTrue);
    expect(syncedInsideJson.mode, 'synced');
    expect(syncedInsideJson.lines.length, 2);
    expect(syncedInsideJson.lines.first.startMs, 2000);

    final malformedJson = SyncLrcLyrics.fromRawText(
      r'{"plain":"Первая строка\nВторая строка\пТретья строка"}',
    );
    expect(malformedJson.ok, isTrue);
    expect(malformedJson.mode, 'plain');
    expect(malformedJson.lines.length, 3);
    expect(malformedJson.lines.last.text, 'пТретья строка');
  });

  test('AziEqPresetInfo exposes 8 valid presets matching flat defaults', () {
    expect(AziEqPresetInfo.presets.length, 8);
    expect(AziEqPresetInfo.presets.first.id, 'flat');
    expect(AziEqPresetInfo.presets.first.bassBoost, 0);
    final ids = AziEqPresetInfo.presets.map((p) => p.id).toSet();
    expect(ids.length, 8);
    for (final preset in AziEqPresetInfo.presets) {
      expect(preset.bandsDb.length, 5);
      expect(preset.bassBoost, inInclusiveRange(0, 1000));
      for (final db in preset.bandsDb) {
        expect(db, inInclusiveRange(-12.0, 12.0));
      }
    }
  });

  test('AziPlayerState parses audio effects, sleep timer, shader mode, and track stats', () {
    final state = AziPlayerState.fromMap({
      'authMode': 'guest',
      'playback': {
        'currentTrackKey': '42',
        'isPlaying': true,
        'positionMs': 12000,
        'durationMs': 180000,
        'playbackSpeed': 1.25,
        'playbackPitch': 0.9,
      },
      'eqEnabled': true,
      'eqPresetId': 'bass_boost',
      'eqBandsDb': [4.0, 2.5, 0.0, 1.0, 2.0],
      'bassBoostStrength': 650,
      'sleepTimerRemainingSec': 900,
      'sleepTimerEndOfTrack': false,
      'shaderMode': 'impeller',
      'trackStats': {
        '42': {
          'playCount': 7,
          'lastPlayedMs': 1700000000000,
        },
      },
    });

    expect(state.playback.playbackSpeed, closeTo(1.25, 0.001));
    expect(state.playback.playbackPitch, closeTo(0.9, 0.001));
    expect(state.eqEnabled, isTrue);
    expect(state.eqPresetId, 'bass_boost');
    expect(state.eqBandsDb, [4.0, 2.5, 0.0, 1.0, 2.0]);
    expect(state.bassBoostStrength, 650);
    expect(state.sleepTimerRemainingSec, 900);
    expect(state.sleepTimerEndOfTrack, isFalse);
    expect(state.shaderMode, 'impeller');
    expect(state.trackStats['42']?.playCount, 7);
    expect(state.trackStats['42']?.lastPlayedMs, 1700000000000);
  });

  test('SyncLrcLyrics.fromRawText marks parenthesized background vocals and overlaps', () {
    final lrc = SyncLrcLyrics.fromRawText(
      '[00:01.00]<00:01.00>lead <00:01.50>(back <00:01.90>vocal)\n[00:02.00](echo line)',
    );
    expect(lrc.ok, isTrue);
    expect(lrc.mode, 'karaoke');
    expect(lrc.lines.length, 2);
    expect(lrc.lines.first.isBackground, isFalse);
    expect(lrc.lines.first.words[0].isBackground, isFalse);
    expect(lrc.lines.first.words[1].isBackground, isTrue);
    expect(lrc.lines.first.words[2].isBackground, isTrue);
    expect(lrc.lines.last.isBackground, isTrue);

    final jsonOverlap = SyncLrcLyrics.fromRawText(
      '{"mode":"karaoke","lines":[{"startMs":1000,"endMs":4000,"text":"first","words":[{"text":"a","startMs":1000,"endMs":2600},{"text":"(b)","startMs":1800,"endMs":3200}]},{"startMs":2200,"endMs":4500,"text":"(parallel)","words":[]}]}',
    );
    expect(jsonOverlap.ok, isTrue);
    expect(jsonOverlap.lines.length, 2);
    expect(jsonOverlap.lines.first.words.first.endMs, greaterThan(jsonOverlap.lines.first.words.last.startMs));
    expect(jsonOverlap.lines.first.words.last.isBackground, isTrue);
    expect(jsonOverlap.lines.last.isBackground, isTrue);
  });

  test('AziStudioAccent clamps custom colors into muted #RRGGBB studio shades', () {
    final neon = const Color(0xFFFF0033);
    final mutedHex = AziStudioAccent.toMutedHex(neon);
    expect(AziStudioAccent.isCustomHex(mutedHex), isTrue);
    expect(AziStudioAccent.isCustomHex('platinum'), isFalse);
    expect(AziStudioAccent.isCustomHex('#zzz'), isFalse);

    final parsed = AziStudioAccent.parseHex(mutedHex);
    expect(parsed, isNotNull);
    final hsl = HSLColor.fromColor(parsed!);
    expect(hsl.saturation, inInclusiveRange(0.13, 0.35));
    expect(hsl.lightness, inInclusiveRange(0.55, 0.77));
    expect(AziStudioAccent.parseHex('invalid'), isNull);
  });

  test('AziPlayerState parses 0.3 alpha DSP, lyrics, updater, Spotify, and screen share fields', () {
    final state = AziPlayerState.fromMap({
      'authMode': 'google',
      'loudnessNormEnabled': true,
      'skipSilenceEnabled': true,
      'crossfadeSec': 6,
      'virtualizerStrength': 420,
      'reverbPreset': 3,
      'sleepFadeSec': 15,
      'visualizerEnabled': false,
      'reactiveCoverEnabled': false,
      'lyricsOffsetMs': -750,
      'lyricsFontScale': 1.2,
      'appVersion': '0.3 alpha',
      'spotifyConnected': true,
      'callScreenSharing': true,
      'remoteScreenActive': true,
    });

    expect(state.loudnessNormEnabled, isTrue);
    expect(state.skipSilenceEnabled, isTrue);
    expect(state.crossfadeSec, 6);
    expect(state.virtualizerStrength, 420);
    expect(state.reverbPreset, 3);
    expect(state.sleepFadeSec, 15);
    expect(state.visualizerEnabled, isFalse);
    expect(state.reactiveCoverEnabled, isFalse);
    expect(state.lyricsOffsetMs, -750);
    expect(state.lyricsFontScale, closeTo(1.2, 0.001));
    expect(state.appVersion, '0.3 alpha');
    expect(state.spotifyConnected, isTrue);
    expect(state.callScreenSharing, isTrue);
    expect(state.remoteScreenActive, isTrue);
  });

  testWidgets('Crash Shield intercepts errors and renders recovery overlay', (tester) async {
    final controller = AziBridgeController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(AziPlayerApp(controller: controller));
    await tester.pump();

    AziCrashShield.instance.recordError(
      source: 'rust.test',
      message: 'Simulated panic in test',
      stackTrace: '#0 test',
    );
    await tester.pump();

    expect(find.text('Перехвачен сбой'), findsOneWidget);
    expect(find.text('Источник: Rust-ядро'), findsOneWidget);
    expect(find.text('Отключить плагины (Безопасный режим)'), findsOneWidget);

    AziCrashShield.instance.dismiss();
    await tester.pump();
    expect(find.text('Перехвачен сбой'), findsNothing);
  });
}
