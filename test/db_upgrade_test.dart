import 'dart:io';
import 'package:field_leads/db.dart';
import 'package:field_leads/lead.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test('unsynced changes survive the v1 to v2 upgrade', () async {
    final dir = await Directory.systemTemp.createTemp('field_leads');
    final path = '${dir.path}/test.db';

    final old = await databaseFactoryFfi.openDatabase(path,
        options: OpenDatabaseOptions(version: 1, onCreate: (db, _) => LeadsDb.createV1(db)));
    await old.insert('leads', {
      'id': 1, 'name': 'Asha', 'company': 'Acme',
      'stage': 'contacted', 'version': 3, 'pending': 1,
    });
    await old.insert('outbox', {
      'op_id': 'op-1', 'lead_id': 1, 'type': 'stage',
      'payload': '{"stage":"contacted"}', 'base_version': 3,
    });
    await old.close();

    final db = LeadsDb(factory: databaseFactoryFfi, path: path);
    final op = await db.nextOp();
    final lead = (await db.leads('', 10, LeadFilter.all)).single;

    expect(op!['op_id'], 'op-1');
    expect(op['base_version'], 3);
    expect(lead.stage, Stage.contacted);
    expect(lead.pending, true);
    expect(lead.priority, 'medium');

    await db.close();
    await dir.delete(recursive: true);
  });
}