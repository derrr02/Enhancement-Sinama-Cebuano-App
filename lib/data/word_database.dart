import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

import 'sinama_cebuano_data.dart';

class WordDatabase {
  static final WordDatabase instance = WordDatabase._init();
  static Database? _database;

  WordDatabase._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('words.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 1,
      onCreate: _createDB,
    );
  }

  Future _createDB(Database db, int version) async {
    // Sinama words table
    await db.execute('''
      CREATE TABLE sinama_words(
        id INTEGER PRIMARY KEY,
        word TEXT NOT NULL,
        audio_path TEXT
      )
    ''');

    // Cebuano words table
    await db.execute('''
      CREATE TABLE cebuano_words(
        id INTEGER PRIMARY KEY,
        word TEXT NOT NULL
      )
    ''');

    // Tagalog words table
    await db.execute('''
      CREATE TABLE tagalog_words(
        id INTEGER PRIMARY KEY,
        word TEXT NOT NULL
      )
    ''');

    // English words table
    await db.execute('''
      CREATE TABLE english_words(
        id INTEGER PRIMARY KEY,
        word TEXT NOT NULL
      )
    ''');

    // Translation mappings: Sinama to Cebuano
    await db.execute('''
      CREATE TABLE sinama_cebuano_translations(
        sinama_id INTEGER,
        cebuano_id INTEGER,
        PRIMARY KEY (sinama_id, cebuano_id),
        FOREIGN KEY (sinama_id) REFERENCES sinama_words(id),
        FOREIGN KEY (cebuano_id) REFERENCES cebuano_words(id)
      )
    ''');

    // Translation mappings: Sinama to Tagalog
    await db.execute('''
      CREATE TABLE sinama_tagalog_translations(
        sinama_id INTEGER,
        tagalog_id INTEGER,
        PRIMARY KEY (sinama_id, tagalog_id),
        FOREIGN KEY (sinama_id) REFERENCES sinama_words(id),
        FOREIGN KEY (tagalog_id) REFERENCES tagalog_words(id)
      )
    ''');

    // Translation mappings: Sinama to English
    await db.execute('''
      CREATE TABLE sinama_english_translations(
        sinama_id INTEGER,
        english_id INTEGER,
        PRIMARY KEY (sinama_id, english_id),
        FOREIGN KEY (sinama_id) REFERENCES sinama_words(id),
        FOREIGN KEY (english_id) REFERENCES english_words(id)
      )
    ''');

    // Create indexes for faster searches
    await db.execute('CREATE INDEX idx_sinama_word ON sinama_words(word)');
    await db.execute('CREATE INDEX idx_cebuano_word ON cebuano_words(word)');
    await db.execute('CREATE INDEX idx_tagalog_word ON tagalog_words(word)');
    await db.execute('CREATE INDEX idx_english_word ON english_words(word)');

    await _seedSinamaCebuano(db);
  }

  Future<void> _seedSinamaCebuano(Database db) async {
    final cebuanoBatch = db.batch();
    cebuanoSeedMap.forEach((id, word) {
      cebuanoBatch.insert(
        'cebuano_words',
        {'id': id, 'word': word},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
    await cebuanoBatch.commit(noResult: true);

    final sinamaBatch = db.batch();
    for (final entry in sinamaSeedEntries) {
      sinamaBatch.insert(
        'sinama_words',
        {
          'id': entry.falsiID,
          'word': entry.word,
          'audio_path': entry.vLocation,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await sinamaBatch.commit(noResult: true);

    final translationBatch = db.batch();
    for (final entry in sinamaSeedEntries) {
      for (final cebuanoId in entry.translation.toSet()) {
        if (!cebuanoSeedMap.containsKey(cebuanoId)) continue;
        translationBatch.insert(
          'sinama_cebuano_translations',
          {
            'sinama_id': entry.falsiID,
            'cebuano_id': cebuanoId,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    }
    await translationBatch.commit(noResult: true);
  }

  Future<void> close() async {
    final db = await instance.database;
    await db.close();
  }
}

