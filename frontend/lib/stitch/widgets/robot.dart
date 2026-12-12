import 'dart:math' as math;

import 'dart:ui' as dartui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../state.dart';

/// ---------------------------------------------------------------------------
/// Faithful port of initVpnRobot() from code1.html (script 1, lines 28-247).
/// Same STATES table, same keyframe curves, same spring helper, same blink
/// logic, same two-bone arm IK, same eyelid paths. The only adaptation is
/// the pointer->eye transform: the browser uses getScreenCTM() on the eye
/// groups; here we map the global pointer into the robot SVG coordinate
/// space and take the direction from each eye centre (the robot group is
/// near-identity in the standing pose, so this matches to sub-degree
/// accuracy).
/// ---------------------------------------------------------------------------

class _Spring {
  double x;
  double v = 0;
  _Spring(this.x);
  void spr(double t, double k, double c, double dt) {
    v += (k * (t - x) - c * v) * dt;
    x += v * dt;
  }
}

class _RobotParams {
  double lti,
      lto,
      lbl,
      mouth,
      mw,
      breath,
      bf,
      sway,
      curious,
      bounce,
      armUp,
      armOut,
      armSw,
      droop,
      pup,
      scan,
      gl,
      rAdd,
      eng;
  List<List<int>> col; // 4 colours [c1,c2,c3,glow] as RGB
  _RobotParams(
      this.col,
      this.lti,
      this.lto,
      this.lbl,
      this.mouth,
      this.mw,
      this.breath,
      this.bf,
      this.sway,
      this.curious,
      this.bounce,
      this.armUp,
      this.armOut,
      this.armSw,
      this.droop,
      this.pup,
      this.scan,
      this.gl,
      this.rAdd,
      this.eng);
}

List<List<int>> _hexCols(List<String> hs) => hs
    .map((h) => [1, 3, 5]
        .map((i) => int.parse(h.substring(i, i + 2), radix: 16))
        .toList())
    .toList();

final Map<RobotMode, _RobotParams> _states = {
  RobotMode.disconnected: _RobotParams(
      _hexCols(['#4d0c10', '#e0343f', '#5e0d14', '#ff4552']),
      .17,
      .46,
      .05,
      -1,
      7,
      .5,
      .28,
      .3,
      .4,
      0,
      -5,
      0,
      .6,
      4,
      4.3,
      0,
      .16,
      0,
      .1),
  RobotMode.connecting: _RobotParams(
      _hexCols(['#4f2a04', '#ffb02a', '#7a4205', '#ffb52e']),
      .07,
      .09,
      .16,
      0,
      5,
      .9,
      .5,
      .8,
      3.6,
      0,
      3,
      2,
      2.4,
      0,
      5.2,
      1,
      .26,
      .16,
      .55),
  RobotMode.connected: _RobotParams(
      _hexCols(['#06431f', '#3df28f', '#0b7a3c', '#44ff9c']),
      .05,
      .10,
      .26,
      1,
      11,
      1,
      .55,
      1.2,
      1.2,
      1,
      9,
      4,
      5,
      -2,
      5.6,
      0,
      .30,
      0,
      1),
};

const _sc = [
  [0.0, 1.0],
  [0.6, 1.0],
  [0.92, 1.22],
  [1.0, 1.22]
];
const _by = [
  [0.0, 0.0],
  [0.16, 6.0],
  [0.34, 10.0],
  [0.52, 12.0],
  [0.6, 10.0],
  [0.8, -8.0],
  [0.92, -16.0],
  [1.0, -16.0]
];
const _rot = [
  [0.0, 0.0],
  [0.16, -2.0],
  [0.34, 2.0],
  [0.52, -1.0],
  [0.75, 3.0],
  [0.92, 0.0],
  [1.0, 0.0]
];
const _sq = [
  [0.0, 1.0],
  [0.16, .93],
  [0.34, .9],
  [0.52, .92],
  [0.6, .97],
  [0.8, 1.1],
  [0.92, 1.04],
  [1.0, 1.03]
];
const _hb = [
  [0.0, 0.0],
  [0.1, 0.0],
  [0.34, 1.0],
  [1.0, 1.0]
];
const _grip = [
  [0.0, 0.0],
  [0.38, 0.0],
  [0.5, 1.0],
  [1.0, 1.0]
];
const _wind = [
  [0.0, 0.0],
  [0.16, 1.0],
  [0.3, .5],
  [0.4, 0.0]
];
const _tuck = [
  [0.0, 0.0],
  [0.6, 0.0],
  [0.92, 1.0],
  [1.0, 1.0]
];
const _pitch = [
  [0.0, 0.0],
  [0.12, .5],
  [0.34, 1.0],
  [1.0, 1.0]
];

double _clamp(double v, double a, double b) => v < a ? a : (v > b ? b : v);
double _lerp(double a, double b, double t) => a + (b - a) * t;
double _sm(double t) {
  t = _clamp(t, 0, 1);
  return t * t * (3 - 2 * t);
}

double _kf(double p, List<List<double>> k) {
  if (p <= k[0][0]) return k[0][1];
  for (var i = 1; i < k.length; i++) {
    if (p <= k[i][0]) {
      final a = k[i - 1];
      final b = k[i];
      return _lerp(a[1], b[1], _sm((p - a[0]) / (b[0] - a[0])));
    }
  }
  return k[k.length - 1][1];
}

class _Eye {
  final int side; // -1 left, +1 right
  final double k;
  final _Spring sx = _Spring(0);
  final _Spring sy = _Spring(0);
  double tx = 0;
  double ty = .1;
  _Eye(this.side, this.k);
}

class _ArmVis {
  double bx = 0, byy = 0, tx = 0, ty = 0, fa = 0;
  String pathD = '';
  String fingersD = '';
}

