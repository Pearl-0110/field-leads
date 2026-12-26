import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import 'lead.dart';

enum LeadFilter { all, high, queued, overruled }

class Counts {
  const Counts({this.total = 0, this.queued = 0, this.failed = 0, this.queuedLeads = 0, this.overruled = 0});
  final int total, queued, failed, queuedLeads, overruled;
}

/// Screens read only from here. SyncService drains the outbox table.
class LeadsDb {
  // Future<Database>? _db;
  //
  // Future<Database> get _database => _db ??= openDatabase(
  //       'field_leads.db',
  //   version: 3,
  //   onCreate: (db, _) => _create(db),
  //   onUpgrade: (db, oldVersion, _) async {
  //     await db.execute('DROP TABLE IF EXISTS notes'); // purani table hata do
  //     // v1 held dummy seed data with old stage names, so rebuild it.
  //     if (oldVersion < 2) {
  //       await db.execute('DROP TABLE IF EXISTS leads');
  //       await db.execute('DROP TABLE IF EXISTS outbox');
  //       await _create(db);
  //     } else {
  //       await _createNotes(db); // v2 -> v3: queue stays safe
  //     }
  //   },
  //     );
  //
  // Future<void> _create(Database db) async {
  //   await db.execute('CREATE TABLE leads(id INTEGER PRIMARY KEY, name TEXT, company TEXT, '
  //       'stage TEXT, priority TEXT, version INTEGER, pending INTEGER DEFAULT 0, conflict TEXT)');
  //   await db.execute('CREATE TABLE outbox(seq INTEGER PRIMARY KEY AUTOINCREMENT, '
  //       'op_id TEXT UNIQUE, lead_id INTEGER, type TEXT, payload TEXT, '
  //       'base_version INTEGER, error TEXT)');
  //   await _createNotes(db);
  // }
  LeadsDb({DatabaseFactory? factory, this.path = 'field_leads.db'}) : _factory = factory;

  final DatabaseFactory? _factory;
  final String path;
  Future<Database>? _db;

