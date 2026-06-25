import 'package:live_caption/Connections/imports.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final SpeechService _speechService = SpeechService();

  final ScrollController _scrollController = ScrollController();

  // Active transcription state
  final List<String> _transcriptSegments = [];
  String _currentWords = '';
  String _status = 'Ready';
  final bool _isProcessing = false;
  bool _isListening = false;

  @override
  void initState() {
    super.initState();
    // Request permissions proactively on start
    _initSpeechService();
  }

  Future<void> _initSpeechService() async {
    await _speechService.initialize(
      onStatus: _handleStatus,
      onError: _handleError,
    );
  }

  void _handleStatus(String status) {
    DashboardController.handleStatus(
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

  void _handleError(String error) {
    DashboardController.handleError(
      context: context,
      mounted: mounted,
      error: error,
      updateUI: () => setState(() {}),
      setStatus: (value) => _status = value,
      setListening: (value) => _isListening = value,
    );
  }

  Future<void> _saveSession() async {
    await DashboardController.saveSession(
      context: context,
      mounted: mounted,
      transcriptSegments: _transcriptSegments,
    );
  }

  Future<void> _toggleCaptioning() async {
    if (_isListening) {
      await _speechService.stopListening();
      return;
    }

    await _speechService.startListening(
      onResult: (text, isFinal) {
        if (!mounted) return;

        setState(() {
          if (isFinal) {
            if (text.trim().isNotEmpty) {
              _transcriptSegments.add(text);
            }
            _currentWords = '';
          } else {
            _currentWords = text;
          }
        });

        WidgetsBinding.instance.addPostFrameCallback((_) {
          DashboardController.scrollToBottom(_scrollController);
        });
      },
      onError: _handleError,
    );
  }

  @override
  void dispose() {
    _speechService.stopListening();
    _scrollController.dispose();
    super.dispose();
  }

  void _openHistoryScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const HistoryScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isRecording = _isListening;

    return Scaffold(
      appBar: AppBar(
        title: Center(
          child: SizedBox(
            width: 200,
            child: Row(
              children: [
                isRecording
                    ? Image.asset(
                        'assets/microphone.png',
                        color: isRecording
                            ? (_isProcessing ? Colors.orange : Colors.red)
                            : const Color.fromARGB(255, 11, 255, 141),
                        width: 32,
                      )
                    : Image.asset(
                        'assets/mic.png',
                        color: Colors.green,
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
        backgroundColor: const Color(0xFF0F121D),
        elevation: 0,
      ),
      body: Column(
        children: [
          Expanded(
            flex: 1,
            child: Container(
              margin: const EdgeInsets.fromLTRB(20, 20, 20, 0),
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
              child: Row(children: [
                
            ]
            ),
            ),
          ),

          // Scrollable Caption Text Board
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
                  : Scrollbar(
                      controller: _scrollController,
                      child: ListView.builder(
                        controller: _scrollController,
                        physics: const BouncingScrollPhysics(),
                        itemCount:
                            _transcriptSegments.length +
                            (_currentWords.isNotEmpty ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index < _transcriptSegments.length) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 8.0,
                              ),
                              child: Text(
                                _transcriptSegments[index],
                                style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w500,
                                  height: 1.4,
                                  color: Colors.white,
                                ),
                              ),
                            );
                          } else {
                            return Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 8.0,
                              ),
                              child: Text(
                                _currentWords,
                                style: TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w500,
                                  height: 1.4,
                                  color: const Color(
                                    0xFF0DCDA4,
                                  ).withOpacity(0.85),
                                ),
                              ),
                            );
                          }
                        },
                      ),
                    ),
            ),
          ),
        ],
      ),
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
                blurRadius: 5,
                spreadRadius: 1,
                offset: const Offset(0, 4),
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
      bottomNavigationBar: BottomAppBar(
        shape: const CircularNotchedRectangle(),
        notchMargin: 10,
        color: const Color(0xFF181D2E),
        child: SizedBox(
          height: 65,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              IconButton(onPressed: () {}, icon: const Icon(Icons.qr_code)),

              const SizedBox(width: 60),

              IconButton(
                icon: const Icon(Icons.history),
                tooltip: 'Session History',
                onPressed: _openHistoryScreen,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
