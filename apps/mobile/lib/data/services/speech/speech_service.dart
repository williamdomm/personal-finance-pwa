import 'dart:async';

import 'package:speech_to_text/speech_to_text.dart';

/// Voice input with the platform speech recognizer (FR-015), via `speech_to_text`.
class SpeechService {
  final _stt = SpeechToText();
  bool? _ready;

  Future<bool> get available async => _ready ??= await _stt.initialize(onError: (_) {});

  /// Listens once and completes with the final text ('' when nothing was heard).
  /// [onPartial] receives intermediate results to show while speaking.
  Future<String> listenOnce({required String lang, void Function(String)? onPartial}) async {
    if (!await available) throw StateError('speech-unavailable');
    final done = Completer<String>();
    var last = '';
    void finish() {
      if (!done.isCompleted) done.complete(last);
    }

    _stt.statusListener = (s) {
      if (s == SpeechToText.doneStatus || s == SpeechToText.notListeningStatus) {
        Future.delayed(const Duration(milliseconds: 300), finish);
      }
    };
    _stt.errorListener = (e) {
      if (!done.isCompleted) done.completeError(e.errorMsg);
    };
    await _stt.listen(
      listenOptions: SpeechListenOptions(
        localeId: lang == 'vi' ? 'vi_VN' : 'en_US',
        listenFor: const Duration(seconds: 20),
        pauseFor: const Duration(seconds: 3),
        partialResults: true,
        cancelOnError: true,
      ),
      onResult: (r) {
        last = r.recognizedWords;
        onPartial?.call(last);
        if (r.finalResult) finish();
      },
    );
    return done.future;
  }

  Future<void> stop() => _stt.stop();
}
