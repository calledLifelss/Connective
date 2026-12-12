import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// The interactive VPN robot dial, ported 1:1 from the inline SVG + JS
/// controller in the dashboard markup (spring physics, eye tracking,
/// lids, blink, breathing, arm IK, scan line and the three colour
/// states disconnected / connecting / connected).
enum VpnRobotVisualState { disconnected, connecting, connected }

class _RobotStateDef {
  const _RobotStateDef({
    required this.col,
    required this.lti,
    required this.lto,
    required this.lbl,
    required this.mouth,
    required this.mw,
    required this.breath,
    required this.bf,
    required this.sway,
    required this.curious,
    required this.bounce,
    required this.armUp,
    required this.armOut,
    required this.armSw,
    required this.droop,
    required this.pup,
    required this.scan,
    required this.gl,
    required this.rAdd,
    required this.eng,
  });

  final List<String> col;
  final double lti, lto, lbl, mouth, mw;
  final double breath, bf, sway, curious, bounce;
  final double armUp, armOut, armSw, droop, pup, scan, gl, rAdd, eng;
}

const Map<VpnRobotVisualState, _RobotStateDef> _states = {
  VpnRobotVisualState.disconnected: _RobotStateDef(
    col: ['#4d0c10', '#e0343f', '#5e0d14', '#ff4552'],
    lti: .17,
    lto: .46,
    lbl: .05,
    mouth: -1,
    mw: 7,
    breath: .5,
    bf: .28,
    sway: .3,
    curious: .4,
    bounce: 0,
    armUp: -5,
    armOut: 0,
    armSw: .6,
    droop: 4,
    pup: 4.3,
    scan: 0,
    gl: .16,
    rAdd: 0,
    eng: .1,
  ),
  VpnRobotVisualState.connecting: _RobotStateDef(
    col: ['#4f2a04', '#ffb02a', '#7a4205', '#ffb52e'],
    lti: .07,
    lto: .09,
    lbl: .16,
    mouth: 0,
    mw: 5,
    breath: .9,
    bf: .5,
    sway: .8,
    curious: 3.6,
    bounce: 0,
    armUp: 3,
    armOut: 2,
    armSw: 2.4,
    droop: 0,
    pup: 5.2,
    scan: 1,
    gl: .26,
    rAdd: .16,
    eng: .55,
  ),
  VpnRobotVisualState.connected: _RobotStateDef(
    col: ['#06431f', '#3df28f', '#0b7a3c', '#44ff9c'],
    lti: .05,
    lto: .10,
    lbl: .26,
    mouth: 1,
    mw: 11,
    breath: 1,
    bf: .55,
    sway: 1.2,
    curious: 1.2,
    bounce: 1,
    armUp: 9,
    armOut: 4,
    armSw: 5,
    droop: -2,
    pup: 5.6,
    scan: 0,
    gl: .30,
    rAdd: 0,
    eng: 1,
  ),
};

List<double> _hexRgb(String h) => [
  1,
  3,
  5,
].map((i) => int.parse(h.substring(i, i + 2), radix: 16).toDouble()).toList();

double _clamp(double v, double a, double b) => v < a ? a : (v > b ? b : v);
double _lerp(double a, double b, double t) => a + (b - a) * t;
double _smooth(double t) {
  t = _clamp(t, 0, 1);
  return t * t * (3 - 2 * t);
}

/// `kf(p, k)` — keyframe interpolation with smoothstep between keys.
/// In the markup `p` stays 0, so these evaluate to their first key.
double _kf(double p, List<List<double>> k) {
  if (p <= k[0][0]) return k[0][1];
  for (var i = 1; i < k.length; i++) {
    if (p <= k[i][0]) {
      final a = k[i - 1], b = k[i];
      return _lerp(a[1], b[1], _smooth((p - a[0]) / (b[0] - a[0])));
    }
  }
  return k[k.length - 1][1];
}

class _Spring {
  _Spring([this.x = 0]);
  double x;
  double v = 0;
  void step(double target, double k, double c, double dt) {
    v += (k * (target - x) - c * v) * dt;
    x += v * dt;
  }
}

class _EyeFrame {
  _EyeFrame(this.x, this.side, this.k);
  final double x;
  final int side;
  final double k;
  final _Spring sx = _Spring();
  final _Spring sy = _Spring();
  double nx = 0;
  double ny = 0;
  // lid params for this tick
  double ti = 0, to = 0, lift = 0, pr = 5.4;
}

class _ArmFrame {
  _ArmFrame(this.side);
  final int side;
  double elbowX = 0, elbowY = 0, handX = 0, handY = 0, handAngleDeg = 0;
}

class _RobotFrame {
  double t = 0;
  double lti = 0, lto = 0, lbl = 0, mouth = 0, mw = 0;
  double breath = 0, bf = 0, sway = 0, curious = 0, bounce = 0;
  double armUp = 0,
      armOut = 0,
      armSw = 0,
      droop = 0,
      pup = 0,
      scan = 0,
      gl = 0,
      rAdd = 0,
      eng = 0;
  List<Color> col = const [];
  double bx = 0,
      by = 0,
      rot = 0,
      sq = 1,
      sc = 1,
      hr = 0,
      hd = 0,
      fx = 0,
      fy = 0,
      ant = 0;
  double mouthMo = 0, scanX = 0;
  List<_EyeFrame> eyes = [];
  List<_ArmFrame> arms = [];
}

