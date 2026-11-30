import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/detection.dart';
import '../models/plate_detection_candidate.dart';
import '../models/plate_recognition_result.dart';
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
      version: 4,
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
            plate_crop_path TEXT,
            bbox_x REAL,
            bbox_y REAL,
            bbox_width REAL,
            bbox_height REAL,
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

        await _createScanTables(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('''
            ALTER TABLE detections
            ADD COLUMN confidence_type TEXT NOT NULL DEFAULT 'detection'
          ''');
        }
        if (oldVersion < 3) {
          await db.execute(
            'ALTER TABLE detections ADD COLUMN plate_crop_path TEXT',
          );
          await db.execute('ALTER TABLE detections ADD COLUMN bbox_x REAL');
          await db.execute('ALTER TABLE detections ADD COLUMN bbox_y REAL');
          await db.execute('ALTER TABLE detections ADD COLUMN bbox_width REAL');
          await db.execute(
            'ALTER TABLE detections ADD COLUMN bbox_height REAL',
          );
        }
        if (oldVersion < 4) {
          await _createScanTables(db);
        }
      },
    );
  }

  Future<void> _createScanTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS scan_captures (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        session_id TEXT NOT NULL,
        image_path TEXT NOT NULL,
        captured_at TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending_ocr'
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS plate_candidates (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        capture_id INTEGER NOT NULL,
        candidate_index INTEGER NOT NULL,
        bbox_x REAL NOT NULL,
        bbox_y REAL NOT NULL,
        bbox_width REAL NOT NULL,
        bbox_height REAL NOT NULL,
        detection_confidence REAL NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending',
        recognized_plate TEXT,
        ocr_confidence REAL,
        error_message TEXT,
        FOREIGN KEY (capture_id)
          REFERENCES scan_captures(id)
          ON DELETE CASCADE,
        UNIQUE(capture_id, candidate_index)
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_scan_captures_status
      ON scan_captures(status)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_plate_candidates_capture_status
      ON plate_candidates(capture_id, status)
    ''');
  }

  Future<int> insertScanCapture({
    required String sessionId,
    required String imagePath,
    required DateTime capturedAt,
    required List<PlateDetectionCandidate> candidates,
  }) async {
    if (candidates.isEmpty) {
      throw ArgumentError(
        'A scan capture must contain at least one candidate.',
      );
    }

    final db = await database;
    return db.transaction((txn) async {
      final captureId = await txn.insert('scan_captures', {
        'session_id': sessionId,
        'image_path': imagePath,
        'captured_at': capturedAt.toUtc().toIso8601String(),
        'status': 'pending_ocr',
      });

      for (final candidate in candidates) {
        await txn.insert('plate_candidates', {
          'capture_id': captureId,
          'candidate_index': candidate.candidateIndex,
          'bbox_x': candidate.boundingBox.x,
          'bbox_y': candidate.boundingBox.y,
          'bbox_width': candidate.boundingBox.width,
          'bbox_height': candidate.boundingBox.height,
          'detection_confidence': candidate.detectionConfidence,
          'status': 'pending',
        });
      }
      return captureId;
    });
  }

  Future<List<PendingScanCapture>> getPendingScanCaptures() async {
    final db = await database;
    final captureRows = await db.query(
      'scan_captures',
      where: "status = 'pending_ocr'",
      orderBy: 'captured_at ASC, id ASC',
    );

    final captures = <PendingScanCapture>[];
    for (final row in captureRows) {
      final captureId = row['id'] as int;
      final candidateRows = await db.query(
        'plate_candidates',
        where: "capture_id = ? AND status = 'pending'",
        whereArgs: [captureId],
        orderBy: 'candidate_index ASC',
      );

      if (candidateRows.isEmpty) continue;

      captures.add(
        PendingScanCapture(
          id: captureId,
          sessionId: row['session_id'] as String,
          imagePath: row['image_path'] as String,
          capturedAt: DateTime.parse(row['captured_at'] as String),
          candidates: candidateRows
              .map((candidate) => PendingPlateCandidate.fromMap(candidate))
              .toList(growable: false),
        ),
      );
    }
    return captures;
  }

  Future<int> getPendingOcrCandidateCount() async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT COUNT(pc.id) AS total
      FROM plate_candidates pc
      INNER JOIN scan_captures sc ON sc.id = pc.capture_id
      WHERE sc.status = 'pending_ocr' AND pc.status = 'pending'
    ''');
    return (rows.first['total'] as num).toInt();
  }

  Future<int> getReviewCandidateCount() async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT COUNT(id) AS total
      FROM plate_candidates
      WHERE status IN ('review', 'error')
    ''');
    return (rows.first['total'] as num).toInt();
  }

  Future<void> updatePlateCandidate({
    required int candidateId,
    required String status,
    String? recognizedPlate,
    double? ocrConfidence,
    String? errorMessage,
  }) async {
    const allowed = {'saved', 'duplicate', 'review', 'error'};
    if (!allowed.contains(status)) {
      throw ArgumentError('Invalid plate candidate status: $status');
    }
    final db = await database;
    await db.update(
      'plate_candidates',
      {
        'status': status,
        'recognized_plate': recognizedPlate,
        'ocr_confidence': ocrConfidence,
        'error_message': errorMessage,
      },
      where: 'id = ?',
      whereArgs: [candidateId],
    );
  }

  Future<String?> finalizeScanCapture(int captureId) async {
    final db = await database;
    return db.transaction((txn) async {
      final rows = await txn.query(
        'plate_candidates',
        columns: ['status'],
        where: 'capture_id = ?',
        whereArgs: [captureId],
      );

      final hasReview = rows.any(
        (row) =>
            row['status'] == 'review' ||
            row['status'] == 'error' ||
            row['status'] == 'pending',
      );

      if (hasReview) {
        await txn.update(
          'scan_captures',
          {'status': 'review_pending'},
          where: 'id = ?',
          whereArgs: [captureId],
        );
        return null;
      }

      final capture = await txn.query(
        'scan_captures',
        columns: ['image_path'],
        where: 'id = ?',
        whereArgs: [captureId],
        limit: 1,
      );
      if (capture.isEmpty) return null;
      final imagePath = capture.first['image_path'] as String;
      await txn.delete(
        'scan_captures',
        where: 'id = ?',
        whereArgs: [captureId],
      );
      return imagePath;
    });
  }

  Future<int> insertDetection({
    required String plate,
    required String imagePath,
    required double confidence,
    String confidenceType = 'detection',
    String? plateCropPath,
    PlateBoundingBox? boundingBox,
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
        'plate_crop_path': plateCropPath,
        'bbox_x': boundingBox?.x,
        'bbox_y': boundingBox?.y,
        'bbox_width': boundingBox?.width,
        'bbox_height': boundingBox?.height,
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
        columns: ['image_path', 'plate_crop_path'],
        where: 'plate_id = ?',
        whereArgs: [plateId],
      );

      final imagePaths = <String>{};
      for (final row in rows) {
        final originalPath = row['image_path'] as String?;
        final cropPath = row['plate_crop_path'] as String?;
        if (originalPath != null && originalPath.isNotEmpty) {
          imagePaths.add(originalPath);
        }
        if (cropPath != null && cropPath.isNotEmpty) {
          imagePaths.add(cropPath);
        }
      }

      await txn.delete('plates', where: 'id = ?', whereArgs: [plateId]);

      return imagePaths.toList(growable: false);
    });
  }
}
