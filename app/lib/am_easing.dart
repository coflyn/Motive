// AM's curve editor for cubicBezier easing: the graph with its two white handles and the
// preset tiles beside it. Bounce, Steps and the other easing types are left for later changes.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'am_ui.dart';

/// Easing presets in AM's text form; values come from AM's own exports.
const amEasings = {
  'linear': 'Linear',
  'cubicBezier 0.42 0.0 0.58 1.0': 'Ease in-out',
  'cubicBezier 0.42 0.0 1.0 1.0': 'Ease in',
  'cubicBezier 0.0 0.0 0.58 1.0': 'Ease out',
};

/// The two control points of a cubic Bezier easing curve. [p1] leaves (0, 0) and [p2] leads
/// into (1, 1), as in CSS cubic-bezier.
class AmBezier {
  const AmBezier(this.p1, this.p2);

  final Offset p1, p2;

  /// The curve [easing] holds, or null when it is another easing type.
  static AmBezier? tryParse(String easing) {
    if (easing == 'linear') return const AmBezier(Offset(0, 0), Offset(1, 1));
    final m = RegExp(
      r'^cubicBezier\s+(\S+)\s+(\S+)\s+(\S+)\s+(\S+)$',
    ).firstMatch(easing.trim());
    if (m == null) return null;
    final v = [for (var i = 1; i <= 4; i++) double.tryParse(m.group(i)!)];
    if (v.any((x) => x == null || !x.isFinite)) return null;
    return AmBezier(Offset(v[0]!, v[1]!), Offset(v[2]!, v[3]!));
  }

  /// AM's text form, rounded to 4 decimals: `cubicBezier 0.42 0.0 0.58 1.0`.
  String get text {
    String n(double x) {
      final r = (x * 10000).round() / 10000;
      return (r == 0 ? 0.0 : r).toString();
    }

    return 'cubicBezier ${n(p1.dx)} ${n(p1.dy)} ${n(p2.dx)} ${n(p2.dy)}';
  }

  AmBezier withPoint(int i, Offset p) =>
      i == 0 ? AmBezier(p, p2) : AmBezier(p1, p);
}

/// Opens AM's curve editor for [easing]. [onEasing] gets a new value when a handle drag ends
/// and when a preset is picked.
Future<void> showAmEasingEditor(
  BuildContext anchor, {
  required String easing,
  required ValueChanged<String> onEasing,
}) => showDialog<void>(
  context: anchor,
  builder: (_) => AmEasingEditor(easing: easing, onEasing: onEasing),
);

class AmEasingEditor extends StatefulWidget {
  const AmEasingEditor({
    super.key,
    required this.easing,
    required this.onEasing,
  });

  final String easing;
  final ValueChanged<String> onEasing;

  @override
  State<AmEasingEditor> createState() => _AmEasingEditorState();
}

class _AmEasingEditorState extends State<AmEasingEditor> {
  late String _easing;
  late AmBezier _curve;

  /// Another easing type (bounce, step, ...) shows as linear until a handle moves it.
  late String _sent;
  late bool _overshoot;

  int _active = -1, _drag = -1;
  int? _pointer;

  static const _unit = Rect.fromLTRB(0, 0, 1, 1);

  static bool _isOutside(AmBezier c) {
    bool out(Offset p) =>
        p.dx < 0 || p.dx > 1 || p.dy < 0 || p.dy > 1;
    return out(c.p1) || out(c.p2);
  }

  static Offset _clamped(Offset p) => Offset(
    p.dx.clamp(0.0, 1.0).toDouble(),
    p.dy.clamp(0.0, 1.0).toDouble(),
  );

  @override
  void initState() {
    super.initState();
    _easing = widget.easing;
    _sent = widget.easing;
    _curve =
        AmBezier.tryParse(widget.easing) ??
        const AmBezier(Offset(0, 0), Offset(1, 1));
    // Curves saved with control points outside the unit bounds open with overshoot on, so
    // their handles stay on the graph.
    _overshoot = _isOutside(_curve);
  }

