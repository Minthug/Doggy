import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';

class PingReceiptDatabase extends GeneratedDatabase {
  PingReceiptDatabase(super.executor);
  @override
  int get schemaVersion => 2;
  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => const [];
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (_) async {
      await customStatement(
        'CREATE TABLE IF NOT EXISTS ping_receipts (event_id TEXT PRIMARY KEY, expires_at INTEGER NOT NULL)',
      );
      await _createOutbox();
    },
    onUpgrade: (_, from, to) async {
      if (from < 2) await _createOutbox();
    },
    beforeOpen: (_) async {
      await customStatement('PRAGMA busy_timeout = 5000');
    },
  );
  Future<void> _createOutbox() =>
      customStatement('''CREATE TABLE IF NOT EXISTS ping_timing_outbox (
    event_id TEXT NOT NULL, user_id INTEGER NOT NULL, source TEXT NOT NULL,
    outcome TEXT NOT NULL, payload TEXT NOT NULL, created_at INTEGER NOT NULL,
    PRIMARY KEY(event_id, source, outcome))''');
}

class PingReceiptStore {
  final PingReceiptDatabase db;
  PingReceiptStore(this.db);

  static Future<PingReceiptStore> open() async {
    final dir = await getApplicationSupportDirectory();
    return PingReceiptStore(
      PingReceiptDatabase(
        NativeDatabase.createInBackground(
          File('${dir.path}/doggy_ping_receipts.sqlite'),
          setup: (db) => db.execute('PRAGMA busy_timeout = 5000'),
        ),
      ),
    );
  }

  Future<bool> claim(String id, DateTime expiresAt) async {
    // 원자적 INSERT로 포그라운드·백그라운드 isolate와 재시작 사이에도 한 번만 표시한다.
    await db.customUpdate(
      'DELETE FROM ping_receipts WHERE expires_at < ?',
      variables: [
        Variable(
          DateTime.now()
              .subtract(const Duration(days: 1))
              .millisecondsSinceEpoch,
        ),
      ],
    );
    return await db.customUpdate(
          'INSERT OR IGNORE INTO ping_receipts(event_id, expires_at) VALUES (?, ?)',
          variables: [Variable(id), Variable(expiresAt.millisecondsSinceEpoch)],
        ) ==
        1;
  }

  Future<void> release(String id) =>
      db.customStatement('DELETE FROM ping_receipts WHERE event_id = ?', [id]);
}