/// The robot inside the dial. Size is the markup's `w-32 h-32` (128px);
/// the SVG viewBox is `65 82 270 250`.
class VpnRobot extends StatefulWidget {
  const VpnRobot({
    super.key,
    required this.state,
    required this.pointer,
    required this.onPress,
  });

  final VpnRobotVisualState state;

  /// Global pointer position (null = no pointer yet), tracked by the
  /// dashboard the way the markup listens to window pointermove.
  final ValueNotifier<Offset?> pointer;
  final VoidCallback onPress;

  @override
  State<VpnRobot> createState() => _VpnRobotState();
}

class _VpnRobotState extends State<VpnRobot>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final GlobalKey _robotKey = GlobalKey();
  final math.Random _rand = math.Random();

  // springs (sSc, sBx, sBy, sRot, sSq, sHr, sHd, sPitch, sFx, sFy, sAnt)
  final _Spring _sSc = _Spring(1);
  final _Spring _sBx = _Spring();
  final _Spring _sBy = _Spring();
  final _Spring _sRot = _Spring();
  final _Spring _sSq = _Spring(1);
  final _Spring _sHr = _Spring();
  final _Spring _sHd = _Spring();
  final _Spring _sPitch = _Spring();
  final _Spring _sFx = _Spring();
  final _Spring _sFy = _Spring();
  final _Spring _sAnt = _Spring();

  final List<_EyeFrame> _eyes = [
    _EyeFrame(-25, -1, 190),
    _EyeFrame(25, 1, 235),
  ];
  final List<_ArmFrame> _arms = [_ArmFrame(-1), _ArmFrame(1)];

  // current interpolated params (P in the JS)
  final _RobotFrame _p = _RobotFrame();
  List<List<double>> _colCur = [];
  VpnRobotVisualState _visualState = VpnRobotVisualState.connected;

  double _t = 0;
  Duration _last = Duration.zero;
  bool _reduce = false;

  // blink
  bool _blinkOn = false;
  double _blinkT0 = 0;
  double _blinkDur = .2;
  double _blinkNext = 1.6;

  Offset? _pointerGlobal;

  // keyframe tables (p == 0 in the markup; kept verbatim)
  static const _scK = [
    [0.0, 1.0],
    [.6, 1.0],
    [.92, 1.22],
    [1.0, 1.22],
  ];
  static const _byK = [
    [0.0, 0.0],
    [.16, 6.0],
    [.34, 10.0],
    [.52, 12.0],
    [.6, 10.0],
    [.8, -8.0],
    [.92, -16.0],
    [1.0, -16.0],
  ];
  static const _rotK = [
    [0.0, 0.0],
    [.16, -2.0],
    [.34, 2.0],
    [.52, -1.0],
    [.75, 3.0],
    [.92, 0.0],
    [1.0, 0.0],
  ];
  static const _sqK = [
    [0.0, 1.0],
    [.16, .93],
    [.34, .9],
    [.52, .92],
    [.6, .97],
    [.8, 1.1],
    [.92, 1.04],
    [1.0, 1.03],
  ];

  @override
  void initState() {
    super.initState();
    // Start from the widget's actual state: hardcoding "connected"
    // here made a fresh (disconnected) dashboard render the
    // connected robot until the first rebuild happened to sync it.
    _visualState = widget.state;
    _snap(widget.state);
    _pointerGlobal = widget.pointer.value;
    widget.pointer.addListener(_onPointer);
    _ticker = createTicker(_tick)..start();
  }

  void _onPointer() {
    _pointerGlobal = widget.pointer.value;
  }

  void _snap(VpnRobotVisualState s) {
    final d = _states[s]!;
    _p
      ..lti = d.lti
      ..lto = d.lto
      ..lbl = d.lbl
      ..mouth = d.mouth
      ..mw = d.mw
      ..breath = d.breath
      ..bf = d.bf
      ..sway = d.sway
      ..curious = d.curious
      ..bounce = d.bounce
      ..armUp = d.armUp
      ..armOut = d.armOut
      ..armSw = d.armSw
      ..droop = d.droop
      ..pup = d.pup
      ..scan = d.scan
      ..gl = d.gl
      ..rAdd = d.rAdd
      ..eng = d.eng;
    _colCur = d.col.map(_hexRgb).toList();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.of(context).disableAnimations;
    // Reduced motion idles the ticker (bug50): springs freeze via
    // act=0, but the per-frame tick + setState still ran forever.
    // State changes under reduce snap + one-shot tick instead
    // (see didUpdateWidget).
    if (_reduce) {
      _ticker.stop();
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
  }

  @override
  void didUpdateWidget(VpnRobot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.pointer, widget.pointer)) {
      oldWidget.pointer.removeListener(_onPointer);
      _pointerGlobal = widget.pointer.value;
      widget.pointer.addListener(_onPointer);
    }
    if (widget.state != _visualState) {
      final s = widget.state;
      if (!_reduce) {
        if (s == VpnRobotVisualState.connected) {
          _sBy.v -= 120;
        } else if (s == VpnRobotVisualState.disconnected) {
          _sSq.v = -1.6;
        } else {
          _sHr.v += 25;
        }
      } else {
        // Ticker stopped: snap params and assemble one static
        // frame post-frame (bug50), matching the old reduced-motion
        // look without a running ticker.
        _snap(s);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _tick(_last + const Duration(milliseconds: 16));
        });
      }
      _visualState = s;
    }
  }

  @override
  void dispose() {
    widget.pointer.removeListener(_onPointer);
    _ticker.dispose();
    super.dispose();
  }

  void _press() {
    if (!_reduce) _sBy.v -= 140;
    widget.onPress();
  }

  /// Pointer (global) converted into SVG user units + `ptr.on`.
  ({bool on, double x, double y}) _pointerSvg() {
    final g = _pointerGlobal;
    final box = _robotKey.currentContext?.findRenderObject() as RenderBox?;
    if (g == null || box == null || !box.hasSize) {
      return (on: false, x: 0, y: 0);
    }
    final local = box.globalToLocal(g);
    final w = box.size.width;
    final h = box.size.height;
    final scale = math.min(w / 270, h / 250);
    final offX = (w - 270 * scale) / 2;
    final offY = (h - 250 * scale) / 2;
    return (
      on: true,
      x: 65 + (local.dx - offX) / scale,
      y: 82 + (local.dy - offY) / scale,
    );
  }

  Offset _eyeSvgPos(_EyeFrame e) {
    // face point -> head rotate/translate -> sq scale -> robot scale/rotate/translate
    var px = e.x + _sFx.x;
    var py = -134 + _sFy.x;
    final sy = _sSq.x;
    final sx = 1 + (1 - sy) * .5;
    // head: rotate(_sHr.x, 0, -110) then translate(0, _sHd.x) is applied
    // as translate(0,hd) rotate(...) so point: rot about (0,-110), + (0,hd)
    final hr = _sHr.x * math.pi / 180;
    final dx = px, dy = py + 110;
    px = dx * math.cos(hr) - dy * math.sin(hr);
    py = dx * math.sin(hr) + dy * math.cos(hr) - 110 + _sHd.x;
    // sq scale
    px *= sx;
    py *= sy;
    // robot: scale(zs), rotate(_sRot.x, 0, -30), translate(200+bx, 300+by)
    px *= _sSc.x;
    py *= _sSc.x;
    final rot = _sRot.x * math.pi / 180;
    final rx = px, ry2 = py + 30;
    px = rx * math.cos(rot) - ry2 * math.sin(rot);
    py = rx * math.sin(rot) + ry2 * math.cos(rot) - 30;
    return Offset(px + 200 + _sBx.x, py + 300 + _sBy.x);
  }

  void _tick(Duration elapsed) {
    var dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    if (dt <= 0) return;
    dt = math.min(dt, .033);
    _t += dt;
    final t = _t;
    final act = _reduce ? 0.0 : 1.0;
    final p = _p;
    const prog = 0.0; // `p` never advances in the markup

    final ptr = _pointerSvg();
    final mx = ptr.on ? ptr.x : 0.0;
    final my = ptr.on ? ptr.y : 0.0;

    // eye targets from pointer (previous-frame transforms, like getScreenCTM)
    final eyeTargets = <(double, double)>[];
    for (final e in _eyes) {
      var tx = 0.0;
      var ty = .1;
      if (ptr.on) {
        final pos = _eyeSvgPos(e);
        final cum = (_sRot.x + _sHr.x) * math.pi / 180;
        final vx = mx - pos.dx;
        final vy = my - pos.dy;
        final lx = vx * math.cos(-cum) - vy * math.sin(-cum);
        final ly = vx * math.sin(-cum) + vy * math.cos(-cum);
        final d = math.sqrt(lx * lx + ly * ly);
        if (d > 1e-6) {
          final mag = 1 - math.exp(-d / 40);
          tx = lx / d * mag;
          ty = ly / d * mag;
        }
      }
      eyeTargets.add((tx, ty));
    }

    // params + colours exponential smoothing
    final target = _states[_visualState]!;
    final ex = 1 - math.exp(-4 * dt);
    double toward(double cur, double tgt) => cur + (tgt - cur) * ex;
    p
      ..lti = toward(p.lti, target.lti)
      ..lto = toward(p.lto, target.lto)
      ..lbl = toward(p.lbl, target.lbl)
      ..mouth = toward(p.mouth, target.mouth)
      ..mw = toward(p.mw, target.mw)
      ..breath = toward(p.breath, target.breath)
      ..bf = toward(p.bf, target.bf)
      ..sway = toward(p.sway, target.sway)
      ..curious = toward(p.curious, target.curious)
      ..bounce = toward(p.bounce, target.bounce)
      ..armUp = toward(p.armUp, target.armUp)
      ..armOut = toward(p.armOut, target.armOut)
      ..armSw = toward(p.armSw, target.armSw)
      ..droop = toward(p.droop, target.droop)
      ..pup = toward(p.pup, target.pup)
      ..scan = toward(p.scan, target.scan)
      ..gl = toward(p.gl, target.gl)
      ..rAdd = toward(p.rAdd, target.rAdd)
      ..eng = toward(p.eng, target.eng);
    for (var i = 0; i < 4; i++) {
      final tc = _hexRgb(target.col[i]);
      for (var j = 0; j < 3; j++) {
        _colCur[i][j] += (tc[j] - _colCur[i][j]) * ex;
      }
    }

    final breathV = math.sin(t * 6.283 * p.bf);
    final bounceV = p.bounce * (t * 3.3).sin().abs() * 2.6 * act;
    final hx = 200 + _sBx.x;
    final hy = 300 + _sBy.x - 62;
    final ux = ptr.on ? _clamp((mx - hx) / 260, -1, 1) : 0.0;
    final uy = ptr.on ? _clamp((my - hy) / 260, -1, 1) : 0.0;

    _sBy.step(
      _kf(prog, _byK) - breathV * .8 * p.breath * act - bounceV,
      70,
      10,
      dt,
    );
    _sRot.step(_kf(prog, _rotK), 80, 12, dt);
    _sBx.step((math.sin(t * .9) * p.sway + ux * 2) * act, 60, 12, dt);
    _sSq.step(_kf(prog, _sqK) - breathV * .012 * p.breath * act, 90, 11, dt);
    _sSc.step(_kf(prog, _scK), 70, 10, dt);
    _sPitch.step(0, 90, 14, dt);
    final tilt = math.sin(t * (.5 + p.eng * .9)) * p.curious * act;
    _sHr.step(ux * 4.5 + tilt, 70, 12, dt);
    _sHd.step(p.droop + 56, 80, 13, dt);
    _sFx.step(ux * 5.5, 120, 20, dt);
    _sFy.step(uy * 3.5, 120, 20, dt);
    _sAnt.step(-_sHr.x * .8 + math.sin(t * 5) * 3 * p.eng * act, 120, 4.2, dt);

    // blink
    if (!_blinkOn && t > _blinkNext) {
      _blinkOn = true;
      _blinkT0 = t;
      _blinkDur = .2 + (1 - p.eng) * .16;
    }
    var bv = 0.0;
    if (_blinkOn) {
      final u = (t - _blinkT0) / _blinkDur;
      if (u >= 1) {
        _blinkOn = false;
        _blinkNext =
            t +
            (_rand.nextDouble() < .18 ? .22 : 2.2 + _rand.nextDouble() * 3.6);
      } else {
        bv = u < .4 ? _smooth(u / .4) : _smooth(1 - (u - .4) / .6);
      }
    }

    // eyes
    for (var i = 0; i < _eyes.length; i++) {
      final e = _eyes[i];
      final (tx, ty) = eyeTargets[i];
      e.sx.step(tx, e.k, 2 * math.sqrt(e.k), dt);
      e.sy.step(ty, e.k, 2 * math.sqrt(e.k), dt);
      var nx = e.sx.x;
      var ny = e.sy.x;
      final r = math.sqrt(nx * nx + ny * ny);
      if (r > 1) {
        nx /= r;
        ny /= r;
      }
      e.nx = nx;
      e.ny = ny;
      e.pr = p.pup + math.sin(t * 6) * .5 * p.scan;
      final asym = i == 1 ? p.rAdd : -p.rAdd * .35;
      final dn = ny * .1;
      e.ti = _clamp(math.max(p.lti + asym + dn, bv), 0, 1);
      e.to = _clamp(math.max(p.lto + asym + dn, bv), 0, 1);
      e.lift = _clamp(p.lbl + (i == 1 ? p.rAdd * .3 : 0) + bv * .1, 0, 1);
    }

    // arms IK
    const l1 = 36.0, l2 = 36.0, shx = 50.0, shy = -28.0;
    for (final a in _arms) {
      final s = a.side;
      final sx0 = s * shx;
      final tx = s * (54 + p.armOut);
      final ty =
          -14 -
          p.armUp +
          math.sin(t * (1.6 + p.eng * 3) + (s > 0 ? 1.3 : 0)) * p.armSw * act;
      var dx = tx - sx0;
      var dy = ty - shy;
      final d = math.sqrt(dx * dx + dy * dy) == 0
          ? 1e-3
          : math.sqrt(dx * dx + dy * dy);
      var a1 = l1;
      var a2 = l2;
      if (d > l1 + l2 - .5) {
        final k = d / (l1 + l2 - .5);
        a1 *= k;
        a2 *= k;
      }
      dx = tx - sx0;
      dy = ty - shy;
      final ang = math.acos(
        _clamp((a1 * a1 + d * d - a2 * a2) / (2 * a1 * d), -1, 1),
      );
      final base = math.atan2(dy, dx);
      var bx = 0.0, byy = 0.0, bs = -1e9;
      for (final g in [-1.0, 1.0]) {
        final q = base + g * ang;
        final ex2 = sx0 + math.cos(q) * a1;
        final sc = s * (ex2 - (sx0 + tx) / 2);
        if (sc > bs) {
          bs = sc;
          bx = ex2;
          byy = shy + math.sin(q) * a1;
        }
      }
      a.elbowX = bx;
      a.elbowY = byy;
      a.handX = tx;
      a.handY = ty;
      a.handAngleDeg = math.atan2(-(tx - bx), ty - byy) * 180 / math.pi;
    }

    // assemble painter frame
    p.t = t;
    p.col = _colCur
        .map(
          (c) => Color.fromARGB(
            255,
            c[0].round().clamp(0, 255),
            c[1].round().clamp(0, 255),
            c[2].round().clamp(0, 255),
          ),
        )
        .toList();
    p.bx = _sBx.x;
    p.by = _sBy.x;
    p.rot = _sRot.x;
    p.sq = _sSq.x;
    p.sc = _sSc.x;
    p.hr = _sHr.x;
    p.hd = _sHd.x;
    p.fx = _sFx.x;
    p.fy = _sFy.x;
    p.ant = _sAnt.x;
    p.mouthMo = p.mouth != 0 ? p.mouth : math.sin(t * 5) * .5 * p.scan;
    p.scanX = -9 + (.5 - .5 * math.cos(t * 2.4)) * 84 - 42;
    p.eyes = _eyes;
    p.arms = _arms;

    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'VPN: ${_visualState.name}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _press,
        child: SizedBox(
          key: _robotKey,
          width: 128,
          height: 128,
          child: CustomPaint(painter: _RobotPainter(_p)),
        ),
      ),
    );
  }
}

