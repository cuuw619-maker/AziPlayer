import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'bridge/azi_bridge.dart';
import 'screens/auth_screen.dart';
import 'screens/library_screen.dart';
import 'theme/azi_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(const AziPlayerApp());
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
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        systemNavigationBarIconBrightness:
            dark ? Brightness.light : Brightness.dark,
        systemNavigationBarDividerColor: Colors.transparent,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _bridge,
      builder: (context, _) {
        final state = _bridge.state;
        final palette = AziAccentPalette.fromId(state.accentPalette);
        _syncSystemUi(state.darkTheme);

        return MaterialApp(
          title: 'Azi Player',
          debugShowCheckedModeBanner: false,
          theme: AziTheme.light(palette),
          darkTheme: AziTheme.dark(palette),
          themeMode: state.darkTheme ? ThemeMode.dark : ThemeMode.light,
          themeAnimationDuration: const Duration(milliseconds: 260),
          themeAnimationCurve: Curves.easeOutCubic,
          home: AnimatedSwitcher(
            duration: const Duration(milliseconds: 320),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) {
              return FadeTransition(
                opacity: animation,
                child: ScaleTransition(
                  scale: Tween<double>(begin: 0.985, end: 1.0).animate(animation),
                  child: child,
                ),
              );
            },
            child: state.isAuthenticated
                ? LibraryScreen(
                    key: const ValueKey<String>('library'),
                    bridge: _bridge,
                  )
                : AuthScreen(
                    key: const ValueKey<String>('auth'),
                    bridge: _bridge,
                  ),
          ),
        );
      },
    );
  }
}
