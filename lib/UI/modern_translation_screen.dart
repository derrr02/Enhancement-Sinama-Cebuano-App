import 'dart:async';
import 'package:flutter/material.dart';
import '../data/word_repository.dart';
import '../services/speech_service.dart';
import '../services/suggestion_service.dart';
import '../theme/app_theme.dart';

/// Modern redesigned Translation Screen with improved UX
/// Features: Pill-shaped input fields, central swap icon, voice input, language selectors
class ModernTranslationScreen extends StatefulWidget {
  final String? initialWord;
  final String? initialTranslation;
  final String? initialFromLanguage;
  final String? initialToLanguage;

  const ModernTranslationScreen({
    super.key,
    this.initialWord,
    this.initialTranslation,
    this.initialFromLanguage,
    this.initialToLanguage,
  });

  @override
  State<ModernTranslationScreen> createState() =>
      _ModernTranslationScreenState();
}

class _ModernTranslationScreenState extends State<ModernTranslationScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _leftController = TextEditingController();
  final TextEditingController _rightController = TextEditingController();
  final WordRepository _repository = WordRepository();
  final SpeechService _speechService = SpeechService();
  late final SuggestionService _suggestionService;
  final FocusNode _leftFocusNode = FocusNode();

  late final AnimationController _micWaveController;
  late final Animation<double> _micWaveScale;

  // Explicit state variables for FROM and TO languages
  String _fromLanguage = 'SINAMA';
  String _toLanguage = 'CEBUANO';
  bool _isTranslating = false;
  bool _isListening = false;
  bool _isProcessing = false; // true while TFLite runs or model loads
  bool _showFromLanguageMenu = false;
  bool _showToLanguageMenu = false;
  bool _isInputFavorite = false;
  bool _isOutputFavorite = false;
  String _lastTranslatedWord = ''; // Track last translated word
  List<String> _translatedResults = [];
  Map<String, bool> _outputFavorites = {};

  // Suggestion state
  List<String> _suggestions = [];
  bool _showSuggestions = false;

  final List<String> _otherLanguages = ['CEBUANO', 'ENGLISH', 'TAGALOG'];

  // Helper getters for controller mapping - SINAMA is always input source
  bool get _isSinamaInFrom => _fromLanguage == 'SINAMA';
  TextEditingController get _inputController =>
      _isSinamaInFrom ? _leftController : _rightController;
  TextEditingController get _outputController =>
      _isSinamaInFrom ? _rightController : _leftController;

  // Getters for language based on position
  String get _leftLanguage => _fromLanguage;
  String get _rightLanguage => _toLanguage;

  String _cleanTranslationLine(String line) {
    return line.replaceFirst(RegExp(r'^\s*[•\-]\s*'), '').trim();
  }

  List<String> _parseTranslations(String rawText) {
    if (rawText.trim().isEmpty) {
      return [];
    }

    final seen = <String>{};
    final results = <String>[];

    for (final line in rawText.split('\n')) {
      final cleaned = _cleanTranslationLine(line);
      if (cleaned.isEmpty) continue;

      final key = cleaned.toLowerCase();
      if (seen.add(key)) {
        results.add(cleaned);
      }
    }

    return results;
  }

  String get _primaryOutputWord {
    if (_translatedResults.isNotEmpty) {
      return _translatedResults.first;
    }

    return _cleanTranslationLine(_outputController.text);
  }

  String get _serializedTranslations {
    if (_translatedResults.isEmpty) {
      return _outputController.text.trim();
    }

    return _translatedResults.join('\n');
  }

  String _favoriteKeyForWord(String word) => word.trim().toLowerCase();

  @override
  void initState() {
    super.initState();
    _suggestionService = SuggestionService(_repository);
    _speechService.initializeTts();
    _micWaveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _micWaveScale = Tween<double>(begin: 0.85, end: 1.3).animate(
      CurvedAnimation(parent: _micWaveController, curve: Curves.easeInOut),
    );

    // Initialize with favorite/history data if provided
    if (widget.initialWord != null) {
      // Set languages first before setting controller text
      if (widget.initialFromLanguage != null) {
        _fromLanguage = widget.initialFromLanguage!;
      }
      if (widget.initialToLanguage != null) {
        _toLanguage = widget.initialToLanguage!;
      }

      // Now set controller texts based on language configuration
      // After languages are set, _inputController and _outputController point to correct controllers
      _inputController.text = widget.initialWord!;

      if (widget.initialTranslation != null) {
        _outputController.text = widget.initialTranslation!;
        _translatedResults = _parseTranslations(widget.initialTranslation!);
        _lastTranslatedWord = widget.initialWord!;
        // Check favorite states for initial data
        Future.delayed(const Duration(milliseconds: 100), () {
          if (mounted) {
            _checkFavoriteStates();
          }
        });
      }
      // Trigger translation after a short delay to ensure UI is ready
      Future.delayed(const Duration(milliseconds: 300), () {
        if (mounted && widget.initialTranslation == null) {
          _translateText();
        }
      });
    }

    // Add listeners to both controllers to reset favorite state when user types different word
    _leftController.addListener(_onTextChanged);
    _rightController.addListener(_onTextChanged);

    // Add listener for input suggestions to both controllers
    _leftController.addListener(_onInputChanged);
    _rightController.addListener(_onInputChanged);

    // Hide suggestions when focus is lost
    _leftFocusNode.addListener(() {
      if (!_leftFocusNode.hasFocus) {
        Future.delayed(const Duration(milliseconds: 200), () {
          if (mounted) {
            setState(() => _showSuggestions = false);
          }
        });
      }
    });
  }

  void _onTextChanged() {
    // Get the current source controller based on position
    final sourceController = _inputController;
    final currentText = sourceController.text.trim();

    // Reset favorite if user changes the text after a translation
    if (currentText != _lastTranslatedWord && _lastTranslatedWord.isNotEmpty) {
      setState(() {
        _isInputFavorite = false;
        _isOutputFavorite = false;
        _outputFavorites = {};
      });
    }

    // Reset if empty - clear translation output and close suggestions
    if (currentText.isEmpty) {
      setState(() {
        _isInputFavorite = false;
        _isOutputFavorite = false;
        _lastTranslatedWord = '';
        _outputController.clear();
        _translatedResults = [];
        _outputFavorites = {};
        _suggestions = [];
        _showSuggestions = false;
      });
    }
  }

  void _onInputChanged() {
    // Get text from the active input controller
    final text = _inputController.text.trim();

    if (text.isEmpty) {
      setState(() {
        _suggestions = [];
        _showSuggestions = false;
      });
      return;
    }

    // Use debounced suggestions for performance
    _suggestionService.debouncedGetSuggestions(
      input: text,
      language: _fromLanguage,
      onSuggestions: (suggestions) {
        if (mounted &&
            _leftFocusNode.hasFocus &&
            _inputController.text.trim().isNotEmpty) {
          setState(() {
            _suggestions = suggestions;
            _showSuggestions = suggestions.isNotEmpty;
          });
        }
      },
    );
  }

  void _selectSuggestion(String suggestion) {
    setState(() {
      _inputController.text = suggestion;
      _showSuggestions = false;
    });
    // Unfocus to prevent suggestions from reappearing
    _leftFocusNode.unfocus();
  }

  @override
  void dispose() {
    _micWaveController.dispose();
    _leftController.dispose();
    _rightController.dispose();
    _leftFocusNode.dispose();
    _speechService.stopSpeaking();
    _suggestionService.dispose();
    super.dispose();
  }

  Future<void> _translateText() async {
    // Get the source controller based on current position
    final sourceController = _inputController;
    final targetController = _outputController;

    if (sourceController.text.isEmpty) return;

    setState(() => _isTranslating = true);

    try {
      final translations = await _repository.getTranslations(
        sourceController.text,
        _fromLanguage,
        _toLanguage,
      );

      if (mounted) {
        setState(() {
          _translatedResults = translations;
          _outputFavorites = {};
          if (translations.isEmpty) {
            targetController.clear();
          } else {
            targetController.text = translations.first;
          }
          _isTranslating = false;
          _lastTranslatedWord = sourceController.text
              .trim(); // Track translated word
        });

        // Save to recent and check favorite states
        if (translations.isNotEmpty) {
          await _repository.addRecentSearch(
            sourceWord: sourceController.text,
            sourceLanguage: _fromLanguage,
            targetWord: translations.first,
            targetLanguage: _toLanguage,
          );

          // Check if the translated words are already favorited
          await _checkFavoriteStates();
        } else {
          // No translation found, reset favorite state
          setState(() {
            _isInputFavorite = false;
            _isOutputFavorite = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isTranslating = false;
          _isInputFavorite = false;
          _isOutputFavorite = false;
        });
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Translation error: $e')));
      }
    }
  }

  Future<void> _swapLanguages() async {
    print('SWAP BEFORE: FROM=$_fromLanguage, TO=$_toLanguage');

    // Save current input and output text BEFORE swapping languages
    final tempInputText = _inputController.text;
    final tempOutputText = _outputController.text;

    setState(() {
      // Swap FROM and TO languages
      final tempLang = _fromLanguage;
      _fromLanguage = _toLanguage;
      _toLanguage = tempLang;

      // Now swap text contents - the input becomes output and vice versa
      // After language swap, _inputController and _outputController point to different controllers
      _inputController.text = tempOutputText;
      _outputController.text = tempInputText;
      _translatedResults = [];
      _outputFavorites = {};

      // Close any open language menus
      _showFromLanguageMenu = false;
      _showToLanguageMenu = false;

      // Reset last translated word
      _lastTranslatedWord = '';
    });
    print('SWAP AFTER: FROM=$_fromLanguage, TO=$_toLanguage');

    // Check favorite states after swapping
    await _checkFavoriteStates();

    // Trigger translation if there's text in the source field
    if (_inputController.text.isNotEmpty) {
      _translateText();
    }
  }

  /// Check if current input and output words are favorited
  Future<void> _checkFavoriteStates() async {
    final primaryOutput = _primaryOutputWord;

    if (_inputController.text.isNotEmpty && primaryOutput.isNotEmpty) {
      final isInputFav = await _repository.isFavorite(
        _inputController.text.trim(),
        _fromLanguage,
      );
      final outputWords = _translatedResults.isNotEmpty
          ? _translatedResults
          : [primaryOutput];
      final favoriteChecks = await Future.wait(
        outputWords.map((word) => _repository.isFavorite(word, _toLanguage)),
      );

      final outputFavorites = <String, bool>{};
      for (int index = 0; index < outputWords.length; index++) {
        outputFavorites[_favoriteKeyForWord(outputWords[index])] =
            favoriteChecks[index];
      }

      final isOutputFav =
          outputFavorites[_favoriteKeyForWord(primaryOutput)] ?? false;

      if (mounted) {
        setState(() {
          _isInputFavorite = isInputFav;
          _isOutputFavorite = isOutputFav;
          _outputFavorites = outputFavorites;
        });
      }
    }
  }

  Future<void> _toggleInputFavorite() async {
    if (_inputController.text.isEmpty || _primaryOutputWord.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please translate a word first')),
      );
      return;
    }

    try {
      if (_isInputFavorite) {
        await _repository.removeFavorite(_inputController.text, _fromLanguage);
        if (mounted) {
          setState(() => _isInputFavorite = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Removed from favorites')),
          );
        }
      } else {
        await _repository.addFavorite(
          word: _inputController.text,
          language: _fromLanguage,
          translation: _serializedTranslations,
          translationLanguage: _toLanguage,
        );
        if (mounted) {
          setState(() => _isInputFavorite = true);
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Added to favorites')));
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  Future<void> _toggleOutputFavorite([String? outputWord]) async {
    final primaryOutput = outputWord ?? _primaryOutputWord;
    final favoriteKey = _favoriteKeyForWord(primaryOutput);
    final isCurrentlyFavorite =
        _outputFavorites[favoriteKey] ??
        (outputWord == null ? _isOutputFavorite : false);

    if (_inputController.text.isEmpty || primaryOutput.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please translate a word first')),
      );
      return;
    }

    try {
      if (isCurrentlyFavorite) {
        await _repository.removeFavorite(primaryOutput, _toLanguage);
        if (mounted) {
          setState(() {
            _outputFavorites = {..._outputFavorites, favoriteKey: false};
            if (primaryOutput == _primaryOutputWord) {
              _isOutputFavorite = false;
            }
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Removed from favorites')),
          );
        }
      } else {
        await _repository.addFavorite(
          word: primaryOutput,
          language: _toLanguage,
          translation: _inputController.text,
          translationLanguage: _fromLanguage,
        );
        if (mounted) {
          setState(() {
            _outputFavorites = {..._outputFavorites, favoriteKey: true};
            if (primaryOutput == _primaryOutputWord) {
              _isOutputFavorite = true;
            }
          });
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Added to favorites')));
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  // Start/Stop listening with single tap (Google Translate style)
  Future<void> _toggleListening() async {
    print('🎤 Toggle listening called. Current language: $_fromLanguage');

    // Check if FROM language supports speech recognition
    if (_fromLanguage != 'CEBUANO' &&
        _fromLanguage != 'TAGALOG' &&
        _fromLanguage != 'ENGLISH') {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Speech recognition only works for Cebuano, Tagalog, and English. '
              'Current input: $_fromLanguage.',
            ),
            duration: const Duration(seconds: 3),
          ),
        );
      }
      return;
    }

    // If already listening, stop manually
    if (_isListening) {
      print('🎤 Already listening, stopping...');
      await _stopListeningOnRelease();
      return;
    }

    // Initialize Vosk for Tagalog/English first
    if (_fromLanguage == 'TAGALOG' || _fromLanguage == 'ENGLISH') {
      print('🔧 Initializing Vosk for $_fromLanguage...');
      final voskInit = await _speechService.initializeVosk(_fromLanguage);
      if (!voskInit) {
        print('❌ Vosk initialization failed!');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Failed to initialize $_fromLanguage speech recognition. '
                'Check if model files exist.',
              ),
              duration: const Duration(seconds: 4),
              backgroundColor: Colors.red.shade700,
            ),
          );
        }
        return;
      }
      print('✅ Vosk initialized successfully');
    } else if (_fromLanguage == 'CEBUANO') {
      print('🔧 Initializing Cebuano offline model...');
      // Show spinner on mic button while the TFLite model is loading.
      if (mounted) setState(() => _isProcessing = true);
      final cebuanoInit = await _speechService.initializeCebuanoSpeech();
      if (mounted) setState(() => _isProcessing = false);
      if (!cebuanoInit) {
        print('❌ Cebuano model initialization failed!');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Failed to load Cebuano speech model. '
                'Please restart the app.',
              ),
              duration: Duration(seconds: 4),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }
      print('✅ Cebuano model initialized successfully');
    }

    // Check if speech service is available
    final available = await _speechService.isAvailable();
    if (!available) {
      print('❌ Speech service not available');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Speech recognition not available. Initializing...'),
          ),
        );
      }
      return;
    }

    print('✅ Speech service available, starting listening...');

    // Start listening
    _setListeningState(true);
    print('🎤 Calling speechService.startListening...');

    try {
      await _speechService.startListening(
        language: _fromLanguage,
        onRecordingStopped: _fromLanguage == 'CEBUANO'
            ? () {
                // Recording finished; TFLite is now running.
                // Switch mic button from "recording" animation to spinner.
                if (mounted) {
                  setState(() {
                    _isListening = false;
                    _isProcessing = true;
                  });
                  _micWaveController.stop();
                  _micWaveController.reset();
                }
              }
            : null,
        onResult: (result) async {
          print('✅ Got result: $result');
          if (mounted) {
            // Resolve STT output to the nearest dictionary word.
            final exactWord = await _repository.resolveSttWord(
              result,
              _fromLanguage,
            );

            if (exactWord == null) {
              print('⚠️ Word not found in dictionary: $result');
              _setListeningState(false);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'Word "$result" not found in $_fromLanguage dictionary. '
                    'Please try another word.',
                  ),
                  duration: const Duration(seconds: 3),
                  backgroundColor: Colors.orange.shade700,
                ),
              );
              return;
            }

            setState(() {
              _inputController.text = exactWord;
            });
            _setListeningState(false);
            _translateText();
          }
        },
        onError: () {
          print('❌ Error from speech service');
          if (mounted) {
            _setListeningState(false);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Failed to recognize $_fromLanguage speech. '
                  'Make sure microphone permission is granted.',
                ),
                duration: const Duration(seconds: 4),
                backgroundColor: Colors.red.shade700,
              ),
            );
          }
        },
      );
    } catch (e) {
      print('❌ Exception starting listening: $e');
      _setListeningState(false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            duration: const Duration(seconds: 4),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    }
  }

  // Stop listening when mic is tapped while active
  Future<void> _stopListeningOnRelease() async {
    if (!_isListening) return;

    await _speechService.stopListening(
      onResult: (result) async {
        if (mounted) {
          // Resolve STT output to the nearest dictionary word.
          final exactWord = await _repository.resolveSttWord(
            result,
            _fromLanguage,
          );

          if (exactWord == null) {
            _setListeningState(false);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Word "$result" not found in $_fromLanguage dictionary. '
                  'Please try another word.',
                ),
                duration: const Duration(seconds: 3),
              ),
            );
            return;
          }

          setState(() {
            _inputController.text = exactWord;
          });
          _setListeningState(false);
          _translateText();
        }
      },
      onError: () {
        if (mounted) {
          _setListeningState(false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Failed to recognize speech. Please try again.'),
            ),
          );
        }
      },
    );
  }

  void _setListeningState(bool listening) {
    if (!mounted) return;
    setState(() {
      _isListening = listening;
      // Stopping always clears the processing indicator as well.
      if (!listening) _isProcessing = false;
    });
    if (listening) {
      _micWaveController.repeat(reverse: true);
    } else {
      _micWaveController.stop();
      _micWaveController.reset();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Debug: Print current state
    print(
      'BUILD - FROM: $_fromLanguage (isFixed: ${_fromLanguage == 'SINAMA'})',
    );
    print('BUILD - TO: $_toLanguage (isFixed: ${_toLanguage == 'SINAMA'})');

    return WillPopScope(
      onWillPop: () async {
        Navigator.pop(context, true);
        return false;
      },
      child: Scaffold(
        backgroundColor: AppColors.backgroundWarmOffWhite,
        appBar: AppBar(
          elevation: 0,
          backgroundColor: AppColors.primaryForestGreen,
          leading: IconButton(
            icon: const Icon(
              Icons.chevron_left,
              color: AppColors.white,
              size: 32,
            ),
            onPressed: () => Navigator.pop(context, true),
          ),
          title: const Text(
            'Translator',
            style: TextStyle(
              color: AppColors.white,
              fontSize: 20,
              fontWeight: FontWeight.w600,
            ),
          ),
          centerTitle: true,
        ),
        body: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              children: [
                const SizedBox(height: 16),
                // Language selectors (vertical layout)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // FROM label
                      const Text(
                        'From',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textCharcoalGray,
                        ),
                      ),
                      const SizedBox(height: 8),
                      // Top language selector (FROM)
                      _buildLanguageSelector(
                        key: ValueKey('from_${_fromLanguage}_to_$_toLanguage'),
                        language: _fromLanguage,
                        onTap: _fromLanguage == 'SINAMA'
                            ? null
                            : () {
                                setState(() {
                                  _showFromLanguageMenu =
                                      !_showFromLanguageMenu;
                                  _showToLanguageMenu = false;
                                });
                              },
                        showMenu: _showFromLanguageMenu,
                        onSelectLanguage: (lang) {
                          setState(() {
                            _fromLanguage = lang;
                            _showFromLanguageMenu = false;
                            _leftController.clear();
                            _rightController.clear();
                            _isInputFavorite = false;
                            _isOutputFavorite = false;
                            _lastTranslatedWord = '';
                          });
                        },
                        isFixed: _fromLanguage == 'SINAMA',
                      ),
                      const SizedBox(height: 8),
                      // Auto-detect text
                      const Text(
                        'Auto-detect',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                      const SizedBox(height: 16),
                      // Swap button (centered)
                      Center(
                        child: AnimatedRotation(
                          turns: _fromLanguage == 'SINAMA' ? 0 : 0.5,
                          duration: const Duration(milliseconds: 300),
                          child: Container(
                            decoration: BoxDecoration(
                              color: AppColors.accentMutedGold,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.accentMutedGold.withOpacity(
                                    0.4,
                                  ),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: _swapLanguages,
                                customBorder: const CircleBorder(),
                                child: const Padding(
                                  padding: EdgeInsets.all(12),
                                  child: Icon(
                                    Icons.swap_vert,
                                    color: AppColors.white,
                                    size: 24,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      // TO label
                      const Text(
                        'To',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textCharcoalGray,
                        ),
                      ),
                      const SizedBox(height: 8),
                      // Bottom language selector (TO)
                      _buildLanguageSelector(
                        key: ValueKey('to_${_toLanguage}_from_$_fromLanguage'),
                        language: _toLanguage,
                        onTap: _toLanguage == 'SINAMA'
                            ? null
                            : () {
                                setState(() {
                                  _showToLanguageMenu = !_showToLanguageMenu;
                                  _showFromLanguageMenu = false;
                                });
                              },
                        showMenu: _showToLanguageMenu,
                        onSelectLanguage: (lang) {
                          setState(() {
                            _toLanguage = lang;
                            _showToLanguageMenu = false;
                            _leftController.clear();
                            _rightController.clear();
                            _isInputFavorite = false;
                            _isOutputFavorite = false;
                            _lastTranslatedWord = '';
                          });
                        },
                        isFixed: _toLanguage == 'SINAMA',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                // Input fields
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    children: [
                      // FROM input field with suggestions
                      Stack(
                        children: [
                          Column(
                            children: [
                              // FROM input field (always has input features)
                              _buildInputField(
                                controller: _inputController,
                                focusNode: _leftFocusNode,
                                hintText:
                                    'Type ${_fromLanguage.toLowerCase()}...',
                                maxLines: 3,
                                prefixIcon: IconButton(
                                  icon: Icon(
                                    _isInputFavorite
                                        ? Icons.favorite
                                        : Icons.favorite_border,
                                    color: _isInputFavorite
                                        ? AppColors.accentMutedGold
                                        : Colors.grey.shade400,
                                  ),
                                  onPressed: _toggleInputFavorite,
                                ),
                                suffixIcon:
                                    (_fromLanguage == 'CEBUANO' ||
                                        _fromLanguage == 'TAGALOG' ||
                                        _fromLanguage == 'ENGLISH')
                                    ? _buildMicButton()
                                    : null,
                              ),
                              // Suggestions dropdown
                              if (_showSuggestions && _suggestions.isNotEmpty)
                                _buildSuggestionsDropdown(),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _buildTranslationResults(),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                // Translate button
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: _buildModernButton(
                    label: 'Translate',
                    onPressed: _translateText,
                    isLoading: _isTranslating,
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLanguageSelector({
    Key? key,
    required String language,
    required VoidCallback? onTap,
    required bool showMenu,
    required Function(String) onSelectLanguage,
    bool isFixed = false,
  }) {
    print(
      '_buildLanguageSelector: language=$language, isFixed=$isFixed, showMenu=$showMenu',
    );
    return Column(
      key: key,
      children: [
        GestureDetector(
          onTap: isFixed ? null : onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.white,
              border: Border.all(
                color: showMenu
                    ? AppColors.primaryForestGreen
                    : AppColors.secondarySageGreen,
                width: showMenu ? 2 : 1.5,
              ),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: AppColors.shadowColor,
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  language,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryForestGreen,
                  ),
                ),
                if (!isFixed)
                  Icon(
                    showMenu ? Icons.expand_less : Icons.expand_more,
                    color: AppColors.primaryForestGreen,
                    size: 20,
                  ),
              ],
            ),
          ),
        ),
        if (showMenu && !isFixed)
          Container(
            margin: const EdgeInsets.only(top: 8),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: AppColors.shadowColor,
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: _otherLanguages
                  .where((lang) => lang != language)
                  .map(
                    (lang) => GestureDetector(
                      onTap: () => onSelectLanguage(lang),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Text(
                          lang,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: AppColors.textCharcoalGray,
                          ),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
      ],
    );
  }

  Widget _buildInputField({
    required TextEditingController controller,
    String? hintText,
    FocusNode? focusNode,
    bool readOnly = false,
    int maxLines = 1,
    Widget? prefixIcon,
    Widget? suffixIcon,
  }) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadowColor,
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        readOnly: readOnly,
        maxLines: maxLines,
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 14),
          filled: true,
          fillColor: AppColors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(20),
            borderSide: BorderSide(color: Colors.grey.shade300),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(20),
            borderSide: BorderSide(color: Colors.grey.shade300, width: 1.5),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(20),
            borderSide: const BorderSide(
              color: AppColors.primaryForestGreen,
              width: 2,
            ),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 16,
          ),
          prefixIcon: prefixIcon,
          suffixIcon: suffixIcon,
        ),
        style: const TextStyle(
          fontSize: 15,
          color: AppColors.textCharcoalGray,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  Widget _buildTranslationResults() {
    if (_isTranslating) {
      return _buildInputField(
        controller: _outputController,
        readOnly: true,
        hintText: 'Translating...',
        maxLines: 2,
      );
    }

    if (_translatedResults.isEmpty) {
      return _buildInputField(
        controller: _outputController,
        readOnly: true,
        hintText: 'Translation appears here...',
        maxLines: 2,
      );
    }

    return Column(
      children: [
        for (int index = 0; index < _translatedResults.length; index++)
          Padding(
            padding: EdgeInsets.only(
              bottom: index == _translatedResults.length - 1 ? 0 : 12,
            ),
            child: _buildTranslationResultCard(
              word: _translatedResults[index],
              isPrimary: index == 0,
            ),
          ),
      ],
    );
  }

  Widget _buildTranslationResultCard({
    required String word,
    required bool isPrimary,
  }) {
    final isFavorite =
        _outputFavorites[_favoriteKeyForWord(word)] ??
        (isPrimary ? _isOutputFavorite : false);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadowColor,
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.grey.shade300, width: 1.5),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 44,
              child: IconButton(
                icon: Icon(
                  isFavorite ? Icons.favorite : Icons.favorite_border,
                  color: isFavorite
                      ? AppColors.accentMutedGold
                      : Colors.grey.shade400,
                ),
                onPressed: () => _toggleOutputFavorite(word),
              ),
            ),
            Expanded(
              child: Text(
                word,
                style: const TextStyle(
                  fontSize: 15,
                  color: AppColors.textCharcoalGray,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            IconButton(
              icon: Icon(Icons.volume_up, color: Colors.grey.shade600),
              onPressed: () async {
                await _speechService.speak(word, language: _toLanguage);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMicButton() {
    // While the model is loading (first tap) or TFLite is running: show spinner.
    if (_isProcessing) {
      return IconButton(
        onPressed: null, // disabled while processing
        tooltip: 'Processing…',
        icon: const SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    return IconButton(
      onPressed: _toggleListening,
      tooltip: _isListening
          ? 'Tap to stop'
          : 'Tap to speak ${_fromLanguage.toLowerCase()}',
      icon: SizedBox(
        width: 34,
        height: 34,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (_isListening)
              AnimatedBuilder(
                animation: _micWaveScale,
                builder: (context, child) {
                  return Transform.scale(
                    scale: _micWaveScale.value,
                    child: child,
                  );
                },
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.red.withOpacity(0.20),
                  ),
                ),
              ),
            Icon(
              _isListening ? Icons.mic : Icons.mic_none,
              color: _isListening
                  ? Colors.red.shade600
                  : AppColors.primaryForestGreen,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModernButton({
    required String label,
    required VoidCallback onPressed,
    bool isLoading = false,
  }) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryForestGreen.withOpacity(0.4),
            blurRadius: 16,
            offset: const Offset(0, 6),
            spreadRadius: 1,
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: isLoading ? null : onPressed,
          customBorder: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(
              color: AppColors.primaryForestGreen,
              borderRadius: BorderRadius.circular(28),
            ),
            child: Center(
              child: isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          AppColors.white,
                        ),
                      ),
                    )
                  : Text(
                      label,
                      style: const TextStyle(
                        color: AppColors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSuggestionsDropdown() {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      margin: const EdgeInsets.only(top: 4),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadowColor.withOpacity(0.15),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Suggestions header
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primaryForestGreen.withOpacity(0.05),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(16),
                    topRight: Radius.circular(16),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.lightbulb_outline,
                      size: 16,
                      color: AppColors.primaryForestGreen,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Suggestions',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryForestGreen,
                      ),
                    ),
                  ],
                ),
              ),
              // Suggestions list - constrained height for scrolling
              ConstrainedBox(
                constraints: const BoxConstraints(
                  maxHeight: 300, // Limit height to make it scrollable
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  itemCount: _suggestions.length,
                  separatorBuilder: (context, index) => Divider(
                    height: 1,
                    color: Colors.grey.shade200,
                    indent: 16,
                    endIndent: 16,
                  ),
                  itemBuilder: (context, index) {
                    final suggestion = _suggestions[index];
                    return InkWell(
                      onTap: () => _selectSuggestion(suggestion),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.history,
                              size: 18,
                              color: Colors.grey.shade600,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                suggestion,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.textCharcoalGray,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Icon(
                              Icons.arrow_forward_ios,
                              size: 14,
                              color: Colors.grey.shade400,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