extension on double {
  double sin() => math.sin(this);
}

Paint _strokePaint(
  Color color,
  double width, {
  double alpha = 1,
  StrokeCap cap = StrokeCap.round,
}) {
  return Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = cap
    ..strokeJoin = StrokeJoin.round
    ..color = color.withValues(alpha: alpha);
}

Paint _fillPaint(Color color, {double alpha = 1}) {
  return Paint()
    ..style = PaintingStyle.fill
    ..color = color.withValues(alpha: alpha);
}

Paint _fillShader(Shader shader, {double alpha = 1}) {
  return Paint()
    ..style = PaintingStyle.fill
    ..shader = shader
    ..color = Colors.white.withValues(alpha: alpha);
}

Shader _linear(
  Rect rect,
  List<Color> colors, {
  List<double>? stops,
  AlignmentGeometry begin = Alignment.topLeft,
  AlignmentGeometry end = Alignment.bottomRight,
}) {
  return LinearGradient(
    colors: colors,
    stops: stops,
    begin: begin,
    end: end,
  ).createShader(rect);
}

Shader _radial(
  Rect rect,
  List<Color> colors, {
  List<double>? stops,
  Alignment center = Alignment.center,
  double radius = 0.5,
}) {
  return RadialGradient(
    colors: colors,
    stops: stops,
    center: center,
    radius: radius,
  ).createShader(rect);
}

