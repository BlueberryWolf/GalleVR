import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const int kPhotoDbVersion = 4;

Future<void> createPhotoTables(Database db) async {
  await db.execute('''
    CREATE TABLE IF NOT EXISTS photo_metadata (
      id TEXT PRIMARY KEY,
      filename TEXT NOT NULL,
      taken_date INTEGER NOT NULL,
      local_path TEXT,
      gallery_url TEXT,
      views INTEGER DEFAULT 0,
      is_non_vrcx INTEGER DEFAULT 0,
      is_edited INTEGER DEFAULT 0,
      log_checked INTEGER DEFAULT 0,
      world_id TEXT,
      world_name TEXT,
      world_instance_id TEXT,
      world_access_type TEXT,
      world_region TEXT,
      world_owner_id TEXT,
      world_group_id TEXT,
      world_group_access_type TEXT,
      world_can_request_invite INTEGER,
      world_invite_only INTEGER,
      application TEXT,
      taken_global_position TEXT,
      taken_global_rotation TEXT,
      taken_global_scale TEXT,
      camera_fov TEXT,
      camera_manufacturer TEXT,
      taken_by_id TEXT,
      metadata_json TEXT
    )
  ''');

  await db.execute('''
    CREATE TABLE IF NOT EXISTS players (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL
    )
  ''');

  await db.execute('''
    CREATE TABLE IF NOT EXISTS photo_players (
      photo_id TEXT NOT NULL,
      player_id TEXT NOT NULL,
      PRIMARY KEY (photo_id, player_id),
      FOREIGN KEY (photo_id) REFERENCES photo_metadata (id) ON DELETE CASCADE,
      FOREIGN KEY (player_id) REFERENCES players (id) ON DELETE CASCADE
    )
  ''');

  await db.execute(
    'CREATE INDEX IF NOT EXISTS idx_filename ON photo_metadata (filename)',
  );
  await db.execute(
    'CREATE INDEX IF NOT EXISTS idx_local_path ON photo_metadata (local_path)',
  );
  await db.execute(
    'CREATE INDEX IF NOT EXISTS idx_photo_players_photo ON photo_players (photo_id)',
  );
  await db.execute(
    'CREATE INDEX IF NOT EXISTS idx_photo_players_player ON photo_players (player_id)',
  );
}

Future<void> upgradePhotoTables(
  Database db,
  int oldVersion,
  int newVersion,
) async {
  if (oldVersion < 2) {
    try {
      await db.execute(
        'ALTER TABLE photo_metadata ADD COLUMN log_checked INTEGER DEFAULT 0',
      );
    } catch (_) {}
  }
  if (oldVersion < 3) {
    for (final col in const [
      'application',
      'taken_global_position',
      'taken_global_rotation',
      'taken_global_scale',
      'camera_fov',
      'camera_manufacturer',
      'taken_by_id',
    ]) {
      try {
        await db.execute('ALTER TABLE photo_metadata ADD COLUMN $col TEXT');
      } catch (_) {}
    }
  }
  if (oldVersion < 4) {
    try {
      await db.execute(
        'ALTER TABLE photo_metadata ADD COLUMN metadata_json TEXT',
      );
    } catch (_) {}
  }
}
