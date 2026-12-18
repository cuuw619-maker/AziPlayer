import 'dart:async';
import 'dart:ui';

import 'package:flutter/widgets.dart';

/// Immutable report shown inside the Crash Shield recovery overlay.
class AziCrashReport {
  const AziCrashReport({
    required this.source,
    required this.message,
    required this.stackTrace,
    required this.timestampMs,
    this.fatal = false,
  });

  final String source;
  final String message;
  final String stackTrace;
  final int timestampMs;
  final bool fatal;

  factory AziCrashReport.fromMap(Map<Object?, Object?> map) {
    return AziCrashReport(
      source: map['source']?.toString() ?? 'UI / Dart',
      message: map['message']?.toString() ?? 'Непредвиденная ошибка интерфейса',
      stackTrace: map['stackTrace']?.toString() ?? '',
      timestampMs: (map['timestampMs'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
      fatal: map['fatal'] == true,
    );
  }

  String get humanSource {
    final s = source.toLowerCase();
    if (s.contains('rust')) return 'Rust-ядро';
    if (s.contains('plugin')) return 'Плагин';
    if (s.contains('android') || s.contains('kotlin') || s.contains('thread')) {
      return 'Android-слой';
    }
    return 'UI / Dart';
  }

  String get formattedDetails =>
      'Источник: $humanSource ($source)\nСообщение: $message\n\n$stackTrace';
}

/// Global Crash Shield controller that intercepts Flutter, PlatformDispatcher,
/// and Zone errors so the app renders a recovery overlay instead of closing.
class AziCrashShield extends ChangeNotifier {
  AziCrashShield._();

  static final AziCrashShield instance = AziCrashShield._();

  final List<AziCrashReport> _history = <AziCrashReport>[];
  AziCrashReport? _activeReport;
  bool _safeMode = false;
  int _resetGeneration = 0;
  bool _installed = false;

  void Function(AziCrashReport report)? onForwardToNative;

  AziCrashReport? get activeReport => _activeReport;
  bool get safeMode => _safeMode;
  int get resetGeneration => _resetGeneration;
  List<AziCrashReport> get history => List<AziCrashReport>.unmodifiable(_history);

  void install() {
    if (_installed) return;
    _installed = true;

    final previousFlutterError = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      // Do not recurse into Crash Shield if logging itself fails.
      final msg = details.exceptionAsString();
      final stack = details.stack?.toString() ?? '';
      recordError(
        source: 'flutter.framework',
        message: msg,
        stackTrace: stack,
        fatal: false,
      );
      if (previousFlutterError != null) {
        previousFlutterError(details);
      }
    };

    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      recordError(
        source: 'dart.platform',
        message: error.toString(),
        stackTrace: stack.toString(),
        fatal: true,
      );
      // Mark handled so the Dart isolate stays alive and shows recovery UI.
      return true;
    };

    ErrorWidget.builder = (FlutterErrorDetails details) {
      final msg = details.exceptionAsString();
      scheduleMicrotask(() {
        recordError(
          source: 'flutter.widget_build',
          message: msg,
          stackTrace: details.stack?.toString() ?? '',
          fatal: false,
        );
      });
      return _SafeFallbackSlot(message: msg);
    };
  }

  void syncFromNative({
    required bool safeModeEnabled,
    AziCrashReport? lastNativeCrash,
  }) {
    var changed = false;
    if (_safeMode != safeModeEnabled) {
      _safeMode = safeModeEnabled;
      changed = true;
    }
    if (lastNativeCrash != null && _activeReport == null) {
      final alreadySeen = _history.any(
        (e) =>
            e.timestampMs == lastNativeCrash.timestampMs &&
            e.message == lastNativeCrash.message,
      );
      if (!alreadySeen) {
        _history.insert(0, lastNativeCrash);
        if (_history.length > 20) _history.removeLast();
        _activeReport = lastNativeCrash;
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  void recordError({
    required String source,
    required String message,
    required String stackTrace,
    bool fatal = false,
  }) {
    final trimmed = message.trim();
    if (trimmed.isEmpty) return;

    // Deduplicate bursts of identical errors while overlay is already open.
    if (_activeReport != null && _activeReport!.message == trimmed) {
      return;
    }

    final report = AziCrashReport(
      source: source,
      message: trimmed,
      stackTrace: stackTrace.length > 4000
          ? '${stackTrace.substring(0, 4000)}…'
          : stackTrace,
      timestampMs: DateTime.now().millisecondsSinceEpoch,
      fatal: fatal,
    );
    _history.insert(0, report);
    if (_history.length > 20) _history.removeLast();
    _activeReport = report;
    onForwardToNative?.call(report);
    notifyListeners();
  }

  void dismiss() {
    if (_activeReport == null) return;
    _activeReport = null;
    notifyListeners();
  }

  void reloadScreen() {
    _activeReport = null;
    _resetGeneration++;
    notifyListeners();
  }

  void setSafeMode(bool enabled) {
    _safeMode = enabled;
    notifyListeners();
  }
}

class _SafeFallbackSlot extends StatelessWidget {
  const _SafeFallbackSlot({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF221316),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x4DFF7A7A)),
      ),
      child: Text(
        'Перехвачена ошибка блока: $message',
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 12,
          color: Color(0xFFFFB4B4),
        ),
      ),
    );
  }
}