class RobotSim {
  RobotMode state = RobotMode.connected;
  // current animated params (P in JS), starts snapped to connected
  double lti = 0,
      lto = 0,
      lbl = 0,
      mouth = 0,
      mw = 0,
      breath = 0,
      bf = 0,
      sway = 0,
      curious = 0,
      bounce = 0;
  double armUp = 0,
      armOut = 0,
      armSw = 0,
      droop = 0,
      pup = 0,
      scan = 0,
      gl = 0,
      rAdd = 0,
      eng = 0;
  List<List<double>> colCur = List.generate(4, (_) => [0.0, 0.0, 0.0]);
  List<List<int>> colInt = List.generate(4, (_) => [0, 0, 0]);

  final sSc = _Spring(1),
      sBx = _Spring(0),
      sBy = _Spring(0),
      sRot = _Spring(0),
      sSq = _Spring(1);
  final sHr = _Spring(0),
      sHd = _Spring(0),
      sPitch = _Spring(0),
      sFx = _Spring(0),
      sFy = _Spring(0),
      sAnt = _Spring(0);
  final eyes = [_Eye(-1, 190), _Eye(1, 235)];
  final arms = [_ArmVis(), _ArmVis()];

  double p = 0;
  bool want = false;
  double belowT = 0, awayT = 0;
  bool wasBelow = false;
  double notice = 0;
  double t = 0;
  bool blinkOn = false;
  double blinkT0 = 0, blinkDur = .2, blinkNext = 1.6;
  double blinkValue = 0;
  final math.Random rng = math.Random();

  // derived per-frame values consumed by the painter
  double pit = 0;
  double zs = 1;
  double mouthMo = 0;
  double scanX = -9;
  List<double> lidTopL = [0, 0, 0, 0], lidTopR = [0, 0, 0, 0];

  RobotSim() {
    _snap(RobotMode.connected);
  }

  void _snap(RobotMode s) {
    final st = _states[s]!;
    lti = st.lti;
    lto = st.lto;
    lbl = st.lbl;
    mouth = st.mouth;
    mw = st.mw;
    breath = st.breath;
    bf = st.bf;
    sway = st.sway;
    curious = st.curious;
    bounce = st.bounce;
    armUp = st.armUp;
    armOut = st.armOut;
    armSw = st.armSw;
    droop = st.droop;
    pup = st.pup;
    scan = st.scan;
    gl = st.gl;
    rAdd = st.rAdd;
    eng = st.eng;
    colCur = st.col.map((c) => c.map((v) => v.toDouble()).toList()).toList();
    _syncColInt();
  }

  void _syncColInt() {
    for (var i = 0; i < 4; i++) {
      for (var j = 0; j < 3; j++) {
        colInt[i][j] = colCur[i][j].round().clamp(0, 255);
      }
    }
  }

  Color col(int i) =>
      Color.fromRGBO(colInt[i][0], colInt[i][1], colInt[i][2], 1);

  /// JS window.setVpnRobotState(s)
  void setMode(RobotMode m, {required bool reducedMotion}) {
    if (!_states.containsKey(m)) return;
    if (m != state && p < .1 && !reducedMotion) {
      if (m == RobotMode.connected) {
        sBy.v -= 120;
      } else if (m == RobotMode.disconnected) {
        sSq.v = -1.6;
      } else {
        sHr.v += 25;
      }
    }
    state = m;
  }

  /// JS press()
  void press({required bool reducedMotion}) {
    if (p < .1 && !reducedMotion) sBy.v -= 140;
  }

  /// JS 'bento:drag' listener
  void bentoReact(String kind, {required bool reducedMotion}) {
    if (p > .1 || reducedMotion) return;
    switch (kind) {
      case 'start':
        sBy.v -= 55;
        sPitch.v -= 4;
      case 'drop':
        sBy.v -= 130;
        sSq.v = -2;
      case 'cancel':
      case 'away':
        sHr.v += 55;
        sSq.v = -1.4;
      case 'resize':
        sSq.v = -.7;
    }
  }

  static const rxE = 17.5, ryE = 19.5;

