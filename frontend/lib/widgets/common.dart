import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../theme/connective_theme.dart';

/// Compact status tag: warm pill with a tiny semantic light.
class StatusBadge extends StatelessWidget {
  final String label;
  final Color color;

  const StatusBadge({super.key, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.24)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.4),
                  blurRadius: 5,
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label.toUpperCase(),
            style: TextStyle(
              color: color,
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.7,
            ),
          ),
        ],
      ),
    );
  }
}

/// Section header: a tiny amber rule, an uppercase label, optional
/// supporting count and action. Quiet, but unmistakably deliberate.
class SectionHeader extends StatelessWidget {
  final String title;
  final Widget? action;
  final String? count;
  final IconData? icon;

  const SectionHeader({
    super.key,
    required this.title,
    this.action,
    this.count,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 9),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: ConnectiveTheme.accent),
            const SizedBox(width: 7),
          ] else ...[
            Container(
              width: 12,
              height: 1,
              color: ConnectiveTheme.accent.withValues(alpha: 0.7),
            ),
            const SizedBox(width: 7),
          ],
          Text(
            title.toUpperCase(),
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.45,
              color: ConnectiveTheme.textSecondary,
            ),
          ),
          if (count != null) ...[
            const SizedBox(width: 8),
            Text(
              count!,
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.4,
                color: ConnectiveTheme.textMuted,
              ),
            ),
          ],
          const Spacer(),
          if (action != null) action!,
        ],
      ),
    );
  }
}

/// Dismissible message banner with a soft semantic wash.
class ErrorBanner extends StatelessWidget {
  final String message;
  final VoidCallback onDismiss;

  const ErrorBanner(
      {super.key, required this.message, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [
          ConnectiveTheme.danger.withValues(alpha: 0.10),
          ConnectiveTheme.surface.withValues(alpha: 0.85),
        ]),
        borderRadius: BorderRadius.circular(ConnectiveTheme.radiusSmall),
        border: Border.all(
            color: ConnectiveTheme.danger.withValues(alpha: 0.32)),
      ),
      padding: const EdgeInsets.fromLTRB(13, 9, 7, 9),
      child: Row(
        children: [
          const Icon(Icons.error_outline,
              color: ConnectiveTheme.danger, size: 18),
          const SizedBox(width: 10),
          Expanded(
              child: Text(message,
                  style: const TextStyle(
                      fontSize: 12.5,
                      height: 1.45,
                      color: ConnectiveTheme.textPrimary))),
          IconButton(
            icon: const Icon(Icons.close, size: 16),
            onPressed: onDismiss,
            tooltip: 'Dismiss',
          ),
        ],
      ),
    );
  }
}

/// Loading row with a warm spinner and breathing label.
class LoadingRow extends StatelessWidget {
  final String label;

  const LoadingRow({super.key, required this.label});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 15,
            height: 15,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: ConnectiveTheme.accent.withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(width: 10),
          Text(label,
              style: const TextStyle(
                  fontSize: 12,
                  color: ConnectiveTheme.textSecondary)),
        ],
      ),
    );
  }
}

/// Generic informational banner with a semantic accent.
class ToneBanner extends StatelessWidget {
  final IconData icon;
  final String message;
  final Color tone;
  final Widget? action;

  const ToneBanner({
    super.key,
    required this.icon,
    required this.message,
    required this.tone,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [
          tone.withValues(alpha: 0.09),
          ConnectiveTheme.surface.withValues(alpha: 0.78),
        ]),
        borderRadius: BorderRadius.circular(ConnectiveTheme.radiusSmall),
        border: Border.all(color: tone.withValues(alpha: 0.28)),
      ),
      child: Row(
        children: [
          Icon(icon, color: tone, size: 18),
          const SizedBox(width: 10),
          Expanded(
              child: Text(message,
                  style: const TextStyle(
                      fontSize: 12.5,
                      height: 1.45,
                      color: ConnectiveTheme.textPrimary))),
          if (action != null) action!,
        ],
      ),
    );
  }
}

/// Health indicator with a soft pill: color AND text, never color alone.
class HealthBadge extends StatelessWidget {
  final String health;
  final bool compact;

