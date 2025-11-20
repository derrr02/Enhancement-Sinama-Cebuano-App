import 'package:flutter/material.dart';

import '../data/word_repository.dart';

class WordDetailScreen extends StatefulWidget {
  final String word;
  final String sourceLanguage;
  final String targetLanguage;

  const WordDetailScreen({
    super.key,
    required this.word,
    required this.sourceLanguage,
    required this.targetLanguage,
  });

  @override
  State<WordDetailScreen> createState() => _WordDetailScreenState();
}

class _WordDetailScreenState extends State<WordDetailScreen> {
  late String _leftLanguage;
  late String _rightLanguage;
  late String _leftWord;
  String _rightWord = '';
  bool _isLoadingTranslation = true;
  final WordRepository _repository = WordRepository();

  @override
  void initState() {
    super.initState();
    _leftLanguage = widget.sourceLanguage;
    _rightLanguage = widget.targetLanguage;
    _leftWord = widget.word;
    _loadTranslation();
  }

  void _swapLanguages() {
    setState(() {
      // Swap the languages
      final tempLang = _leftLanguage;
      _leftLanguage = _rightLanguage;
      _rightLanguage = tempLang;
      
      // Swap the words
      final tempWord = _leftWord;
      _leftWord = _rightWord.isNotEmpty ? _rightWord : tempWord;
      _rightWord = '';
    });
    _loadTranslation();
  }

