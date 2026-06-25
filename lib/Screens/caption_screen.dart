import 'package:live_caption/exports.dart';
import 'package:flutter/services.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';

class CaptionScreen extends StatefulWidget {
  const CaptionScreen({super.key});

  @override
  State<CaptionScreen> createState() => _CaptionScreenState();
}

class _CaptionScreenState extends State<CaptionScreen> {
  // SpeechService instance to handle speech recognition
  final SpeechService _speechService = SpeechService();

  // ScrollController to manage scrolling of the transcript display
  final ScrollController _scrollController = ScrollController();

  // Transcript and status management
  final List<String> _transcriptSegments = [];
  String _currentWords = '';
  String _status = 'Ready';
  bool _isListening = false;
  final Set<String> _detectedLanguages = {};

  String _lastSavedPartial = '';
  bool _isStopping = false;

  final LanguageIdentifier _languageIdentifier = LanguageIdentifier(
    confidenceThreshold: 0.5,
  );

  // Platform channels for audio capture
  static const MethodChannel _methodChannel = MethodChannel('com.example.live_caption/audio_capture');
  static const EventChannel _eventChannel = EventChannel('com.example.live_caption/audio_capture_stream');

  bool _isOverlayMode = false;
  StreamSubscription? _audioSubscription;
  String _runningSessionTranscript = '';
  int? _overlaySessionId;

  // Initialize the state of the widget
  @override
  void initState() {
    super.initState();
    // Request permissions proactively on start
    _initSpeechService();
    // Listen for close requests from the background overlay window isolate
    FlutterOverlayWindow.overlayListener.listen((event) {
      if (event == "CLOSE_REQUEST") {
        _stopOverlayMode();
      }
    });
  }

  // Initialize the speech service and set up callbacks for status and error handling
  Future<void> _initSpeechService() async {
    await _speechService.initialize(
      onStatus: _handleStatus,
      onError: _handleError,
    );
  }

  // Handle status updates from the speech service
  void _handleStatus(String status) {
    CaptionService.handleStatus(
      status: status,
      mounted: mounted,
      context: context,
      updateUI: () => setState(() {}),
      setStatus: (value) => _status = value,
      setListening: (value) => _isListening = value,
      transcriptSegments: _transcriptSegments,
      currentWords: _currentWords,
      clearCurrentWords: (value) => _currentWords = value,
      saveSession: _saveSession,
    );
  }

  // Handle errors from the speech service
  void _handleError(String error) {
    CaptionService.handleError(
      context: context,
      mounted: mounted,
      error: error,
      updateUI: () => setState(() {}),
      setStatus: (value) => _status = value,
      setListening: (value) => _isListening = value,
    );
  }

  // Save the current session to the history
  Future<void> _saveSession() async {
    final String languageString = _detectedLanguages.isEmpty
        ? 'unknown'
        : _detectedLanguages.join(', ');

    await CaptionService.saveSession(
      context: context,
      mounted: mounted,
      transcriptSegments: _transcriptSegments,
      language: languageString,
      completeTranscript: [
        ..._transcriptSegments,
        if (_currentWords.isNotEmpty) _currentWords,
      ].join(' '),
    );
  }

  Future<void> _handleRealSpeechText(String text, bool isFinal) async {
    if (text.trim().isEmpty) return;

    if (isFinal) {
      final sentenceText = text.trim();
      setState(() {
        if (_transcriptSegments.isEmpty || _transcriptSegments.last != sentenceText) {
          _transcriptSegments.add(sentenceText);
        }
        _currentWords = '';
      });

      _runningSessionTranscript = _transcriptSegments.join(' ');
      FlutterOverlayWindow.shareData(sentenceText);

      final String title = 'Overlay Session - ${DateTime.now().toLocal().toString().split('.').first.substring(5, 16)}';
      if (_overlaySessionId == null) {
        _overlaySessionId = await HistoryDatabase.insertSession(title, _runningSessionTranscript, 'en');
      } else {
        final db = await HistoryDatabase.database;
        await db.update(
          HistoryDatabase.tableSessions,
          {
            HistoryDatabase.colText: _runningSessionTranscript,
            HistoryDatabase.colCreatedAt: DateTime.now().toIso8601String(),
          },
          where: '${HistoryDatabase.colId} = ?',
          whereArgs: [_overlaySessionId],
        );
      }
    } else {
      setState(() {
        _currentWords = text.trim();
      });
      FlutterOverlayWindow.shareData(_currentWords);
    }
  }