  void tick(double dt,
      {required bool pointerOn,
      required Offset? pointerSvg,
      required bool reducedMotion}) {
    if (dt <= 0) return;
    dt = math.min(dt, .033);
    t += dt;
    final act = reducedMotion ? 0.0 : 1.0;

    final mx = pointerOn && pointerSvg != null ? pointerSvg.dx : 0.0;
    final my = pointerOn && pointerSvg != null ? pointerSvg.dy : 0.0;

    // eyes look-at (approx of getScreenCTM per eye group)
    for (final e in eyes) {
      e.tx = 0;
      e.ty = .1;
      if (pointerOn && pointerSvg != null) {
        final ecx = 200 + sBx.x + sFx.x + e.side * 25;
        final ecy = 300 + sBy.x + sHd.x + sFy.x - 261;
        final lx = pointerSvg.dx - ecx;
        final ly = pointerSvg.dy - ecy;
        final d = math.sqrt(lx * lx + ly * ly) == 0
            ? 1e-6
            : math.sqrt(lx * lx + ly * ly);
        final mag = 1 - math.exp(-d / 40);
        e.tx = lx / d * mag;
        e.ty = ly / d * mag;
      }
    }

    final below =
        pointerOn && my > (wasBelow ? 378 : 396) && mx > -140 && mx < 540;
    wasBelow = below;
    if (below) {
      belowT += dt;
      awayT = 0;
    } else {
      awayT += dt;
      belowT = 0;
    }
    if (act == 1) {
      if (belowT > .3) {
        want = true;
      } else if (awayT > .5) {
        want = false;
      }
    } else {
      want = false;
    }
    final pp = p;
    p = _clamp(p + (want ? dt / 2.5 : -dt / 2.8), 0, 1);
    if (pp > .05 && p <= .05) sSq.v = -2.5;
    notice += ((below ? 1 : 0) - notice) * (1 - math.exp(-6 * dt));

    final t0 = _states[state]!;
    final ex = 1 - math.exp(-4 * dt);
    lti += (t0.lti - lti) * ex;
    lto += (t0.lto - lto) * ex;
    lbl += (t0.lbl - lbl) * ex;
    mouth += (t0.mouth - mouth) * ex;
    mw += (t0.mw - mw) * ex;
    breath += (t0.breath - breath) * ex;
    bf += (t0.bf - bf) * ex;
    sway += (t0.sway - sway) * ex;
    curious += (t0.curious - curious) * ex;
    bounce += (t0.bounce - bounce) * ex;
    armUp += (t0.armUp - armUp) * ex;
    armOut += (t0.armOut - armOut) * ex;
    armSw += (t0.armSw - armSw) * ex;
    droop += (t0.droop - droop) * ex;
    pup += (t0.pup - pup) * ex;
    scan += (t0.scan - scan) * ex;
    gl += (t0.gl - gl) * ex;
    rAdd += (t0.rAdd - rAdd) * ex;
    eng += (t0.eng - eng) * ex;
    var dirty = false;
    for (var i = 0; i < 4; i++) {
      for (var j = 0; j < 3; j++) {
        final d = t0.col[i][j] - colCur[i][j];
        colCur[i][j] += d * ex;
        if (d.abs() > .4) dirty = true;
      }
    }
    if (dirty) _syncColInt();

    final stand = 1 - _sm(p / .22);
    final hang = _sm((p - .82) / .18);
    final breathV = math.sin(t * 6.283 * bf);
    final bounceV = bounce * math.sin(t * 3.3).abs() * 2.6 * act * stand;
    final hx = 200 + sBx.x;
    final hy = 300 + sBy.x - 62;
    final ux = pointerOn ? _clamp((mx - hx) / 260, -1, 1) : 0.0;
    final uy = pointerOn ? _clamp((my - hy) / 260, -1, 1) : 0.0;
    final wig = (t % 8) < .9 ? math.sin((t % 8) / .9 * math.pi) : 0.0;
    sBy.spr(_kf(p, _by) - breathV * .8 * breath * act * stand - bounceV, 70, 10,
        dt);
    sRot.spr(
        _kf(p, _rot) +
            math.sin(t * 1.6) * 1.5 * hang * act +
            math.sin(t * 16) * 2.2 * wig * bounce * act * stand,
        80,
        12,
        dt);
    sBx.spr(
        (math.sin(t * .9) * sway + ux * 2) * act * stand + ux * 3 * hang * act,
        60,
        12,
        dt);
    final sqT = _kf(p, _sq) - breathV * .012 * breath * act * stand;
    sSq.spr(sqT, 90, 11, dt);
    sSc.spr(_kf(p, _sc), 70, 10, dt);
    zs = sSc.x;

    final pitchT = math.max(_kf(p, _pitch), notice * .45);
    sPitch.spr(pitchT, 90, 14, dt);
    pit = sPitch.x;
    final tilt =
        math.sin(t * (.5 + eng * .9)) * curious * act * (1 - _sm(p / .3));
    final sigh = eng < .3 && act == 1 && (t % 9) < 2.2
        ? math.sin((t % 9) / 2.2 * math.pi) * 3
        : 0.0;
    sHr.spr(ux * 4.5 * (1 - .5 * p) + tilt, 70, 12, dt);
    sHd.spr(droop + sigh + 56 + _kf(p, _tuck) * 0 + pit * 2, 80, 13, dt);
    sFx.spr(ux * 5.5, 120, 20, dt);
    sFy.spr(uy * 3.5 + pit * 7, 120, 20, dt);
    sAnt.spr(
        -sHr.x * .8 -
            _clamp(sBy.v * .02, -12, 12) +
            math.sin(t * 5) * 3 * eng * act,
        120,
        4.2,
        dt);

    if (!blinkOn && t > blinkNext) {
      blinkOn = true;
      blinkT0 = t;
      blinkDur = .2 + (1 - eng) * .16;
    }
    blinkValue = 0;
    if (blinkOn) {
      final u = (t - blinkT0) / blinkDur;
      if (u >= 1) {
        blinkOn = false;
        blinkNext =
            t + (rng.nextDouble() < .18 ? .22 : 2.2 + rng.nextDouble() * 3.6);
      } else {
        blinkValue = u < .4 ? _sm(u / .4) : _sm(1 - (u - .4) / .6);
      }
    }

    for (var i = 0; i < eyes.length; i++) {
      final e = eyes[i];
      e.sx.spr(e.tx, e.k, 2 * math.sqrt(e.k), dt);
      e.sy.spr(e.ty, e.k, 2 * math.sqrt(e.k), dt);
    }

    mouthMo = mouth != 0 ? mouth : math.sin(t * 5) * .5 * scan;
    scanX = -9 + (.5 - .5 * math.cos(t * 2.4)) * 84 - 42;

    // arms IK (JS lines 193-213)
    const l1 = 36.0, l2 = 36.0, shx = 50.0, shy = -28.0, lipx = 82.0;
    final lipy = 298 + 16 * math.sqrt(1 - math.pow(82 / 150, 2));
    final wind = _kf(p, _wind);
    final hb = _kf(p, _hb);
    final grip = _kf(p, _grip);
    final rr = sRot.x * math.pi / 180;
    final cr = math.cos(rr);
    final sr = math.sin(rr);
    const pv = -30.0;
    for (var ai = 0; ai < 2; ai++) {
      final s = ai == 0 ? -1.0 : 1.0;
      final a = arms[ai];
      final sx0 = s * shx;
      final rx = s * (54 + armOut + wind * 6);
      final ry = -14 -
          armUp -
          wind * 22 +
          math.sin(t * (1.6 + eng * 3) + (s > 0 ? 1.3 : 0)) *
              armSw *
              act *
              stand;
      final dxw = 200 + s * lipx - (200 + sBx.x);
      final dyw = lipy - (300 + sBy.x) - pv;
      final lx = (cr * dxw + sr * dyw) / zs;
      final ly = (-sr * dxw + cr * dyw + pv) / zs;
      final tx = _lerp(rx, lx, hb);
      final ty = _lerp(ry, ly, hb);
      var dx = tx - sx0;
      var dy = ty - shy;
      var d = math.sqrt(dx * dx + dy * dy);
      if (d == 0) d = 1e-3;
      var a1 = l1;
      var a2 = l2;
      if (d > l1 + l2 - .5) {
        final k = d / (l1 + l2 - .5);
        a1 *= k;
        a2 *= k;
      }
      final ang =
          math.acos(_clamp((a1 * a1 + d * d - a2 * a2) / (2 * a1 * d), -1, 1));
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
      a.bx = bx;
      a.byy = byy;
      a.tx = tx;
      a.ty = ty;
      a.pathD = 'M$sx0 $shy L$bx $byy L$tx $ty';
      a.fa = math.atan2(-(tx - bx), ty - byy) * 180 / math.pi;
      final spread = _lerp(34, 0, grip) * math.pi / 180;
      final len = _lerp(9.5, 7, grip);
      final fd = StringBuffer();
      for (var i = -1; i <= 1; i++) {
        final th = i * spread;
        final x0 = i * 3.8;
        fd.write(
            'M$x0 4.5L${x0 + math.sin(th) * len} ${4.5 + math.cos(th) * len}');
      }
      a.fingersD = fd.toString();
      // hand rotation uses lerp(fa,0,grip) at paint time
      a.fa = _lerp(a.fa, 0, grip);
    }
  }

