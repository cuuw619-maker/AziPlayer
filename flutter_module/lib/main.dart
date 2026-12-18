import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' as compat;

import 'bridge/azi_bridge.dart';
import 'screens/auth_screen.dart';
import 'screens/library_screen.dart';
import 'services/azi_crash_shield.dart';
import 'services/azi_rust_service.dart';
import 'theme/azi_studio_theme.dart';
import 'theme/azi_theme.dart';
import 'widgets/azi_studio_ui.dart';

void main() {
  runZonedGuarded<void>(
    () {
      WidgetsFlutterBinding.ensureInitialized();
      AziCrashShield.instance.install();
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      unawaited(AziRustService.instance.ensureInit());
      runApp(const AziPlayerApp());
    },
    (Object error, StackTrace stack) {
      AziCrashShield.instance.recordError(
        source: 'dart.zone',
        message: error.toString(),
        stackTrace: stack.toString(),
        fatal: true,
      );
    },
  );
}

class AziPlayerApp extends StatefulWidget {
  const AziPlayerApp({super.key, this.controller});

  final AziBridgeController? controller;

  @override
  State<AziPlayerApp> createState() => _AziPlayerAppState();
}

class _AziPlayerAppState extends State<AziPlayerApp> {
  late final AziBridgeController _bridge;
  late final bool _ownsController;
  bool? _lastDarkTheme;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _bridge = widget.controller ?? AziBridgeController();
  }

  @override
  void dispose() {
    if (_ownsController) {
      _bridge.dispose();
    }
    super.dispose();
  }

  void _syncSystemUi(bool dark) {
    if (_lastDarkTheme == dark) return;
    _lastDarkTheme = dark;
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: const Color(0x00000000),
        systemNavigationBarColor: const Color(0x00000000),
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        systemNavigationBarIconBrightness:
            dark ? Brightness.light : Brightness.dark,
        systemNavigationBarDividerColor: const Color(0x00000000),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[_bridge, AziCrashShield.instance]),
      builder: (context, _) {
        final state = _bridge.state;
        final accent = AziStudioAccent.fromId(state.accentPalette);
        final themeData = AziStudioThemeData.build(
          isDark: state.darkTheme,
          accentPalette: accent,
        );
        final activeCrash = AziCrashShield.instance.activeReport;
        final generation = AziCrashShield.instance.resetGeneration;
        _syncSystemUi(state.darkTheme);

        final legacyPalette = AziAccentPalette.fromId(state.accentPalette);
        final legacyTheme = state.darkTheme
            ? AziTheme.dark(legacyPalette)
            : AziTheme.light(legacyPalette);

        return AziStudioTheme(
          data: themeData,
          child: WidgetsApp(
            title: 'Azi Player',
            debugShowCheckedModeBanner: false,
            color: themeData.colors.background,
            textStyle: themeData.typography.body,
            localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
              compat.DefaultMaterialLocalizations.delegate,
              DefaultWidgetsLocalizations.delegate,
            ],
            pageRouteBuilder: <T>(RouteSettings settings, WidgetBuilder builder) {
              return PageRouteBuilder<T>(
                settings: settings,
                transitionDuration: const Duration(milliseconds: 280),
                reverseTransitionDuration: const Duration(milliseconds: 220),
                pageBuilder: (context, animation, secondaryAnimation) =>
                    compat.Theme(
                  data: legacyTheme,
                  child: compat.Material(
                    type: compat.MaterialType.transparency,
                    child: builder(context),
                  ),
                ),
                transitionsBuilder:
                    (context, animation, secondaryAnimation, child) {
                  final curved = CurvedAnimation(
                    parent: animation,
                    curve: AziSprings.smoothOut,
                  );
                  return FadeTransition(opacity: curved, child: child);
                },
              );
            },
            home: Directionality(
              textDirection: TextDirection.ltr,
              child: compat.Theme(
                data: legacyTheme,
                child: compat.Material(
                  type: compat.MaterialType.transparency,
                  child: ColoredBox(
                    color: themeData.colors.background,
                    child: Stack(
                      fit: StackFit.expand,
                      children: <Widget>[
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 300),
                          switchInCurve: const Interval(
                            0.28,
                            1.0,
                            curve: Curves.easeOutCubic,
                          ),
                          switchOutCurve: const Interval(
                            0.0,
                            0.32,
                            curve: Curves.easeInCubic,
                          ),
                          transitionBuilder: (child, animation) =>
                              FadeTransition(opacity: animation, child: child),
                          child: state.isAuthenticated
                              ? LibraryScreen(
                                  key: ValueKey<String>('library_$generation'),
                                  bridge: _bridge,
                                )
                              : AuthScreen(
                                  key: ValueKey<String>('auth_$generation'),
                                  bridge: _bridge,
                                ),
                        ),
                        if (activeCrash != null)
                          Positioned.fill(
                            child: AziCrashShieldOverlay(
                              report: activeCrash,
                              onContinue: () => unawaited(
                                _bridge.clearLastCrashReport(),
                              ),
                              onEnableSafeMode: () async {
                                await _bridge.disableAllPlugins();
                                await _bridge.clearLastCrashReport();
                                AziCrashShield.instance.reloadScreen();
                              },
                              onReloadScreen: () {
                                unawaited(_bridge.clearLastCrashReport());
                                AziCrashShield.instance.reloadScreen();
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
