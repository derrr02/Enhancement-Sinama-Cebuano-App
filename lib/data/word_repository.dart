// ignore: unused_import
import 'package:sqflite/sqflite.dart';
import 'word_database.dart';
import '../services/translation_api_service.dart';
import '../services/api_config.dart';

class WordRepository {
  final WordDatabase _db = WordDatabase.instance;

  String _canonicalizeQuotesAndApostrophes(String text) {
    return text
        // Normalize apostrophe variants to straight apostrophe.
        .replaceAll('\u2018', "'")
        .replaceAll('\u2019', "'")
        .replaceAll('`', "'")
        .replaceAll('´', "'")
        // Normalize quote variants to straight double quote.
        .replaceAll('\u201C', '"')
        .replaceAll('\u201D', '"')
        .replaceAll('«', '"')
        .replaceAll('»', '"');
  }

  List<String> _dedupeWords(Iterable<String> words) {
    final seen = <String>{};
    final deduped = <String>[];

    for (final word in words) {
      final trimmed = word.trim();
      if (trimmed.isEmpty) continue;

      final key = trimmed.toLowerCase();
      if (seen.add(key)) {
        deduped.add(trimmed);
      }
    }

    return deduped;
  }

  String _normalizeWord(String word) {
    final canonical = _canonicalizeQuotesAndApostrophes(word);
    return canonical
        .toLowerCase()
        .trim()
        // Remove common punctuation marks that STT doesn't output
        // NOTE: We keep apostrophes ' \u2018 \u2019 because they're significant in Filipino words
        .replaceAll(RegExp('[?!.,;:"]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  // Aggressive normalization for fallback matching (removes ALL punctuation)
  String _normalizeWordAggressive(String word) {
    final canonical = _canonicalizeQuotesAndApostrophes(word);
    return canonical
        .toLowerCase()
        .trim()
        // Remove ALL punctuation including apostrophes
        .replaceAll(RegExp('[?!.,;:"\'-]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  int _levenshteinDistance(String a, String b) {
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;

    final rows = a.length + 1;
    final cols = b.length + 1;
    final matrix = List.generate(rows, (_) => List.filled(cols, 0));

    for (int i = 0; i < rows; i++) {
      matrix[i][0] = i;
    }
    for (int j = 0; j < cols; j++) {
      matrix[0][j] = j;
    }

    for (int i = 1; i < rows; i++) {
      for (int j = 1; j < cols; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        final deletion = matrix[i - 1][j] + 1;
        final insertion = matrix[i][j - 1] + 1;
        final substitution = matrix[i - 1][j - 1] + cost;
        matrix[i][j] = [
          deletion,
          insertion,
          substitution,
        ].reduce((x, y) => x < y ? x : y);
      }
    }

    return matrix[a.length][b.length];
  }

  Future<int?> _findWordId(String table, String word) async {
    final db = await _db.database;
    final normalizedInput = _normalizeWord(word);

    if (normalizedInput.isEmpty) return null;

    // First pass: exact match
    final exact = await db.query(
      table,
      columns: ['id'],
      where: 'LOWER(word) = ?',
      whereArgs: [normalizedInput],
      limit: 1,
    );

    if (exact.isNotEmpty) {
      return exact.first['id'] as int;
    }

    // Second pass: scan for similar words (handles punctuation variants and minor typos).
    final firstToken = normalizedInput.split(' ').first;
    final prefixCandidates = await db.query(
      table,
      columns: ['id', 'word'],
      where: 'LOWER(word) LIKE ?',
      whereArgs: ['$firstToken%'],
      limit: 120,
    );
    final containsCandidates = await db.query(
      table,
      columns: ['id', 'word'],
      where: 'LOWER(word) LIKE ?',
      whereArgs: ['%$firstToken%'],
      limit: 220,
    );
    final candidates = <Map<String, Object?>>[];
    final seenCandidateIds = <Object?>{};
    for (final row in [...prefixCandidates, ...containsCandidates]) {
      if (seenCandidateIds.add(row['id'])) {
        candidates.add(row);
      }
    }

    for (final row in candidates) {
      final candidateWord = _normalizeWord((row['word'] as String?) ?? '');

      if (candidateWord == normalizedInput) {
        return row['id'] as int;
      }

      // Allow very minor variations (1 char difference) for STT/typo tolerance.
      if (_levenshteinDistance(candidateWord, normalizedInput) == 1) {
        return row['id'] as int;
      }
    }

    // Third pass: aggressive normalization (removes apostrophes)
    final aggressiveInput = _normalizeWordAggressive(word);
    if (aggressiveInput != normalizedInput) {
      final aggressiveFirstToken = aggressiveInput.split(' ').first;
      final aggressivePrefixCandidates = await db.query(
        table,
        columns: ['id', 'word'],
        where: 'LOWER(word) LIKE ?',
        whereArgs: ['$aggressiveFirstToken%'],
        limit: 120,
      );
      final aggressiveContainsCandidates = await db.query(
        table,
        columns: ['id', 'word'],
        where: 'LOWER(word) LIKE ?',
        whereArgs: ['%$aggressiveFirstToken%'],
        limit: 220,
      );

      final aggressiveCandidates = <Map<String, Object?>>[];
      final seenAggressiveIds = <Object?>{};
      for (final row in [
        ...aggressivePrefixCandidates,
        ...aggressiveContainsCandidates,
      ]) {
        if (seenAggressiveIds.add(row['id'])) {
          aggressiveCandidates.add(row);
        }
      }

      for (final row in aggressiveCandidates) {
        final candidateWord = _normalizeWordAggressive(
          (row['word'] as String?) ?? '',
        );
        if (candidateWord == aggressiveInput) {
          return row['id'] as int;
        }
      }
    }

    // Final fallback: broader scan for hard punctuation cases.
    final broadCandidates = await db.query(
      table,
      columns: ['id', 'word'],
      orderBy: 'word COLLATE NOCASE',
      limit: 600,
    );
    for (final row in broadCandidates) {
      final candidateWord = (row['word'] as String?) ?? '';
      if (candidateWord.isEmpty) continue;

      final normalizedCandidate = _normalizeWord(candidateWord);
      if (normalizedCandidate == normalizedInput) {
        return row['id'] as int;
      }

      if (_normalizeWordAggressive(candidateWord) == aggressiveInput) {
        return row['id'] as int;
      }
    }

    return null;
  }

  Future<String?> getSinamaAudioPath(String sinamaWord) async {
    try {
      final db = await _db.database;
      final sinamaId = await _findWordId('sinama_words', sinamaWord);

      if (sinamaId == null) {
        return null;
      }

      final result = await db.query(
        'sinama_words',
        columns: ['audio_path'],
        where: 'id = ?',
        whereArgs: [sinamaId],
        limit: 1,
      );

      if (result.isEmpty) {
        return null;
      }

      return result.first['audio_path'] as String?;
    } catch (e) {
      print('Error getting Sinama audio path for "$sinamaWord": $e');
      return null;
    }
  }

  Future<List<String>> _searchWordsByTable(String table, String query) async {
    try {
      final db = await _db.database;
      if (query.isEmpty) {
        return [];
      }

      final rawQuery = query.toLowerCase().trim();
      final normalizedQuery = _normalizeWord(query);

      if (normalizedQuery.isEmpty) {
        return [];
      }

      final searchPattern = '$rawQuery%';
      final normalizedPattern = '$normalizedQuery%';

      // First search: direct LIKE match (preserves apostrophes)
      final results = await db.query(
        table,
        where: 'LOWER(word) LIKE ?',
        whereArgs: [searchPattern],
        orderBy: 'word COLLATE NOCASE',
        limit: 100,
      );

      final words = results.map((row) => row['word'] as String).toSet();

      // Also search using normalized pattern so words with quote/punctuation
      // variants remain discoverable.
      if (normalizedQuery != rawQuery) {
        final normalizedResults = await db.query(
          table,
          where: 'LOWER(word) LIKE ?',
          whereArgs: [normalizedPattern],
          orderBy: 'word COLLATE NOCASE',
          limit: 120,
        );
        words.addAll(normalizedResults.map((row) => row['word'] as String));
      }

      // Second search: aggressive match (for finding words with apostrophes when user types without)
      // Example: user types "dalawampuisa" -> finds "dalawampu't isa"
      final aggressiveQuery = _normalizeWordAggressive(query);
      if (aggressiveQuery.isNotEmpty) {
        // Get words that either start with or contain the token.
        final firstToken = aggressiveQuery.split(' ').first;
        final aggressivePrefixCandidates = await db.query(
          table,
          where: 'LOWER(word) LIKE ?',
          whereArgs: ['$firstToken%'],
          orderBy: 'word COLLATE NOCASE',
          limit: 150,
        );

        final aggressiveContainsCandidates = await db.query(
          table,
          where: 'LOWER(word) LIKE ?',
          whereArgs: ['%$firstToken%'],
          orderBy: 'word COLLATE NOCASE',
          limit: 220,
        );

        // Filter candidates using aggressive normalization
        for (final row in [
          ...aggressivePrefixCandidates,
          ...aggressiveContainsCandidates,
        ]) {
          final word = row['word'] as String;
          final normalizedWord = _normalizeWordAggressive(word);
          if (normalizedWord.startsWith(aggressiveQuery) ||
              normalizedWord.contains(aggressiveQuery)) {
            words.add(word);
          }
        }
      }

      final wordList = words.toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      print('Search in $table for "$query": found ${wordList.length} results');
      return wordList.take(100).toList();
    } catch (e, stackTrace) {
      print('Error searching $table for "$query": $e');
      print('Stack trace: $stackTrace');
      return [];
    }
  }

  // Get Sinama words that match a search query
  Future<List<String>> searchSinamaWords(String query) {
    return _searchWordsByTable('sinama_words', query);
  }

  // Get Cebuano words that match a search query
  Future<List<String>> searchCebuanoWords(String query) {
    return _searchWordsByTable('cebuano_words', query);
  }

  // Get Tagalog words that match a search query
  Future<List<String>> searchTagalogWords(String query) {
    return _searchWordsByTable('tagalog_words', query);
  }

  // Get English words that match a search query
  Future<List<String>> searchEnglishWords(String query) {
    return _searchWordsByTable('english_words', query);
  }

  // Check if a word exists and return the original formatted word from database
  Future<String?> findExactWord(String word, String language) async {
    try {
      final db = await _db.database;
      final table = _getTableName(language);
      final normalizedInput = _normalizeWord(word);

      if (normalizedInput.isEmpty) return null;

      // First pass: exact match (fast path with apostrophes preserved)
      var results = await db.query(
        table,
        where: 'LOWER(word) = ?',
        whereArgs: [normalizedInput],
        limit: 1,
      );

      if (results.isNotEmpty) {
        return results.first['word'] as String;
      }

      // Second pass: candidate scan with normal normalization and near-match.
      final firstToken = normalizedInput.split(' ').first;
      final prefixCandidates = await db.query(
        table,
        where: 'LOWER(word) LIKE ?',
        whereArgs: ['$firstToken%'],
        limit: 120,
      );

      final containsCandidates = await db.query(
        table,
        where: 'LOWER(word) LIKE ?',
        whereArgs: ['%$firstToken%'],
        limit: 220,
      );

      final candidates = <Map<String, Object?>>[];
      final seenCandidateIds = <Object?>{};
      for (final row in [...prefixCandidates, ...containsCandidates]) {
        if (seenCandidateIds.add(row['id'])) {
          candidates.add(row);
        }
      }

      for (final row in candidates) {
        final candidate = _normalizeWord((row['word'] as String?) ?? '');
        if (candidate == normalizedInput) {
          return row['word'] as String;
        }

        final distance = _levenshteinDistance(candidate, normalizedInput);
        if (distance == 1) {
          print('Near-match accepted: "$word" -> "${row['word']}"');
          return row['word'] as String;
        }
      }

      // Third pass: aggressive normalization (removes apostrophes) for STT fallback
      // This handles cases where STT outputs "dalawampuisa" but DB has "dalawampu't isa"
      final aggressiveInput = _normalizeWordAggressive(word);
      if (aggressiveInput != normalizedInput) {
        final aggressiveFirstToken = aggressiveInput.split(' ').first;
        final aggressivePrefixCandidates = await db.query(
          table,
          where: 'LOWER(word) LIKE ?',
          whereArgs: ['$aggressiveFirstToken%'],
          limit: 120,
        );

        final aggressiveContainsCandidates = await db.query(
          table,
          where: 'LOWER(word) LIKE ?',
          whereArgs: ['%$aggressiveFirstToken%'],
          limit: 220,
        );

        final aggressiveCandidates = <Map<String, Object?>>[];
        final seenAggressiveIds = <Object?>{};
        for (final row in [
          ...aggressivePrefixCandidates,
          ...aggressiveContainsCandidates,
        ]) {
          if (seenAggressiveIds.add(row['id'])) {
            aggressiveCandidates.add(row);
          }
        }

        for (final row in aggressiveCandidates) {
          final candidate = _normalizeWordAggressive(
            (row['word'] as String?) ?? '',
          );
          if (candidate == aggressiveInput) {
            print(
              'Aggressive match: "$word" -> "${row['word']}" (apostrophe handling)',
            );
            return row['word'] as String;
          }
        }
      }

      // Final fallback: broader scan so punctuation-heavy words still resolve.
      final broad = await db.query(
        table,
        columns: ['word'],
        orderBy: 'word COLLATE NOCASE',
        limit: 600,
      );

      for (final row in broad) {
        final candidateWord = (row['word'] as String?) ?? '';
        if (candidateWord.isEmpty) continue;

        final candidate = _normalizeWord(candidateWord);
        if (candidate == normalizedInput) {
          return candidateWord;
        }

        if (_normalizeWordAggressive(candidateWord) == aggressiveInput) {
          return candidateWord;
        }
      }

      return null;
    } catch (e) {
      print('Error finding exact word: $e');
      return null;
    }
  }

  /// Resolve STT text to the nearest dictionary word.
  ///
  /// This is more tolerant than [findExactWord] and is intended for
  /// speech-recognition output that may include extra words or inflected forms.
  Future<String?> resolveSttWord(String recognizedText, String language) async {
    try {
      final normalizedText = _normalizeWord(recognizedText);
      if (normalizedText.isEmpty) return null;

      // 1) Fast path: direct match against the full recognition result.
      final direct = await findExactWord(normalizedText, language);
      if (direct != null) {
        return direct;
      }

      final tokens = normalizedText
          .split(' ')
          .map((token) => token.trim())
          .where((token) => token.isNotEmpty)
          .toList();

      if (tokens.isEmpty) return null;

      // 2) Try phrase segments first (important when recognizer returns short phrases).
      final phraseCandidates = <String>[];
      for (int size = tokens.length; size >= 1; size--) {
        for (int start = 0; start + size <= tokens.length; start++) {
          phraseCandidates.add(tokens.sublist(start, start + size).join(' '));
        }
      }

      final variantCandidates = <String>{};
      for (final phrase in phraseCandidates) {
        variantCandidates.add(phrase);
        if (language.toUpperCase() == 'ENGLISH') {
          variantCandidates.addAll(_generateEnglishSttVariants(phrase));
        }
      }

      for (final candidate in variantCandidates) {
        final matched = await findExactWord(candidate, language);
        if (matched != null) {
          print('✅ STT resolved "$recognizedText" -> "$matched"');
          return matched;
        }
      }

      // 3) Fuzzy fallback against likely dictionary candidates.
      final fuzzyMatch = await _findBestApproximateWord(
        searchText: normalizedText,
        language: language,
        candidateVariants: variantCandidates,
      );

      if (fuzzyMatch != null) {
        print('✅ STT fuzzy-resolved "$recognizedText" -> "$fuzzyMatch"');
      }

      return fuzzyMatch;
    } catch (e) {
      print('Error resolving STT word "$recognizedText" ($language): $e');
      return null;
    }
  }

  Set<String> _generateEnglishSttVariants(String input) {
    final variants = <String>{};
    final words = input
        .split(' ')
        .map((w) => w.trim())
        .where((w) => w.isNotEmpty)
        .toList();

    if (words.isEmpty) return variants;

    final homophones = <String, List<String>>{
      'to': ['two', 'too'],
      'two': ['to', 'too'],
      'too': ['to', 'two'],
      'for': ['four'],
      'four': ['for'],
      'one': ['won'],
      'won': ['one'],
      'ate': ['eight'],
      'eight': ['ate'],
      'tree': ['three'],
      'free': ['three'],
      'sick': ['six'],
      'sex': ['six'],
    };

    for (int i = 0; i < words.length; i++) {
      final word = words[i];

      // Basic stemming-like variants to map spoken forms to base entries.
      final stems = <String>{word};
      if (word.endsWith('ing') && word.length > 4) {
        stems.add(word.substring(0, word.length - 3));
      }
      if (word.endsWith('ed') && word.length > 3) {
        stems.add(word.substring(0, word.length - 2));
      }
      if (word.endsWith('es') && word.length > 3) {
        stems.add(word.substring(0, word.length - 2));
      }
      if (word.endsWith('s') && word.length > 2) {
        stems.add(word.substring(0, word.length - 1));
      }

      final alternatives = <String>{
        ...stems,
        ...(homophones[word] ?? const []),
      };

      for (final alt in alternatives) {
        final replaced = [...words];
        replaced[i] = alt;
        variants.add(replaced.join(' '));
        variants.add(alt);
      }
    }

    return variants;
  }

  Future<String?> _findBestApproximateWord({
    required String searchText,
    required String language,
    required Set<String> candidateVariants,
  }) async {
    final db = await _db.database;
    final table = _getTableName(language);
    final normalizedSearch = _normalizeWord(searchText);
    if (normalizedSearch.isEmpty) return null;

    final tokens = normalizedSearch
        .split(' ')
        .map((token) => token.trim())
        .where((token) => token.length >= 2)
        .toList();

    final prefixes = <String>{
      if (tokens.isNotEmpty) tokens.first,
      if (tokens.length > 1) tokens.last,
      normalizedSearch.split(' ').first,
    };

    final rows = <Map<String, Object?>>[];
    final seenIds = <Object?>{};

    for (final prefix in prefixes) {
      final result = await db.query(
        table,
        columns: ['id', 'word'],
        where: 'LOWER(word) LIKE ?',
        whereArgs: ['$prefix%'],
        limit: 220,
      );
      for (final row in result) {
        if (seenIds.add(row['id'])) {
          rows.add(row);
        }
      }
    }

    // If prefix-scoped search yields nothing, do one broader pass.
    if (rows.isEmpty) {
      final broad = await db.query(
        table,
        columns: ['id', 'word'],
        orderBy: 'word COLLATE NOCASE',
        limit: 600,
      );
      rows.addAll(broad);
    }

    if (rows.isEmpty) return null;

    final normalizedCandidates = <String>{
      normalizedSearch,
      ...candidateVariants.map(_normalizeWord),
      ...candidateVariants.map(_normalizeWordAggressive),
    }..removeWhere((item) => item.isEmpty);

    String? bestWord;
    int bestScore = 1 << 30;

    for (final row in rows) {
      final word = (row['word'] as String?) ?? '';
      if (word.isEmpty) continue;

      final normalizedWord = _normalizeWord(word);
      final aggressiveWord = _normalizeWordAggressive(word);

      var localBest = 1 << 30;
      for (final candidate in normalizedCandidates) {
        final d1 = _levenshteinDistance(normalizedWord, candidate);
        final d2 = _levenshteinDistance(
          aggressiveWord,
          _normalizeWordAggressive(candidate),
        );
        final d = d1 < d2 ? d1 : d2;
        if (d < localBest) {
          localBest = d;
        }
        if (localBest == 0) break;
      }

      if (localBest < bestScore) {
        bestScore = localBest;
        bestWord = word;
      }
    }

    if (bestWord == null) return null;

    final normalizedLen = normalizedSearch.length;
    final maxAllowedDistance = normalizedLen <= 4
        ? 1
        : (normalizedLen <= 8 ? 2 : 3);

    if (bestScore <= maxAllowedDistance) {
      return bestWord;
    }

    return null;
  }

  // Check if a word exists in a specific language table
  Future<bool> wordExists(String word, String language) async {
    final found = await findExactWord(word, language);
    return found != null;
  }

  // Get table name for a language
  String _getTableName(String language) {
    switch (language.toUpperCase()) {
      case 'SINAMA':
        return 'sinama_words';
      case 'CEBUANO':
        return 'cebuano_words';
      case 'TAGALOG':
        return 'tagalog_words';
      case 'ENGLISH':
        return 'english_words';
      default:
        return 'sinama_words';
    }
  }

  // Get translations for a Sinama word
  // Uses internet API for Cebuano translations, database for others
  Future<Map<String, List<String>>> getSinamaTranslations(
    String sinamaWord,
  ) async {
    try {
      final db = await _db.database;

      // Get Sinama word ID using normalized, case-insensitive lookup.
      final sinamaId = await _findWordId('sinama_words', sinamaWord);

      if (sinamaId == null) {
        print('Sinama word "$sinamaWord" not found in database');
        return {'cebuano': [], 'tagalog': [], 'english': []};
      }

      // Get Cebuano translations - Try API first unless forced offline
      List<String> cebuanoList = [];
      if (!ApiConfig.forceOfflineTranslation) {
        try {
          print('🌐 Attempting API translation: Sama → Cebuano');
          final apiResults = await TranslationApiService.translateSamaToCebuano(
            sinamaWord,
          );
          if (apiResults.isNotEmpty) {
            print('✅ API translation successful: ${apiResults.length} results');
            cebuanoList = apiResults;
          }
        } catch (e) {
          print('⚠️ API translation failed, using offline database: $e');
        }
      } else {
        print('ℹ️ Forced offline translation mode enabled');
      }

      // Fallback to database if API fails
      if (cebuanoList.isEmpty) {
        print('📀 Using offline database for Cebuano translation');
        final cebuanoResults = await db.rawQuery(
          '''
          SELECT c.word 
          FROM cebuano_words c
          INNER JOIN sinama_cebuano_translations t ON c.id = t.cebuano_id
          WHERE t.sinama_id = ?
        ''',
          [sinamaId],
        );
        cebuanoList = cebuanoResults
            .map((row) => row['word'] as String)
            .toList();
      }

      // Get Tagalog translations (offline only)
      final tagalogResults = await db.rawQuery(
        '''
        SELECT t.word 
        FROM tagalog_words t
        INNER JOIN sinama_tagalog_translations st ON t.id = st.tagalog_id
        WHERE st.sinama_id = ?
      ''',
        [sinamaId],
      );

      // Get English translations (offline only)
      final englishResults = await db.rawQuery(
        '''
        SELECT e.word 
        FROM english_words e
        INNER JOIN sinama_english_translations se ON e.id = se.english_id
        WHERE se.sinama_id = ?
      ''',
        [sinamaId],
      );

      final result = {
        'cebuano': cebuanoList,
        'tagalog': tagalogResults.map((row) => row['word'] as String).toList(),
        'english': englishResults.map((row) => row['word'] as String).toList(),
      };

      print(
        'Sinama translations for "$sinamaWord": Cebuano=${result['cebuano']!.length}, Tagalog=${result['tagalog']!.length}, English=${result['english']!.length}',
      );
      return result;
    } catch (e, stackTrace) {
      print('Error getting Sinama translations for "$sinamaWord": $e');
      print('Stack trace: $stackTrace');
      return {'cebuano': [], 'tagalog': [], 'english': []};
    }
  }

  // Get translations for a Cebuano word (reverse lookup)
  // Uses internet API first, then falls back to local database
  Future<List<String>> getCebuanoToSinama(String cebuanoWord) async {
    final collected = <String>[];

    // Try API translation first unless forced offline
    if (!ApiConfig.forceOfflineTranslation) {
      try {
        print('🌐 Attempting API translation: Cebuano → Sama');
        final apiResults = await TranslationApiService.translateCebuanoToSama(
          cebuanoWord,
        );

        if (apiResults.isNotEmpty) {
          print('✅ API translation successful: ${apiResults.length} results');
          collected.addAll(apiResults);
        }
      } catch (e) {
        print('⚠️ API translation failed, using offline database: $e');
      }
    } else {
      print('ℹ️ Forced offline translation mode enabled');
    }

    // Fallback to offline database
    print('📀 Using offline database for translation');
    final db = await _db.database;

    final normalizedInput = _normalizeWord(cebuanoWord);
    if (normalizedInput.isEmpty) {
      return [];
    }

    // Gather translations from all Cebuano rows sharing the same word text.
    // This preserves multiple valid Sinama meanings for repeated Cebuano words.
    final exactResults = await db.rawQuery(
      '''
      SELECT DISTINCT s.word
      FROM sinama_words s
      INNER JOIN sinama_cebuano_translations t ON s.id = t.sinama_id
      INNER JOIN cebuano_words c ON c.id = t.cebuano_id
      WHERE LOWER(c.word) = ?
      ORDER BY s.word COLLATE NOCASE
    ''',
      [normalizedInput],
    );

    if (exactResults.isNotEmpty) {
      collected.addAll(exactResults.map((row) => row['word'] as String));
      return _dedupeWords(collected);
    }

    // Fallback: keep tolerant matching behavior for minor STT/typing variations.
    final cebuanoId = await _findWordId('cebuano_words', cebuanoWord);
    if (cebuanoId == null) {
      return [];
    }

    final fallbackResults = await db.rawQuery(
      '''
      SELECT s.word 
      FROM sinama_words s
      INNER JOIN sinama_cebuano_translations t ON s.id = t.sinama_id
      WHERE t.cebuano_id = ?
    ''',
      [cebuanoId],
    );

    collected.addAll(fallbackResults.map((row) => row['word'] as String));

    return _dedupeWords(collected);
  }

  // Get translations for Tagalog word (reverse lookup)
  Future<List<String>> getTagalogToSinama(String tagalogWord) async {
    final db = await _db.database;

    final normalizedInput = _normalizeWord(tagalogWord);
    if (normalizedInput.isEmpty) {
      return [];
    }

    final exactResults = await db.rawQuery(
      '''
      SELECT DISTINCT s.word
      FROM sinama_words s
      INNER JOIN sinama_tagalog_translations t ON s.id = t.sinama_id
      INNER JOIN tagalog_words tg ON tg.id = t.tagalog_id
      WHERE LOWER(tg.word) = ?
      ORDER BY s.word COLLATE NOCASE
    ''',
      [normalizedInput],
    );

    if (exactResults.isNotEmpty) {
      return _dedupeWords(exactResults.map((row) => row['word'] as String));
    }

    final tagalogId = await _findWordId('tagalog_words', tagalogWord);

    if (tagalogId == null) {
      return [];
    }

    final fallbackResults = await db.rawQuery(
      '''
      SELECT s.word 
      FROM sinama_words s
      INNER JOIN sinama_tagalog_translations t ON s.id = t.sinama_id
      WHERE t.tagalog_id = ?
    ''',
      [tagalogId],
    );

    return _dedupeWords(fallbackResults.map((row) => row['word'] as String));
  }

  // Get translations for English word (reverse lookup)
  Future<List<String>> getEnglishToSinama(String englishWord) async {
    final db = await _db.database;

    final normalizedInput = _normalizeWord(englishWord);
    if (normalizedInput.isEmpty) {
      return [];
    }

    final exactResults = await db.rawQuery(
      '''
      SELECT DISTINCT s.word
      FROM sinama_words s
      INNER JOIN sinama_english_translations t ON s.id = t.sinama_id
      INNER JOIN english_words e ON e.id = t.english_id
      WHERE LOWER(e.word) = ?
      ORDER BY s.word COLLATE NOCASE
    ''',
      [normalizedInput],
    );

    if (exactResults.isNotEmpty) {
      return _dedupeWords(exactResults.map((row) => row['word'] as String));
    }

    final englishId = await _findWordId('english_words', englishWord);

    if (englishId == null) {
      return [];
    }

    final fallbackResults = await db.rawQuery(
      '''
      SELECT s.word 
      FROM sinama_words s
      INNER JOIN sinama_english_translations t ON s.id = t.sinama_id
      WHERE t.english_id = ?
    ''',
      [englishId],
    );

    return _dedupeWords(fallbackResults.map((row) => row['word'] as String));
  }

  // Get translations for Tagalog word to Cebuano (direct lookup using matching IDs)
  Future<List<String>> getTagalogToCebuano(String tagalogWord) async {
    final db = await _db.database;

    final tagalogId = await _findWordId('tagalog_words', tagalogWord);

    if (tagalogId == null) {
      return [];
    }

    // Since IDs match, directly get Cebuano word with same ID
    final cebuanoResult = await db.query(
      'cebuano_words',
      where: 'id = ?',
      whereArgs: [tagalogId],
      limit: 1,
    );

    if (cebuanoResult.isEmpty) {
      return [];
    }

    return [cebuanoResult.first['word'] as String];
  }

  // Get translations for Cebuano word to Tagalog (direct lookup using matching IDs)
  Future<List<String>> getCebuanoToTagalog(String cebuanoWord) async {
    final db = await _db.database;

    final cebuanoId = await _findWordId('cebuano_words', cebuanoWord);

    if (cebuanoId == null) {
      return [];
    }

    // Since IDs match, directly get Tagalog word with same ID
    final tagalogResult = await db.query(
      'tagalog_words',
      where: 'id = ?',
      whereArgs: [cebuanoId],
      limit: 1,
    );

    if (tagalogResult.isEmpty) {
      return [];
    }

    return [tagalogResult.first['word'] as String];
  }

  // Get translations for Tagalog word to English (direct lookup using matching IDs)
  Future<List<String>> getTagalogToEnglish(String tagalogWord) async {
    final db = await _db.database;

    final tagalogId = await _findWordId('tagalog_words', tagalogWord);

    if (tagalogId == null) {
      return [];
    }

    // Since IDs match, directly get English word with same ID
    final englishResult = await db.query(
      'english_words',
      where: 'id = ?',
      whereArgs: [tagalogId],
      limit: 1,
    );

    if (englishResult.isEmpty) {
      return [];
    }

    return [englishResult.first['word'] as String];
  }

  // Get translations for English word to Tagalog (direct lookup using matching IDs)
  Future<List<String>> getEnglishToTagalog(String englishWord) async {
    final db = await _db.database;

    final englishId = await _findWordId('english_words', englishWord);

    if (englishId == null) {
      return [];
    }

    // Since IDs match, directly get Tagalog word with same ID
    final tagalogResult = await db.query(
      'tagalog_words',
      where: 'id = ?',
      whereArgs: [englishId],
      limit: 1,
    );

    if (tagalogResult.isEmpty) {
      return [];
    }

    return [tagalogResult.first['word'] as String];
  }

  // Get translations for Cebuano word to English (direct lookup using matching IDs)
  Future<List<String>> getCebuanoToEnglish(String cebuanoWord) async {
    final db = await _db.database;

    final cebuanoId = await _findWordId('cebuano_words', cebuanoWord);

    if (cebuanoId == null) {
      return [];
    }

    // Since IDs match, directly get English word with same ID
    final englishResult = await db.query(
      'english_words',
      where: 'id = ?',
      whereArgs: [cebuanoId],
      limit: 1,
    );

    if (englishResult.isEmpty) {
      return [];
    }

    return [englishResult.first['word'] as String];
  }

  // Get translations for English word to Cebuano (direct lookup using matching IDs)
  Future<List<String>> getEnglishToCebuano(String englishWord) async {
    final db = await _db.database;

    final englishId = await _findWordId('english_words', englishWord);

    if (englishId == null) {
      return [];
    }

    // Since IDs match, directly get Cebuano word with same ID
    final cebuanoResult = await db.query(
      'cebuano_words',
      where: 'id = ?',
      whereArgs: [englishId],
      limit: 1,
    );

    if (cebuanoResult.isEmpty) {
      return [];
    }

    return [cebuanoResult.first['word'] as String];
  }

  // Generic search based on language
  Future<List<String>> searchWords(String language, String query) async {
    switch (language.toUpperCase()) {
      case 'SINAMA':
        return searchSinamaWords(query);
      case 'CEBUANO':
        return searchCebuanoWords(query);
      case 'TAGALOG':
        return searchTagalogWords(query);
      case 'ENGLISH':
        return searchEnglishWords(query);
      default:
        return [];
    }
  }

  // Get translations between two languages (supports all language pairs)
  Future<List<String>> getTranslations(
    String sourceWord,
    String sourceLang,
    String targetLang,
  ) async {
    try {
      final source = sourceLang.toUpperCase();
      final target = targetLang.toUpperCase();

      // If source and target are the same, return empty
      if (source == target) {
        return [];
      }

      List<String> translations = [];

      // Sinama as source
      if (source == 'SINAMA') {
        final translationMap = await getSinamaTranslations(sourceWord);
        switch (target) {
          case 'CEBUANO':
            translations = translationMap['cebuano'] ?? [];
            break;
          case 'TAGALOG':
            translations = translationMap['tagalog'] ?? [];
            break;
          case 'ENGLISH':
            translations = translationMap['english'] ?? [];
            break;
          default:
            translations = [];
        }
      }
      // Cebuano as source
      else if (source == 'CEBUANO') {
        switch (target) {
          case 'SINAMA':
            translations = await getCebuanoToSinama(sourceWord);
            break;
          case 'TAGALOG':
            translations = await getCebuanoToTagalog(sourceWord);
            break;
          case 'ENGLISH':
            translations = await getCebuanoToEnglish(sourceWord);
            break;
          default:
            translations = [];
        }
      }
      // Tagalog as source
      else if (source == 'TAGALOG') {
        switch (target) {
          case 'SINAMA':
            translations = await getTagalogToSinama(sourceWord);
            break;
          case 'CEBUANO':
            translations = await getTagalogToCebuano(sourceWord);
            break;
          case 'ENGLISH':
            translations = await getTagalogToEnglish(sourceWord);
            break;
          default:
            translations = [];
        }
      }
      // English as source
      else if (source == 'ENGLISH') {
        switch (target) {
          case 'SINAMA':
            translations = await getEnglishToSinama(sourceWord);
            break;
          case 'CEBUANO':
            translations = await getEnglishToCebuano(sourceWord);
            break;
          case 'TAGALOG':
            translations = await getEnglishToTagalog(sourceWord);
            break;
          default:
            translations = [];
        }
      }

      print(
        'Translation from $source "$sourceWord" to $target: ${translations.length} results',
      );
      return translations;
    } catch (e, stackTrace) {
      print(
        'Error getting translation from $sourceLang "$sourceWord" to $targetLang: $e',
      );
      print('Stack trace: $stackTrace');
      return [];
    }
  }

  // Favorites methods
  Future<void> addFavorite({
    required String word,
    required String language,
    String? translation,
    String? translationLanguage,
  }) async {
    try {
      final db = await _db.database;

      // Check if already exists
      final existing = await db.query(
        'favorites',
        where: 'word = ? AND language = ?',
        whereArgs: [word, language],
        limit: 1,
      );

      if (existing.isEmpty) {
        await db.insert('favorites', {
          'word': word,
          'language': language,
          'translation': translation,
          'translation_language': translationLanguage,
          'created_at': DateTime.now().millisecondsSinceEpoch,
        });
        // Verify the insert was successful
        final verify = await db.query(
          'favorites',
          where: 'word = ? AND language = ?',
          whereArgs: [word, language],
          limit: 1,
        );
        if (verify.isEmpty) {
          print(
            'Warning: Favorite was not saved properly for $word ($language)',
          );
        }
      }
    } catch (e, stackTrace) {
      print('Error adding favorite: $e');
      print('Stack trace: $stackTrace');
      rethrow; // Re-throw to ensure caller knows operation failed
    }
  }

  Future<void> removeFavorite(String word, String language) async {
    try {
      final db = await _db.database;
      await db.delete(
        'favorites',
        where: 'word = ? AND language = ?',
        whereArgs: [word, language],
      );
    } catch (e, stackTrace) {
      print('Error removing favorite: $e');
      print('Stack trace: $stackTrace');
      rethrow;
    }
  }

  Future<bool> isFavorite(String word, String language) async {
    final db = await _db.database;
    final result = await db.query(
      'favorites',
      where: 'word = ? AND language = ?',
      whereArgs: [word, language],
      limit: 1,
    );
    return result.isNotEmpty;
  }

  Future<List<Map<String, dynamic>>> getAllFavorites() async {
    final db = await _db.database;
    final results = await db.query('favorites', orderBy: 'created_at DESC');
    return results;
  }

  // Recent searches methods
  Future<void> addRecentSearch({
    required String sourceWord,
    required String sourceLanguage,
    required String targetWord,
    required String targetLanguage,
  }) async {
    try {
      final db = await _db.database;

      // Remove duplicate if exists (to move it to top)
      await db.delete(
        'recent_searches',
        where:
            'source_word = ? AND source_language = ? AND target_word = ? AND target_language = ?',
        whereArgs: [sourceWord, sourceLanguage, targetWord, targetLanguage],
      );

      // Insert new entry
      await db.insert('recent_searches', {
        'source_word': sourceWord,
        'source_language': sourceLanguage,
        'target_word': targetWord,
        'target_language': targetLanguage,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });

      // Keep only last 100 recent searches
      final allRecent = await db.query(
        'recent_searches',
        orderBy: 'created_at DESC',
      );

      if (allRecent.length > 100) {
        final idsToDelete = allRecent
            .sublist(100)
            .map((e) => e['id'] as int)
            .toList();
        for (final id in idsToDelete) {
          await db.delete('recent_searches', where: 'id = ?', whereArgs: [id]);
        }
      }
    } catch (e, stackTrace) {
      print('Error adding recent search: $e');
      print('Stack trace: $stackTrace');
      // Don't rethrow for recent searches - it's not critical if it fails
    }
  }

  Future<List<Map<String, dynamic>>> getRecentSearches({int limit = 50}) async {
    final db = await _db.database;
    final results = await db.query(
      'recent_searches',
      orderBy: 'created_at DESC',
      limit: limit,
    );
    return results;
  }

  Future<void> clearRecentSearches() async {
    try {
      final db = await _db.database;
      await db.delete('recent_searches');
    } catch (e, stackTrace) {
      print('Error clearing recent searches: $e');
      print('Stack trace: $stackTrace');
      rethrow;
    }
  }

  Future<void> removeRecentSearch(int id) async {
    try {
      final db = await _db.database;
      await db.delete('recent_searches', where: 'id = ?', whereArgs: [id]);
    } catch (e, stackTrace) {
      print('Error removing recent search: $e');
      print('Stack trace: $stackTrace');
      rethrow;
    }
  }

  Future<void> clearAllFavorites() async {
    try {
      final db = await _db.database;
      await db.delete('favorites');
    } catch (e, stackTrace) {
      print('Error clearing all favorites: $e');
      print('Stack trace: $stackTrace');
      rethrow;
    }
  }

  // Get all words for a specific language (for suggestions)
  Future<List<String>> getAllWordsForLanguage(String language) async {
    try {
      final db = await _db.database;
      String tableName;

      switch (language.toUpperCase()) {
        case 'SINAMA':
          tableName = 'sinama_words';
          break;
        case 'CEBUANO':
          tableName = 'cebuano_words';
          break;
        case 'ENGLISH':
          tableName = 'english_words';
          break;
        case 'TAGALOG':
          tableName = 'tagalog_words';
          break;
        default:
          return [];
      }

      final results = await db.query(
        tableName,
        columns: ['word'],
        orderBy: 'word COLLATE NOCASE',
        limit: 10000, // Increased limit to show more suggestions
      );

      return results.map((row) => row['word'] as String).toList();
    } catch (e) {
      print('Error getting all words for $language: $e');
      return [];
    }
  }
}
