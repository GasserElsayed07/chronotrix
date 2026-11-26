import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_controller.dart';
import '../states.dart';
import 'theme.dart';

/// The pop-up dial.
///
/// Drag anywhere on the watch to rotate the faces. The state under the
/// marker at the top is the one that will be saved. Press the square in
/// the middle to lock it in.
class OmnitrixPage extends StatefulWidget {
  const OmnitrixPage({
    super.key,
    required this.controller,
    this.overOtherApps = false,
  });

  final AppController controller;

  /// True when this dial is the transparent screen the bubble opens.
  /// That screen is not the home page, so closing it leaves the phone
  /// on whatever app was already open.
  final bool overOtherApps;

  @override
  State<OmnitrixPage> createState() => _OmnitrixPageState();
}

class _OmnitrixPageState extends State<OmnitrixPage>
    with SingleTickerProviderStateMixin {
  static const _count = 11;

  final _dialKey = GlobalKey();

  late double _rotation;
  var _lastIndex = 0;
  var _locking = false;
  var _tracking = false;
  var _dragged = false;
  Offset _lastPoint = Offset.zero;
  late final AnimationController _lock;

  double get _slice => 2 * math.pi / _count;

  @override
  void initState() {
    super.initState();
    final current = widget.controller.current?.state;
    final index = ActivityStates.all.indexWhere(
      (state) => state.slug == current,
    );
    final start = index < 0 ? 0 : index;
    _rotation = -start * _slice;
    _lastIndex = start;
    _lock = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    )..addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _lock.dispose();
    super.dispose();
  }

  int get _selected {
    var best = 0;
    var bestDistance = double.infinity;
    for (var i = 0; i < _count; i++) {
      final distance = _wrap(i * _slice + _rotation).abs();
      if (distance < bestDistance) {
        bestDistance = distance;
        best = i;
      }
    }
    return best;
  }

  double _wrap(double angle) {
    var value = angle % (2 * math.pi);
    if (value > math.pi) value -= 2 * math.pi;
    if (value < -math.pi) value += 2 * math.pi;
    return value;
  }

  void _rotateBy(double delta) {
    setState(() => _rotation += delta);
    final selected = _selected;
    if (selected != _lastIndex) {
      _lastIndex = selected;
      HapticFeedback.selectionClick();
    }
  }

  void _snap() {
    final target = -_selected * _slice;
    var delta = target - _rotation;
    delta = _wrap(delta);
    setState(() => _rotation += delta);
  }

  /// The center square is drawn on a 64-pixel grid, inset by the padding.
  bool _pressIsOnCore(Offset local) {
    final box = _dialKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return false;
    final painted = box.size.shortestSide - 56;
    final core = painted * (16 / 64);
    final center = box.size.center(Offset.zero);
    return (local.dx - center.dx).abs() <= core / 2 &&
        (local.dy - center.dy).abs() <= core / 2;
  }

  void _onPointerDown(PointerDownEvent event) {
    if (_locking) return;
    _tracking = true;
    _dragged = false;
    _lastPoint = event.localPosition;
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (!_tracking || _locking) return;
    final local = event.localPosition;
    if ((local - _lastPoint).distance > 6) _dragged = true;
    final box = _dialKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final center = box.size.center(Offset.zero);
    final a1 = math.atan2(_lastPoint.dy - center.dy, _lastPoint.dx - center.dx);
    final a2 = math.atan2(local.dy - center.dy, local.dx - center.dx);
    _lastPoint = local;
    _rotateBy(_wrap(a2 - a1));
  }

  void _onPointerUp(PointerUpEvent event) {
    if (!_tracking) return;
    _tracking = false;
    if (!_dragged && _pressIsOnCore(event.localPosition)) {
      _confirm();
      return;
    }
    _snap();
  }

  Future<void> _confirm() async {
    if (_locking) return;
    setState(() => _locking = true);
    HapticFeedback.mediumImpact();
    await _lock.forward();
    if (!mounted) return;
    await widget.controller.switchTo(ActivityStates.all[_selected].slug);
    if (!mounted) return;
    await _leave();
  }

  /// Preview, opened from settings, sits on top of the home page, so we
  /// just go back to it. The bubble's dial is its own screen: finishing
  /// that screen reveals the app the person was already using.
  Future<void> _leave() async {
    if (widget.overOtherApps) {
      await widget.controller.closeDial();
      return;
    }
    Navigator.of(context).pop();
  }

  /// One icon per state, standing upright while the ring turns under them.
  Widget _faces(double side) {
    final radius = side * 18 / 64;
    final iconSize = side * 0.10;
    final selectedSize = side * 0.16;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (var i = 0; i < _count; i++)
          Positioned(
            left:
                side / 2 +
                math.cos(-math.pi / 2 + i * _slice + _rotation) * radius -
                iconSize / 2,
            top:
                side / 2 +
                math.sin(-math.pi / 2 + i * _slice + _rotation) * radius -
                iconSize / 2,
            width: iconSize,
            height: iconSize,
            child: Icon(
              iconForState(ActivityStates.all[i].slug),
              size: iconSize,
              color: i == _selected
                  ? const Color(0xFFE9D5FF)
                  : const Color(0xFFA855F7),
            ),
          ),
        Positioned(
          left: side / 2 - selectedSize / 2,
          top: side / 2 - selectedSize / 2,
          width: selectedSize,
          height: selectedSize,
          child: Icon(
            iconForState(ActivityStates.all[_selected].slug),
            size: selectedSize,
            color: const Color(0xFFE9D5FF),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ActivityStates.all[_selected];
    return Scaffold(
      backgroundColor: widget.overOtherApps
          ? const Color(0x99000000)
          : const Color(0xE6120818),
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                onPressed: _locking ? null : _leave,
                icon: const Icon(Icons.close, color: Color(0xFFE9D5FF)),
              ),
            ),
            const Spacer(),
            Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _onPointerDown,
              onPointerMove: _onPointerMove,
              onPointerUp: _onPointerUp,
              onPointerCancel: (_) => _tracking = false,
              child: AspectRatio(
                key: _dialKey,
                aspectRatio: 1,
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final side = constraints.maxWidth;
                      return Stack(
                        children: [
                          CustomPaint(
                            painter: _DialPainter(lock: _lock.value),
                            child: const SizedBox.expand(),
                          ),
                          // Icons are pictures only. The listener above
                          // them is what receives the drag and the press.
                          IgnorePointer(child: _faces(side)),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            PixelText(state.label.toUpperCase(), scale: 3),
            const SizedBox(height: 8),
            const PixelText(
              'TURN  THEN  PRESS',
              scale: 2,
              color: Color(0xFF6D28D9),
            ),
            const Spacer(),
          ],
        ),
      ),
    );
  }
}