  /// Lid path data for eye i (setLids in JS), returned as [xi, yo, cy, yi, yb, lift...]
  List<double> lidParams(int i) {
    final e = eyes[i];
    var nx = e.sx.x, ny = e.sy.x;
    final r = math.sqrt(nx * nx + ny * ny);
    if (r > 1) {
      nx /= r;
      ny /= r;
    }
    final asym = i == 1 ? rAdd : -rAdd * .35;
    final dn = pit * .1 + ny * .1;
    final ti = _clamp(math.max(lti + asym + dn, blinkValue), 0, 1);
    final to = _clamp(math.max(lto + asym + dn, blinkValue), 0, 1);
    final lift = _clamp(lbl + (i == 1 ? rAdd * .3 : 0) + blinkValue * .1, 0, 1);
    return [ti, to, lift, nx, ny];
  }
}

/// The dial robot itself: the 112x112 `dial-robot-wrap` SVG
/// (viewBox 65 82 270 250), plus dial speech bubble / toolbox / sweat extras
/// rendered by [VpnRobotDial] in dashboard_page.dart.
class VpnRobot extends StatefulWidget {
  final RobotMode mode;
  final ValueListenable<Offset?>? pointerGlobal;
  final ValueListenable<String?>? bentoEvents;
  final bool sweatVisible;
  final double opacity;
  const VpnRobot({
    super.key,
    required this.mode,
    this.pointerGlobal,
    this.bentoEvents,
    this.sweatVisible = false,
    this.opacity = 1,
  });

  @override
  State<VpnRobot> createState() => VpnRobotState();
}

class VpnRobotState extends State<VpnRobot>
    with SingleTickerProviderStateMixin {
  final RobotSim sim = RobotSim();
  // Repaint-only ticking: the sim advances every frame (like the JS
  // requestAnimationFrame loop) but the widget tree is not rebuilt.
  final ValueNotifier<int> repaintTick = ValueNotifier<int>(0);
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  final GlobalKey _wrapKey = GlobalKey();

  void press() {
    sim.press(reducedMotion: MediaQuery.disableAnimationsOf(context));
    // One-shot repaint so the snap lands even with the ticker
    // stopped under reduced motion (bug50).
    repaintTick.value++;
  }

  @override
  void initState() {
    super.initState();
    sim.setMode(widget.mode, reducedMotion: false);
    _ticker = createTicker((elapsed) {
      final dt = _last == Duration.zero
          ? 0.016
          : (elapsed - _last).inMicroseconds / 1e6;
      _last = elapsed;
      final reduced = MediaQuery.disableAnimationsOf(context);
      Offset? svgPoint;
      final pointer = widget.pointerGlobal?.value;
      if (pointer != null) {
        // global -> wrap-local -> svg viewBox coords (65 82 270 250, meet)
        final box = _wrapKey.currentContext?.findRenderObject() as RenderBox?;
        if (box != null && box.hasSize) {
          final local = box.globalToLocal(pointer);
          final scale = math.min(box.size.width / 270, box.size.height / 250);
          final ox = (box.size.width - 270 * scale) / 2;
          final oy = (box.size.height - 250 * scale) / 2;
          svgPoint = Offset(
              (local.dx - ox) / scale + 65, (local.dy - oy) / scale + 82);
        }
      }
      sim.tick(dt,
          pointerOn: pointer != null,
          pointerSvg: svgPoint,
          reducedMotion: reduced);
      repaintTick.value++;
    });
    widget.bentoEvents?.addListener(_onBento);
  }

  // Reduced motion idles the ticker completely (bug50): the sim
  // already snaps internally, so running a per-frame ticker (and
  // repaint bump) forever was pure waste. Presses/mode changes
  // repaint once via repaintTick.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (reduced) {
      _ticker.stop();
    } else if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _onBento() {
    final v = widget.bentoEvents?.value;
    if (v != null) {
      sim.bentoReact(v,
          reducedMotion: MediaQuery.disableAnimationsOf(context));
      repaintTick.value++;
    }
  }

  @override
  void didUpdateWidget(VpnRobot old) {
    super.didUpdateWidget(old);
    if (old.mode != widget.mode) {
      sim.setMode(widget.mode,
          reducedMotion: MediaQuery.disableAnimationsOf(context));
      repaintTick.value++;
    }
    if (old.bentoEvents != widget.bentoEvents) {
      old.bentoEvents?.removeListener(_onBento);
      widget.bentoEvents?.addListener(_onBento);
    }
  }

  @override
  void dispose() {
    widget.bentoEvents?.removeListener(_onBento);
    repaintTick.dispose();
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: widget.opacity,
      child: SizedBox(
        key: _wrapKey,
        width: 112,
        height: 112,
        child: AnimatedBuilder(
            animation: repaintTick,
            builder: (context, _) => CustomPaint(
                painter: _RobotPainter(sim, sweat: widget.sweatVisible))),
      ),
    );
  }
}

