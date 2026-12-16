import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        navigationBarColor: Colors.transparent,
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        navigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _bridge,
      builder: (context, _) {
        final state = _bridge.state;
        _syncSystemUi(state.darkTheme);

        return MaterialApp(
          title: 'Azi Player',
          debugShowCheckedModeBanner: false,
          theme: AziTheme.light(),
          darkTheme: AziTheme.dark(),
          themeMode: state.darkTheme ? ThemeMode.dark : ThemeMode.light,
          home: AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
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