class _DialPainter extends CustomPainter {
  _DialPainter({required this.lock});

  final double lock;

  static const _void = Color(0xFF120818);
  static const _purple = Color(0xFFA855F7);
  static const _deep = Color(0xFF6D28D9);
  static const _pale = Color(0xFFE9D5FF);
  static const _black = Color(0xFF1A1028);

  @override
  void paint(Canvas canvas, Size size) {
    const grid = 64;
    final unit = size.shortestSide / grid;
    final paint = Paint();

    void cell(int x, int y, Color color) {
      if (x < 0 || y < 0 || x >= grid || y >= grid) return;
      paint.color = color;
      canvas.drawRect(Rect.fromLTWH(x * unit, y * unit, unit, unit), paint);
    }

    for (var y = 0; y < grid; y++) {
      for (var x = 0; x < grid; x++) {
        final dx = x - 31.5;
        final dy = y - 31.5;
        final distance = dx * dx + dy * dy;
        if (distance > 31 * 31) continue;
        if (distance >= 25 * 25) {
          final angle = math.atan2(dy, dx);
          final fromTop = _wrap(angle - (-math.pi / 2)).abs();
          final inMarker = fromTop < 0.28;
          cell(x, y, inMarker ? _pale : ((x + y).isEven ? _purple : _deep));
        } else if (distance >= 22 * 22) {
          cell(x, y, _black);
        } else {
          cell(x, y, _void);
        }
      }
    }

    // The button. A square, because a smooth circle would fight the pixels.
    // The picture of the chosen state is drawn on top of this, in _faces.
    for (var y = 26; y <= 37; y++) {
      for (var x = 26; x <= 37; x++) {
        final edge = x == 26 || x == 37 || y == 26 || y == 37;
        cell(x, y, edge ? _purple : _black);
      }
    }

    if (lock > 0) {
      final radius = 8 + (lock * 26).floor();
      for (var y = 0; y < grid; y++) {
        for (var x = 0; x < grid; x++) {
          final dx = x - 32;
          final dy = y - 32;
          final distance = math.sqrt(dx * dx + dy * dy);
          if ((distance - radius).abs() < 1.2 && (x + y) % 2 == 0) {
            cell(x, y, lock < 0.55 ? _pale : _purple);
          }
        }
      }
    }
  }

  double _wrap(double angle) {
    var value = angle % (2 * math.pi);
    if (value > math.pi) value -= 2 * math.pi;
    if (value < -math.pi) value += 2 * math.pi;
    return value;
  }

  @override
  bool shouldRepaint(covariant _DialPainter oldDelegate) {
    return oldDelegate.lock != lock;
  }
}

/// A picture that matches the state. The ring used to draw 5-pixel blobs
/// that did not look like the activity.
IconData iconForState(String slug) {
  switch (slug) {
    case 'work':
      return Icons.work_outline;
    case 'personal_projects':
      return Icons.laptop_mac;
    case 'praying':
      return Icons.mosque_outlined;
    case 'eating':
      return Icons.restaurant;
    case 'with_friends':
      return Icons.groups;
    case 'mashawer':
      return Icons.directions_walk;
    case 'studying':
      return Icons.menu_book;
    case 'college':
      return Icons.school;
    case 'training':
      return Icons.fitness_center;
    case 'sleep':
      return Icons.bed;
    case 'free':
      return Icons.coffee;
    default:
      return Icons.circle;
  }
}