  Future<void> _loadTranslation() async {
    setState(() {
      _isLoadingTranslation = true;
    });
    final translations =
        await _repository.getTranslations(_leftWord, _leftLanguage, _rightLanguage);
    if (!mounted) return;
    setState(() {
      _rightWord = translations.isNotEmpty ? translations.first : '';
      _isLoadingTranslation = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    // Palette
    const mustard = Color(0xFFE2A24C);
    const tealDark = Color(0xFF0F7F7A);
    const tealPill = Color(0xFF7BA7AB);
    const pillBrown = Color(0xFFB9785F);

    return Scaffold(
      body: Stack(
        children: [
          // Top rounded header
          Container(
            height: 200,
            decoration: const BoxDecoration(
              color: mustard,
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(32),
                bottomRight: Radius.circular(32),
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.chevron_left, color: Colors.white, size: 36),
                          onPressed: () {
                            Navigator.pop(context);
                          },
                        ),
                        const SizedBox(width: 24),
                      ],
                    ),
                    const Spacer(),
                    // SINAMA title in header with logo
                    Stack(
                      children: [
                        // Logo positioned to the far left
                        Positioned(
                          left: 5,
                          top: 0,
                          child: Container(
                            width: 55,
                            height: 55,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.transparent,
                            ),
                            child: ClipOval(
                              child: Transform.scale(
                                scale: 1.3,
                                child: Image.asset(
                                  'assets/images/logo.png',
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) {
                                    return const SizedBox(width: 55, height: 55);
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),
                        // Centered text
                        Center(
                          child: Column(
                            children: const [
                              Text(
                                'SINAMA',
                                style: TextStyle(
                                  color: tealDark,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 40,
                                  letterSpacing: 1.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    Transform.translate(
                      offset: const Offset(0, -2),
                      child: const Text(
                        'Translator App',
                        style: TextStyle(
                          color: Colors.black,
                          fontStyle: FontStyle.italic,
                          fontWeight: FontWeight.w600,
                          fontSize: 22,
                          letterSpacing: 1.2,
                          height: 0.01,
                          fontFamily: 'cursive',
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ),

          // Language pills showing translation direction
          Positioned(
            top: 200,
            left: 8,
            right: 8,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Source language pill
                Container(
                  width: 130,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                  decoration: BoxDecoration(
                    color: _leftLanguage == 'SINAMA' 
                        ? tealPill.withOpacity(0.3)
                        : tealPill,
                    borderRadius: BorderRadius.circular(8),
                    border: _leftLanguage == 'SINAMA' 
                        ? Border.all(color: tealPill, width: 2)
                        : null,
                    boxShadow: _leftLanguage == 'SINAMA' 
                        ? null
                        : const [
                            BoxShadow(
                              color: Colors.black12,
                              blurRadius: 4,
                              offset: Offset(0, 2),
                            ),
                          ],
                  ),
                  child: Text(
                    _leftLanguage,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _leftLanguage == 'SINAMA' 
                          ? Colors.black87
                          : Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // Swap icon
                GestureDetector(
                  onTap: _swapLanguages,
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: const BoxDecoration(
                      color: pillBrown,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.sync_alt,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // Target language pill
                Container(
                  width: 130,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                  decoration: BoxDecoration(
                    color: _rightLanguage == 'SINAMA' 
                        ? tealPill.withOpacity(0.3)
                        : tealPill,
                    borderRadius: BorderRadius.circular(8),
                    border: _rightLanguage == 'SINAMA' 
                        ? Border.all(color: tealPill, width: 2)
                        : null,
                    boxShadow: _rightLanguage == 'SINAMA' 
                        ? null
                        : const [
                            BoxShadow(
                              color: Colors.black12,
                              blurRadius: 4,
                              offset: Offset(0, 2),
                            ),
                          ],
                  ),
                  child: Text(
                    _rightLanguage,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _rightLanguage == 'SINAMA' 
                          ? Colors.black87
                          : Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Word detail content
          Positioned(
            top: 260,
            left: 8,
            right: 8,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Source word card (left side, under source language)
                SizedBox(
                  width: 130,
                  child: Column(
                    children: [
                      Container(
                        width: 130,
                        height: 100,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: _leftLanguage == 'SINAMA' 
                              ? tealPill.withOpacity(0.3)
                              : tealPill,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: tealPill, width: 2),
                          boxShadow: _leftLanguage == 'SINAMA' 
                              ? null
                              : const [
                                  BoxShadow(
                                    color: Colors.black12,
                                    blurRadius: 8,
                                    offset: Offset(0, 4),
                                  ),
                                ],
                        ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                _leftWord,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: _leftLanguage == 'SINAMA' 
                                      ? Colors.black87
                                      : Colors.white,
                                ),
                              ),
                            const SizedBox(height: 8),
                            Icon(
                              Icons.volume_up, 
                              color: _leftLanguage == 'SINAMA' 
                                  ? Colors.black54
                                  : Colors.white, 
                              size: 20,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      IconButton(
                        icon: const Icon(Icons.favorite_border),
                        iconSize: 24,
                        color: Colors.red.shade300,
                        onPressed: () {
                          // Toggle favorite for left word
                        },
                      ),
                    ],
                  ),
                ),
                
                const SizedBox(width: 8),
                
                // Spacer for swap button
                const SizedBox(width: 42),
                
                const SizedBox(width: 8),
                
                // Translation card (right side, under target language)
                SizedBox(
                  width: 130,
                  child: Column(
                    children: [
                      Container(
                        width: 130,
                        height: 100,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: _rightLanguage == 'SINAMA' 
                              ? tealPill.withOpacity(0.3)
                              : tealPill,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: tealPill, width: 2),
                          boxShadow: _rightLanguage == 'SINAMA' 
                              ? null
                              : const [
                                  BoxShadow(
                                    color: Colors.black12,
                                    blurRadius: 8,
                                    offset: Offset(0, 4),
                                  ),
                                ],
                        ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (_isLoadingTranslation)
                                const SizedBox(
                                  height: 24,
                                  width: 24,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                  ),
                                )
                              else
                                Text(
                                  _rightWord.isEmpty ? 'No translation' : _rightWord,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                    color: _rightLanguage == 'SINAMA'
                                        ? Colors.black87
                                        : Colors.white,
                                  ),
                                ),
                            const SizedBox(height: 8),
                            Icon(
                              Icons.volume_up,
                              color: _rightLanguage == 'SINAMA'
                                  ? Colors.black54
                                  : Colors.white,
                              size: 20,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      IconButton(
                        icon: const Icon(Icons.favorite_border),
                        iconSize: 24,
                        color: Colors.red.shade300,
                        onPressed: () {
                          // Toggle favorite for right word
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),


          // Bottom bar
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              height: 64,
              decoration: const BoxDecoration(
                color: mustard,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Simple translation mapping (you can expand this)
  String _getTranslation(String word, String from, String to) {
    // Mock translations - replace with actual translation logic
    final Map<String, Map<String, String>> translations = {
      // Sinama words
      'abbuhan': {
        'CEBUANO': 'abante',
        'TAGALOG': 'abala',
        'ENGLISH': 'abandon',
      },
      'abolengok': {
        'CEBUANO': 'abot',
        'TAGALOG': 'abante',
        'ENGLISH': 'abbreviate',
      },
      'abu': {
        'CEBUANO': 'abli',
        'TAGALOG': 'abot',
        'ENGLISH': 'abdomen',
      },
      'abuhat': {
        'CEBUANO': 'abog',
        'TAGALOG': 'abraso',
        'ENGLISH': 'abide',
      },
      'abuhuk': {
        'CEBUANO': 'abogado',
        'TAGALOG': 'absuwelto',
        'ENGLISH': 'ability',
      },
      'abuntol': {
        'CEBUANO': 'abrir',
        'TAGALOG': 'abogado',
        'ENGLISH': 'abolish',
      },
      // Cebuano words
      'abante': {
        'SINAMA': 'abbuhan',
        'TAGALOG': 'abante',
        'ENGLISH': 'forward',
      },
      'abot': {
        'SINAMA': 'abolengok',
        'TAGALOG': 'abot',
        'ENGLISH': 'reach',
      },
      'abli': {
        'SINAMA': 'abu',
        'TAGALOG': 'bukas',
        'ENGLISH': 'open',
      },
      'abog': {
        'SINAMA': 'abuhat',
        'TAGALOG': 'alikabok',
        'ENGLISH': 'dust',
      },
      'abogado': {
        'SINAMA': 'abuhuk',
        'TAGALOG': 'abogado',
        'ENGLISH': 'lawyer',
      },
      'abrir': {
        'SINAMA': 'abuntol',
        'TAGALOG': 'buksan',
        'ENGLISH': 'open',
      },
      // Tagalog words
      'abala': {
        'SINAMA': 'abbuhan',
        'CEBUANO': 'abante',
        'ENGLISH': 'busy',
      },
      'abraso': {
        'SINAMA': 'abuhat',
        'CEBUANO': 'abog',
        'ENGLISH': 'embrace',
      },
      'absuwelto': {
        'SINAMA': 'abuhuk',
        'CEBUANO': 'abogado',
        'ENGLISH': 'acquitted',
      },
      'bukas': {
        'SINAMA': 'abu',
        'CEBUANO': 'abli',
        'ENGLISH': 'open',
      },
      'alikabok': {
        'SINAMA': 'abuhat',
        'CEBUANO': 'abog',
        'ENGLISH': 'dust',
      },
      'buksan': {
        'SINAMA': 'abuntol',
        'CEBUANO': 'abrir',
        'ENGLISH': 'open',
      },
      // English words
      'abandon': {
        'SINAMA': 'abbuhan',
        'CEBUANO': 'abante',
        'TAGALOG': 'abala',
      },
      'abbreviate': {
        'SINAMA': 'abolengok',
        'CEBUANO': 'abot',
        'TAGALOG': 'abante',
      },
      'abdomen': {
        'SINAMA': 'abu',
        'CEBUANO': 'abli',
        'TAGALOG': 'abot',
      },
      'abide': {
        'SINAMA': 'abuhat',
        'CEBUANO': 'abog',
        'TAGALOG': 'abraso',
      },
      'ability': {
        'SINAMA': 'abuhuk',
        'CEBUANO': 'abogado',
        'TAGALOG': 'absuwelto',
      },
      'abolish': {
        'SINAMA': 'abuntol',
        'CEBUANO': 'abrir',
        'TAGALOG': 'abogado',
      },
    };

    return translations[word.toLowerCase()]?[to] ?? word;
  }
}

