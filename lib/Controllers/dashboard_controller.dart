import 'package:live_caption/Connections/imports.dart';


class DashboardController {
  const DashboardController._();

  static void handleStatus({
    required String status,
    required bool mounted,
    required BuildContext context,
    required VoidCallback updateUI,
    required Function(String) setStatus,
    required Function(bool) setListening,
    required List<String> transcriptSegments,
    required String currentWords,
    required Function(String) clearCurrentWords,
    required Future<void> Function() saveSession,
  }) {
    if (!mounted) return;

    switch (status) {
      case 'listening':
        setStatus('Listening...');
        setListening(true);
        break;

      case 'notListening':
        setStatus('Stopping...');
        setListening(false);
        break;

      case 'done':
        setStatus('Ready');
        setListening(false);

        if (currentWords.isNotEmpty) {
          transcriptSegments.add(currentWords);
          clearCurrentWords('');
        }

        saveSession();
        break;

      default:
        setStatus(status);
    }

    updateUI();
  }

  static void handleError({
    required BuildContext context,
    required bool mounted,
    required String error,
    required VoidCallback updateUI,
    required Function(String) setStatus,
    required Function(bool) setListening,
  }) {
    if (!mounted) return;

    setStatus('Ready');
    setListening(false);

    updateUI();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Speech Recognition Error: $error'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  static Future<void> saveSession({
    required BuildContext context,
    required bool mounted,
    required List<String> transcriptSegments,
  }) async {
    if (transcriptSegments.isEmpty) return;

    try {
      final String fullText = transcriptSegments.join(' ');

      final String title =
          'Live Session - ${DateTime.now().toLocal().toString().split('.').first.substring(5, 16)}';

      await DatabaseHelper.insertSession(title, fullText, 'unknown');

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Session saved to local database'),
          backgroundColor: Color(0xFF0DCDA4),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to save session: $e'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  static void scrollToBottom(ScrollController scrollController) {
    if (!scrollController.hasClients) return;

    scrollController.animateTo(
      scrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOut,
    );
  }
}
