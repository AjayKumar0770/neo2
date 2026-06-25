import 'package:live_caption/exports.dart';

class SpeechService {
  final SpeechToText _speechToText = SpeechToText();
  bool _isInitialized = false;

  bool get isListening => _speechToText.isListening;

  /// Initialize speech-to-text and request permissions.
  Future<bool> initialize({
    Function(String status)? onStatus,
    Function(String error)? onError,
  }) async {
    if (_isInitialized) return true;

    try {
      _isInitialized = await _speechToText.initialize(
        onError: (val) {
          debugPrint('SpeechService: error $val');
          if (onError != null)
            if (val.errorMsg.contains('error_no_match')) {
              return;
            }
        },
        onStatus: (val) {
          debugPrint('SpeechService: status $val');
          if (onStatus != null) onStatus(val);
        },
      );
    } catch (e) {
      debugPrint('SpeechService: Exception during initialization: $e');
      _isInitialized = false;
    }
    return _isInitialized;
  }

  /// Start listening for speech inputs.
  Future<void> startListening({
    required Function(String text, bool isFinal) onResult,
    required Function(String error) onError,
    String? localeId,
  }) async {
    final bool hasPermission = await initialize();
    if (!hasPermission) {
      onError('Microphone or Speech Recognition permission denied.');
      return;
    }

    try {
      await _speechToText.listen(
        localeId: localeId,
        onResult: (result) {
          onResult(result.recognizedWords, result.finalResult);
        },
        listenFor: const Duration(hours: 10),
        pauseFor: const Duration(hours: 1),
        partialResults: true,
        cancelOnError: false,
        listenMode: ListenMode.dictation,
      );
    } catch (e) {
      debugPrint('SpeechService: Error starting listener: $e');
      onError('Error starting listener: $e');
    }
  }

  /// Stop listening and finalize results.
  Future<void> stopListening() async {
    if (_speechToText.isListening) {
      await _speechToText.stop();
    }
  }

  /// Cancel listening immediately.
  Future<void> cancelListening() async {
    if (_speechToText.isListening) {
      await _speechToText.cancel();
    }
  }
}
