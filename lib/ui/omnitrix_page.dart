import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_controller.dart';
import '../dial_math.dart';
import '../states.dart';
import 'add_state_dialog.dart';
import 'custom_icons.dart';
import 'theme.dart';

/// The pop-up dial.
///
/// Drag anywhere on the watch to rotate the faces, or tap a face to turn
/// the dial anti-clockwise until that face is under the marker. The face
/// under the marker is the one that will be saved. Press the square in
/// the middle to lock it in. A tap on a face only selects it.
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

enum _FaceKind { builtIn, otherGate, custom, plus }

class _Face {
  const _Face({
    required this.label,
    required this.icon,
    required this.kind,
    this.detail,
  });

  final String label;
  final IconData icon;
  final _FaceKind kind;
  final String? detail;
}

class _OmnitrixPageState extends State<OmnitrixPage>
    with TickerProviderStateMixin {
  final _dialKey = GlobalKey();

  late final ValueNotifier<double> _rotation;
  var _lastIndex = 0;
  var _locking = false;
  var _tracking = false;
  var _dragged = false;
  var _onOtherWheel = false;
  var _adding = false;
  Offset _lastPoint = Offset.zero;
  late final AnimationController _lock;
  late final AnimationController _glide;
  var _glideFrom = 0.0;
  var _glideDelta = 0.0;

  /// Where a turn in progress is heading. A press on the center finishes
  /// that turn before it switches, even if the finger stopped the animation.
  double? _pendingTurn;

  /// After a tap turns Other under the marker, open the Other wheel.
  var _openOtherWhenSettled = false;

  List<_Face> get _faces {
    if (_onOtherWheel) {
      return [
        for (final state in widget.controller.customs)
          _Face(
            label: state.title,
            icon: iconFromCode(state.icon),
            kind: _FaceKind.custom,
            detail: state.title,
          ),
        const _Face(label: 'Add', icon: Icons.add, kind: _FaceKind.plus),
      ];
    }
    return [
      for (final state in ActivityStates.all)
        _Face(
          label: state.label,
          icon: iconForState(state.slug),
          kind: state.slug == ActivityStates.other
              ? _FaceKind.otherGate
              : _FaceKind.builtIn,
        ),
    ];
  }

  int get _count => _faces.length;

  double get _slice => 2 * math.pi / _count;

  int get _selected => selectedIndex(rotation: _rotation.value, count: _count);

  _Face get _selectedFace {
    final faces = _faces;
    final index = _lastIndex.clamp(0, faces.length - 1);
    return faces[index];
  }

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onController);
    final current = widget.controller.current?.state;
    final index = ActivityStates.all.indexWhere(
      (state) => state.slug == current,
    );
    final start = index < 0 ? 0 : index;
    _rotation = ValueNotifier<double>(-start * _slice);
    _lastIndex = start;
    _lock = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    )..addListener(() => setState(() {}));
    _glide = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    )..addListener(_onGlide);
  }

  void _onController() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onController);
    _glide.removeListener(_onGlide);
    _glide.dispose();
    _lock.dispose();
    _rotation.dispose();
    super.dispose();
  }

  /// Moves the faces. The name under the dial changes only when the face
  /// under the marker changes, so a drag does not rebuild the whole page.
  void _applyRotation(double next, {required bool haptic}) {
    _rotation.value = next;
    final selected = _selected;
    if (selected == _lastIndex) return;
    _lastIndex = selected;
    if (haptic) HapticFeedback.selectionClick();
    if (mounted) setState(() {});
  }

  void _onGlide() {
    final t = Curves.easeOutCubic.transform(_glide.value);
    _applyRotation(_glideFrom + _glideDelta * t, haptic: false);
    if (_glide.isCompleted) {
      _pendingTurn = null;
      if (_openOtherWhenSettled) {
        _openOtherWhenSettled = false;
        _enterOtherWheel();
      }
    }
  }

  void _enterOtherWheel() {
    if (_onOtherWheel) return;
    _glide.stop();
    _pendingTurn = null;
    _onOtherWheel = true;
    _lastIndex = 0;
    _rotation.value = 0;
    if (mounted) setState(() {});
  }

  void _leaveOtherWheel() {
    if (!_onOtherWheel) return;
    _glide.stop();
    _pendingTurn = null;
    _onOtherWheel = false;
    final other = ActivityStates.all.indexWhere(
      (state) => state.slug == ActivityStates.other,
    );
    final index = other < 0 ? 0 : other;
    _lastIndex = index;
    _rotation.value = -index * (2 * math.pi / ActivityStates.all.length);
    if (mounted) setState(() {});
  }

  void _snap() {
    _turnBy(snapDelta(rotation: _rotation.value, count: _count));
  }

  /// Turns the dial so [index] sits under the marker, always anti-clockwise.
  void _selectIndex(int index) {
    final delta = antiClockwiseDelta(
      rotation: _rotation.value,
      index: index,
      count: _count,
    );
    if (delta.abs() < 0.0005) return;
    HapticFeedback.selectionClick();
    _turnBy(delta);
  }

  void _turnBy(double delta) {
    if (delta.abs() < 0.0005) {
      _applyRotation(_rotation.value + delta, haptic: false);
      return;
    }
    _glideFrom = _rotation.value;
    _glideDelta = delta;
    _pendingTurn = _glideFrom + delta;
    // A longer anti-clockwise turn takes longer, so the speed stays even.
    final turn = delta.abs() / (2 * math.pi);
    _glide.duration = Duration(
      milliseconds: (240 + 640 * turn).round().clamp(240, 880),
    );
    _glide.forward(from: 0);
  }

  /// Stops a turn in progress on the face it was heading for.
  void _finishTurn() {
    final target = _pendingTurn;
    if (target == null) return;
    if (_glide.isAnimating) _glide.stop();
    _pendingTurn = null;
    _applyRotation(target, haptic: false);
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

  /// The face whose icon is under [local], or null when the tap missed.
  ///
  /// [local] is in the dial's own coordinates, including the padding.
  int? _stateAt(Offset local) {
    final box = _dialKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return null;
    final side = box.size.shortestSide - 56;
    if (side <= 0) return null;
    final center = box.size.center(Offset.zero);
    final radius = side * 18 / 64;
    final iconSize = side * 0.10;
    final hit = math.max(iconSize * 1.7, 28.0);
    int? best;
    var bestDistance = hit;
    for (var i = 0; i < _count; i++) {
      final angle = -math.pi / 2 + i * _slice + _rotation.value;
      final icon = Offset(
        center.dx + math.cos(angle) * radius,
        center.dy + math.sin(angle) * radius,
      );
      final distance = (local - icon).distance;
      if (distance < bestDistance) {
        bestDistance = distance;
        best = i;
      }
    }
    return best;
  }

  void _onPointerDown(PointerDownEvent event) {
    if (_locking) return;
    if (_glide.isAnimating) _glide.stop();
    _tracking = true;
    _dragged = false;
    _lastPoint = event.localPosition;
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (!_tracking || _locking) return;
    final local = event.localPosition;
    if ((local - _lastPoint).distance > 6) {
      _dragged = true;
      // The finger took over. Do not jump back to the turn's target.
      _pendingTurn = null;
    }
    final box = _dialKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final center = box.size.center(Offset.zero);
    final a1 = math.atan2(_lastPoint.dy - center.dy, _lastPoint.dx - center.dx);
    final a2 = math.atan2(local.dy - center.dy, local.dx - center.dx);
    final painted = math.max(0.0, box.size.shortestSide - 56);
    final minRadius = painted * 18 / 64;
    final radius = (local - center).distance;
    _lastPoint = local;
    _applyRotation(
      _rotation.value +
          dampedAngleDelta(
            rawDelta: wrapAngle(a2 - a1),
            radius: radius,
            minRadius: minRadius,
          ),
      haptic: true,
    );
  }

  void _onPointerUp(PointerUpEvent event) {
    if (!_tracking) return;
    _tracking = false;
    if (!_dragged && _pressIsOnCore(event.localPosition)) {
      _confirm();
      return;
    }
    if (!_dragged) {
      final tapped = _stateAt(event.localPosition);
      if (tapped != null) {
        _onFaceTap(tapped);
        return;
      }
    }
    _snap();
  }

  void _onFaceTap(int index) {
    final face = _faces[index];
    if (face.kind == _FaceKind.plus) {
      _selectIndex(index);
      _openAddDialog();
      return;
    }
    if (face.kind == _FaceKind.otherGate) {
      final already = _selected == index && _pendingTurn == null;
      _selectIndex(index);
      if (already) {
        _enterOtherWheel();
      } else {
        _openOtherWhenSettled = true;
        if (_pendingTurn == null && !_glide.isAnimating) {
          _openOtherWhenSettled = false;
          _enterOtherWheel();
        }
      }
      return;
    }
    _selectIndex(index);
  }

  Future<void> _openAddDialog() async {
    if (_adding || !mounted) return;
    _adding = true;
    final result = await showDialog<AddStateResult>(
      context: context,
      builder: (context) => const AddStateDialog(),
    );
    _adding = false;
    if (!mounted || result == null) return;
    final created = await widget.controller.addCustomState(
      title: result.title,
      icon: result.icon,
    );
    if (!mounted || created == null) return;
    final index = widget.controller.customs.indexWhere(
      (state) => state.id == created.id,
    );
    if (index >= 0) {
      _lastIndex = index;
      _rotation.value = -index * _slice;
      setState(() {});
    }
  }

  Future<void> _confirm() async {
    if (_locking) return;
    _finishTurn();
    final face = _selectedFace;
    if (face.kind == _FaceKind.otherGate) {
      _enterOtherWheel();
      return;
    }
    if (face.kind == _FaceKind.plus) {
      await _openAddDialog();
      return;
    }
    setState(() => _locking = true);
    HapticFeedback.mediumImpact();
    await _lock.forward();
    if (!mounted) return;
    // Save and close now. Waiting for the server is what froze the dial
    // while the phone was online. The row is already on the phone, and
    // closing this window starts the background upload if it is still pending.
    if (face.kind == _FaceKind.custom) {
      await widget.controller.switchTo(
        ActivityStates.other,
        detail: face.detail,
        source: 'dial',
      );
    } else {
      await widget.controller.switchTo(
        ActivityStates.all[_selected].slug,
        source: 'dial',
      );
    }
    if (!mounted) return;
    await _closeDial();
  }

  /// Preview, opened from settings, sits on top of the home page, so we
  /// just go back to it. The bubble's dial is its own screen: finishing
  /// that screen reveals the app the person was already using.
  Future<void> _leave() async {
    if (_onOtherWheel) {
      _leaveOtherWheel();
      return;
    }
    await _closeDial();
  }

  Future<void> _closeDial() async {
    if (widget.overOtherApps) {
      await widget.controller.closeDial();
      return;
    }
    Navigator.of(context).pop();
  }

  /// One icon per state, standing upright while the ring turns under them.
  ///
  /// Each icon keeps its own widget and only changes a transform, so a turn
  /// does not rebuild and lay the icons out again on every pointer move.
  Color _faceColor(_Face face, {required bool selected}) {
    if (face.kind == _FaceKind.plus) {
      return selected ? const Color(0xFFFEF3C7) : const Color(0xFFFBBF24);
    }
    if (_onOtherWheel) {
      return selected ? const Color(0xFFCCFBF1) : const Color(0xFF5EEAD4);
    }
    return selected ? const Color(0xFFE9D5FF) : const Color(0xFFA855F7);
  }

  Widget _wheelFaces(double side) {
    final faces = _faces;
    final radius = side * 18 / 64;
    final iconSize = side * 0.10;
    final selectedSize = side * 0.16;
    final selected = _lastIndex.clamp(0, faces.length - 1);
    return Stack(
      fit: StackFit.expand,
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        for (var i = 0; i < faces.length; i++)
          ValueListenableBuilder<double>(
            valueListenable: _rotation,
            child: Icon(
              faces[i].icon,
              size: iconSize,
              color: _faceColor(faces[i], selected: i == selected),
            ),
            builder: (context, rotation, child) {
              final angle = -math.pi / 2 + i * _slice + rotation;
              return Transform.translate(
                offset: Offset(
                  math.cos(angle) * radius,
                  math.sin(angle) * radius,
                ),
                child: child,
              );
            },
          ),
        Icon(
          faces[selected].icon,
          size: selectedSize,
          color: _faceColor(faces[selected], selected: true),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final face = _selectedFace;
    final hintColor = _onOtherWheel
        ? const Color(0xFF0F766E)
        : const Color(0xFF6D28D9);
    final closeColor = _onOtherWheel
        ? const Color(0xFFCCFBF1)
        : const Color(0xFFE9D5FF);
    return Scaffold(
      backgroundColor: widget.overOtherApps
          ? const Color(0x99000000)
          : (_onOtherWheel ? const Color(0xE6041614) : const Color(0xE6120818)),
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                onPressed: _locking ? null : _leave,
                icon: Icon(
                  _onOtherWheel ? Icons.arrow_back : Icons.close,
                  color: closeColor,
                ),
              ),
            ),
            const Spacer(),
            Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _onPointerDown,
              onPointerMove: _onPointerMove,
              onPointerUp: _onPointerUp,
              onPointerCancel: (_) {
                if (!_tracking) return;
                _tracking = false;
                if (_pendingTurn != null) {
                  _finishTurn();
                } else if (_dragged) {
                  _snap();
                }
              },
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
                          // The ring is thousands of pixel cells. Without
                          // its own layer, every turn of the icons redraws
                          // it, and the first seconds of a drag hitch until
                          // that picture is cached.
                          RepaintBoundary(
                            child: CustomPaint(
                              painter: _DialPainter(
                                lock: _lock.value,
                                other: _onOtherWheel,
                              ),
                              isComplex: true,
                              willChange: false,
                              child: const SizedBox.expand(),
                            ),
                          ),
                          // Icons are pictures only. The listener above
                          // them is what receives the drag and the press.
                          // Their own layer keeps a turn from redrawing
                          // the ring underneath.
                          RepaintBoundary(
                            child: IgnorePointer(
                              child: SizedBox.expand(child: _wheelFaces(side)),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            PixelText(
              face.label.toUpperCase(),
              scale: 3,
              color: face.kind == _FaceKind.plus
                  ? const Color(0xFFFBBF24)
                  : (_onOtherWheel
                        ? const Color(0xFFCCFBF1)
                        : const Color(0xFFE9D5FF)),
            ),
            const SizedBox(height: 8),
            PixelText('TURN  OR  TAP  THEN  PRESS', scale: 2, color: hintColor),
            const Spacer(),
          ],
        ),
      ),
    );
  }
}

