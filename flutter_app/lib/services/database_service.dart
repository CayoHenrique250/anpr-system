import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/detection.dart';
import '../models/plate.dart';

class DatabaseService {
  DatabaseService._();

  static final DatabaseService instance = DatabaseService._();

  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;

    _database = await _initializeDatabase();
    return _database!;
  }

  Future<Database> _initializeDatabase() async {
    final databasesPath = await getDatabasesPath();
    final databasePath = p.join(databasesPath, 'anpr_mobile.db');

    return openDatabase(
      databasePath,
      version: 2,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE plates (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            plate TEXT NOT NULL UNIQUE,
            first_seen TEXT NOT NULL,
            last_seen TEXT NOT NULL
          )
        ''');

        await db.execute('''
          CREATE TABLE detections (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            plate_id INTEGER NOT NULL,
            image_path TEXT NOT NULL,
            confidence REAL NOT NULL,
            confidence_type TEXT NOT NULL DEFAULT 'detection',
            source TEXT NOT NULL,
            captured_at TEXT NOT NULL,
            FOREIGN KEY (plate_id)
              REFERENCES plates(id)
              ON DELETE CASCADE
          )
        ''');

        await db.execute('''
          CREATE INDEX idx_detections_plate_id
          ON detections(plate_id)
        ''');

        await db.execute('''
          CREATE INDEX idx_plates_plate
          ON plates(plate)
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('''
            ALTER TABLE detections
            ADD COLUMN confidence_type TEXT NOT NULL DEFAULT 'detection'
          ''');
        }
      },
    );
  }

  Future<int> insertDetection({
    required String plate,
    required String imagePath,
    required double confidence,
    String confidenceType = 'detection',
    required String source,
    required DateTime capturedAt,
  }) async {
    final db = await database;

    final normalizedPlate = plate.toUpperCase().trim();
    final date = capturedAt.toUtc().toIso8601String();

    return db.transaction((txn) async {
      final existing = await txn.query(
        'plates',
        columns: ['id'],
        where: 'plate = ?',
        whereArgs: [normalizedPlate],
        limit: 1,
      );

      int plateId;

      if (existing.isNotEmpty) {
        plateId = existing.first['id'] as int;

        await txn.update(
          'plates',
          {'last_seen': date},
          where: 'id = ?',
          whereArgs: [plateId],
        );
      } else {
        plateId = await txn.insert('plates', {
          'plate': normalizedPlate,
          'first_seen': date,
          'last_seen': date,
        });
      }

      final detectionId = await txn.insert('detections', {
        'plate_id': plateId,
        'image_path': imagePath,
        'confidence': confidence,
        'confidence_type': confidenceType,
        'source': source,
        'captured_at': date,
      });

      return detectionId;
    });
  }

  Future<List<Plate>> getPlates({String search = ''}) async {
    final db = await database;
    final normalizedSearch = search.trim().toUpperCase();

    final rows = await db.rawQuery(
      '''
      SELECT
        p.id,
        p.plate,
        p.first_seen,
        p.last_seen,
        COUNT(d.id) AS total_detections,
        (
          SELECT d2.image_path
          FROM detections d2
          WHERE d2.plate_id = p.id
          ORDER BY d2.captured_at DESC, d2.id DESC
          LIMIT 1
        ) AS latest_image_path
      FROM plates p
      LEFT JOIN detections d ON d.plate_id = p.id
      WHERE p.plate LIKE ?
      GROUP BY p.id
      ORDER BY p.last_seen DESC
      ''',
      ['%$normalizedSearch%'],
    );

    return rows.map((row) => Plate.fromMap(row)).toList();
  }

  Future<List<Detection>> getDetections(int plateId) async {
    final db = await database;

    final rows = await db.query(
      'detections',
      where: 'plate_id = ?',
      whereArgs: [plateId],
      orderBy: 'captured_at DESC, id DESC',
    );

    return rows.map((row) => Detection.fromMap(row)).toList();
  }

  Future<bool> hasRecentDetection({
    required String plate,
    required DateTime since,
  }) async {
    final db = await database;

    final rows = await db.rawQuery(
      '''
      SELECT d.id
      FROM detections d
      INNER JOIN plates p ON p.id = d.plate_id
      WHERE p.plate = ? AND d.captured_at >= ?
      LIMIT 1
      ''',
      [plate.toUpperCase().trim(), since.toUtc().toIso8601String()],
    );

    return rows.isNotEmpty;
  }

  Future<List<String>> deletePlate(int plateId) async {
    final db = await database;

    return db.transaction((txn) async {
      final rows = await txn.query(
        'detections',
        columns: ['image_path'],
        where: 'plate_id = ?',
        whereArgs: [plateId],
      );

      final imagePaths = rows
          .map((row) => row['image_path'] as String)
          .toList();

      await txn.delete('plates', where: 'id = ?', whereArgs: [plateId]);

      return imagePaths;
    });
  }
}
