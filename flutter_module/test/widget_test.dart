import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:azi_flutter_module/bridge/azi_bridge.dart';
import 'package:azi_flutter_module/main.dart';
import 'package:azi_flutter_module/services/azi_crash_shield.dart';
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

  test('AziAccentPalette maps curated palette ids and falls back to platinum', () {
    expect(AziAccentPalette.fromId('champagne'), AziAccentPalette.champagne);
    expect(AziAccentPalette.fromId('crimson'), AziAccentPalette.crimson);
    expect(AziAccentPalette.fromId('cobalt'), AziAccentPalette.cobalt);
    expect(AziAccentPalette.fromId('emerald'), AziAccentPalette.emerald);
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

  testWidgets('Guest Library shows Песни and Профиль bottom tabs and switches', (tester) async {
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
    expect(find.text('Плагины'), findsWidgets);
    expect(find.text('Профиль'), findsWidgets);
    expect(find.text('Monochrome Pulse'), findsOneWidget);

    await tester.tap(find.text('Плагины').last);
    await tester.pumpAndSettle();

    expect(find.text('Создать плагин'), findsOneWidget);
    expect(find.text('Тёплый студийный свет'), findsOneWidget);

    await tester.tap(find.text('Чат').last);
    await tester.pumpAndSettle();

    expect(find.text('Защищённый мессенджер'), findsOneWidget);

    await tester.tap(find.text('Профиль').last);
    await tester.pumpAndSettle();

    expect(find.text('Гостевой режим'), findsOneWidget);
    expect(find.text('Оформление и библиотека'), findsOneWidget);
    expect(find.text('Платина'), findsOneWidget);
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
