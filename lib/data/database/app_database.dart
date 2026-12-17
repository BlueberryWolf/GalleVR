import 'dart:io';
import 'dart:developer' as developer;
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:path_provider/path_provider.dart';

import 'photo_schema.dart';

class AppDatabase {
  static final AppDatabase _instance = AppDatabase._internal();
  static Database? _database;

  factory AppDatabase() => _instance;

  AppDatabase._internal();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    if (Platform.isWindows || Platform.isLinux) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }

    final dbDirectory = await getApplicationSupportDirectory();
    final path = join(dbDirectory.path, 'gallevr.db');

    return await openDatabase(
      path,
      version: kPhotoDbVersion,
      onCreate: (db, _) => createPhotoTables(db),
      onOpen: (db) async {
        try {
          await db.rawQuery('PRAGMA journal_mode = WAL');
          await db.rawQuery('PRAGMA busy_timeout = 5000');
          await db.execute('PRAGMA cache_size = -1024');
        } catch (e) {
          developer.log(
            'Error configuring SQLite pragmas: $e',
            name: 'AppDatabase',
          );
        }
      },
      onUpgrade: upgradePhotoTables,
    );
  }

  Future<void> shrinkMemory() async {
    final db = _database;
    if (db == null) return;
    try {
      await db.execute('PRAGMA shrink_memory');
    } catch (e) {
      developer.log('Error shrinking SQLite memory: $e', name: 'AppDatabase');
    }
  }

  Future<void> close() async {
    final db = _database;
    if (db != null) {
      await db.close();
      _database = null;
    }
  }
}
