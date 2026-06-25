import 'package:live_caption/exports.dart';

class TranslationScreen extends StatefulWidget {
  final String initialText;

  const TranslationScreen({super.key, required this.initialText});

  @override
  State<TranslationScreen> createState() => _TranslationScreenState();
}

class _TranslationScreenState extends State<TranslationScreen> {
  final TextEditingController _sourceController = TextEditingController();
  final TextEditingController _translatedController = TextEditingController();

  final LanguageIdentifier _languageIdentifier = LanguageIdentifier(
    confidenceThreshold: 0.5,
  );

  String selectedFromLanguage = "English";
  String selectedToLanguage = "Tamil";

  bool _isTranslating = false;
  final GoogleTranslator _translator = GoogleTranslator();

  final Map<String, String> languageMap = {
    "English": "en",
    "Tamil": "ta",
    "Malayalam": "ml",
    "Hindi": "hi",
    "Telugu": "te",
    "Kannada": "kn",
    "Bengali": "bn",
    "Gujarati": "gu",
    "Marathi": "mr",
    "Punjabi": "pa",
    "Urdu": "ur",
    "Arabic": "ar",
    "Chinese": "zh-cn",
    "Japanese": "ja",
    "Korean": "ko",
    "French": "fr",
    "German": "de",
    "Spanish": "es",
    "Italian": "it",
    "Portuguese": "pt",
    "Russian": "ru",
    "Turkish": "tr",
    "Thai": "th",
    "Vietnamese": "vi",
    "Indonesian": "id",
  };

  @override
  void initState() {
    super.initState();

    _sourceController.text = widget.initialText;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _autoDetectAndTranslate();
    });
  }

  Future<void> _autoDetectAndTranslate() async {
    try {
      final detectedLanguage = await _languageIdentifier.identifyLanguage(
        widget.initialText,
      );

      final match = languageMap.entries.where(
        (entry) => entry.value == detectedLanguage,
      );

      if (match.isNotEmpty) {
        selectedFromLanguage = match.first.key;
      } else {
        selectedFromLanguage = "English";
      }

      if (selectedFromLanguage == selectedToLanguage) {
        selectedToLanguage = "Tamil";
      }

      if (mounted) {
        setState(() {});
      }

      await _translateText();
    } catch (e) {
      debugPrint("Language Detection Error: $e");
    }
  }

  Future<void> _translateText() async {
    final text = _sourceController.text.trim();

    if (text.isEmpty) {
      _translatedController.clear();
      return;
    }

    try {
      setState(() {
        _isTranslating = true;
      });

      final sourceCode = languageMap[selectedFromLanguage];

      final targetCode = languageMap[selectedToLanguage];

      if (sourceCode == null || targetCode == null) {
        return;
      }

      if (sourceCode == targetCode) {
        _translatedController.text = text;
        return;
      }

      final translation = await _translator.translate(
        text,
        from: sourceCode,
        to: targetCode,
      );

      _translatedController.text = translation.text;
    } catch (e) {
      debugPrint("Translation Error: $e");

      _translatedController.text = "Translation unavailable.\n$e";
    } finally {
      if (mounted) {
        setState(() {
          _isTranslating = false;
        });
      }
    }
  }

  Future<void> _swapLanguages() async {
    final sourceLanguage = selectedFromLanguage;
    final sourceText = _sourceController.text;

    setState(() {
      selectedFromLanguage = selectedToLanguage;
      selectedToLanguage = sourceLanguage;

      _sourceController.text = _translatedController.text;
      _translatedController.text = sourceText;
    });

    await _translateText();
  }

  @override
  void dispose() {
    _languageIdentifier.close();
    _sourceController.dispose();
    _translatedController.dispose();

    super.dispose();
  }

  Widget _buildTextContainer({
    required TextEditingController controller,
    required bool editable,
  }) {
    return Container(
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
      child: TextField(
        controller: controller,
        readOnly: !editable,
        maxLines: null,
        expands: true,
        style: const TextStyle(color: Colors.white, fontSize: 18),
        decoration: const InputDecoration(border: InputBorder.none),
        onChanged: editable ? (_) => _translateText() : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        centerTitle: true,
        title: const Text('Translation'),
        backgroundColor: const Color(0xFF0F121D),
      ),
      body: Column(
        children: [
          Expanded(
            flex: 1,
            child: Container(
              margin: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
              decoration: BoxDecoration(
                color: const Color(0xFF181D2E),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                children: [
                  Row(
                    children: const [
                      Spacer(),
                      Text(
                        'From',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Spacer(flex: 4),
                      Text(
                        'To',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Spacer(),
                    ],
                  ),

                  Spacer(),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        customDropdownMenu(
                          selectedValue: selectedFromLanguage,
                          options: languageMap.keys.toList(),
                          onChanged: (value) async {
                            if (value == null) return;

                            setState(() {
                              selectedFromLanguage = value;
                            });

                            await _translateText();
                          },
                        ),
                        SizedBox(width: 30),
                        IconButton(
                          onPressed: _swapLanguages,
                          icon: const Icon(
                            Icons.swap_horiz,
                            color: Color(0xFF0DCDA4),
                          ),
                        ),
                        SizedBox(width: 30),

                        customDropdownMenu(
                          selectedValue: selectedToLanguage,
                          options: languageMap.keys.toList(),
                          onChanged: (value) async {
                            if (value == null) return;

                            setState(() {
                              selectedToLanguage = value;
                            });

                            await _translateText();
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          Expanded(
            flex: 4,
            child: _buildTextContainer(
              controller: _sourceController,
              editable: true,
            ),
          ),

          Expanded(
            flex: 4,
            child: Stack(
              children: [
                _buildTextContainer(
                  controller: _translatedController,
                  editable: false,
                ),
                if (_isTranslating)
                  const Center(
                    child: CircularProgressIndicator(color: Color(0xFF0DCDA4)),
                  ),
              ],
            ),
          ),
          SizedBox(height: 20),
        ],
      ),
    );
  }
}