class _RobotPainter extends CustomPainter {
  final RobotSim sim;
  final bool sweat;
  _RobotPainter(this.sim, {required this.sweat});

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / 270, size.height / 250);
    final ox = (size.width - 270 * scale) / 2;
    final oy = (size.height - 250 * scale) / 2;
    canvas.translate(ox, oy);
    canvas.scale(scale);
    canvas.translate(-65, -82);
    // now drawing in SVG viewBox coordinates

    final c1 = sim.col(0), c2 = sim.col(1), c3 = sim.col(2), glow = sim.col(3);

    Shader linear(Offset a, Offset b, List<Color> colors,
            [List<double>? stops]) =>
        ui_Gradient.linear(a, b, colors, stops);
    // shadow
    canvas.save();
    final shadowOpacity = 1 - .45 * _sm((sim.p - .5) / .4);
    canvas.translate(200, 301);
    canvas.scale(1 + (sim.zs - 1) * 1.2, 1);
    canvas.translate(-200, -301);
    final shadowPaint = Paint()
      ..shader = ui_Gradient.radial(const Offset(200, 301), 50, const [
        Color(0xA6000000),
        Color(0x00000000),
      ])
      ..color = const Color(0xFFFFFFFF).withValues(alpha: shadowOpacity);
    canvas.drawOval(
        Rect.fromCenter(center: const Offset(200, 301), width: 100, height: 16),
        shadowPaint);
    canvas.restore();

    // robot group: translate(200+sBx, 300+sBy) rotate(sRot,0,-30) scale(zs)
    canvas.save();
    canvas.translate(200 + sim.sBx.x, 300 + sim.sBy.x);
    // rotate(sRot, 0, -30) about pivot (0,-30), then scale(zs)
    canvas.translate(0, -30);
    canvas.rotate(sim.sRot.x * math.pi / 180);
    canvas.translate(0, 30);
    canvas.scale(sim.zs);

    // arms (behind body squash group)
    for (var ai = 0; ai < 2; ai++) {
      final a = sim.arms[ai];
      final path = _pathFromD(a.pathD);
      drawStrokePath(canvas, path, const Color(0xFF08080A), 11.5);
      drawStrokePath(canvas, path, const Color(0xFF2A2C31), 8);
      canvas.save();
      canvas.translate(-1.5, -1.5);
      drawStrokePath(
          canvas, path, const Color(0xFF5A5E66).withValues(alpha: .5), 2);
      canvas.restore();
      canvas.drawCircle(
          Offset(a.bx, a.byy), 5, Paint()..color = const Color(0xFF16171A));
      canvas.drawCircle(
          Offset(a.bx, a.byy),
          5,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = const Color(0xFF4A4D54));
    }

    // sq scale(sx,sy)
    final sy = sim.sSq.x;
    final sx = 1 + (1 - sy) * .5;
    canvas.save();
    canvas.scale(sx, sy);

    // head: translate(0,sHd) rotate(sHr,0,-110)
    canvas.save();
    canvas.translate(0, sim.sHd.x);
    canvas.translate(0, -110);
    canvas.rotate(sim.sHr.x * math.pi / 180);
    canvas.translate(0, 110);

    // antenna: rotate(sAnt,0,-178)
    canvas.save();
    canvas.translate(0, -178);
    canvas.rotate(sim.sAnt.x * math.pi / 180);
    canvas.translate(0, 178);
    canvas.drawLine(
        const Offset(0, -176),
        const Offset(0, -199),
        Paint()
          ..color = const Color(0xFF2C2E33)
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round);
    canvas.drawCircle(
        const Offset(0, -205),
        13,
        Paint()
          ..shader = ui_Gradient.radial(const Offset(0, -205), 13, [
            glow.withValues(alpha: .5),
            glow.withValues(alpha: 0),
          ]));
    canvas.drawCircle(const Offset(0, -205), 5.5, Paint()..color = glow);
    canvas.drawCircle(const Offset(-1.6, -206.6), 1.8,
        Paint()..color = const Color(0xB3FFFFFF));
    canvas.restore();

    // ears
    for (final ex in [-61.0, 61.0]) {
      canvas.drawCircle(
          Offset(ex, -122),
          9.5,
          Paint()
            ..shader = linear(
                Offset(ex - 9.5, -131.5),
                Offset(ex + 9.5, -112.5),
                const [Color(0xFF43464C), Color(0xFF232529), Color(0xFF121315)],
                const [0, .5, 1]));
      canvas.drawCircle(
          Offset(ex, -122),
          9.5,
          Paint()
            ..style = PaintingStyle.stroke
            ..color = const Color(0xFF08080A));
      canvas.drawCircle(
          Offset(ex, -122),
          4,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4
            ..color = glow.withValues(alpha: .6));
    }

    // head circle
    canvas.drawCircle(
        const Offset(0, -118),
        62,
        Paint()
          ..shader = linear(const Offset(0, -180), const Offset(0, -56),
              const [Color(0xFF3D4046), Color(0xFF232529), Color(0xFF131416)]));
    canvas.drawCircle(
        const Offset(0, -118),
        62,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = const Color(0xFF08080A));
    // head highlight ellipse
    canvas.save();
    canvas.translate(-22, -158);
    canvas.rotate(-25 * math.pi / 180);
    canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: 48, height: 18),
        Paint()..color = const Color(0x14FFFFFF));
    canvas.restore();
    // forehead arc
    drawStrokePath(canvas, _pathFromD('M-36 -168Q0 -180 36 -168'),
        const Color(0xFF8A8E96).withValues(alpha: .45), 1.6);

    // visor outer + inner
    final visorOuter = RRect.fromRectAndRadius(
        const Rect.fromLTWH(-52, -162, 104, 70), const Radius.circular(33));
    canvas.drawRRect(visorOuter, Paint()..color = const Color(0xFF0A0A0C));
    canvas.drawRRect(
        visorOuter,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = const Color(0xFF3A3D43).withValues(alpha: .7));
    final visor = RRect.fromRectAndRadius(
        const Rect.fromLTWH(-49, -159, 98, 64), const Radius.circular(30));
    canvas.drawRRect(
        visor,
        Paint()
          ..shader = linear(const Offset(0, -159), const Offset(0, -95),
              const [Color(0xFF16171C), Color(0xFF030304)]));
    canvas.save();
    canvas.clipRRect(visor);

    // face group
    canvas.save();
    canvas.translate(sim.sFx.x, sim.sFy.x);
    canvas.translate(0, -127);
    canvas.scale(1, 1 - sim.pit * .05);
    canvas.translate(0, 127);
    for (var i = 0; i < 2; i++) {
      _drawEye(canvas, i, sim, c1, c2, c3, glow, linear);
    }
    // mouth
    final mo = sim.mouthMo;
    final mw = sim.mw;
    const my0 = -102.0;
    final mouthPath = Path()
      ..moveTo(-mw, my0 - mo * 2)
      ..quadraticBezierTo(0, my0 + mo * 9, mw, my0 - mo * 2);
    canvas.drawPath(
        mouthPath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round
          ..color = glow.withValues(alpha: .8));
    canvas.restore();

    // scan rect
    canvas.drawRect(
        Rect.fromLTWH(sim.scanX, -159, 18, 64),
        Paint()
          ..shader = linear(Offset(sim.scanX, 0), Offset(sim.scanX + 18, 0), [
            glow.withValues(alpha: 0),
            glow.withValues(alpha: .5),
            glow.withValues(alpha: 0),
          ])
          ..color = Colors.white.withValues(alpha: sim.scan * .8));
    // glass reflection
    canvas.drawPath(_pathFromD('M-49 -135L-16 -159H12L-49 -112Z'),
        Paint()..color = const Color(0x0DFFFFFF));
    canvas.restore();

    // visor top highlight arc
    drawStrokePath(canvas, _pathFromD('M-34 -156Q0 -164 34 -156'),
        const Color(0xFFFFFFFF).withValues(alpha: .13), 1.4);

    // sweat drop (dial only)
    if (sweat) {
      canvas.drawPath(
          _pathFromD(
              'M36 -168 C36 -168 42 -158 42 -154 A6 6 0 1 1 30 -154 C30 -158 36 -168 36 -168 Z'),
          Paint()..color = const Color(0xFF7DD3FC));
      canvas.drawPath(
          _pathFromD(
              'M36 -168 C36 -168 42 -158 42 -154 A6 6 0 1 1 30 -154 C30 -158 36 -168 36 -168 Z'),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = const Color(0xFF082F49));
    }

    canvas.restore(); // head
    canvas.restore(); // sq

    // hands (hL/hR groups)
    for (var ai = 0; ai < 2; ai++) {
      final a = sim.arms[ai];
      canvas.save();
      canvas.translate(a.tx, a.ty);
      canvas.rotate(a.fa * math.pi / 180);
      final bodyPaint = Paint()
        ..shader = linear(
            const Offset(-7.3, -7.3),
            const Offset(7.3, 7.3),
            const [Color(0xFF43464C), Color(0xFF232529), Color(0xFF121315)],
            const [0, .5, 1]);
      canvas.drawCircle(Offset.zero, 7.3, bodyPaint);
      final fingers = _pathFromD(a.fingersD);
      drawStrokePath(canvas, fingers, const Color(0xFF08080A), 5.6);
      drawStrokePath(canvas, fingers, const Color(0xFF3A3D43), 3.6);
      canvas.drawCircle(Offset.zero, 7.3, bodyPaint);
      drawStrokePath(canvas, _pathFromD('M-3.5 -3.5Q0 -5.5 3.5 -3.5'),
          const Color(0xFF9A9EA6).withValues(alpha: .4), 1);
      canvas.restore();
    }

    canvas.restore(); // robot
  }

  void _drawEye(
      Canvas canvas,
      int i,
      RobotSim sim,
      Color c1,
      Color c2,
      Color c3,
      Color glow,
      Shader Function(Offset, Offset, List<Color>, [List<double>?]) linear) {
    final e = sim.eyes[i];
    final ex = i == 0 ? -25.0 : 25.0;
    var nx = e.sx.x, ny = e.sy.x;
    final r = math.sqrt(nx * nx + ny * ny);
    if (r > 1) {
      nx /= r;
      ny /= r;
    }
    const mxM = RobotSim.rxE - 11 - 1.3; // MX = 5.2
    const myM = RobotSim.ryE - 11 - 1.3; // MY = 7.2
    final ox = nx * mxM;
    final oy = ny * myM;
    final pr = sim.pup + math.sin(sim.t * 6) * .5 * sim.scan;
    final lid = sim.lidParams(i);
    final ti = lid[0], to = lid[1], lift = lid[2];

    canvas.save();
    canvas.translate(ex, -134);

    // glow
    canvas.drawCircle(
        Offset.zero,
        30,
        Paint()
          ..shader = ui_Gradient.radial(Offset.zero, 30, [
            glow.withValues(alpha: .5),
            glow.withValues(alpha: 0),
          ])
          ..color = Colors.white.withValues(alpha: sim.gl * 2.2));

    // sclera
    canvas.save();
    canvas.clipPath(Path()
      ..addOval(Rect.fromCenter(center: Offset.zero, width: 35, height: 39)));
    canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 35, height: 39),
        Paint()
          ..shader =
              ui_Gradient.radial(const Offset(-1.75, -3.9), 13.65, const [
            Color(0xFFFDFDF8),
            Color(0xFFE4E5DE),
            Color(0xFFA9ABA6),
          ], const [
            0,
            .5,
            1
          ]));

    // iris group
    canvas.save();
    canvas.translate(ox, oy);
    final irisPaint = Paint()
      ..shader = ui_Gradient.radial(
          Offset.zero,
          11,
          [c1, c1, c2, c3, const Color(0xFF050505)],
          const [0, .35, .62, .88, 1]);
    canvas.drawCircle(Offset.zero, 11, irisPaint);
    // spokes: 18 lines r 4.8 -> 10.3, stroke c2 opacity .4 width .7
    final spoke = Paint()
      ..color = c2.withValues(alpha: .4)
      ..strokeWidth = .7;
    for (var k = 0; k < 18; k++) {
      final a = k * math.pi / 9;
      canvas.drawLine(Offset(math.cos(a) * 4.8, math.sin(a) * 4.8),
          Offset(math.cos(a) * 10.3, math.sin(a) * 10.3), spoke);
    }
    canvas.drawCircle(
        Offset.zero,
        6.8,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .8
          ..color = glow.withValues(alpha: .28));
    // scan ring .sc rotate(T*140) opacity scan*.85
    canvas.save();
    canvas.rotate(sim.t * 140 * math.pi / 180);
    canvas.drawCircle(
        Offset.zero,
        9,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = glow.withValues(alpha: sim.scan * .85));
    canvas.restore();
    canvas.drawCircle(
        Offset.zero,
        10.6,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = const Color(0x99000000));
    // pupil
    canvas.save();
    canvas.translate(nx * 2.6, ny * 2.6);
    canvas.drawCircle(
        Offset.zero, pr, Paint()..color = const Color(0xFF040405));
    canvas.restore();
    canvas.restore(); // iris group

    // shade + lid shade ellipses
    canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 35, height: 39),
        Paint()
          ..shader = ui_Gradient.radial(Offset.zero, 19.5, const [
            Color(0x00000000),
            Color(0x6B1A1410),
          ], const [
            .55,
            1
          ]));
    canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 35, height: 39),
        Paint()
          ..shader =
              linear(const Offset(0, -19.5), const Offset(0, 19.5), const [
            Color(0x61000000),
            Color(0x00000000),
          ]));

    // highlights .cl translate(-ox*.15,-oy*.15)
    canvas.save();
    canvas.translate(-ox * .15, -oy * .15);
    canvas.drawCircle(const Offset(-6.2, -7.4), 3.3,
        Paint()..color = const Color(0xEBFFFFFF));
    canvas.drawCircle(
        const Offset(5.6, 6.2), 1.5, Paint()..color = const Color(0x80FFFFFF));
    canvas.restore();

    // lids (setLids)
    final s = i == 0 ? -1.0 : 1.0;
    final xi = -s * (RobotSim.rxE + 3);
    final xo = s * (RobotSim.rxE + 3);
    const h = 2 * RobotSim.ryE + 3;
    final yi = -RobotSim.ryE + ti * h;
    final yo = -RobotSim.ryE + to * h;
    final cy = (yi + yo) / 2 + 2 * ((ti + to) / 2 * 5 - 3);
    final yb = RobotSim.ryE - lift * RobotSim.ryE * .95;
    final lidPaint = Paint()
      ..shader = linear(const Offset(0, -19.5), const Offset(0, 19.5),
          const [Color(0xFF3A3D43), Color(0xFF1B1C20)]);
    final topPath = Path()
      ..moveTo(xi, -RobotSim.ryE - 6)
      ..lineTo(xo, -RobotSim.ryE - 6)
      ..lineTo(xo, yo)
      ..quadraticBezierTo(0, cy, xi, yi)
      ..close();
    canvas.drawPath(topPath, lidPaint);
    final edgePath = Path()
      ..moveTo(xo, yo)
      ..quadraticBezierTo(0, cy, xi, yi);
    canvas.drawPath(
        edgePath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = const Color(0xFF6A6E76).withValues(alpha: .55));
    final botPath = Path()
      ..moveTo(xi, RobotSim.ryE + 6)
      ..lineTo(xo, RobotSim.ryE + 6)
      ..lineTo(xo, yb + lift * 3.5)
      ..quadraticBezierTo(0, yb - lift * 9, xi, yb + lift * 3.5)
      ..close();
    canvas.drawPath(botPath, lidPaint);

    canvas.restore(); // clip ellipse

    // outline
    canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 35, height: 39),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = const Color(0x8C000000));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RobotPainter old) => true;
}