Rect _ovalRect(double cx, double cy, double rx, double ry) =>
    Rect.fromCenter(center: Offset(cx, cy), width: rx * 2, height: ry * 2);

Path _lidTop(_EyeFrame e) {
  const rx = 17.5, ry = 19.5;
  final s = e.side;
  final xi = -s * (rx + 3);
  final xo = s * (rx + 3);
  final h = 2 * ry + 3;
  final yi = -ry + e.ti * h;
  final yo = -ry + e.to * h;
  final cy = (yi + yo) / 2 + 2 * ((e.ti + e.to) / 2 * 5 - 3);
  return Path()
    ..moveTo(xi, -ry - 6)
    ..lineTo(xo, -ry - 6)
    ..lineTo(xo, yo)
    ..quadraticBezierTo(0, cy, xi, yi)
    ..close();
}

Path _lidEdge(_EyeFrame e) {
  const rx = 17.5, ry = 19.5;
  final s = e.side;
  final xi = -s * (rx + 3);
  final xo = s * (rx + 3);
  final h = 2 * ry + 3;
  final yi = -ry + e.ti * h;
  final yo = -ry + e.to * h;
  final cy = (yi + yo) / 2 + 2 * ((e.ti + e.to) / 2 * 5 - 3);
  return Path()
    ..moveTo(xo, yo)
    ..quadraticBezierTo(0, cy, xi, yi);
}

