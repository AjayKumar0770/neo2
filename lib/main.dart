import 'package:live_caption/exports.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';

// Entry point for the background caption overlay service
@pragma('vm:entry-point')
void overlayMain() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: OverlayCaptionWidget(),
    ),
  );
}

// Interactive YouTube-style subtitle overlay widget
class OverlayCaptionWidget extends StatefulWidget {
  const OverlayCaptionWidget({super.key});

  @override
  State<OverlayCaptionWidget> createState() => _OverlayCaptionWidgetState();
}

class _OverlayCaptionWidgetState extends State<OverlayCaptionWidget> {
  String _captionText = 'Waiting for audio playback...';
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    // Listen for real-time transcription segments from the main isolate
    FlutterOverlayWindow.overlayListener.listen((event) {
      if (event != null) {
        setState(() {
          _captionText = event.toString();
        });
        _scrollToBottom();
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: SafeArea(
        child: Center(
          child: GestureDetector(
            onDoubleTap: () async {
              await FlutterOverlayWindow.shareData("CLOSE_REQUEST");
              await FlutterOverlayWindow.closeOverlay();
            },
            onLongPress: () async {
              await FlutterOverlayWindow.shareData("CLOSE_REQUEST");
              await FlutterOverlayWindow.closeOverlay();
            },
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 8.0),
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 10.0),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.65),
                borderRadius: BorderRadius.circular(6.0),
                border: Border.all(
                  color: Colors.white.withOpacity(0.1),
                  width: 0.5,
                ),
              ),
              constraints: const BoxConstraints(
                minHeight: 40.0,
                maxHeight: 120.0,
              ),
              child: SingleChildScrollView(
                controller: _scrollController,
                physics: const NeverScrollableScrollPhysics(),
                child: Text(
                  _captionText,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16.0,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'sans-serif',
                    height: 1.3,
                    shadows: [
                      Shadow(
                        blurRadius: 3.0,
                        color: Colors.black87,
                        offset: Offset(1.0, 1.0),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// Entry point of the application
void main() {
  runApp(
    // MaterialApp is a widget that wraps several widgets that are commonly required for material design applications.
    MaterialApp(
      title: 'LiveSpeak',
      debugShowCheckedModeBanner: false,
      // The theme property defines the colors and font styles for the app.
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0F121D),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF0DCDA4),
          secondary: Color(0xFF3A86FF),
          surface: Color(0xFF181D2E),
        ),
        fontFamily: 'Serif',
      ),
      // The home property is the default route of the app, which is displayed when the app is launched.
      home: const CaptionScreen(),
    ),
  );
}