// Gradient helpers (avoid importing dart:ui directly in painter body above)
typedef ui_Gradient = _Grad;

class _Grad {
  static List<double> _stops(List<Color> colors, List<double>? stops) =>
      stops ??
      List<double>.generate(colors.length,
          (i) => colors.length == 1 ? 0 : i / (colors.length - 1));
  static Shader linear(Offset a, Offset b, List<Color> colors,
          [List<double>? stops]) =>
      dartui.Gradient.linear(a, b, colors, _stops(colors, stops));
  static Shader radial(Offset c, double r, List<Color> colors,
          [List<double>? stops]) =>
      dartui.Gradient.radial(c, r, colors, _stops(colors, stops));
}

void drawStrokePath(Canvas canvas, Path path, Color color, double width) {
  canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color);
}

/// Minimal SVG path parser for the static paths used here
/// (M L H V Q C A Z, absolute only).
Path _pathFromD(String d) {
  final path = Path();
  final tokens = RegExp(r'[MLHVQCAZ]|-?\d*\.?\d+(?:e-?\d+)?')
      .allMatches(d)
      .map((m) => m.group(0)!)
      .toList();
  var i = 0;
  double num() => double.parse(tokens[i++]);
  var cx = 0.0, cy = 0.0;
  var startX = 0.0, startY = 0.0;
  var cmd = '';
  void moveTo(double x, double y) {
    path.moveTo(x, y);
    cx = x;
    cy = y;
    startX = x;
    startY = y;
  }

  while (i < tokens.length) {
    final tk = tokens[i];
    if (RegExp(r'^[MLHVQCAZ]$').hasMatch(tk)) {
      cmd = tk;
      i++;
      if (cmd == 'Z') {
        path.close();
        cx = startX;
        cy = startY;
        continue;
      }
    }
    switch (cmd) {
      case 'M':
        moveTo(num(), num());
        cmd = 'L';
      case 'L':
        final x = num(), y = num();
        path.lineTo(x, y);
        cx = x;
        cy = y;
      case 'H':
        cx = num();
        path.lineTo(cx, cy);
      case 'V':
        cy = num();
        path.lineTo(cx, cy);
      case 'Q':
        final x1 = num(), y1 = num(), x = num(), y = num();
        path.quadraticBezierTo(x1, y1, x, y);
        cx = x;
        cy = y;
      case 'C':
        final x1 = num(),
            y1 = num(),
            x2 = num(),
            y2 = num(),
            x = num(),
            y = num();
        path.cubicTo(x1, y1, x2, y2, x, y);
        cx = x;
        cy = y;
      case 'A':
        num();
        num();
        num();
        num();
        final sweep = num();
        final x = num(), y = num();
        // only used for the sweat drop arc back to start; approximate with quadratic bulge
        final mx = (cx + x) / 2, my = (cy + y) / 2;
        final dx = x - cx, dy = y - cy;
        final bulgeX = mx - dy * 0.35 * (sweep == 1 ? 1 : -1);
        final bulgeY = my + dx * 0.35 * (sweep == 1 ? 1 : -1);
        path.quadraticBezierTo(bulgeX, bulgeY, x, y);
        cx = x;
        cy = y;
      default:
        i++;
    }
  }
  return path;
}