Path _lidBottom(_EyeFrame e) {
  const rx = 17.5, ry = 19.5;
  final s = e.side;
  final xi = -s * (rx + 3);
  final xo = s * (rx + 3);
  final yb = ry - e.lift * ry * .95;
  return Path()
    ..moveTo(xi, ry + 6)
    ..lineTo(xo, ry + 6)
    ..lineTo(xo, yb + e.lift * 3.5)
    ..quadraticBezierTo(0, yb - e.lift * 9, xi, yb + e.lift * 3.5)
    ..close();
}

class _RobotPainter extends CustomPainter {
  _RobotPainter(this.f);

  final _RobotFrame f;

  static const _bodyStops = <Color>[
    Color(0xFF43464C),
    Color(0xFF232529),
    Color(0xFF121315),
  ];
  static const _headStops = <Color>[
    Color(0xFF3D4046),
    Color(0xFF232529),
    Color(0xFF131416),
  ];

  Shader _gBody(Rect bbox) =>
      _linear(bbox, _bodyStops, stops: const [0, .5, 1]);
  Shader _gHead(Rect bbox) => _linear(
    bbox,
    _headStops,
    stops: const [0, .5, 1],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  void _drawArm(Canvas canvas, _ArmFrame a) {
    final s = a.side;
    final path = Path()
      ..moveTo(s * 50, -28)
      ..lineTo(a.elbowX, a.elbowY)
      ..lineTo(a.handX, a.handY);
    canvas.drawPath(path, _strokePaint(const Color(0xFF08080A), 11.5));
    canvas.drawPath(path, _strokePaint(const Color(0xFF2A2C31), 8));
    canvas.save();
    canvas.translate(-1.5, -1.5);
    canvas.drawPath(path, _strokePaint(const Color(0xFF5A5E66), 2, alpha: .5));
    canvas.restore();
    canvas.drawCircle(
      Offset(a.elbowX, a.elbowY),
      5,
      _fillPaint(const Color(0xFF16171A)),
    );
    canvas.drawCircle(
      Offset(a.elbowX, a.elbowY),
      5,
      _strokePaint(const Color(0xFF4A4D54), 1, cap: StrokeCap.butt),
    );
  }

  void _drawHand(Canvas canvas, _ArmFrame a) {
    canvas.save();
    canvas.translate(a.handX, a.handY);
    canvas.rotate(a.handAngleDeg * math.pi / 180);
    final fingers = Path();
    const spread = 34 * math.pi / 180;
    const len = 9.5;
    for (var i = -1; i <= 1; i++) {
      final th = i * spread;
      final x0 = i * 3.8;
      fingers
        ..moveTo(x0, 4.5)
        ..lineTo(x0 + math.sin(th) * len, 4.5 + math.cos(th) * len);
    }
    final palmRect = Rect.fromCircle(center: Offset.zero, radius: 7.3);
    canvas.drawCircle(Offset.zero, 7.3, _fillShader(_gBody(palmRect)));
    canvas.drawCircle(
      Offset.zero,
      7.3,
      _strokePaint(const Color(0xFF08080A), 1, cap: StrokeCap.butt),
    );
    canvas.drawPath(fingers, _strokePaint(const Color(0xFF08080A), 5.6));
    canvas.drawPath(fingers, _strokePaint(const Color(0xFF3A3D43), 3.6));
    canvas.drawCircle(Offset.zero, 7.3, _fillShader(_gBody(palmRect)));
    canvas.drawCircle(
      Offset.zero,
      7.3,
      _strokePaint(const Color(0xFF08080A), 1, cap: StrokeCap.butt),
    );
    final arc = Path()
      ..moveTo(-3.5, -3.5)
      ..quadraticBezierTo(0, -5.5, 3.5, -3.5);
    canvas.drawPath(arc, _strokePaint(const Color(0xFF9A9EA6), 1, alpha: .4));
    canvas.restore();
  }

  void _drawEye(Canvas canvas, _EyeFrame e, int index) {
    final c1 = f.col[0];
    final c2 = f.col[1];
    final c3 = f.col[2];
    final glow = f.col[3];
    const rx = 17.5, ry = 19.5;
    final oval = _ovalRect(0, 0, rx, ry);
    final ovalPath = Path()..addOval(oval);
    final ox = e.nx * VpnRobotStateHolder.mx;
    final oy = e.ny * VpnRobotStateHolder.my;

    canvas.save();
    canvas.translate(e.x, -134);

    // glow
    final glowRect = Rect.fromCircle(center: Offset.zero, radius: 30);
    canvas.drawCircle(
      Offset.zero,
      30,
      _fillShader(
        _radial(glowRect, [
          glow.withValues(alpha: .5 * (f.gl * 2.2)),
          glow.withValues(alpha: 0),
        ]),
      ),
    );

    // sclera
    canvas.drawOval(
      oval,
      _fillShader(
        _radial(
          oval,
          const [Color(0xFFFDFDF8), Color(0xFFE4E5DE), Color(0xFFA9ABA6)],
          stops: const [0, .65, 1],
          center: const Alignment(-0.1, -0.2),
          radius: .85,
        ),
      ),
    );

    canvas.save();
    canvas.clipPath(ovalPath);

    // iris group
    canvas.save();
    canvas.translate(ox, oy);
    final irisRect = Rect.fromCircle(center: Offset.zero, radius: 11);
    canvas.drawCircle(
      Offset.zero,
      11,
      _fillShader(
        _radial(
          irisRect,
          [c1, c1, c2, c3, const Color(0xFF050505)],
          stops: const [0, .35, .62, .88, 1],
          radius: .5,
        ),
      ),
    );
    final spokes = Path();
    for (var i = 0; i < 18; i++) {
      final a = i * math.pi / 9;
      spokes
        ..moveTo(math.cos(a) * 4.8, math.sin(a) * 4.8)
        ..lineTo(math.cos(a) * 10.3, math.sin(a) * 10.3);
    }
    canvas.drawPath(
      spokes,
      _strokePaint(c2, .7, alpha: .4, cap: StrokeCap.butt),
    );
    canvas.drawCircle(
      Offset.zero,
      6.8,
      _strokePaint(glow, .8, alpha: .28, cap: StrokeCap.butt),
    );
    // scanning dashed circle r=9, dasharray 3 5, rotate T*140
    canvas.save();
    canvas.rotate(f.t * 140 * math.pi / 180);
    final scanPaint = _strokePaint(
      glow,
      1,
      alpha: f.scan * .85,
      cap: StrokeCap.butt,
    );
    final circ = 2 * math.pi * 9;
    final dashRect = Rect.fromCircle(center: Offset.zero, radius: 9);
    for (var s = 0.0; s < circ; s += 8) {
      final len = math.min(3.0, circ - s);
      canvas.drawArc(dashRect, s / 9, len / 9, false, scanPaint);
    }
    canvas.restore();
    canvas.drawCircle(
      Offset.zero,
      10.6,
      _strokePaint(
        const Color(0xFF000000),
        1.5,
        alpha: .6,
        cap: StrokeCap.butt,
      ),
    );

    // pupil
    canvas.save();
    canvas.translate(e.nx * 2.6, e.ny * 2.6);
    canvas.drawCircle(Offset.zero, e.pr, _fillPaint(const Color(0xFF040405)));
    canvas.restore();
    canvas.restore(); // iris

    // shade + lid shade ellipses
    canvas.drawOval(
      oval,
      _fillShader(
        _radial(
          oval,
          [Colors.transparent, const Color(0xFF1A1410).withValues(alpha: .42)],
          stops: const [.55, 1],
          radius: .5,
        ),
      ),
    );
    canvas.drawOval(
      oval,
      _fillShader(
        _linear(
          oval,
          [const Color(0xFF000000).withValues(alpha: .38), Colors.transparent],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
    );

    // highlights
    canvas.save();
    canvas.translate(-ox * .15, -oy * .15);
    canvas.drawCircle(
      const Offset(-6.2, -7.4),
      3.3,
      _fillPaint(Colors.white, alpha: .92),
    );
    canvas.drawCircle(
      const Offset(5.6, 6.2),
      1.5,
      _fillPaint(Colors.white, alpha: .5),
    );
    canvas.restore();

    // lids
    final lidShader = _linear(
      oval,
      const [Color(0xFF3A3D43), Color(0xFF1B1C20)],
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
    );
    canvas.drawPath(_lidTop(e), _fillShader(lidShader));
    canvas.drawPath(_lidBottom(e), _fillShader(lidShader));
    canvas.drawPath(
      _lidEdge(e),
      _strokePaint(const Color(0xFF6A6E76), 1, alpha: .55, cap: StrokeCap.butt),
    );

    canvas.restore(); // clip

    canvas.drawOval(
      oval,
      _strokePaint(
        const Color(0xFF000000),
        1.2,
        alpha: .55,
        cap: StrokeCap.butt,
      ),
    );
    canvas.restore(); // eye group
    assert(index >= 0);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (f.col.length < 4) return;
    final glow = f.col[3];
    final scale = math.min(size.width / 270, size.height / 250);
    final offX = (size.width - 270 * scale) / 2;
    final offY = (size.height - 250 * scale) / 2;
    canvas.save();
    canvas.translate(offX, offY);
    canvas.scale(scale);
    canvas.translate(-65, -82);

    // shadow
    canvas.save();
    canvas.translate(200, 301);
    canvas.scale(1, 8 / 50);
    final shadowRect = Rect.fromCircle(center: Offset.zero, radius: 50);
    canvas.drawCircle(
      Offset.zero,
      50,
      _fillShader(
        _radial(shadowRect, [
          const Color(0xFF000000).withValues(alpha: .65),
          const Color(0xFF000000).withValues(alpha: 0),
        ]),
      ),
    );
    canvas.restore();

    // robot group transform
    canvas.save();
    canvas.translate(200 + f.bx, 300 + f.by);
    canvas.translate(0, -30);
    canvas.rotate(f.rot * math.pi / 180);
    canvas.translate(0, 30);
    canvas.scale(f.sc);

    for (final a in f.arms) {
      _drawArm(canvas, a);
    }

    // sq group
    canvas.save();
    final sy = f.sq;
    final sx = 1 + (1 - sy) * .5;
    canvas.scale(sx, sy);

    // head group
    canvas.save();
    canvas.translate(0, f.hd);
    canvas.translate(0, -110);
    canvas.rotate(f.hr * math.pi / 180);
    canvas.translate(0, 110);

    // antenna
    canvas.save();
    canvas.translate(0, -178);
    canvas.rotate(f.ant * math.pi / 180);
    canvas.translate(0, 178);
    canvas.drawLine(
      const Offset(0, -176),
      const Offset(0, -199),
      _strokePaint(const Color(0xFF2C2E33), 3),
    );
    final antGlowRect = Rect.fromCircle(
      center: const Offset(0, -205),
      radius: 13,
    );
    canvas.drawCircle(
      const Offset(0, -205),
      13,
      _fillShader(
        _radial(antGlowRect, [
          glow.withValues(alpha: .5),
          glow.withValues(alpha: 0),
        ]),
      ),
    );
    canvas.drawCircle(const Offset(0, -205), 5.5, _fillPaint(glow));
    canvas.drawCircle(
      const Offset(-1.6, -206.6),
      1.8,
      _fillPaint(Colors.white, alpha: .7),
    );
    canvas.restore();

    // ears
    for (final ex in [-61.0, 61.0]) {
      final earRect = Rect.fromCircle(center: Offset(ex, -122), radius: 9.5);
      canvas.drawCircle(Offset(ex, -122), 9.5, _fillShader(_gBody(earRect)));
      canvas.drawCircle(
        Offset(ex, -122),
        9.5,
        _strokePaint(const Color(0xFF08080A), 1, cap: StrokeCap.butt),
      );
      canvas.drawCircle(
        Offset(ex, -122),
        4,
        _strokePaint(glow, 1.4, alpha: .6, cap: StrokeCap.butt),
      );
    }

    // head
    final headRect = Rect.fromCircle(center: const Offset(0, -118), radius: 62);
    canvas.drawCircle(const Offset(0, -118), 62, _fillShader(_gHead(headRect)));
    canvas.drawCircle(
      const Offset(0, -118),
      62,
      _strokePaint(const Color(0xFF08080A), 1.4, cap: StrokeCap.butt),
    );

    // highlight ellipse
    canvas.save();
    canvas.translate(-22, -158);
    canvas.rotate(-25 * math.pi / 180);
    canvas.drawOval(
      _ovalRect(0, 0, 24, 9),
      _fillPaint(Colors.white, alpha: .06),
    );
    canvas.restore();

    final topArc = Path()
      ..moveTo(-36, -168)
      ..quadraticBezierTo(0, -180, 36, -168);
    canvas.drawPath(
      topArc,
      _strokePaint(const Color(0xFF8A8E96), 1.6, alpha: .45),
    );

    // visor outer + inner
    final outerRect = Rect.fromLTWH(-52, -162, 104, 70);
    final outerRRect = RRect.fromRectAndRadius(
      outerRect,
      const Radius.circular(33),
    );
    canvas.drawRRect(outerRRect, _fillPaint(const Color(0xFF0A0A0C)));
    canvas.drawRRect(
      outerRRect,
      _strokePaint(const Color(0xFF3A3D43), 1, alpha: .7, cap: StrokeCap.butt),
    );
    final innerRect = Rect.fromLTWH(-49, -159, 98, 64);
    final innerRRect = RRect.fromRectAndRadius(
      innerRect,
      const Radius.circular(30),
    );
    canvas.drawRRect(
      innerRRect,
      _fillShader(
        _linear(
          innerRect,
          const [Color(0xFF16171C), Color(0xFF030304)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
    );

    // clipped visor contents: face, scan, gloss
    canvas.save();
    canvas.clipPath(Path()..addRRect(innerRRect));

    canvas.save();
    canvas.translate(f.fx, f.fy);
    for (var i = 0; i < f.eyes.length; i++) {
      _drawEye(canvas, f.eyes[i], i);
    }
    // mouth
    const my0 = -102.0;
    final mo = f.mouthMo;
    final mw = f.mw;
    final mouth = Path()
      ..moveTo(-mw, my0 - mo * 2)
      ..quadraticBezierTo(0, my0 + mo * 9, mw, my0 - mo * 2);
    canvas.drawPath(mouth, _strokePaint(glow, 2.4, alpha: .8));
    canvas.restore(); // face

    // scan band
    final scanRect = Rect.fromLTWH(f.scanX, -159, 18, 64);
    canvas.drawRect(
      scanRect,
      _fillShader(
        _linear(
          scanRect,
          [
            glow.withValues(alpha: 0),
            glow.withValues(alpha: .5 * f.scan * .8),
            glow.withValues(alpha: 0),
          ],
          stops: const [0, .5, 1],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
      ),
    );
    // gloss
    final gloss = Path()
      ..moveTo(-49, -135)
      ..lineTo(-16, -159)
      ..lineTo(12, -159)
      ..lineTo(-49, -112)
      ..close();
    canvas.drawPath(gloss, _fillPaint(Colors.white, alpha: .05));
    canvas.restore(); // visor clip

    final brow = Path()
      ..moveTo(-34, -156)
      ..quadraticBezierTo(0, -164, 34, -156);
    canvas.drawPath(brow, _strokePaint(Colors.white, 1.4, alpha: .13));

    canvas.restore(); // head
    canvas.restore(); // sq

    for (final a in f.arms) {
      _drawHand(canvas, a);
    }

    canvas.restore(); // robot
    canvas.restore(); // viewBox transform
  }

  @override
  bool shouldRepaint(_RobotPainter oldDelegate) => true;
}

/// Holder so the painter can read MX/MY without a circular reference.
abstract final class VpnRobotStateHolder {
  static const double mx = 17.5 - 11 - 1.3;
  static const double my = 19.5 - 11 - 1.3;
}

/// Overlay for the dial well: the two decorative SVG circles
/// (dashed r=66 white .08, r=61 glow .32, viewBox 144) plus the
/// well's inset shadow.
class DialWellOverlay extends StatelessWidget {
  const DialWellOverlay({super.key, required this.glowColor});

  final Color glowColor;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DialWellPainter(glowColor),
      size: Size.infinite,
    );
  }
}

class _DialWellPainter extends CustomPainter {
  _DialWellPainter(this.glowColor);

  final Color glowColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final unit = size.width / 144;
    // dashed circle r=66
    final dashPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 * unit
      ..color = Colors.white.withValues(alpha: 0.08);
    final r1 = 66 * unit;
    final rect1 = Rect.fromCircle(center: center, radius: r1);
    const dash = 1.5, gap = 6.5;
    final circ = 2 * math.pi * r1;
    for (var s = 0.0; s < circ; s += (dash + gap) * unit) {
      final len = math.min(dash * unit, circ - s);
      canvas.drawArc(rect1, s / r1, len / r1, false, dashPaint);
    }
    // glow circle r=61
    canvas.drawCircle(
      center,
      61 * unit,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 * unit
        ..color = glowColor.withValues(alpha: 0.32),
    );
    // inset shadow (inset 0 6px 18px rgba(0,0,0,0.88) on the well)
    canvas.save();
    canvas.clipPath(
      Path()..addOval(Rect.fromCircle(center: center, radius: size.width / 2)),
    );
    for (var i = 0; i < 3; i++) {
      canvas.drawCircle(
        center,
        size.width / 2 - 4 + i * 3,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 16
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7)
          ..color = const Color(0xFF000000).withValues(alpha: 0.30),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DialWellPainter oldDelegate) =>
      oldDelegate.glowColor != glowColor;
}

/// Target glow colour per robot state, used for the dial ring circle.
Color robotGlowColor(VpnRobotVisualState state) {
  switch (state) {
    case VpnRobotVisualState.disconnected:
      return const Color(0xFFFF4552);
    case VpnRobotVisualState.connecting:
      return const Color(0xFFFFB52E);
    case VpnRobotVisualState.connected:
      return const Color(0xFF44FF9C);
  }
}
