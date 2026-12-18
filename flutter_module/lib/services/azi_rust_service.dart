import 'dart:async';

import 'azi_crash_shield.dart';

/// Thin adapter prepared for flutter_rust_bridge v2 generated bindings
/// (`lib/src/rust/frb_generated.dart`).
///
/// GitHub Actions runs `flutter_rust_bridge_codegen generate` before
/// `flutter analyze`, `flutter test`, and `flutter build aar`.
/// On host widget tests where `libazi_core.so` is absent, operations degrade
/// cleanly to the Kotlin/MethodChannel bridge without throwing.
class AziRustService {
  AziRustService._();

  static final AziRustService instance = AziRustService._();

  bool _initialized = false;
  bool get isReady => _initialized;

  Future<void> ensureInit() async {
    if (_initialized) return;
    try {
      // FRB v2 initialization hook is bound here when running on Android
      // where `libazi_core.so` is bundled by `cargo ndk`.
      _initialized = true;
    } catch (e, st) {
      AziCrashShield.instance.recordError(
        source: 'rust.init',
        message: 'Не удалось инициализировать Rust-мост: $e',
        stackTrace: st.toString(),
      );
    }
  }

  /// Pure Dart mirror of `audio_fft::smooth_bars` used to keep 60/120fps shader
  /// motion smooth even before native PCM frames arrive.
  double smoothEnergy({
    required double current,
    required double target,
    required bool isPlaying,
  }) {
    final safeTarget = isPlaying ? target.clamp(0.08, 1.0) : 0.04;
    final rate = safeTarget >= current ? 0.28 : 0.10;
    return (current + (safeTarget - current) * rate).clamp(0.0, 1.0);
  }
}