/// Toolbox SVG from #dial-toolbox (viewBox 0 0 32 28), lid rotation in degrees.
class ToolboxPainter extends CustomPainter {
  final double lidDeg;
  ToolboxPainter(this.lidDeg);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / 32, size.height / 28);
    canvas.scale(scale);
    final handle = Path()
      ..moveTo(11, 8)
      ..lineTo(11, 5)
      ..arcToPoint(const Offset(13, 3),
          radius: const Radius.circular(2), clockwise: false)
      ..lineTo(19, 3)
      ..arcToPoint(const Offset(21, 5),
          radius: const Radius.circular(2), clockwise: false)
      ..lineTo(21, 8);
    canvas.drawPath(
        handle,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFF94A3B8));
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(3, 8, 26, 16), const Radius.circular(3)),
        Paint()..color = const Color(0xFFB91C1C));
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(3, 8, 26, 16), const Radius.circular(3)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = const Color(0xFF0F172A));
    canvas.save();
    canvas.translate(4, 11);
    canvas.rotate(lidDeg * math.pi / 180);
    canvas.translate(-4, -11);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(2, 8, 28, 6), const Radius.circular(2)),
        Paint()..color = const Color(0xFFEF4444));
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(2, 8, 28, 6), const Radius.circular(2)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = const Color(0xFF0F172A));
    canvas.restore();
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(13, 12, 6, 4), const Radius.circular(1)),
        Paint()..color = const Color(0xFFFBBF24));
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(13, 12, 6, 4), const Radius.circular(1)),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = const Color(0xFF0F172A));
  }

  @override
  bool shouldRepaint(ToolboxPainter old) => old.lidDeg != lidDeg;
}

