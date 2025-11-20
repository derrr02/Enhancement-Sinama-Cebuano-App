import 'package:flutter/material.dart';
import '../data/word_repository.dart';
import 'word_detail_screen.dart';
import 'help_dialog.dart';

class TranslationScreen extends StatefulWidget {
  const TranslationScreen({super.key});

  @override
  State<TranslationScreen> createState() => _TranslationScreenState();
}

class _TranslationScreenState extends State<TranslationScreen> {
  final TextEditingController _searchController = TextEditingController();
  final WordRepository _repository = WordRepository();

  List<String> _filteredWords = [];
  bool _showLanguageOptions = false;
  String _leftLanguage = 'SINAMA';
  String _rightLanguage = 'CEBUANO';
  bool _isLoadingWords = true;

  void _swapLanguages() {
    setState(() {
      final temp = _leftLanguage;
      _leftLanguage = _rightLanguage;
      _rightLanguage = temp;
      _showLanguageOptions = false;
      _searchController.clear();
    });
    _loadWords();
  }

  @override
  void initState() {
    super.initState();
    _loadWords();
    _searchController.addListener(_filterWords);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _filterWords() {
    final query = _searchController.text.toLowerCase();
    setState(() {
      _loadWords(query: query);
    });
  }

  Future<void> _loadWords({String query = ''}) async {
    setState(() {
      _isLoadingWords = true;
    });
    final words = await _repository.searchWords(_leftLanguage, query);
    if (!mounted) return;
    setState(() {
      _filteredWords = words;
      _isLoadingWords = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    const mustard = Color(0xFFE2A24C);
    const tealDark = Color(0xFF0F7F7A);
    const tealPill = Color(0xFF7BA7AB);
    const pillBrown = Color(0xFFB9785F);

    return Scaffold(
      body: Stack(
        children: [
          // Top rounded header - copied from home screen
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
                        IconButton(
                          icon: const Icon(Icons.help_outline, color: tealDark, size: 28),
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => const HelpScreen(),
                              ),
                            );
                          },
                        ),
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

          // Language selector pills
          Positioned(
            top: 200,
            left: 8,
            right: 8,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
               children: [
                 // Left language pill
                 Container(
                   width: _leftLanguage == 'SINAMA' ? 110 : 130,
                   padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                   decoration: BoxDecoration(
                     color: tealPill,
                     borderRadius: BorderRadius.circular(8),
                     boxShadow: const [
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
                     style: const TextStyle(
                       color: Colors.white,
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
                // Right side language pills
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GestureDetector(
                      onTap: _rightLanguage != 'SINAMA' ? () {
                        setState(() {
                          _showLanguageOptions = !_showLanguageOptions;
                        });
                      } : null,
                      child: Container(
                        width: _rightLanguage == 'SINAMA' ? 110 : 130,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                        decoration: BoxDecoration(
                          color: tealPill,
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: const [
                            BoxShadow(
                              color: Colors.black12,
                              blurRadius: 4,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisAlignment: _rightLanguage != 'SINAMA' 
                              ? MainAxisAlignment.spaceBetween 
                              : MainAxisAlignment.center,
                          children: [
                            Text(
                              _rightLanguage,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                                letterSpacing: 0.5,
                              ),
                            ),
                            if (_rightLanguage != 'SINAMA')
                              Icon(
                                _showLanguageOptions ? Icons.keyboard_arrow_down : Icons.arrow_forward_ios,
                                color: Colors.white,
                                size: _showLanguageOptions ? 20 : 14,
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (_showLanguageOptions && _rightLanguage != 'SINAMA') ...[
                      if (_rightLanguage != 'CEBUANO') ...[
                        const SizedBox(height: 10),
                        GestureDetector(
                          onTap: () {
                            setState(() {
                              _rightLanguage = 'CEBUANO';
                              _showLanguageOptions = false;
                              _searchController.clear();
                            });
                            _loadWords();
                          },
                          child: Container(
                            width: 130,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                            decoration: BoxDecoration(
                              color: tealPill,
                              borderRadius: BorderRadius.circular(8),
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black12,
                                  blurRadius: 4,
                                  offset: Offset(0, 2),
                                ),
                              ],
                            ),
                            child: const Text(
                              'CEBUANO',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (_rightLanguage != 'TAGALOG') ...[
                        const SizedBox(height: 10),
                        GestureDetector(
                          onTap: () {
                            setState(() {
                              _rightLanguage = 'TAGALOG';
                              _showLanguageOptions = false;
                              _searchController.clear();
                            });
                            _loadWords();
                          },
                          child: Container(
                            width: 130,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                            decoration: BoxDecoration(
                              color: tealPill,
                              borderRadius: BorderRadius.circular(8),
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black12,
                                  blurRadius: 4,
                                  offset: Offset(0, 2),
                                ),
                              ],
                            ),
                            child: const Text(
                              'TAGALOG',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (_rightLanguage != 'ENGLISH') ...[
                        const SizedBox(height: 10),
                        GestureDetector(
                          onTap: () {
                            setState(() {
                              _rightLanguage = 'ENGLISH';
                              _showLanguageOptions = false;
                              _searchController.clear();
                            });
                            _loadWords();
                          },
                          child: Container(
                            width: 130,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                            decoration: BoxDecoration(
                              color: tealPill,
                              borderRadius: BorderRadius.circular(8),
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black12,
                                  blurRadius: 4,
                                  offset: Offset(0, 2),
                                ),
                              ],
                            ),
                            child: const Text(
                              'ENGLISH',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ],
            ),
          ),

          // Search bar and word list
          if (!_showLanguageOptions)
            Positioned.fill(
              top: 280,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  children: [
                    const SizedBox(height: 16),
                    // Search bar
                    TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText: 'ab',
                        suffixIcon: const Icon(Icons.search),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: const BorderSide(color: Colors.black87),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: const BorderSide(color: Colors.black87),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    // Word list
                    Container(
                      margin: (_rightLanguage != 'TAGALOG' && _leftLanguage != 'TAGALOG')
                          ? const EdgeInsets.only(bottom: 80)
                          : null,
                      decoration: BoxDecoration(
                        color: tealPill,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: _isLoadingWords
                          ? const Padding(
                              padding: EdgeInsets.symmetric(vertical: 32),
                              child: Center(
                                child: CircularProgressIndicator(
                                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                ),
                              ),
                            )
                          : _filteredWords.isEmpty
                              ? const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 32),
                                  child: Center(
                                    child: Text(
                                      'No words found',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                )
                              : ListView.builder(
                                  shrinkWrap: true,
                                  padding: const EdgeInsets.all(0),
                                  physics: const NeverScrollableScrollPhysics(),
                                  itemCount: _filteredWords.length,
                                  itemBuilder: (context, index) {
                                    return InkWell(
                                      onTap: () {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (context) => WordDetailScreen(
                                              word: _filteredWords[index],
                                              sourceLanguage: _leftLanguage,
                                              targetLanguage: _rightLanguage,
                                            ),
                                          ),
                                        );
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 20,
                                          vertical: 16,
                                        ),
                                        decoration: BoxDecoration(
                                          border: Border(
                                            bottom: BorderSide(
                                              color: Colors.white.withOpacity(0.3),
                                              width: 1,
                                            ),
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            const Icon(
                                              Icons.search,
                                              color: Colors.white70,
                                              size: 20,
                                            ),
                                            const SizedBox(width: 12),
                                            Text(
                                              _filteredWords[index],
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 16,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                    ),
                    const Spacer(),
                  ],
                ),
              ),
            ),

          // Microphone button (hide if Tagalog is involved on either side)
          if (!_showLanguageOptions && _rightLanguage != 'TAGALOG' && _leftLanguage != 'TAGALOG')
            Positioned(
              bottom: 80,
              left: 0,
              right: 0,
              child: Center(
                child: FloatingActionButton(
                  onPressed: () {
                    // Speech recognition functionality
                    // You can integrate speech_to_text package here
                  },
                  backgroundColor: tealDark,
                  child: const Icon(Icons.mic, color: Colors.white, size: 32),
                ),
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
}