  Future<Database> get _database => _db ??= (_factory ?? databaseFactory).openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: 2,
      onCreate: (db, version) async {
        await createV1(db);
        await _migrate(db, 1, version);
      },
      onUpgrade: _migrate,
    ),
  );

  /// Version 1 schema. Never edit it; add a step in _migrate instead.
  static Future<void> createV1(Database db) async {
    await db.execute('CREATE TABLE leads(id INTEGER PRIMARY KEY, name TEXT, company TEXT, '
        'stage TEXT, version INTEGER, pending INTEGER DEFAULT 0, conflict TEXT)');
    await db.execute('CREATE TABLE outbox(seq INTEGER PRIMARY KEY AUTOINCREMENT, '
        'op_id TEXT UNIQUE, lead_id INTEGER, type TEXT, payload TEXT, '
        'base_version INTEGER, error TEXT)');
    await db.execute(
        'CREATE TABLE notes(id TEXT PRIMARY KEY, lead_id INTEGER, content TEXT, created_at TEXT)');
  }

  static Future<void> _migrate(Database db, int from, int to) async {
    if (from < 2) {
      await db.execute("ALTER TABLE leads ADD COLUMN priority TEXT NOT NULL DEFAULT 'medium'");
    }
  }

  Future<void> close() async => (await _database).close();

  Future<void> addNote(int leadId, String content) async {
    final db = await _database;
    final id = const Uuid().v4();
    await db.transaction((txn) async {
      await txn.insert('notes', {
        'id': id,
        'lead_id': leadId,
        'content': content,
        'created_at': DateTime.now().toIso8601String(),
      });
      await txn.insert('outbox', {
        'op_id': id,
        'lead_id': leadId,
        'type': 'note',
        'payload': jsonEncode({'content': content}),
        'base_version': 0,
      });
      await txn.update('leads', {'pending': 1}, where: 'id = ?', whereArgs: [leadId]);
    });
  }

  Future<List<Map<String, Object?>>> notes(int leadId) async {
    final db = await _database;
    return db.query('notes',
        where: 'lead_id = ?', whereArgs: [leadId], orderBy: 'created_at DESC');
  }

  Future<List<Map<String, Object?>>> operations() async {
    final db = await _database;
    return db.rawQuery('SELECT o.*, l.company FROM outbox o '
        'JOIN leads l ON l.id = o.lead_id WHERE o.error IS NULL ORDER BY o.seq');
  }

  // Future<void> _createNotes(Database db) => db.execute(
  //     'CREATE TABLE notes(id TEXT PRIMARY KEY, lead_id INTEGER, content TEXT, created_at TEXT)');

  Future<List<Lead>> leads(String query, int limit, LeadFilter filter) async {
    final db = await _database;
    final extra = switch (filter) {
      LeadFilter.all => '',
      LeadFilter.high => " AND priority = 'high'",
      LeadFilter.queued => ' AND pending = 1',
      LeadFilter.overruled => ' AND conflict IS NOT NULL',
    };
    final rows = await db.query('leads',
        where: '(name LIKE ? OR company LIKE ?)$extra',
        whereArgs: ['%$query%', '%$query%'],
        orderBy: 'id',
        limit: limit);
    return rows.map(Lead.fromMap).toList();
  }

  Future<Counts> counts() async {
    final db = await _database;
    final r = (await db.rawQuery('SELECT '
            '(SELECT COUNT(*) FROM leads) AS total, '
            '(SELECT COUNT(*) FROM outbox WHERE error IS NULL) AS queued, '
            '(SELECT COUNT(*) FROM outbox WHERE error IS NOT NULL) AS failed, '
            '(SELECT COUNT(*) FROM leads WHERE pending = 1) AS queuedLeads, '
            '(SELECT COUNT(*) FROM leads WHERE conflict IS NOT NULL) AS overruled'))
        .first;
    return Counts(
      total: r['total'] as int,
      queued: r['queued'] as int,
      failed: r['failed'] as int,
      queuedLeads: r['queuedLeads'] as int,
      overruled: r['overruled'] as int,
    );
  }

  /// One transaction: the lead and its queue entry are saved together or not at all.
  Future<void> changeStage(Lead lead, Stage stage) async {
    final db = await _database;
    await db.transaction((txn) async {
      // If a sync bumped the version while the sheet was open and the stage
      // is still what the rep saw, use the newer version.
      final row = (await txn.query('leads', where: 'id = ?', whereArgs: [lead.id])).first;
      final base = row['stage'] == lead.stage.wire ? row['version'] as int : lead.version;
      await txn.update('leads', {'stage': stage.wire, 'pending': 1, 'conflict': null},
          where: 'id = ?', whereArgs: [lead.id]);
      await txn.insert('outbox', {
        'op_id': const Uuid().v4(),
        'lead_id': lead.id,
        'type': 'stage',
        'payload': jsonEncode({'stage': stage.wire}),
        'base_version': base,
      });
    });
  }

  Future<void> dismissConflict(int leadId) async {
    final db = await _database;
    await db.update('leads', {'conflict': null}, where: 'id = ?', whereArgs: [leadId]);
  }

  /// Oldest operation still waiting. Failed ones are kept but skipped.
  Future<Map<String, Object?>?> nextOp() async {
    final db = await _database;
    final rows = await db.query('outbox', where: 'error IS NULL', orderBy: 'seq', limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> completeOp(Map<String, Object?> op, Map<String, dynamic>? server) async {
    final db = await _database;
    await db.transaction((txn) async {
      final id = op['lead_id'] as int;
      await txn.delete('outbox', where: 'seq = ?', whereArgs: [op['seq']]);
      if (op['type'] == 'stage' && server != null) {
        // Later edits of the same lead now build on the new version.
        final later = await txn.update('outbox', {'base_version': server['version']},
            where: "lead_id = ? AND type = 'stage'", whereArgs: [id]);
        await txn.update(
            'leads',
            {'version': server['version'], if (later == 0) 'stage': server['stage']},
            where: 'id = ?',
            whereArgs: [id]);
      }
      await _refreshPending(txn, id);
    });
  }

  /// HTTP 409: the server stage wins. Notes and visits stay queued.
  Future<void> overrule(int leadId, Map<String, dynamic> server) async {
    final db = await _database;
    await db.transaction((txn) async {
      final mine = (await txn.query('leads', where: 'id = ?', whereArgs: [leadId])).first['stage'];
      await txn.delete('outbox', where: "lead_id = ? AND type = 'stage'", whereArgs: [leadId]);
      await txn.update(
          'leads',
          {
            'stage': server['stage'],
            'version': server['version'],
            'conflict': mine == server['stage'] ? null : mine,
          },
          where: 'id = ?',
          whereArgs: [leadId]);
      await _refreshPending(txn, leadId);
    });
  }

  Future<void> failOp(Map<String, Object?> op, String reason) async {
    final db = await _database;
    await db.update('outbox', {'error': reason}, where: 'seq = ?', whereArgs: [op['seq']]);
  }

  Future<void> _refreshPending(Transaction txn, int leadId) => txn.rawUpdate(
      'UPDATE leads SET pending = EXISTS(SELECT 1 FROM outbox WHERE lead_id = ?) WHERE id = ?',
      [leadId, leadId]);

  /// Saves a server page. Rows with unsent changes are never overwritten.
  Future<void> savePage(List<dynamic> page) async {
    final db = await _database;
    final batch = db.batch();
    for (final l in page) {
      final values = <String, Object?>{
        'name': l['name'],
        'company': l['company'],
        'stage': l['stage'],
        'priority': l['priority'],
        'version': l['version'],
      };
      batch.insert('leads', {'id': l['id'], ...values},
          conflictAlgorithm: ConflictAlgorithm.ignore);
      batch.update('leads', values, where: 'id = ? AND pending = 0', whereArgs: [l['id']]);
    }
    await batch.commit(noResult: true);
  }

  Future<void> wipe() async {
    final db = await _database;
    await db.transaction((txn) async {
      await txn.delete('leads');
      await txn.delete('outbox');
      await txn.delete('notes');
    });
  }
}
