import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Local profile stored in the `User` table.
class AppUser {
  const AppUser({
    required this.id,
    required this.nama,
    required this.email,
    this.avatar,
  });

  final int id;
  final String nama;
  final String email;
  final String? avatar;

  /// Single-letter avatar used across the UI.
  String get initial {
    final source = (avatar != null && avatar!.trim().isNotEmpty)
        ? avatar!.trim()
        : nama.trim();
    if (source.isEmpty) return 'N';
    return source.substring(0, 1).toUpperCase();
  }

  factory AppUser.fromMap(Map<String, Object?> map) {
    return AppUser(
      id: (map['id'] as num?)?.toInt() ?? 1,
      nama: map['nama'] as String? ?? 'Ain',
      email: map['email'] as String? ?? 'ain@gmail.com',
      avatar: map['avatar'] as String?,
    );
  }
}

/// Offline-first SQLite helper. One singleton connection is shared by all DAOs.
class DatabaseHelper {
  DatabaseHelper._();

  static final DatabaseHelper instance = DatabaseHelper._();

  static const String _dbName = 'noteku.db';
  static const int _dbVersion = 1;

  Database? _database;
  Future<Database>? _opening;

  Future<Database> get database async {
    final current = _database;
    if (current != null) return current;
    return init();
  }

  /// Opens (and if needed creates + seeds) the database. Idempotent.
  Future<Database> init() {
    final current = _database;
    if (current != null) return Future.value(current);
    return _opening ??= _open().whenComplete(() => _opening = null);
  }

