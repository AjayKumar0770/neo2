import 'package:live_caption/exports.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:io';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  // List to hold the sessions fetched from the database
  List<Map<String, dynamic>> _sessions = [];
  bool _isLoading = true;

  // Initialize the state and load sessions from the database
  @override
  void initState() {
    super.initState();
    _loadSessions();
  }

  // Load sessions from the database
  Future<void> _loadSessions() async {
    final list = await HistoryDatabase.getAllSessions();

    if (!mounted) return;

    setState(() {
      _sessions = list;
      _isLoading = false;
    });
  }

  // Delete a session from the database
  Future<void> _deleteSession(int id) async {
    await HistoryDatabase.deleteSession(id);

    await _loadSessions();

    if (!mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Session deleted')));
  }

  void _viewSessionDetails(Map<String, dynamic> session) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF181D2E),
        title: Text(
          session[HistoryDatabase.colTitle],
          style: const TextStyle(color: Colors.white),
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Text(
              session[HistoryDatabase.colText],
              style: const TextStyle(
                fontSize: 16,
                height: 1.5,
                color: Colors.white,
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              await _exportSingleTranscript(session);
            },
            child: const Text(
              'Export',
              style: TextStyle(color: Color(0xFF0DCDA4)),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'Close',
              style: TextStyle(color: Color(0xFF0DCDA4)),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _exportSingleTranscript(Map<String, dynamic> session) async {
    try {
      final String title = session[HistoryDatabase.colTitle] ?? 'Session';
      final String text = session[HistoryDatabase.colText] ?? '';
      final String date = session[HistoryDatabase.colCreatedAt] ?? '';
      final String lang = session[HistoryDatabase.colLanguage] ?? 'unknown';

      final StringBuffer buffer = StringBuffer();
      buffer.writeln('==================================================');
      buffer.writeln('LIVESPEAK SESSION TRANSCRIPT');
      buffer.writeln('Title: $title');
      buffer.writeln('Date: $date');
      buffer.writeln('Language: $lang');
      buffer.writeln('==================================================\n');
      buffer.writeln(text);

      final Directory tempDir = await getTemporaryDirectory();
      final safeTitle = title.replaceAll(RegExp(r'[^\w\s\-]'), '').replaceAll(' ', '_');
      final File tempFile = File('${tempDir.path}/$safeTitle.txt');
      await tempFile.writeAsString(buffer.toString());

      await Share.shareXFiles(
        [XFile(tempFile.path)],
        text: 'Exported Session: $title',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to export transcript: $e'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _exportAllTranscripts() async {
    if (_sessions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No saved transcripts to export.'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    try {
      final StringBuffer buffer = StringBuffer();
      buffer.writeln('==================================================');
      buffer.writeln('LIVESPEAK TRANSCRIPT LOGS - EXPORTED');
      buffer.writeln('Export Date: ${DateTime.now().toLocal().toString().split('.').first}');
      buffer.writeln('==================================================\n');

      for (final session in _sessions) {
        final String title = session[HistoryDatabase.colTitle] ?? 'Untitled Session';
        final String text = session[HistoryDatabase.colText] ?? '';
        final String date = session[HistoryDatabase.colCreatedAt] ?? '';
        final String lang = session[HistoryDatabase.colLanguage] ?? 'unknown';

        buffer.writeln('Session: $title');
        buffer.writeln('Created: $date');
        buffer.writeln('Language: $lang');
        buffer.writeln('--------------------------------------------------');
        buffer.writeln(text);
        buffer.writeln('\n==================================================\n');
      }

      final Directory tempDir = await getTemporaryDirectory();
      final File tempFile = File('${tempDir.path}/livespeak_transcripts_${DateTime.now().millisecondsSinceEpoch}.txt');
      await tempFile.writeAsString(buffer.toString());

      await Share.shareXFiles(
        [XFile(tempFile.path)],
        text: 'Exported LiveSpeak Transcription Logs',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to export transcripts: $e'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  // Build the empty state widget
  Widget _buildEmptyState() {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.history, size: 80, color: Colors.grey),
          SizedBox(height: 16),
          Text(
            'No saved transcripts yet',
            style: TextStyle(color: Colors.grey, fontSize: 16),
          ),
        ],
      ),
    );
  }

  // Build the list of sessions
  Widget _buildSessionList() {
    return ListView.builder(
      physics: const BouncingScrollPhysics(),
      itemCount: _sessions.length,
      itemBuilder: (context, index) {
        // Extract session details for display
        final session = _sessions[index];
        final int sessionId = session[HistoryDatabase.colId];
        final String title = session[HistoryDatabase.colTitle];
        final String text = session[HistoryDatabase.colText];

        final String dateStr = session[HistoryDatabase.colCreatedAt]
            .toString()
            .split('T')
            .first;

        // Build a card for each session with title, date, and text preview
        return Card(
          color: const Color(0xFF1F263E),
          margin: const EdgeInsets.symmetric(vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 10,
            ),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  dateStr,
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ],
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ),
            onTap: () => _viewSessionDetails(session),
            trailing: SizedBox(
              width: 120,
              child: Row(
                children: [
                  Spacer(),
                  IconButton(
                    tooltip: 'Translate',
                    icon: const Icon(Icons.translate, color: Color(0xFF0DCDA4)),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => TranslationScreen(initialText: text),
                        ),
                      );
                    },
                  ),
                  Spacer(),
                  IconButton(
                    tooltip: 'Delete',
                    icon: const Icon(
                      Icons.delete_outline,
                      color: Color(0xFFFF4D6D),
                    ),
                    onPressed: () => _deleteSession(sessionId),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        centerTitle: true,
        title: const Text(
          'Transcription History',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: const Color(0xFF0F121D),
      ),
      // Display loading indicator, empty state, or session list based on the state
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: _isLoading
            ? const Center(
                child: CircularProgressIndicator(color: Color(0xFF0DCDA4)),
              )
            : _sessions.isEmpty
            ? _buildEmptyState()
            : _buildSessionList(),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: const Color(0xFF0DCDA4),
        onPressed: _exportAllTranscripts,
        icon: const Icon(Icons.share, color: Colors.white),
        label: const Text(
          'Export Transcripts',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}