  /// The curve-space rectangle the graph shows. With overshoot off it is AM's dotted unit
  /// square; with overshoot on it grows to include the handles with a quarter-unit margin.
  Rect _viewFor(AmBezier c) {
    if (!_overshoot) return _unit;
    final xs = [0.0, 1.0, c.p1.dx, c.p2.dx];
    final ys = [0.0, 1.0, c.p1.dy, c.p2.dy];
    return Rect.fromLTRB(
      xs.reduce(math.min) - 0.25,
      ys.reduce(math.min) - 0.25,
      xs.reduce(math.max) + 0.25,
      ys.reduce(math.max) + 0.25,
    );
  }

  Offset _toCurve(Offset at, Size size, Rect view) => Offset(
    view.left + (at.dx / size.width) * view.width,
    view.top + (1 - at.dy / size.height) * view.height,
  );

  void _down(Offset at, Size size) {
    final view = _viewFor(_curve);
    final u = _toCurve(at, size, view);
    _active = (_curve.p1 - u).distance <= (_curve.p2 - u).distance ? 0 : 1;
    _drag = _active;
    _dragView = view;
  }

  Rect _dragView = _unit;

  void _move(Offset at, Size size) {
    if (_drag < 0) return;
    final u = _toCurve(at, size, _dragView);
    // AM frees only y under overshoot, within -2..3; x stays on the unit interval.
    final x = u.dx.clamp(0.0, 1.0).toDouble();
    final y = _overshoot
        ? u.dy.clamp(-2.0, 3.0).toDouble()
        : u.dy.clamp(0.0, 1.0).toDouble();
    setState(() {
      _curve = _curve.withPoint(_drag, Offset(x, y));
      _easing = _curve.text;
    });
  }

  void _choose(String e) {
    final curve = AmBezier.tryParse(e);
    setState(() {
      _easing = e;
      if (curve != null) _curve = curve;
      _sent = e;
    });
    widget.onEasing(e);
  }

  void _setOvershoot(bool on) {
    final parsed = AmBezier.tryParse(_easing);
    var changed = false;
    setState(() {
      _overshoot = on;
      if (!on && parsed != null) {
        final clamped = AmBezier(_clamped(_curve.p1), _clamped(_curve.p2));
        if (clamped.p1 != _curve.p1 || clamped.p2 != _curve.p2) {
          _curve = clamped;
          _easing = clamped.text;
          changed = _easing != _sent;
        }
      }
    });
    if (changed) {
      _sent = _easing;
      widget.onEasing(_easing);
    }
  }

  void _finish() {
    _drag = -1;
    if (_easing != _sent) {
      _sent = _easing;
      widget.onEasing(_easing);
    }
    setState(() {});
  }

