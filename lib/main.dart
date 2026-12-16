import 'package:flutter/services.dart';
// UI widgets. Older tutorials import `package:flutter/material.dart`.
// This Flutter version moved those widgets to material_ui.
import 'package:material_ui/material_ui.dart';
import 'package:workmanager/workmanager.dart';

import 'app_controller.dart';
import 'sync/sync_log.dart';
import 'sync/sync_service.dart';
import 'ui/home_page.dart';
import 'ui/omnitrix_page.dart';
import 'ui/picker_page.dart';
import 'ui/theme.dart';

/// Visible app. [backgroundSync], [omnitrixOverlay], and [callbackDispatcher]
/// are separate entry points Android starts when the screen is not open.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Workmanager().initialize(callbackDispatcher);
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const ChronotrixApp());
}

/// WorkManager calls this later, in a background isolate, to retry a sync.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    final result = await SyncService().flush(source: 'retry');
    // false tells Android to retry with the backoff we registered.
    return result != SyncResult.queued;
  });
}

/// Started by the foreground service after the Free button writes a row
/// while this UI is not running. The entry point's name is looked up from
/// Kotlin, so it has to stay a top-level function called `backgroundSync`.
@pragma('vm:entry-point')
Future<void> backgroundSync() async {
  WidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.mangawy.chronotrix/status');
  var busy = false;
  var again = false;

  // One upload at a time. A second kick that arrives mid-upload runs after
  // it, so a row written during the first attempt is not left behind.
  Future<void> run() async {
    if (busy) {
      again = true;
      return;
    }
    busy = true;
    try {
      do {
        again = false;
        await SyncService().flush(source: 'background');
      } while (again);
    } catch (error) {
      await SyncLog().add('background', 'Sync stopped (${error.runtimeType}).');
    } finally {
      busy = false;
    }
  }

  channel.setMethodCallHandler((call) async {
    if (call.method == 'sync') await run();
  });
  // Tells Kotlin this engine can accept another sync, then syncs the row
  // that was just written.
  await channel.invokeMethod('engineReady');
  await run();
}

/// The floating bubble opens this instead of the home screen.
/// The name is looked up from Kotlin, so it has to stay `omnitrixOverlay`.
@pragma('vm:entry-point')
void omnitrixOverlay() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const OmnitrixOverlayApp());
}

class ChronotrixApp extends StatefulWidget {
  const ChronotrixApp({super.key});

  @override
  State<ChronotrixApp> createState() => _ChronotrixAppState();
}

class _ChronotrixAppState extends State<ChronotrixApp>
    with WidgetsBindingObserver {
  final _navigatorKey = GlobalKey<NavigatorState>();
  final _controller = AppController();
  var _handledPicker = 0;
  var _handledOmnitrix = 0;
  var _pickerVisible = false;
  var _omnitrixVisible = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller.addListener(_onController);
    _controller.start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_onController);
    _controller.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _controller.onAppResumed();
    }
  }

  void _onController() {
    final picker = _controller.pickerRequest;
    if (picker != _handledPicker) {
      _handledPicker = picker;
      WidgetsBinding.instance.addPostFrameCallback((_) => _openPicker());
    }
    final omnitrix = _controller.omnitrixRequest;
    if (omnitrix != _handledOmnitrix) {
      _handledOmnitrix = omnitrix;
      WidgetsBinding.instance.addPostFrameCallback((_) => _openOmnitrix());
    }
    if (mounted) setState(() {});
  }

  void _openPicker() {
    if (_pickerVisible) return;
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return;
    _pickerVisible = true;
    navigator.push(pickerRoute(_controller)).whenComplete(() {
      _pickerVisible = false;
    });
  }

  void _openOmnitrix() {
    if (_omnitrixVisible) return;
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return;
    _omnitrixVisible = true;
    navigator.push(omnitrixRoute(_controller)).whenComplete(() {
      _omnitrixVisible = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Chronotrix',
      debugShowCheckedModeBanner: false,
      theme: chronoTheme(),
      navigatorKey: _navigatorKey,
      home: HomePage(controller: _controller),
    );
  }
}