class _DialPainter extends CustomPainter {
  _DialPainter({required this.lock, required this.other});

  final double lock;
  final bool other;

  Color get _void => other ? const Color(0xFF041614) : const Color(0xFF120818);
  Color get _purple =>
      other ? const Color(0xFF2DD4BF) : const Color(0xFFA855F7);
  Color get _deep => other ? const Color(0xFF0F766E) : const Color(0xFF6D28D9);
  Color get _pale => other ? const Color(0xFFCCFBF1) : const Color(0xFFE9D5FF);
  Color get _black => other ? const Color(0xFF0B2422) : const Color(0xFF1A1028);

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
          final fromTop = wrapAngle(angle - (-math.pi / 2)).abs();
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

  @override
  bool shouldRepaint(covariant _DialPainter oldDelegate) {
    return oldDelegate.lock != lock || oldDelegate.other != other;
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
    case 'other':
      return Icons.more_horiz;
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
  '0': ['.#.', '#.#', '#.#', '#.#', '.#.'],
  '1': ['.#.', '##.', '.#.', '.#.', '###'],
  '2': ['##.', '..#', '.#.', '#..', '###'],
  '3': ['##.', '..#', '.#.', '..#', '##.'],
  '4': ['#.#', '#.#', '###', '..#', '..#'],
  '5': ['###', '#..', '##.', '..#', '##.'],
  '6': ['.##', '#..', '##.', '#.#', '.##'],
  '7': ['###', '..#', '.#.', '.#.', '.#.'],
  '8': ['.#.', '#.#', '.#.', '#.#', '.#.'],
  '9': ['.#.', '#.#', '.##', '..#', '##.'],
  '-': ['...', '...', '###', '...', '...'],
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