  Widget _preset(String key, String label) {
    final on = key == _easing;
    final curve =
        AmBezier.tryParse(key) ??
        const AmBezier(Offset(0, 0), Offset(1, 1));
    final ink = on ? AmColors.y1 : const Color(0xe6ffffff);
    return Semantics(
      button: true,
      selected: on,
      child: SizedBox(
        height: 40,
        child: Material(
          color: on ? AmColors.s9 : AmColors.s8,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(6),
            side: BorderSide(
              color: on ? AmColors.y1.withValues(alpha: 0.9) : Colors.transparent,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: on ? null : () => _choose(key),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: Row(
                children: [
                  SizedBox.square(
                    dimension: 32,
                    child: CustomPaint(painter: _MiniCurvePainter(curve, ink)),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        label,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 12,
                          color: on ? AmColors.y1 : AmColors.w1,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final presets = [
      for (final e in amEasings.entries) (e.key, e.value),
      if (!amEasings.containsKey(_easing)) (_easing, 'Custom'),
    ];
    return Dialog(
      backgroundColor: AmColors.a9,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SizedBox(
          width: double.infinity,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Easing',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          color: AmColors.w1,
                        ),
                      ),
                    ),
                    PopupMenuButton<bool>(
                      tooltip: 'Curve options',
                      color: AmColors.s9,
                      surfaceTintColor: Colors.transparent,
                      elevation: 6,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      position: PopupMenuPosition.under,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 190),
                      onSelected: _setOvershoot,
                      itemBuilder: (context) => [
                        PopupMenuItem<bool>(
                          value: !_overshoot,
                          height: 40,
                          child: Text(
                            _overshoot
                                ? 'Disable Overshoot'
                                : 'Enable Overshoot',
                            style: const TextStyle(
                              fontSize: 14,
                              color: AmColors.w1,
                            ),
                          ),
                        ),
                      ],
                      child: const SizedBox(
                        width: 36,
                        height: 36,
                        child: Center(
                          child: AmIcon(
                            'ac_ic_overflow_horiz',
                            color: AmColors.w1,
                            width: 22,
                            height: 22,
                          ),
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: TextButton.styleFrom(
                        foregroundColor: AmColors.y1,
                        visualDensity: VisualDensity.compact,
                        textStyle: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      child: const Text('Done'),
                    ),
                  ],
                ),
                LayoutBuilder(
                  builder: (context, box) {
                    const presetWidth = 120.0, gap = 10.0;
                    final side = math.max(
                      80.0,
                      math.min(box.maxWidth - presetWidth - gap, 252.0),
                    );
                    final view = _drag >= 0 ? _dragView : _viewFor(_curve);
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox.square(
                          dimension: side,
                          child: Semantics(
                            label: 'Easing curve',
                            value: _easing,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Listener(
                                key: const ValueKey('am-easing-graph'),
                                behavior: HitTestBehavior.opaque,
                                onPointerDown: (e) {
                                  final size = Size.square(side);
                                  _pointer = e.pointer;
                                  setState(() {
                                    _down(e.localPosition, size);
                                  });
                                },
                                onPointerMove: (e) {
                                  if (e.pointer == _pointer) {
                                    _move(e.localPosition, Size.square(side));
                                  }
                                },
                                onPointerUp: (e) {
                                  if (e.pointer != _pointer) return;
                                  _pointer = null;
                                  _finish();
                                },
                                onPointerCancel: (e) {
                                  if (e.pointer != _pointer) return;
                                  _pointer = null;
                                  _finish();
                                },
                                child: CustomPaint(
                                  painter: _CurvePainter(
                                    _curve,
                                    _active,
                                    _drag >= 0,
                                    view,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: gap),
                        SizedBox(
                          width: presetWidth,
                          height: side,
                          child: SingleChildScrollView(
                            child: Column(
                              children: [
                                for (final (i, p) in presets.indexed) ...[
                                  if (i > 0) const SizedBox(height: 2),
                                  _preset(p.$1, p.$2),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 8),
                const Center(
                  child: Text(
                    'Cubic Bezier Easing',
                    style: TextStyle(
                      fontSize: 11,
                      color: AmColors.slateExtraLight,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CurvePainter extends CustomPainter {
  _CurvePainter(this.c, this.active, this.dragging, this.view);

  final AmBezier c;
  final int active;
  final bool dragging;
  final Rect view;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = AmColors.s9);

    // AM's fine grid fills the whole view, with slightly brighter quarter lines.
    final grid = Paint()
      ..color = const Color(0x10ffffff)
      ..strokeWidth = 1;
    for (var i = 1; i < 12; i++) {
      final d = i / 12;
      canvas.drawLine(
        Offset(size.width * d, 0),
        Offset(size.width * d, size.height),
        grid,
      );
      canvas.drawLine(
        Offset(0, size.height * d),
        Offset(size.width, size.height * d),
        grid,
      );
    }
    final major = Paint()
      ..color = const Color(0x1cffffff)
      ..strokeWidth = 1;
    for (final d in const [0.25, 0.5, 0.75]) {
      canvas.drawLine(
        Offset(size.width * d, 0),
        Offset(size.width * d, size.height),
        major,
      );
      canvas.drawLine(
        Offset(0, size.height * d),
        Offset(size.width, size.height * d),
        major,
      );
    }

    Offset at(Offset p) => Offset(
      (p.dx - view.left) / view.width * size.width,
      (1 - (p.dy - view.top) / view.height) * size.height,
    );

    // Dotted unit bounds: the handles stay inside them while overshoot is off.
    final unitRect = Rect.fromPoints(
      at(const Offset(0, 1)),
      at(const Offset(1, 0)),
    );
    final dots = Paint()..color = const Color(0x66ffffff);
    void dotted(Offset a, Offset b) {
      final d = b - a;
      final len = d.distance;
      if (len <= 0) return;
      final u = d / len;
      for (var s = 0.0; s <= len; s += 5) {
        canvas.drawCircle(a + u * s, 1.1, dots);
      }
    }

    dotted(unitRect.topLeft, unitRect.topRight);
    dotted(unitRect.topRight, unitRect.bottomRight);
    dotted(unitRect.bottomRight, unitRect.bottomLeft);
    dotted(unitRect.bottomLeft, unitRect.topLeft);

    final start = at(Offset.zero), end = at(const Offset(1, 1));
    final p1 = at(c.p1), p2 = at(c.p2);

    // AM shows a dashed guide from the active handle down to the unit baseline.
    if (active >= 0) {
      final handle = active == 0 ? p1 : p2;
      final guide = Paint()
        ..color = const Color(0x66ffffff)
        ..strokeWidth = 1.2;
      final y0 = handle.dy <= unitRect.bottom ? handle.dy : unitRect.bottom;
      final y1 = handle.dy <= unitRect.bottom ? unitRect.bottom : handle.dy;
      for (var y = y0; y < y1; y += 5) {
        canvas.drawLine(
          Offset(handle.dx, y),
          Offset(handle.dx, math.min(y + 2.5, y1)),
          guide,
        );
      }
    }

    final arm = Paint()
      ..color = const Color(0xccffffff)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(start, p1, arm);
    canvas.drawLine(end, p2, arm);

    final curve = Path()
      ..moveTo(start.dx, start.dy)
      ..cubicTo(p1.dx, p1.dy, p2.dx, p2.dy, end.dx, end.dy);
    canvas.drawPath(
      curve,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round
        ..color = AmColors.y1.withValues(alpha: 0.22),
    );
    canvas.drawPath(
      curve,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8
        ..strokeCap = StrokeCap.round
        ..color = AmColors.y1,
    );

    for (final e in [start, end]) {
      canvas.drawCircle(e, 3.2, Paint()..color = AmColors.a11);
      canvas.drawCircle(e, 2.1, Paint()..color = AmColors.y1);
    }

    for (final (i, p) in [p1, p2].indexed) {
      final r = i == active ? (dragging ? 8.5 : 7.5) : 7.0;
      canvas.drawCircle(
        p,
        r + 2.2,
        Paint()..color = const Color(0x66000000),
      );
      canvas.drawCircle(p, r, Paint()..color = AmColors.w1);
      if (i == active) {
        canvas.drawCircle(
          p,
          r + 2.2,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = AmColors.y1,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_CurvePainter old) =>
      old.c.p1 != c.p1 ||
      old.c.p2 != c.p2 ||
      old.active != active ||
      old.dragging != dragging ||
      old.view != view;
}

class _MiniCurvePainter extends CustomPainter {
  _MiniCurvePainter(this.c, this.color);

  final AmBezier c;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final box = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(5),
    );
    canvas.drawRRect(box, Paint()..color = AmColors.a11);

    final unit = Rect.fromLTWH(4, 4, size.width - 8, size.height - 8);
    Offset at(Offset p) => Offset(
      unit.left + p.dx.clamp(0.0, 1.0) * unit.width,
      unit.top + (1 - p.dy.clamp(0.0, 1.0)) * unit.height,
    );

    final dots = Paint()..color = const Color(0x55ffffff);
    void dotted(Offset a, Offset b) {
      final d = b - a;
      final len = d.distance;
      if (len <= 0) return;
      final u = d / len;
      for (var s = 0.0; s <= len; s += 3.2) {
        canvas.drawCircle(a + u * s, 0.7, dots);
      }
    }

    dotted(unit.topLeft, unit.topRight);
    dotted(unit.topRight, unit.bottomRight);
    dotted(unit.bottomRight, unit.bottomLeft);
    dotted(unit.bottomLeft, unit.topLeft);

    final start = at(Offset.zero), end = at(const Offset(1, 1));
    final p1 = at(c.p1), p2 = at(c.p2);
    final arm = Paint()
      ..color = color.withValues(alpha: 0.55)
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(start, p1, arm);
    canvas.drawLine(end, p2, arm);

    final curve = Path()
      ..moveTo(start.dx, start.dy)
      ..cubicTo(p1.dx, p1.dy, p2.dx, p2.dy, end.dx, end.dy);
    canvas.drawPath(
      curve,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
    for (final p in [p1, p2]) {
      canvas.drawCircle(p, 2.4, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_MiniCurvePainter old) =>
      old.c.p1 != c.p1 || old.c.p2 != c.p2 || old.color != color;
}