/// Tick ring + status arc circles from the dial well SVG (144x144).
class DialRingPainter extends CustomPainter {
  final Color glowColor;
  DialRingPainter(this.glowColor);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 144;
    canvas.scale(scale);
    final dash = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = const Color(0x14FFFFFF);
    // dashed circle r66: dasharray 1.5 6.5
    final path = Path()
      ..addOval(Rect.fromCircle(center: const Offset(72, 72), radius: 66));
    canvas.drawPath(path, dash);
    // solid glow circle r61 opacity .32 — dashes approximated above are
    // drawn as dotted (Flutter has no dasharray); use small dots along circle.
    final dotPaint = Paint()..color = glowColor.withValues(alpha: .32);
    for (var i = 0; i < 72; i++) {
      final m = i * (360 / 72) * math.pi / 180;
      canvas.drawCircle(Offset(72 + math.cos(m) * 66, 72 + math.sin(m) * 66),
          0.75, Paint()..color = const Color(0x14FFFFFF));
    }
    canvas.drawCircle(
        const Offset(72, 72),
        61,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = glowColor.withValues(alpha: .32));
    dotPaint.color = glowColor.withValues(alpha: 0);
  }

  @override
  bool shouldRepaint(DialRingPainter old) => old.glowColor != glowColor;
}

// re-export for dashboard dial chrome
const robotGlow = Color(0xFF44FF9C);
