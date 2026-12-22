import 'dart:async';

import 'package:speech_to_text/speech_to_text.dart';

/// Why listening stopped without a usable result.
enum SpeechProblem { nothingHeard, noInternet, noPermission, languageMissing, other }

SpeechProblem speechProblemFor(String code) {
  final c = code.toLowerCase();
  if (c.contains('permission')) return SpeechProblem.noPermission;
  if (c.contains('network') || c.contains('server')) return SpeechProblem.noInternet;
  if (c.contains('language')) return SpeechProblem.languageMissing;
  if (c.contains('no_match') || c.contains('timeout')) return SpeechProblem.nothingHeard;
  return SpeechProblem.other;
}

/// Thin wrapper around the platform speech recogniser. Audio is processed by
/// the OS speech service; the app keeps only the final text the user confirms
/// and never stores recordings.
class SpeechService {
  final SpeechToText _stt = SpeechToText();
  bool _available = false;
  void Function(SpeechProblem? problem)? _onEnd;

  bool get isListening => _stt.isListening;

  /// Every listen() ends exactly once through this: with null when the phone
  /// finished normally, or with the reason it could not hear.
  void _end(SpeechProblem? problem) {
    final f = _onEnd;
    _onEnd = null;
    f?.call(problem);
  }

  Future<bool> init() async {
    if (_available) return true;
    try {
      _available = await _stt.initialize(
        onError: (e) => _end(speechProblemFor(e.errorMsg)),
        onStatus: (s) {
          if (s == SpeechToText.doneStatus) _end(null);
        },
      );
    } catch (_) {
      _available = false;
    }
    return _available;
  }

  /// Picks the best device locale for the app language ("ur" → ur_PK, etc.).
  Future<String?> localeFor(String languageCode) async {
    // Start the recogniser first; otherwise the very first command of the day
    // would use the phone's default language instead of the chosen one.
    if (!_available && !await init()) return null;
    final locales = await _stt.locales();
    final wanted = switch (languageCode) {
      'ur' => ['ur_PK', 'ur_IN', 'ur'],
      'hi' => ['hi_IN', 'hi'],
      'ar' => ['ar_SA', 'ar_AE', 'ar'],
      _ => ['${languageCode}_PK', '${languageCode}_US', '${languageCode}_GB', languageCode],
    };
    for (final w in wanted) {
      for (final l in locales) {
        if (l.localeId.toLowerCase().replaceAll('-', '_').startsWith(w.toLowerCase())) return l.localeId;
      }
    }
    // Some phones do not list Urdu although Google's recogniser knows it.
    return languageCode == 'ur' ? 'ur_PK' : null;
  }

  Future<void> listen({
    required void Function(String text, bool isFinal) onText,
    void Function(SpeechProblem? problem)? onEnd,
    String? localeId,
  }) async {
    if (!_available && !await init()) throw StateError('speech_unavailable');
    if (_stt.isListening) await _stt.cancel();
    _onEnd = onEnd;
    await _stt.listen(
      onResult: (r) => onText(r.recognizedWords, r.finalResult),
      listenOptions: SpeechListenOptions(
        partialResults: true,
        cancelOnError: true,
        localeId: localeId,
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 4),
      ),
    );
  }

  Future<void> stop() => _stt.stop();
  Future<void> cancel() {
    _onEnd = null;
    return _stt.cancel();
  }
}
