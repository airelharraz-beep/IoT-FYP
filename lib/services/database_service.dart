import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

/// A single tracking record stored in SQLite.
class TrackingRecord {
  final int? id;
  final String time;
  final double latitude;
  final double longitude;
  final String status; // "Normal" or "Accident"

  TrackingRecord({
    this.id,
    required this.time,
    required this.latitude,
    required this.longitude,
    required this.status,
  });

  /// Convert a record into a map for inserting into the database.
  Map<String, dynamic> toMap() {
    return {
      // 'id' is auto-generated, so we don't include it on insert.
      'time': time,
      'latitude': latitude,
      'longitude': longitude,
      'status': status,
    };
  }

  /// Build a record from a database row.
  factory TrackingRecord.fromMap(Map<String, dynamic> map) {
    return TrackingRecord(
      id: map['id'] as int?,
      time: map['time'] as String,
      latitude: (map['latitude'] as num).toDouble(),
      longitude: (map['longitude'] as num).toDouble(),
      status: map['status'] as String,
    );
  }
}

/// Handles all local database operations for tracking history.
class DatabaseService {
  // Singleton so the whole app shares one database connection.
  DatabaseService._privateConstructor();
  static final DatabaseService instance = DatabaseService._privateConstructor();

  static Database? _database;

  static const String _dbName = 'tracking.db';
  static const String _tableName = 'tracking_history';

  /// Returns the open database, creating it on first use.
  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    // Store the db file in the default databases location for the device.
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, _dbName);

    return await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $_tableName (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            time TEXT NOT NULL,
            latitude REAL NOT NULL,
            longitude REAL NOT NULL,
            status TEXT NOT NULL
          )
        ''');
      },
    );
  }

  /// Insert a new tracking record. Returns the new row id.
  Future<int> insertRecord(TrackingRecord record) async {
    final db = await database;
    return await db.insert(_tableName, record.toMap());
  }

  /// Get all records, newest first.
  Future<List<TrackingRecord>> getAllRecords() async {
    final db = await database;
    final maps = await db.query(_tableName, orderBy: 'id DESC');
    return maps.map((m) => TrackingRecord.fromMap(m)).toList();
  }

  /// Delete every record (used by the "clear history" button).
  Future<int> clearAll() async {
    final db = await database;
    return await db.delete(_tableName);
  }
}