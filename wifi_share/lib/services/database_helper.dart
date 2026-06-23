import 'dart:io';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path_provider/path_provider.dart';
import '../models/transfer_history_model.dart';

class DatabaseHelper {
  static const String _databaseName = "transfer_history.db";
  static const int _databaseVersion = 1;
  static const String _configFileName = "history_path.txt";

  static const String table = "transfer_history";

  static const String columnId = "id";
  static const String columnFileName = "fileName";
  static const String columnFileSize = "fileSize";
  static const String columnSenderIp = "senderIp";
  static const String columnReceiverIp = "receiverIp";
  static const String columnTimestamp = "timestamp";
  static const String columnDirection = "direction";
  static const String columnStatus = "status";

  // Singleton instance
  static final DatabaseHelper _instance = DatabaseHelper._internal();
  factory DatabaseHelper() => _instance;
  DatabaseHelper._internal();

  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getEffectiveDatabasePath();
    final path = join(dbPath, _databaseName);
    return await openDatabase(
      path,
      version: _databaseVersion,
      onCreate: _onCreate,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE $table (
        $columnId INTEGER PRIMARY KEY AUTOINCREMENT,
        $columnFileName TEXT NOT NULL,
        $columnFileSize INTEGER NOT NULL,
        $columnSenderIp TEXT NOT NULL,
        $columnReceiverIp TEXT NOT NULL,
        $columnTimestamp TEXT NOT NULL,
        $columnDirection TEXT NOT NULL,
        $columnStatus TEXT NOT NULL
      )
    ''');
  }

  // Get custom path from internal text config
  Future<String?> getCustomDatabasePath() async {
    try {
      final appDocDir = await getApplicationDocumentsDirectory();
      final file = File(join(appDocDir.path, _configFileName));
      if (await file.exists()) {
        final path = (await file.readAsString()).trim();
        if (path.isNotEmpty && await Directory(path).exists()) {
          return path;
        }
      }
    } catch (_) {}
    return null;
  }

  // Get effective database path (custom if set, otherwise default application documents folder in the device)
  Future<String> getEffectiveDatabasePath() async {
    final customPath = await getCustomDatabasePath();
    if (customPath != null) return customPath;

    if (Platform.isAndroid) {
      try {
        final extDir = await getExternalStorageDirectory();
        if (extDir != null) {
          String path = extDir.path.replaceAll('/Android/data/', '/Android/media/');
          if (path.endsWith('/files')) {
            path = path.substring(0, path.length - 6);
          }
          final dir = Directory(path);
          if (!await dir.exists()) {
            await dir.create(recursive: true);
          }
          return path;
        }
      } catch (_) {}
    }

    final appDocDir = await getApplicationDocumentsDirectory();
    return appDocDir.path;
  }

  // Save custom path and re-initialize db connection
  Future<void> setCustomDatabasePath(String path) async {
    final appDocDir = await getApplicationDocumentsDirectory();
    final file = File(join(appDocDir.path, _configFileName));
    await file.writeAsString(path.trim());

    if (_database != null) {
      await _database!.close();
      _database = null;
    }
  }

  Future<int> insertRecord(TransferHistory record) async {
    try {
      final db = await database;
      return await db.rawInsert('''
        INSERT OR REPLACE INTO $table (
          $columnFileName,
          $columnFileSize,
          $columnSenderIp,
          $columnReceiverIp,
          $columnTimestamp,
          $columnDirection,
          $columnStatus
        ) VALUES (?, ?, ?, ?, ?, ?, ?)
      ''', [
        record.fileName,
        record.fileSize,
        record.senderIp,
        record.receiverIp,
        record.timestamp,
        record.direction,
        record.status,
      ]);
    } catch (e) {
      print("Database insert error: $e");
      rethrow;
    }
  }

  Future<List<TransferHistory>> getHistory({int? limit}) async {
    try {
      final db = await database;
      final queryStr = limit != null
          ? "SELECT * FROM $table ORDER BY $columnTimestamp DESC LIMIT $limit"
          : "SELECT * FROM $table ORDER BY $columnTimestamp DESC";
      final List<Map<String, dynamic>> maps = await db.rawQuery(queryStr);

      return List.generate(maps.length, (i) {
        return TransferHistory.fromMap(maps[i]);
      });
    } catch (e) {
      print("Database query error: $e");
      return [];
    }
  }

  Future<int> clearHistory() async {
    try {
      final db = await database;
      return await db.rawDelete("DELETE FROM $table");
    } catch (e) {
      print("Database clear error: $e");
      return 0;
    }
  }

  Future<void> updateRecordStatus(
    String fileName,
    String senderIp,
    String receiverIp,
    String status,
  ) async {
    try {
      final db = await database;
      await db.rawUpdate('''
        UPDATE $table 
        SET $columnStatus = ? 
        WHERE $columnId = (
          SELECT $columnId 
          FROM $table 
          WHERE $columnFileName = ? AND $columnSenderIp = ? AND $columnReceiverIp = ? AND $columnStatus = 'Failed'
          ORDER BY $columnTimestamp DESC 
          LIMIT 1
        )
      ''', [status, fileName, senderIp, receiverIp]);
    } catch (e) {
      print("Database update error: $e");
    }
  }

  Future<void> updateRecordStatusById(int id, String status) async {
    try {
      final db = await database;
      await db.rawUpdate('''
        UPDATE $table 
        SET $columnStatus = ? 
        WHERE $columnId = ?
      ''', [status, id]);
    } catch (e) {
      print("Database update error by ID: $e");
    }
  }
}
