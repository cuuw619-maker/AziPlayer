import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

import '../bridge/azi_bridge.dart';
import '../theme/azi_studio_theme.dart';
import '../widgets/azi_logo.dart';
import '../widgets/azi_studio_icons.dart';
import '../widgets/azi_studio_ui.dart';

/// Pure WidgetsApp authentication screen with lightweight ambient gradient
/// backdrop and one-shot spring entrance animation (0% idle CPU/GPU).
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.bridge});

  final AziBridgeController bridge;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _enterCtrl;

  @override
  void initState() {
    super.initState();
    _enterCtrl = AnimationController.unbounded(vsync: this, value: 0.0);
    _enterCtrl.animateWith(
      SpringSimulation(AziSprings.sheetExpand, 0.0, 1.0, 0.0),
    );
  }

  @override
  void dispose() {
    _enterCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);
    final isSigningIn = widget.bridge.isSigningIn;
    final authError = widget.bridge.authError;
    final authHint = widget.bridge.authHint;

    return AziAmbientBackdrop(
      isDark: colors.isDark,
      glowIntensity: 0.85,
      colors: <Color>[
        colors.accentGlow,
        colors.isDark ? const Color(0xFF232840) : const Color(0xFFDFD9CE),
        colors.isDark ? const Color(0xFF332622) : const Color(0xFFE9E2D7),
      ],
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: AnimatedBuilder(
                animation: _enterCtrl,
                builder: (context, child) {
                  final p = _enterCtrl.value.clamp(0.0, 1.05);
                  return Transform.translate(
                    offset: Offset(0, (1.0 - p) * 32),
                    child: child,
                  );
                },
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: <Color>[colors.glassTop, colors.glassBottom],
                          ),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: colors.glassBorder),
                        ),
                        alignment: Alignment.center,
                        child: AziLogoMark(
                          size: 38,
                          primaryColor: colors.accent,
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    Text(
                      'Azi Player',
                      style: type.display.copyWith(fontSize: 36),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Студийный плеер нового поколения: адаптивный свет обложки, караоке SyncLRC, E2EE-чат и плагины на Rust.',
                      style: type.body.copyWith(color: colors.textSecondary),
                    ),
                    const SizedBox(height: 28),
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: <Color>[colors.glassTop, colors.glassBottom],
                        ),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: colors.glassBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          AziButton(
                            label: isSigningIn ? 'Вход…' : 'Войти через Google',
                            icon: AziIconKind.profileFilled,
                            expanded: true,
                            onPressed: isSigningIn
                                ? null
                                : () => widget.bridge.signInWithGoogle(),
                          ),
                          const SizedBox(height: 10),
                          AziButton(
                            label: 'Продолжить без аккаунта',
                            variant: AziButtonVariant.secondary,
                            expanded: true,
                            onPressed: isSigningIn
                                ? null
                                : () => widget.bridge.continueAsGuest(),
                          ),
                          if (authError != null) ...<Widget>[
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: colors.dangerSurface,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: colors.danger.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Text(
                                authError,
                                style:
                                    type.caption.copyWith(color: colors.danger),
                              ),
                            ),
                          ],
                          if (authHint != null) ...<Widget>[
                            const SizedBox(height: 12),
                            Text(
                              authHint,
                              style: type.caption.copyWith(
                                color: colors.textSecondary,
                              ),
                            ),
                          ],
                        ],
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
  }
}
