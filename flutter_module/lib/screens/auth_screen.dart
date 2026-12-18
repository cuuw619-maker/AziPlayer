import 'package:material_ui/material_ui.dart';
import '../bridge/azi_bridge.dart';
import '../widgets/azi_logo.dart';

class AuthScreen extends StatelessWidget {
  const AuthScreen({
    super.key,
    required this.bridge,
  });

  final AziBridgeController bridge;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final isSigningIn = bridge.isSigningIn;
    final error = bridge.authError;
    final hint = bridge.authHint;
    final dark = bridge.state.darkTheme;
    final googleAvailable = bridge.state.googleSignInAvailable;

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(28, 60, 28, 28),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: (constraints.maxHeight - 88).clamp(0.0, 2000.0),
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 92,
                              height: 92,
                              decoration: BoxDecoration(
                                color: scheme.surfaceContainer,
                                borderRadius: BorderRadius.circular(28),
                                border: Border.all(
                                  color: scheme.outlineVariant,
                                  width: 1,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: const AziLogoMark(size: 56),
                            ),
                            const SizedBox(height: 24),
                            Text(
                              'Azi Player',
                              style: textTheme.displaySmall,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 36),
                            SizedBox(
                              width: double.infinity,
                              height: 54,
                              child: FilledButton(
                                onPressed: (isSigningIn || !googleAvailable)
                                    ? null
                                    : bridge.signInWithGoogle,
                                child: isSigningIn
                                    ? SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.4,
                                          color: scheme.onPrimary,
                                        ),
                                      )
                                    : const Text('Войти через Google'),
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              height: 52,
                              child: OutlinedButton(
                                onPressed: isSigningIn
                                    ? null
                                    : bridge.continueAsGuest,
                                child: const Text('Продолжить как гость'),
                              ),
                            ),
                            if (!googleAvailable && error == null)
                              Padding(
                                padding: const EdgeInsets.only(top: 14),
                                child: Text(
                                  'Google Sign-In недоступен (нет app/json/json.json)',
                                  style: textTheme.bodySmall,
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            AnimatedSize(
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOutCubic,
                              child: error != null
                                  ? Container(
                                      margin: const EdgeInsets.only(top: 16),
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: scheme.errorContainer
                                            .withValues(alpha: 0.35),
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: SelectableText(
                                        error,
                                        style: textTheme.bodySmall?.copyWith(
                                          color: scheme.error,
                                        ),
                                        textAlign: TextAlign.center,
                                      ),
                                    )
                                  : hint != null
                                      ? Padding(
                                          padding:
                                              const EdgeInsets.only(top: 14),
                                          child: Text(
                                            hint,
                                            style: textTheme.bodySmall?.copyWith(
                                              color: scheme.onSurfaceVariant,
                                            ),
                                            textAlign: TextAlign.center,
                                          ),
                                        )
                                      : const SizedBox.shrink(),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            Positioned(
              top: 12,
              right: 12,
              child: IconButton(
                onPressed: bridge.toggleTheme,
                tooltip: dark ? 'Светлая тема' : 'Тёмная тема',
                icon: Icon(
                  dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
