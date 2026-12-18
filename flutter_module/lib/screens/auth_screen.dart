import 'package:flutter/widgets.dart';

import '../bridge/azi_bridge.dart';
import '../theme/azi_studio_theme.dart';
import '../widgets/azi_studio_icons.dart';
import '../widgets/azi_studio_ui.dart';

/// Pure WidgetsApp Dark Studio authentication screen with animated GLSL cover glow.
class AuthScreen extends StatelessWidget {
  const AuthScreen({super.key, required this.bridge});

  final AziBridgeController bridge;

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);
    final isSigningIn = bridge.isSigningIn;
    final authError = bridge.authError;
    final authHint = bridge.authHint;

    return AziShaderBackdrop(
      isDark: colors.isDark,
      isPlaying: true,
      energy: 0.30,
      glowIntensity: 0.72,
      speedMultiplier: 0.85,
      colors: <Color>[
        colors.accentGlow,
        colors.isDark ? const Color(0xFF1F2334) : const Color(0xFFDDD8CE),
        colors.isDark ? const Color(0xFF2B241E) : const Color(0xFFE7E2D8),
      ],
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        color: colors.panel.withValues(alpha: 0.86),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: colors.hairlineStrong),
                      ),
                      alignment: Alignment.center,
                      child: AziIcon(
                        AziIconKind.music,
                        size: 28,
                        color: colors.accent,
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text('Azi Player', style: type.display.copyWith(fontSize: 36)),
                  const SizedBox(height: 8),
                  Text(
                    'Тёмная студия: живые шейдеры обложки, полноэкранное караоке SyncLRC, E2EE-чат и плагины на Rust.',
                    style: type.body.copyWith(color: colors.textSecondary),
                  ),
                  const SizedBox(height: 28),
                  AziPanel(
                    color: colors.panel.withValues(alpha: 0.88),
                    borderColor: colors.hairlineStrong,
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        AziButton(
                          label: isSigningIn ? 'Вход…' : 'Войти через Google',
                          icon: AziIconKind.profile,
                          expanded: true,
                          onPressed: isSigningIn
                              ? null
                              : () => bridge.signInWithGoogle(),
                        ),
                        const SizedBox(height: 10),
                        AziButton(
                          label: 'Продолжить без аккаунта',
                          variant: AziButtonVariant.secondary,
                          expanded: true,
                          onPressed: isSigningIn
                              ? null
                              : () => bridge.continueAsGuest(),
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
                              style: type.caption.copyWith(color: colors.danger),
                            ),
                          ),
                        ],
                        if (authHint != null) ...<Widget>[
                          const SizedBox(height: 12),
                          Text(
                            authHint,
                            style: type.caption.copyWith(color: colors.textSecondary),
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
    );
  }
}
