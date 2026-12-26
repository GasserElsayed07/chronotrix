import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:chronotrix/app_controller.dart';
import 'package:chronotrix/custom_state.dart';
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
  String? switchedDetail;

  @override
  Future<void> switchTo(
    String slug, {
    String source = 'tap',
    String? detail,
  }) async {
    switched = slug;
    switchedDetail = detail;
  }

  @override
  Future<CustomState?> addCustomState({
    required String title,
    required int icon,
  }) async {
    final created = CustomState(id: 'custom-1', title: title, icon: icon);
    customs = [...customs, created];
    notifyListeners();
    return created;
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
    // Widget tests do not load the icon font on their own, so the faces
    // would otherwise photograph as empty squares.
    final iconFont = [
      '/opt/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      'build/unit_test_assets/fonts/MaterialIcons-Regular.otf',
    ].map(File.new).where((file) => file.existsSync()).firstOrNull;
    if (iconFont != null) {
      final icons = FontLoader('MaterialIcons')
        ..addFont(
          Future.value(ByteData.sublistView(iconFont.readAsBytesSync())),
        );
      await icons.load();
    }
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
    const count = 12;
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

  testWidgets('tapping Other opens the other wheel, and plus adds a state', (
    tester,
  ) async {
    await openDial(tester);

    // Other sits one face clockwise from Free, which is index 11.
    await tester.tapAt(faceCenter(tester, 11));
    await tester.pumpAndSettle();

    expect(
      find.byWidgetPredicate(
        (widget) => widget is PixelText && widget.text == 'ADD',
      ),
      findsOneWidget,
    );
    expect(controller.switched, isNull);
    await saveShot(tester, 'other_wheel_plus.png');

    await pressCenter(tester);
    expect(find.text('New state'), findsOneWidget);
    await saveShot(tester, 'add_state_dialog.png');

    await tester.enterText(find.byType(TextField), 'Gym');
    await tester.tap(find.byKey(const ValueKey('icon-selector')));
    await tester.pumpAndSettle();
    expect(find.text('Icon'), findsOneWidget);
    await saveShot(tester, 'add_state_icon_grid.png');
    await tester.tap(find.byKey(ValueKey('pick-icon-${Icons.star.codePoint}')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('save-state')));
    await tester.pumpAndSettle();

    expect(
      find.byWidgetPredicate(
        (widget) => widget is PixelText && widget.text == 'GYM',
      ),
      findsOneWidget,
    );
    await saveShot(tester, 'other_wheel_gym.png');

    await pressCenter(tester);

    expect(controller.switched, 'other');
    expect(controller.switchedDetail, 'Gym');
    expect(find.text('Open dial'), findsOneWidget);
  });
}