  Future<Database> _open() async {
    final databasesPath = await getDatabasesPath();
    final path = p.join(databasesPath, _dbName);
    final db = await openDatabase(
      path,
      version: _dbVersion,
      onConfigure: (db) async {
        // Required for ON DELETE SET NULL / CASCADE to work.
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
    _database = db;
    return db;
  }

  Future<void> _onCreate(Database db, int version) async {
    await _createSchema(db);
    await _seed(db);
  }

  Future<void> _createSchema(Database db) async {
    await db.execute('''
      CREATE TABLE User (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nama TEXT NOT NULL,
        email TEXT NOT NULL,
        avatar TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE Course (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nama TEXT NOT NULL,
        warna TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE Note (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        content TEXT NOT NULL,
        course_id INTEGER,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (course_id) REFERENCES Course(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE Material (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        course_id INTEGER,
        nama_file TEXT NOT NULL,
        path TEXT NOT NULL,
        tipe TEXT NOT NULL,
        ukuran INTEGER NOT NULL DEFAULT 0,
        uploaded_at TEXT NOT NULL,
        FOREIGN KEY (course_id) REFERENCES Course(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE Flashcard (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        course_id INTEGER,
        question TEXT NOT NULL,
        answer TEXT NOT NULL,
        FOREIGN KEY (course_id) REFERENCES Course(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE Quiz (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        material_id INTEGER,
        total_soal INTEGER NOT NULL,
        created_at TEXT NOT NULL,
        FOREIGN KEY (material_id) REFERENCES Material(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE QuizQuestion (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        quiz_id INTEGER NOT NULL,
        question TEXT NOT NULL,
        option_a TEXT NOT NULL,
        option_b TEXT NOT NULL,
        option_c TEXT NOT NULL,
        option_d TEXT NOT NULL,
        correct_answer TEXT NOT NULL,
        user_answer TEXT,
        FOREIGN KEY (quiz_id) REFERENCES Quiz(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE QuizResult (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        quiz_id INTEGER NOT NULL,
        skor INTEGER NOT NULL,
        benar INTEGER NOT NULL,
        salah INTEGER NOT NULL,
        durasi_detik INTEGER NOT NULL,
        selesai_at TEXT NOT NULL,
        FOREIGN KEY (quiz_id) REFERENCES Quiz(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE Reminder (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        course_id INTEGER,
        jadwal TEXT NOT NULL,
        jam TEXT NOT NULL,
        aktif INTEGER NOT NULL DEFAULT 1,
        next_at TEXT,
        FOREIGN KEY (course_id) REFERENCES Course(id) ON DELETE SET NULL
      )
    ''');

    await _createIndexes(db);
  }

  Future<void> _createIndexes(Database db) async {
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_note_course ON Note(course_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_note_updated ON Note(updated_at)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_material_course ON Material(course_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_flashcard_course ON Flashcard(course_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_quizquestion_quiz ON QuizQuestion(quiz_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_quizresult_quiz ON QuizResult(quiz_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_reminder_active ON Reminder(aktif)',
    );
  }

  /// Migration hook. Bump [_dbVersion] and add `if (oldVersion < N)` blocks
  /// whenever the schema changes; existing user data is preserved.
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // Schema v2 (prepared): indexes for faster lookups. Safe to re-run.
      await _createIndexes(db);
    }
  }

  Future<void> _seed(Database db) async {
    final batch = db.batch();
    final now = DateTime.now();

    batch.insert('User', {
      'id': 1,
      'nama': 'Ain',
      'email': 'ain@gmail.com',
      'avatar': 'A',
    });

    final courseSeeds = <Map<String, Object?>>[
      {'id': 1, 'nama': 'Basis Data', 'warna': '#7C3AED'},
      {'id': 2, 'nama': 'Pemrograman', 'warna': '#3B82F6'},
      {'id': 3, 'nama': 'Jaringan Komputer', 'warna': '#10B981'},
      {'id': 4, 'nama': 'Struktur Data', 'warna': '#F59E0B'},
      {'id': 5, 'nama': 'Sistem Operasi', 'warna': '#EC4899'},
      {'id': 6, 'nama': 'Matematika Diskrit', 'warna': '#14B8A6'},
    ];
    for (var i = 0; i < courseSeeds.length; i++) {
      batch.insert('Course', {
        ...courseSeeds[i],
        'created_at': now
            .subtract(Duration(days: 6 - i))
            .toIso8601String(),
      });
    }

    final notes = <Map<String, Object?>>[
      {
        'title': 'Normalisasi Database',
        'course_id': 1,
        'content':
            'Normalisasi database adalah proses mengorganisasi tabel agar mengurangi redundansi data dan mencegah anomali saat insert, update, maupun delete.\n\n'
            '1. First Normal Form (1NF): setiap kolom hanya menyimpan satu nilai atomik dan setiap baris memiliki kunci unik.\n\n'
            '2. Second Normal Form (2NF): tabel sudah memenuhi 1NF dan semua atribut non-kunci bergantung penuh pada primary key, bukan pada sebagian key.\n\n'
            '3. Third Normal Form (3NF): tabel sudah memenuhi 2NF dan tidak ada ketergantungan transitif antar atribut non-kunci.\n\n'
            'Contoh penerapan: memisahkan data mahasiswa, mata kuliah, dan nilai KRS ke dalam tabel yang berbeda lalu menghubungkannya dengan foreign key.',
        'created_at': now.subtract(const Duration(days: 2)).toIso8601String(),
        'updated_at': now
            .subtract(const Duration(hours: 5))
            .toIso8601String(),
      },
      {
        'title': 'Algoritma dan Struktur Data',
        'course_id': 4,
        'content':
            'Struktur data menentukan cara data disimpan dan diakses, sedangkan algoritma menentukan langkah penyelesaian masalah secara efisien.\n\n'
            '• Array menyimpan elemen berurutan di memori sehingga akses berdasarkan indeks berjalan O(1).\n'
            '• Linked list terdiri dari node yang saling terhubung melalui pointer sehingga penambahan di tengah relatif cepat.\n'
            '• Stack menggunakan prinsip LIFO (Last In First Out), sedangkan queue menggunakan prinsip FIFO (First In First Out).\n'
            '• Binary search hanya dapat digunakan pada data yang sudah terurut dan memiliki kompleksitas O(log n).',
        'created_at': now.subtract(const Duration(days: 1)).toIso8601String(),
        'updated_at': now
            .subtract(const Duration(hours: 2))
            .toIso8601String(),
      },
      {
        'title': 'Konsep Jaringan Komputer',
        'course_id': 3,
        'content':
            'Jaringan komputer adalah kumpulan perangkat yang saling terhubung untuk bertukar data melalui media transmisi dan aturan komunikasi yang disebut protokol.\n\n'
            'Model OSI membagi komunikasi menjadi tujuh lapisan: physical, data link, network, transport, session, presentation, dan application. Pada model TCP/IP, lapisan-lapisan tersebut disederhanakan menjadi empat lapisan.\n\n'
            'Router bekerja pada lapisan network dan meneruskan paket berdasarkan alamat IP. Switch bekerja pada lapisan data link dan meneruskan frame berdasarkan alamat MAC. TCP menyediakan pengiriman yang andal dan berurutan, sementara UDP lebih ringan tetapi tidak menjamin urutan pengiriman.',
        'created_at': now.subtract(const Duration(days: 3)).toIso8601String(),
        'updated_at': now
            .subtract(const Duration(minutes: 40))
            .toIso8601String(),
      },
    ];
    for (final note in notes) {
      batch.insert('Note', note);
    }

    await batch.commit(noResult: true);
  }

  Future<AppUser?> getUser() async {
    final db = await database;
    final rows = await db.query('User', where: 'id = ?', whereArgs: [1], limit: 1);
    if (rows.isEmpty) return null;
    return AppUser.fromMap(rows.first);
  }

  Future<void> updateUser({
    required String nama,
    required String email,
    String? avatar,
  }) async {
    final db = await database;
    await db.update(
      'User',
      {
        'nama': nama.trim(),
        'email': email.trim(),
        if (avatar != null) 'avatar': avatar.trim(),
      },
      where: 'id = ?',
      whereArgs: [1],
    );
  }
}