  Future<void> _toggleOverlayMode() async {
    // If not listening, turn it ON
    if (!_isOverlayMode) {
      // 1. Request Overlay Permission
      bool isAllowed = await FlutterOverlayWindow.isPermissionGranted();
      if (!isAllowed) {
        isAllowed = await FlutterOverlayWindow.requestPermission() ?? false;
      }
      
      if (!isAllowed) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Display over other apps permission is required.'),
              backgroundColor: Colors.red,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return;
      }

      // 2. Request RECORD_AUDIO permission
      final bool hasMicPermission = await _speechService.initialize();
      if (!hasMicPermission) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Microphone permission is required to capture audio.'),
              backgroundColor: Colors.red,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return;
      }
      
      // 3. Show the overlay window
      try {
        if (!await FlutterOverlayWindow.isActive()) {
          await FlutterOverlayWindow.showOverlay(
            alignment: OverlayAlignment.center,
            height: 240,
            width: WindowSize.matchParent,
            enableDrag: true,
          );
        }
      } catch (e) {
        debugPrint("Error showing overlay window: $e");
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to show overlay: $e'),
              backgroundColor: Colors.red,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return;
      }

      // 4. Start native capture
      try {
        final bool? success = await _methodChannel.invokeMethod<bool>('startAudioCapture');
        if (success == true) {
          setState(() {
            _isOverlayMode = true;
            _transcriptSegments.clear();
            _currentWords = 'Initializing offline model...';
            _status = 'Overlay Mode Active';
            _overlaySessionId = null;
          });

          // Cancel any active microphone captioning if it was running
          if (_isListening) {
            await _toggleCaptioning();
          }

          await _audioSubscription?.cancel();
          _runningSessionTranscript = '';

          _audioSubscription = _eventChannel.receiveBroadcastStream().listen((dynamic event) {
            if (event is Map) {
              final type = event['type'];
              if (type == 'text') {
                final String text = event['text'] as String;
                final bool isFinal = event['isFinal'] as bool;
                _handleRealSpeechText(text, isFinal);
              } else if (type == 'log') {
                final String msg = event['message'] as String;
                setState(() {
                  _status = msg;
                });
                if (msg.contains("unpack") || msg.contains("Starting")) {
                  FlutterOverlayWindow.shareData("Loading offline model...");
                } else if (msg.contains("initialized")) {
                  FlutterOverlayWindow.shareData("Model ready. Waiting for audio...");
                } else if (msg.contains("Failed") || msg.contains("Error")) {
                  FlutterOverlayWindow.shareData("Model error: $msg");
                }
              }
            }
          }, onError: (err) {
            debugPrint("EventChannel Audio Capture Error: $err");
          });
        } else {
          await FlutterOverlayWindow.closeOverlay();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Media Projection permission denied.'),
                backgroundColor: Colors.red,
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
        }
      } catch (e) {
        await FlutterOverlayWindow.closeOverlay();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to initiate capture: $e'),
              backgroundColor: Colors.red,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    } else {
      // Stop the overlay mode
      await _stopOverlayMode();
    }
  }

  Future<void> _stopOverlayMode() async {
    // Finalize any pending words
    if (_currentWords.trim().isNotEmpty) {
      final sentenceText = _currentWords.trim();
      setState(() {
        if (_transcriptSegments.isEmpty || _transcriptSegments.last != sentenceText) {
          _transcriptSegments.add(sentenceText);
        }
        _currentWords = '';
      });

      _runningSessionTranscript = _transcriptSegments.join(' ');

      final String title = 'Overlay Session - ${DateTime.now().toLocal().toString().split('.').first.substring(5, 16)}';
      if (_overlaySessionId == null) {
        _overlaySessionId = await HistoryDatabase.insertSession(title, _runningSessionTranscript, 'en');
      } else {
        final db = await HistoryDatabase.database;
        await db.update(
          HistoryDatabase.tableSessions,
          {
            HistoryDatabase.colText: _runningSessionTranscript,
            HistoryDatabase.colCreatedAt: DateTime.now().toIso8601String(),
          },
          where: '${HistoryDatabase.colId} = ?',
          whereArgs: [_overlaySessionId],
        );
      }
    }
    
    // Stop native capture
    try {
      await _methodChannel.invokeMethod('stopAudioCapture');
    } catch (e) {
      debugPrint("Error stopping audio capture: $e");
    }

    // Cancel subscription
    await _audioSubscription?.cancel();
    _audioSubscription = null;

    // Close overlay
    if (await FlutterOverlayWindow.isActive()) {
      await FlutterOverlayWindow.closeOverlay();
    }

    setState(() {
      _isOverlayMode = false;
      _status = 'Ready';
      _currentWords = '';
    });
  }

  // Toggle the captioning state (start/stop listening)
  Future<void> _toggleCaptioning() async {
    if (_isOverlayMode) {
      await _stopOverlayMode();
    }
    if (_isListening && !_isStopping) {
      if (_lastSavedPartial.trim().isNotEmpty &&
          (_transcriptSegments.isEmpty ||
              _transcriptSegments.last != _lastSavedPartial)) {
        _transcriptSegments.add(_lastSavedPartial);
      }

      _isStopping = true;
      await _speechService.stopListening();
      _isStopping = false;
      return;
    }

    setState(() {
      _transcriptSegments.clear();
      _currentWords = '';
      _lastSavedPartial = '';
      _detectedLanguages.clear();
    });

    await _speechService.startListening(
      onResult: (text, isFinal) async {
        CaptionService.resetSessionFlag();
        if (!mounted) return;

        if (text.trim().isEmpty) return;

        if (isFinal) {
          try {
            if (text.length > 8) {
              final detectedLanguage = await _languageIdentifier
                  .identifyLanguage(text);

              _detectedLanguages.add(detectedLanguage);
            }

            if (!mounted) return;

            setState(() {
              if (_transcriptSegments.isEmpty ||
                  _transcriptSegments.last != text) {
                _transcriptSegments.add(text);
              }

              _currentWords = '';
            });
          } catch (_) {
            if (!mounted) return;

            setState(() {
              if (_transcriptSegments.isEmpty ||
                  _transcriptSegments.last != text) {
                _transcriptSegments.add(text);
              }

              _currentWords = '';
            });
          }
        } else {
          setState(() {
            _currentWords = text;
            _lastSavedPartial = text;
          });
        }

        WidgetsBinding.instance.addPostFrameCallback((_) {
          CaptionService.scrollToBottom(_scrollController);
        });
      },
      onError: _handleError,
    );
  }

  // Dispose of resources when the widget is removed from the widget tree
  @override
  void dispose() {
    _speechService.stopListening();
    _languageIdentifier.close();
    _scrollController.dispose();
    _audioSubscription?.cancel();
    super.dispose();
  }

  // Open the history screen
  void _openHistoryScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const HistoryScreen()),
    );
  }

  // Open the translation screen
  void _openTranslationScreen() {
    final String transcript = [
      ..._transcriptSegments,
      if (_currentWords.isNotEmpty) _currentWords,
    ].join(' ');

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TranslationScreen(initialText: transcript),
      ),
    );
  }

  // Open the qr code screen
  void _openQRCodeScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const QRCodeScreen()),
    );
  }

  // Open the settings screen
  void _openSettingsScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SettingsScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isRecording = _isListening;

    return Scaffold(
      // AppBar with title and status
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F121D),
        title: Center(
          child: SizedBox(
            width: 250,
            child: Row(
              children: [
                isRecording
                    ? Image.asset(
                        'assets/microphone.png',
                        color: isRecording
                            ? Color(0xFFFF0A54)
                            : Color(0xFF0DCDA4),
                        width: 32,
                      )
                    : Image.asset(
                        'assets/mic.png',
                        color: Color(0xFF0DCDA4),
                        width: 32,
                      ),
                SizedBox(width: 20),
                Column(
                  children: [
                    const Text(
                      'LiveSpeak',
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Status: $_status',
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        elevation: 0,
      ),
      body: Column(
        children: [
          // System Captions Overlay Toggle Card
          Card(
            color: const Color(0xFF181D2E),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            margin: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0DCDA4).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      _isOverlayMode ? Icons.layers : Icons.layers_clear,
                      color: const Color(0xFF0DCDA4),
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 16),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'System Caption Overlay',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Show YouTube subtitles over other apps',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: _isOverlayMode,
                    activeColor: const Color(0xFF0DCDA4),
                    onChanged: (val) {
                      _toggleOverlayMode();
                    },
                  ),
                ],
              ),
            ),
          ),
          // Expanded widget to take up available space for the transcript display
          Expanded(
            flex: 12,
            child: Container(
              margin: const EdgeInsets.fromLTRB(20, 20, 20, 70),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF181D2E),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.2),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              // Display the transcript segments and current words
              child: _transcriptSegments.isEmpty && _currentWords.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.mic_none,
                            size: 60,
                            color: Colors.grey.withOpacity(0.4),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            isRecording
                                ? 'Listening for speech...'
                                : 'Tap the microphone to start captioning',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 16,
                              color: Colors.grey.withOpacity(0.8),
                            ),
                          ),
                        ],
                      ),
                    )
                  // Scrollable list of transcript segments and current words
                  : Stack(
                      children: [
                        Positioned(
                          top: 0,
                          right: 0,
                          child: IconButton(
                            icon: const Icon(
                              Icons.delete_outline,
                              color: Colors.grey,
                            ),
                            onPressed: () {
                              setState(() {
                                _transcriptSegments.clear();
                                _currentWords = '';
                                _lastSavedPartial = '';
                                _detectedLanguages.clear();
                              });
                            },
                          ),
                        ),

                        Padding(
                          padding: const EdgeInsets.only(top: 40),
                          child: Scrollbar(
                            controller: _scrollController,
                            child: SingleChildScrollView(
                              controller: _scrollController,
                              physics: const BouncingScrollPhysics(),
                              child: Text(
                                [
                                  ..._transcriptSegments,
                                  if (_currentWords.isNotEmpty) _currentWords,
                                ].join(' '),
                                style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w500,
                                  height: 1.4,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),

      // Floating action button for starting/stopping captioning
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,

      floatingActionButton: GestureDetector(
        onTap: _toggleCaptioning,
        child: Container(
          width: 84,
          height: 84,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: isRecording
                  ? const [Color(0xFFFF4D6D), Color(0xFFFF0A54)]
                  : const [Color(0xFF0DCDA4), Color(0xFF05B98A)],
            ),
            boxShadow: [
              BoxShadow(
                color:
                    (isRecording
                            ? const Color(0xFFFF0A54)
                            : const Color(0xFF0DCDA4))
                        .withOpacity(0.4),
                blurRadius: 20,
                spreadRadius: 1,
                offset: const Offset(0, 0),
              ),
            ],
          ),
          child: Icon(
            isRecording ? Icons.stop : Icons.mic,
            size: 38,
            color: Colors.white,
          ),
        ),
      ),

      // Bottom navigation bar with icons for translation, QR code scanning, history, and settings
      bottomNavigationBar: BottomAppBar(
        shape: const CircularNotchedRectangle(),
        notchMargin: 10,
        color: const Color(0xFF181D2E),
        child: SizedBox(
          height: 100,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              IconButton(
                tooltip: 'Translate Captions',
                onPressed:
                    (_transcriptSegments.isEmpty && _currentWords.isEmpty)
                    ? null
                    : _openTranslationScreen,
                icon: const Icon(Icons.translate, color: Color(0xFF0DCDA4)),
                iconSize: 30,
              ),
              IconButton(
                tooltip: 'Scan QR Code',
                onPressed: _openQRCodeScreen,
                icon: const Icon(Icons.qr_code, color: Color(0xFF0DCDA4)),
                iconSize: 30,
              ),
              const SizedBox(width: 60),
              IconButton(
                icon: const Icon(Icons.history, color: Color(0xFF0DCDA4)),
                tooltip: 'Session History',
                onPressed: _openHistoryScreen,
                iconSize: 30,
              ),
              IconButton(
                tooltip: 'Settings',
                onPressed: _openSettingsScreen,
                icon: const Icon(Icons.settings, color: Color(0xFF0DCDA4)),
                iconSize: 30,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
