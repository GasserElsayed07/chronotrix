import 'dart:io';

import 'package:chronotrix/data/event_db.dart';
import 'package:chronotrix/states.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late EventDb database;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final directory = await getDatabasesPath();
    for (final name in [
      EventDb.fileName,
      '${EventDb.fileName}-wal',
      '${EventDb.fileName}-shm',
    ]) {
      final file = File(p.join(directory, name));
      if (file.existsSync()) file.deleteSync();
    }
    database = await EventDb.open();
  });

  test('Other sits to the right of Free', () {
    expect(ActivityStates.all[ActivityStates.all.length - 2].slug, 'free');
    expect(ActivityStates.all.last.slug, 'other');
  });

  test('a custom state is stored, and Other keeps its title', () async {
    final created = await database.addCustomState(
      title: '  Gym  ',
      icon: 0xe838,
    );
    expect(created?.title, 'Gym');
    expect(await database.addCustomState(title: 'gym', icon: 0xe838), isNull);

    final event = await database.insertLocal('other', detail: 'Gym');
    expect(event.state, 'other');
    expect(event.detail, 'Gym');
    expect((await database.latest())?.detail, 'Gym');
    expect(ActivityStates.displayLabel('other', 'Gym'), 'Gym');

    final builtIn = await database.insertLocal('work', detail: 'ignored');
    expect(builtIn.detail, isNull);
  });
}
