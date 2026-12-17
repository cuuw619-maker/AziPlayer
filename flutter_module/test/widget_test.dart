import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:azi_flutter_module/bridge/azi_bridge.dart';
import 'package:azi_flutter_module/main.dart';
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

  test('formatDurationMs formats m:ss cleanly', () {
    expect(formatDurationMs(0), '0:00');
    expect(formatDurationMs(65000), '1:05');
    expect(formatDurationMs(195000), '3:15');
  });

  test('AziPlayerState parses bridge map cleanly including accentPalette and sortOrder', () {
    final state = AziPlayerState.fromMap({
      'authMode': 'guest',
      'darkTheme': true,
      'accentPalette': 'cobalt',
      'sortOrder': 'artist',
      'hasAudioPermission': true,
      'favoriteTrackKeys': ['10'],
      'tracks': [
        {
          'trackKey': '10',
          'title': 'Midnight Gold',
          'artist': 'Azi',
          'album': 'Obsidian',
          'durationMs': 125000,
          'durationLabel': '2:05',
          'albumArtUri': null,
        }
      ],
      'playback': {
        'currentTrackKey': '10',
        'isPlaying': true,
        'positionMs': 15000,
        'durationMs': 125000,
        'shuffleEnabled': false,
        'repeatMode': 0,
        'hasActiveQueue': true,
      },
    });

    expect(state.isAuthenticated, isTrue);
    expect(state.isGuest, isTrue);
    expect(state.accentPalette, 'cobalt');
    expect(state.sortOrder, 'artist');
    expect(state.tracks.length, 1);
    expect(state.tracks.first.title, 'Midnight Gold');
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
    expect(find.text('Продолжить как гость'), findsOneWidget);
  });

  testWidgets('Guest Library shows Песни and Настройки bottom tabs and switches', (tester) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(commandsChannel, (call) async {
      if (call.method == 'getInitialState') {
        return <String, Object?>{
          'authMode': 'guest',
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
    expect(find.text('Настройки'), findsOneWidget);
    expect(find.text('Monochrome Pulse'), findsOneWidget);

    await tester.tap(find.text('Настройки'));
    await tester.pumpAndSettle();

    expect(find.text('Тема оформления'), findsOneWidget);
    expect(find.text('Акцентный цвет'), findsOneWidget);
    expect(find.text('Платина'), findsOneWidget);
  });

  test('AziPlayerState reads googleSignInAvailable flag', () {
    final disabled = AziPlayerState.fromMap({
      'authMode': 'none',
      'googleSignInAvailable': false,
    });
    expect(disabled.googleSignInAvailable, isFalse);
  });
}
