import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:chronotrix/app_controller.dart';
import 'package:chronotrix/data/event_db.dart';
import 'package:chronotrix/data/settings_store.dart';
import 'package:chronotrix/notify/status_bridge.dart';
import 'package:chronotrix/sync/sync_service.dart';
import 'package:chronotrix/ui/omnitrix_page.dart';
import 'package:chronotrix/ui/theme.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _MemorySettings extends SettingsStore {
  @override
  Future<AppSettings> read() async =>
      const AppSettings(baseUrl: '', apiKey: '');
}

/// Records the switch without SQLite. A widget test runs on a fake clock,
/// and the phone database finishes on the real one, so a real write would
/// stall the confirm animation.
class _DialController extends AppController {
  _DialController({
    required super.database,
    required super.settingsStore,
    required super.sync,
  });

  String? switched;

  @override
  Future<void> switchTo(String slug, {String source = 'tap'}) async {
    switched = slug;
  }
}

void main() {
  late EventDb database;
  late _DialController controller;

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

  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel(StatusBridge.channelName),
          (call) async => null,
        );
    final settings = _MemorySettings();
    controller = _DialController(
      database: database,
      settingsStore: settings,
      sync: SyncService(
        database: database,
        settings: settings,
        looksOnline: () async => false,
        scheduleRetry: () async {},
      ),
    );
    await database.insertLocal('work');
    await controller.reloadFromPhone();
  });

  tearDown(() {
    controller.dispose();
  });

  Future<void> openDial(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      RepaintBoundary(
        key: const ValueKey('dial-shot'),
        child: MaterialApp(
          theme: chronoTheme(),
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: TextButton(
                  onPressed: () {
                    Navigator.of(context).push(omnitrixRoute(controller));
                  },
                  child: const Text('Open dial'),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open dial'));
    await tester.pumpAndSettle();
  }

  Offset faceCenter(WidgetTester tester, int index, {double rotation = 0}) {
    final dial = tester.getRect(find.byType(AspectRatio));
    final side = dial.shortestSide - 56;
    final radius = side * 18 / 64;
    const count = 11;
    final slice = 2 * math.pi / count;
    final angle = -math.pi / 2 + index * slice + rotation;
    return dial.center +
        Offset(math.cos(angle) * radius, math.sin(angle) * radius);
  }

  Future<void> pressCenter(WidgetTester tester) async {
    final dial = tester.getRect(find.byType(AspectRatio));
    await tester.tapAt(dial.center);
    await tester.pumpAndSettle();
  }

  Future<void> saveShot(WidgetTester tester, String name) async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('dial-shot')),
    );
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final file = File('/opt/cursor/artifacts/$name');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes!.buffer.asUint8List());
    });
  }

  testWidgets('tapping a state selects it, and the center press switches', (
    tester,
  ) async {
    await openDial(tester);
    expect(find.text('Open dial'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is PixelText && widget.text == 'WORK',
      ),
      findsOneWidget,
    );
    await saveShot(tester, 'dial_work_selected.png');

    // Eating sits three faces clockwise from Work. A tap turns the dial
    // anti-clockwise until Eating is under the marker.
    await tester.tapAt(faceCenter(tester, 3));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));
    await saveShot(tester, 'dial_mid_turn_to_eating.png');
    await tester.pumpAndSettle();

    expect(
      find.byWidgetPredicate(
        (widget) => widget is PixelText && widget.text == 'EATING',
      ),
      findsOneWidget,
    );
    expect(controller.switched, isNull);
    expect(controller.current?.state, 'work');
    await saveShot(tester, 'dial_eating_ready_to_press.png');

    await pressCenter(tester);

    expect(controller.switched, 'eating');
    expect(find.text('Open dial'), findsOneWidget);
  });

  testWidgets('pressing the center finishes a turn that is still moving', (
    tester,
  ) async {
    await openDial(tester);

    await tester.tapAt(faceCenter(tester, 3));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(controller.switched, isNull);

    await pressCenter(tester);

    expect(controller.switched, 'eating');
  });
}