  const HealthBadge({super.key, required this.health, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final Color c;
    final String label;
    switch (health) {
      case 'healthy':
        c = ConnectiveTheme.success;
        label = 'Healthy';
        break;
      case 'degraded':
        c = ConnectiveTheme.warning;
        label = 'Degraded';
        break;
      case 'unhealthy':
        c = ConnectiveTheme.danger;
        label = 'Offline';
        break;
      default:
        c = ConnectiveTheme.textMuted;
        label = 'Unknown';
        break;
    }
    return Semantics(
      label: 'Health: $label',
      child: Container(
        padding: EdgeInsets.symmetric(
            horizontal: compact ? 7 : 8, vertical: 3),
        decoration: BoxDecoration(
          color: c.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: c.withValues(alpha: 0.20)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(color: c, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: compact ? 10.5 : 11,
                fontWeight: FontWeight.w600,
                color: c,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Functional dual-series traffic graph: gridlines, y-axis peak labels,
/// time axis, hover tooltip with current values, down/up legend.
/// Decorative minimalism is avoided — every element aids reading.
class TrafficGraph extends StatefulWidget {
  final List<double> down;
  final List<double> up;

  /// Wall-clock time of each sample, aligned index-for-index with
  /// [down]/[up]. Axis and hover readouts use the real sample times —
  /// never "now minus index", which lies as soon as the sampling rate
  /// is not exactly one sample per second.
  final List<DateTime> times;
  final String downLabel;
  final String upLabel;
  final int windowSec;

  const TrafficGraph({
    super.key,
    required this.down,
    required this.up,
    required this.times,
    required this.downLabel,
    required this.upLabel,
    this.windowSec = 60,
  });

  @override
  State<TrafficGraph> createState() => _TrafficGraphState();
}

class _TrafficGraphState extends State<TrafficGraph> {
  int? _hover;

  List<double> _window(List<double> v) {
    if (v.length <= widget.windowSec) return v;
    return v.sublist(v.length - widget.windowSec);
  }

  List<DateTime> _windowT(List<DateTime> v) {
    if (v.length <= widget.windowSec) return v;
    return v.sublist(v.length - widget.windowSec);
  }

  static String _clock(DateTime t, bool short) {
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    if (short) return '$h:$m';
    return '$h:$m:${t.second.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final down = _window(widget.down);
    final up = _window(widget.up);
    final times = _windowT(widget.times);
    double peak = 1;
    for (final v in [...down, ...up]) {
      if (v > peak) peak = v;
    }
    final peakLabel = _axisRate(peak);
    final midLabel = _axisRate(peak / 2);

    final n = down.length > up.length ? down.length : up.length;
    String xLabel(int i) {
      if (n <= 1 || i < 0 || i >= times.length) return '';
      return _clock(times[i], widget.windowSec > 90);
    }

    // 5 evenly spaced ticks.
    final tickIdx = <int>[
      0,
      n ~/ 4,
      n ~/ 2,
      (n * 3) ~/ 4,
      n - 1
    ];

    final tooltip = '↓ ${widget.downLabel}   ↑ ${widget.upLabel}';
    return Tooltip(
      message: tooltip,
      preferBelow: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 126,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 52,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(peakLabel, style: _axisStyle),
                      Text(midLabel, style: _axisStyle),
                      const Text('0 KB/s', style: _axisStyle),
                    ],
                  ),
                ),
                Expanded(
                  child: MouseRegion(
                    onHover: (e) {
                      final box = context.findRenderObject() as RenderBox?;
                      if (box == null || n < 2) return;
                      // `localPosition` is relative to the MouseRegion,
                      // which is the plot area itself (the 52px axis
                      // gutter is its left sibling) — so no gutter
                      // subtraction, only the plot width for scaling.
                      final w = box.size.width;
                      if (w <= 0) return;
                      final dx = e.localPosition.dx.clamp(0.0, w);
                      final raw =
                          (dx / w * (n - 1)).round();
                      final idx =
                          raw < 0 ? 0 : (raw > n - 1 ? n - 1 : raw);
                      if (idx != _hover) setState(() => _hover = idx);
                    },
                    onExit: (_) => setState(() => _hover = null),
                    child: CustomPaint(
                      painter: _TrafficPainter(
                        down: down,
                        up: up,
                        peak: peak,
                        hover: _hover,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const SizedBox(width: 52),
              Expanded(
                child: Row(
                  children: [
                    for (var t = 0; t < tickIdx.length; t++)
                      Expanded(
                        child: Align(
                          alignment: t == 0
                              ? Alignment.centerLeft
                              : t == tickIdx.length - 1
                                  ? Alignment.centerRight
                                  : Alignment.center,
                          child: Text(
                            xLabel(tickIdx[t] < 0
                                ? 0
                                : (tickIdx[t] > n - 1
                                    ? n - 1
                                    : tickIdx[t])),
                            maxLines: 1,
                            softWrap: false,
                            style: _axisStyle,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (_hover != null && n > 1)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 52),
              child: Text(
                '${xLabel(_hover! < 0 ? 0 : (_hover! > n - 1 ? n - 1 : _hover!))}  ·  ↓ ${_rateAt(down, _hover!)}  ·  ↑ ${_rateAt(up, _hover!)}',
                style: const TextStyle(
                    fontSize: 11,
                    color: ConnectiveTheme.textSecondary,
                    fontFeatures: [FontFeature.tabularFigures()]),
              ),
            ),
          const SizedBox(height: 4),
          const Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              _LegendDot(color: ConnectiveTheme.accent, label: 'Download'),
              SizedBox(width: 12),
              _LegendDot(color: ConnectiveTheme.info, label: 'Upload'),
            ],
          ),
        ],
      ),
    );
  }

  static String _rateAt(List<double> v, int i) {
    if (v.isEmpty) return '—';
    final j = i < 0 ? 0 : (i > v.length - 1 ? v.length - 1 : i);
    final x = v[j];
    return ConnectiveTheme.rate(x.round());
  }

  static String _axisRate(double bps) {
    if (bps < 1024) return '${bps.toStringAsFixed(0)} B/s';
    if (bps < 1024 * 1024) {
      final kb = bps / 1024;
      return '${kb >= 100 ? kb.toStringAsFixed(0) : kb.toStringAsFixed(1)} KB/s';
    }
    return '${(bps / 1048576).toStringAsFixed(1)} MB/s';
  }
}

const _axisStyle = TextStyle(
  fontSize: 10.5,
  color: ConnectiveTheme.textMuted,
  fontFeatures: [FontFeature.tabularFigures()],
);

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label,
            style: const TextStyle(
                fontSize: 11.5, color: ConnectiveTheme.textSecondary)),
      ],
    );
  }
}

class _TrafficPainter extends CustomPainter {
  final List<double> down;
  final List<double> up;
  final double peak;
  final int? hover;

  _TrafficPainter(
      {required this.down, required this.up, required this.peak, this.hover});

  @override
  void paint(Canvas canvas, Size size) {
    // Dotted gridlines: present enough to read values, quiet enough
    // to let the traffic line carry the composition.
    final grid = Paint()
      ..color = ConnectiveTheme.borderSubtle.withValues(alpha: 0.9)
      ..strokeWidth = 1;
    for (var i = 0; i < 3; i++) {
      final y = 4 + (size.height - 8) * i / 2;
      for (var x = 0.0; x < size.width; x += 7) {
        canvas.drawLine(Offset(x, y), Offset(x + 2.5, y), grid);
      }
    }
    if (down.length < 2 && up.length < 2) {
      canvas.drawLine(
        Offset(0, size.height - 1),
        Offset(size.width, size.height - 1),
        Paint()
          ..color = ConnectiveTheme.border
          ..strokeWidth = 1,
      );
      return;
    }
    _stroke(canvas, size, up, ConnectiveTheme.info, 0.82, true);
    _stroke(canvas, size, down, ConnectiveTheme.accent, 1.0, false);
    if (hover != null) {
      final n = down.length > up.length ? down.length : up.length;
      if (n > 1) {
        final h = hover! < 0 ? 0 : (hover! > n - 1 ? n - 1 : hover!);
        final x = h / (n - 1) * size.width;
        canvas.drawLine(
          Offset(x, 0),
          Offset(x, size.height),
          Paint()
            ..color = ConnectiveTheme.accent.withValues(alpha: 0.25)
            ..strokeWidth = 1,
        );
        for (final series in [down, up]) {
          if (series.isEmpty) continue;
          final si = h > series.length - 1 ? series.length - 1 : h;
          final v = series[si];
          final y = size.height - 4 - (v / peak) * (size.height - 8);
          canvas.drawCircle(Offset(x, y), 3.5,
              Paint()..color = ConnectiveTheme.textPrimary);
          canvas.drawCircle(Offset(x, y), 2,
              Paint()
                ..color = series == down
                    ? ConnectiveTheme.accent
                    : ConnectiveTheme.info);
        }
      }
    }
  }

  void _stroke(Canvas canvas, Size size, List<double> values, Color color,
      double alpha, bool dashed) {
    if (values.length < 2) return;
    final dx = size.width / (values.length - 1);
    final points = <Offset>[];
    for (var i = 0; i < values.length; i++) {
      final x = i * dx;
      final y = size.height - 4 - (values[i] / peak) * (size.height - 8);
      points.add(Offset(x, y));
    }

    // Catmull-Rom -> cubic Bezier. Gentle smoothing makes the data
    // feel alive without inventing values or overshooting the axis.
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 0; i < points.length - 1; i++) {
      final p0 = i == 0 ? points[i] : points[i - 1];
      final p1 = points[i];
      final p2 = points[i + 1];
      final p3 = i + 2 < points.length ? points[i + 2] : p2;
      final c1 = Offset(p1.dx + (p2.dx - p0.dx) / 6,
          p1.dy + (p2.dy - p0.dy) / 6);
      final c2 = Offset(p2.dx - (p3.dx - p1.dx) / 6,
          p2.dy - (p3.dy - p1.dy) / 6);
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
    }

    final fill = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: dashed ? 0.045 : 0.15),
            color.withValues(alpha: 0),
          ],
        ).createShader(Offset.zero & size)
        ..style = PaintingStyle.fill,
    );
    final stroke = Paint()
      ..color = color.withValues(alpha: alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = dashed ? 1.25 : 1.65
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(path, stroke);
  }

  @override
  bool shouldRepaint(covariant _TrafficPainter old) =>
      !listEquals(old.down, down) ||
      !listEquals(old.up, up) ||
      old.peak != peak ||
      old.hover != hover;
}