/// Block letters. Used under the dial so the name matches the pixels.
class PixelText extends StatelessWidget {
  const PixelText(
    this.text, {
    super.key,
    this.scale = 2,
    this.color = const Color(0xFFE9D5FF),
  });

  final String text;
  final int scale;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final letters = text.toUpperCase().split('');
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: scale.toDouble(),
      runSpacing: scale.toDouble(),
      children: [
        for (final letter in letters)
          CustomPaint(
            size: Size(3 * scale + 2, 5 * scale + 0),
            painter: _LetterPainter(letter, scale, color),
          ),
      ],
    );
  }
}

class _LetterPainter extends CustomPainter {
  _LetterPainter(this.letter, this.scale, this.color);

  final String letter;
  final int scale;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rows = _font[letter] ?? _font[' ']!;
    final paint = Paint()..color = color;
    for (var y = 0; y < rows.length; y++) {
      for (var x = 0; x < rows[y].length; x++) {
        if (rows[y][x] != '#') continue;
        canvas.drawRect(
          Rect.fromLTWH(
            x * scale.toDouble(),
            y * scale.toDouble(),
            scale.toDouble(),
            scale.toDouble(),
          ),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _LetterPainter oldDelegate) =>
      oldDelegate.letter != letter || oldDelegate.color != color;
}

const _font = <String, List<String>>{
  ' ': ['...', '...', '...', '...', '...'],
  'A': ['.#.', '#.#', '###', '#.#', '#.#'],
  'B': ['##.', '#.#', '##.', '#.#', '##.'],
  'C': ['.##', '#..', '#..', '#..', '.##'],
  'D': ['##.', '#.#', '#.#', '#.#', '##.'],
  'E': ['###', '#..', '##.', '#..', '###'],
  'F': ['###', '#..', '##.', '#..', '#..'],
  'G': ['.##', '#..', '#.#', '#.#', '.##'],
  'H': ['#.#', '#.#', '###', '#.#', '#.#'],
  'I': ['###', '.#.', '.#.', '.#.', '###'],
  'J': ['..#', '..#', '..#', '#.#', '.#.'],
  'K': ['#.#', '##.', '#..', '##.', '#.#'],
  'L': ['#..', '#..', '#..', '#..', '###'],
  'M': ['#.#', '###', '#.#', '#.#', '#.#'],
  'N': ['#.#', '###', '###', '#.#', '#.#'],
  'O': ['.#.', '#.#', '#.#', '#.#', '.#.'],
  'P': ['##.', '#.#', '##.', '#..', '#..'],
  'Q': ['.#.', '#.#', '#.#', '.##', '..#'],
  'R': ['##.', '#.#', '##.', '#.#', '#.#'],
  'S': ['.##', '#..', '.#.', '..#', '##.'],
  'T': ['###', '.#.', '.#.', '.#.', '.#.'],
  'U': ['#.#', '#.#', '#.#', '#.#', '###'],
  'V': ['#.#', '#.#', '#.#', '#.#', '.#.'],
  'W': ['#.#', '#.#', '#.#', '###', '#.#'],
  'X': ['#.#', '#.#', '.#.', '#.#', '#.#'],
  'Y': ['#.#', '#.#', '.#.', '.#.', '.#.'],
  'Z': ['###', '..#', '.#.', '#..', '###'],
};

Route<void> omnitrixRoute(AppController controller) {
  return MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (context) => OmnitrixPage(controller: controller),
  );
}

/// The dial the floating bubble opens.
///
/// This is a second, tiny Flutter app. It does not build the home page,
/// and its Android window is see-through, so the app underneath stays
/// visible. Android starts it by the function name `omnitrixOverlay`
/// in main.dart.
class OmnitrixOverlayApp extends StatefulWidget {
  const OmnitrixOverlayApp({super.key});

  @override
  State<OmnitrixOverlayApp> createState() => _OmnitrixOverlayAppState();
}

class _OmnitrixOverlayAppState extends State<OmnitrixOverlayApp> {
  final _controller = AppController();

  @override
  void initState() {
    super.initState();
    _controller.addListener(_rebuild);
    _controller.startDial();
  }

  @override
  void dispose() {
    _controller.removeListener(_rebuild);
    _controller.dispose();
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = chronoTheme().copyWith(
      scaffoldBackgroundColor: const Color(0x00000000),
      canvasColor: const Color(0x00000000),
    );
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: _controller.ready
          ? OmnitrixPage(controller: _controller, overOtherApps: true)
          : const SizedBox.expand(),
    );
  }
}
