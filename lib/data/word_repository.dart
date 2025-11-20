import 'package:sqflite/sqflite.dart';
import 'word_database.dart';

class WordRepository {
  final WordDatabase _db = WordDatabase.instance;

  Future<List<String>> _searchWordsByTable(String table, String query) async {
    final db = await _db.database;
    final results = await db.query(
      table,
      where: 'LOWER(word) LIKE ?',
      whereArgs: ['${query.toLowerCase()}%'],
      orderBy: 'word COLLATE NOCASE',
      limit: 100,
    );
    return results.map((row) => row['word'] as String).toList();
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

  // Get translations for a Sinama word
  Future<Map<String, List<String>>> getSinamaTranslations(String sinamaWord) async {
    final db = await _db.database;
    
    // Get Sinama word ID
    final sinamaResult = await db.query(
      'sinama_words',
      where: 'word = ?',
      whereArgs: [sinamaWord],
      limit: 1,
    );
    
    if (sinamaResult.isEmpty) {
      return {'cebuano': [], 'tagalog': [], 'english': []};
    }
    
    final sinamaId = sinamaResult.first['id'] as int;
    
    // Get Cebuano translations
    final cebuanoResults = await db.rawQuery('''
      SELECT c.word 
      FROM cebuano_words c
      INNER JOIN sinama_cebuano_translations t ON c.id = t.cebuano_id
      WHERE t.sinama_id = ?
    ''', [sinamaId]);
    
    // Get Tagalog translations
    final tagalogResults = await db.rawQuery('''
      SELECT t.word 
      FROM tagalog_words t
      INNER JOIN sinama_tagalog_translations st ON t.id = st.tagalog_id
      WHERE st.sinama_id = ?
    ''', [sinamaId]);
    
    // Get English translations
    final englishResults = await db.rawQuery('''
      SELECT e.word 
      FROM english_words e
      INNER JOIN sinama_english_translations se ON e.id = se.english_id
      WHERE se.sinama_id = ?
    ''', [sinamaId]);
    
    return {
      'cebuano': cebuanoResults.map((row) => row['word'] as String).toList(),
      'tagalog': tagalogResults.map((row) => row['word'] as String).toList(),
      'english': englishResults.map((row) => row['word'] as String).toList(),
    };
  }

  // Get translations for a Cebuano word (reverse lookup)
  Future<List<String>> getCebuanoToSinama(String cebuanoWord) async {
    final db = await _db.database;
    
    // Get Cebuano word ID
    final cebuanoResult = await db.query(
      'cebuano_words',
      where: 'word = ?',
      whereArgs: [cebuanoWord],
      limit: 1,
    );
    
    if (cebuanoResult.isEmpty) {
      return [];
    }
    
    final cebuanoId = cebuanoResult.first['id'] as int;
    
    // Get Sinama translations
    final results = await db.rawQuery('''
      SELECT s.word 
      FROM sinama_words s
      INNER JOIN sinama_cebuano_translations t ON s.id = t.sinama_id
      WHERE t.cebuano_id = ?
    ''', [cebuanoId]);
    
    return results.map((row) => row['word'] as String).toList();
  }

  // Get translations for Tagalog word (reverse lookup)
  Future<List<String>> getTagalogToSinama(String tagalogWord) async {
    final db = await _db.database;
    
    final tagalogResult = await db.query(
      'tagalog_words',
      where: 'word = ?',
      whereArgs: [tagalogWord],
      limit: 1,
    );
    
    if (tagalogResult.isEmpty) {
      return [];
    }
    
    final tagalogId = tagalogResult.first['id'] as int;
    
    final results = await db.rawQuery('''
      SELECT s.word 
      FROM sinama_words s
      INNER JOIN sinama_tagalog_translations t ON s.id = t.sinama_id
      WHERE t.tagalog_id = ?
    ''', [tagalogId]);
    
    return results.map((row) => row['word'] as String).toList();
  }

  // Get translations for English word (reverse lookup)
  Future<List<String>> getEnglishToSinama(String englishWord) async {
    final db = await _db.database;
    
    final englishResult = await db.query(
      'english_words',
      where: 'word = ?',
      whereArgs: [englishWord],
      limit: 1,
    );
    
    if (englishResult.isEmpty) {
      return [];
    }
    
    final englishId = englishResult.first['id'] as int;
    
    final results = await db.rawQuery('''
      SELECT s.word 
      FROM sinama_words s
      INNER JOIN sinama_english_translations t ON s.id = t.sinama_id
      WHERE t.english_id = ?
    ''', [englishId]);
    
    return results.map((row) => row['word'] as String).toList();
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

  // Get translations between two languages
  Future<List<String>> getTranslations(String sourceWord, String sourceLang, String targetLang) async {
    if (sourceLang == 'SINAMA') {
      final translations = await getSinamaTranslations(sourceWord);
      switch (targetLang.toUpperCase()) {
        case 'CEBUANO':
          return translations['cebuano'] ?? [];
        case 'TAGALOG':
          return translations['tagalog'] ?? [];
        case 'ENGLISH':
          return translations['english'] ?? [];
        default:
          return [];
      }
    } else if (sourceLang == 'CEBUANO') {
      return getCebuanoToSinama(sourceWord);
    } else if (sourceLang == 'TAGALOG') {
      return getTagalogToSinama(sourceWord);
    } else if (sourceLang == 'ENGLISH') {
      return getEnglishToSinama(sourceWord);
    }
    return [];
  }
}

