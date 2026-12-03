import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/connective_theme.dart';

/// Ambient light behind the whole workspace. Two very soft honey/info
/// washes give the flat charcoal depth without gradients on content.
class AmbientBackground extends StatelessWidget {
  final Widget child;

  const AmbientBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: ConnectiveTheme.background),
        Positioned(
          left: -240,
          top: -280,
          width: 760,
          height: 760,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [
                  ConnectiveTheme.accent.withValues(alpha: 0.12),
                  ConnectiveTheme.accent.withValues(alpha: 0.035),
                  Colors.transparent,
                ], stops: const [
                  0,
                  0.42,
                  1
                ]),
              ),
            ),
          ),
        ),
        Positioned(
          right: -320,
          bottom: -380,
          width: 900,
          height: 900,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [
                  ConnectiveTheme.info.withValues(alpha: 0.055),
                  Colors.transparent,
                ], stops: const [
                  0,
                  1
                ]),
              ),
            ),
          ),
        ),
        // A barely-there top sheen keeps the first viewport from
        // feeling like a black rectangle.
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: 260,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    const Color(0xFF2A2117).withValues(alpha: 0.30),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// The primary surface: espresso gradient, a warm hairline, and an
/// optional amber halo for the current focus.
class SurfaceCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final bool glow;
  final bool rim;
  final Gradient? gradient;
  final double radius;
  final VoidCallback? onTap;

  const SurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.margin = EdgeInsets.zero,
    this.glow = false,
    this.rim = false,
    this.gradient,
    this.radius = ConnectiveTheme.radius,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final decoration = BoxDecoration(
      gradient: gradient ?? ConnectiveTheme.panelGradient,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: rim
            ? ConnectiveTheme.accent.withValues(alpha: 0.34)
            : ConnectiveTheme.border,
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.26),
          blurRadius: 26,
          offset: const Offset(0, 14),
        ),
        if (glow)
          BoxShadow(
            color: ConnectiveTheme.accent.withValues(alpha: 0.12),
            blurRadius: 60,
            spreadRadius: -8,
            offset: const Offset(0, 10),
          ),
      ],
    );
    final content = Padding(padding: padding, child: child);
    // A transparent Material above the decorated gradient gives
    // ListTile/SwitchListTile a valid ink surface while keeping the
    // warm panel visible behind it.
    return Container(
      margin: margin,
      decoration: decoration,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(radius),
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? content : InkWell(onTap: onTap, child: content),
      ),
    );
  }
}

/// Editorial page heading used by every screen.
class PageHeader extends StatelessWidget {
  final String eyebrow;
  final String title;
  final String? subtitle;
  final Widget? trailing;

  const PageHeader({
    super.key,
    required this.eyebrow,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: LayoutBuilder(builder: (context, box) {
        final narrow = box.maxWidth < 620;
        final copy = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 18,
                  height: 1,
                  color: ConnectiveTheme.accent.withValues(alpha: 0.7),
                ),
                const SizedBox(width: 8),
                Text(
                  eyebrow.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.8,
                    color: ConnectiveTheme.accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 9),
            Text(
              title,
              style: Theme.of(context).textTheme.displaySmall,
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: ConnectiveTheme.textMuted,
                ),
              ),
            ],
          ],
        );
        if (trailing == null) return copy;
        if (narrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [copy, const SizedBox(height: 14), trailing!],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(child: copy),
            const SizedBox(width: 20),
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: trailing!,
            ),
          ],
        );
      }),
    );
  }
}

/// One-shot entrance: fade and rise with a small stagger. State is tied
/// to the widget's element, so list rebuilds never replay the motion.
class StaggeredReveal extends StatefulWidget {
  final Widget child;
  final int index;
  final double rise;
  final Duration duration;

  const StaggeredReveal({
    super.key,
    required this.child,
    this.index = 0,
    this.rise = 14,
    this.duration = const Duration(milliseconds: 460),
  });

  @override
  State<StaggeredReveal> createState() => _StaggeredRevealState();
}

class _StaggeredRevealState extends State<StaggeredReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late final Animation<double> _curve;

  @override
  void initState() {
    super.initState();
    final delay = (widget.index.clamp(0, 9)) * 42;
    _c = AnimationController(
      vsync: this,
      duration: widget.duration + Duration(milliseconds: delay),
    );
    _curve = CurvedAnimation(
      parent: _c,
      curve: Interval(
        delay / (widget.duration.inMilliseconds + delay),
        1,
        curve: Curves.easeOutCubic,
      ),
    );
    _c.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) {
      _c.value = 1;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _curve,
      child: AnimatedBuilder(
        animation: _curve,
        child: widget.child,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, widget.rise * (1 - _curve.value)),
          child: child,
        ),
      ),
    );
  }
}

/// A segmented control with a genuinely sliding amber selection.
class HoneySegment<T> extends StatelessWidget {
  final List<HoneySegmentItem<T>> items;
  final T selected;
  final ValueChanged<T> onChanged;

  const HoneySegment({
    super.key,
    required this.items,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final index = items.indexWhere((i) => i.value == selected);
    return Container(
      height: 40,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: ConnectiveTheme.background.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ConnectiveTheme.border),
      ),
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth / items.length;
        return Stack(
          children: [
            AnimatedPositioned(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              left: index <= 0 ? 0 : w * index,
              top: 0,
              bottom: 0,
              width: w,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [
                    ConnectiveTheme.accent.withValues(alpha: 0.20),
                    ConnectiveTheme.accent.withValues(alpha: 0.09),
                  ]),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                      color: ConnectiveTheme.accent.withValues(alpha: 0.38)),
                ),
              ),
            ),
            Row(
              children: [
                for (final item in items)
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(9),
                      onTap: () => onChanged(item.value),
                      child: Semantics(
                        button: true,
                        selected: item.value == selected,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(item.icon,
                                size: 15,
                                color: item.value == selected
                                    ? ConnectiveTheme.accent
                                    : ConnectiveTheme.textMuted),
                            const SizedBox(width: 6),
                            Text(
                              item.label,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: item.value == selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: item.value == selected
                                    ? ConnectiveTheme.textPrimary
                                    : ConnectiveTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        );
      }),
    );
  }
}

class HoneySegmentItem<T> {
  final T value;
  final String label;
  final IconData icon;

  const HoneySegmentItem(this.value, this.label, this.icon);
}

/// Empty-state composition that still reads as part of the product.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? body;
  final Widget? action;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.body,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: ConnectiveTheme.accent.withValues(alpha: 0.08),
              border: Border.all(
                  color: ConnectiveTheme.accent.withValues(alpha: 0.22)),
            ),
            child: Icon(icon, size: 23, color: ConnectiveTheme.accent),
          ),
          const SizedBox(height: 14),
          Text(title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: ConnectiveTheme.textPrimary)),
          if (body != null) ...[
            const SizedBox(height: 5),
            Text(body!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 12,
                    height: 1.45,
                    color: ConnectiveTheme.textMuted)),
          ],
          if (action != null) ...[
            const SizedBox(height: 14),
            action!,
          ],
        ],
      ),
    );
  }
}

/// A thin animated meter used for subscription traffic.
class HoneyMeter extends StatelessWidget {
  final double value;
  final Color color;
  final double height;

  const HoneyMeter({
    super.key,
    required this.value,
    this.color = ConnectiveTheme.accent,
    this.height = 4,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: SizedBox(
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
                color: ConnectiveTheme.background.withValues(alpha: 0.8)),
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: value.clamp(0.0, 1.0),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [color.withValues(alpha: 0.55), color],
                  ),
                  borderRadius: BorderRadius.circular(height),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A rotating conic halo for the connection orb. This is a painter so it
/// stays crisp at any size and costs nothing when not animating.
class OrbitPainter extends CustomPainter {
  final double angle;
  final Color color;
  final double stroke;

  OrbitPainter({
    required this.angle,
    required this.color,
    this.stroke = 1.5,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = math.min(size.width, size.height) / 2 - stroke;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        colors: [
          color.withValues(alpha: 0),
          color.withValues(alpha: 0.8),
          color.withValues(alpha: 0),
        ],
        stops: const [0, 0.18, 0.42],
        transform: GradientRotation(angle),
      ).createShader(rect);
    canvas.drawArc(rect, angle, math.pi * 1.15, false, paint);
  }

  @override
  bool shouldRepaint(covariant OrbitPainter old) =>
      old.angle != angle || old.color != color || old.stroke != stroke;
}

/// A shared premium modal frame: warm glass, icon eyebrow, sticky
/// footer. Use for editors and confirmations so every dialog matches.
class HoneyDialog extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData icon;
  final Widget child;
  final List<Widget> actions;
  final double width;

  const HoneyDialog({
    super.key,
    required this.title,
    this.subtitle,
    this.icon = Icons.tune_rounded,
    required this.child,
    required this.actions,
    this.width = 470,
  });

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: width,
          maxHeight: size.height * 0.86,
        ),
        child: Container(
          decoration: BoxDecoration(
            gradient: ConnectiveTheme.panelGradient,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
                color: ConnectiveTheme.accent.withValues(alpha: 0.13)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.55),
                blurRadius: 48,
                offset: const Offset(0, 26),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 12, 14),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [
                          ConnectiveTheme.accent.withValues(alpha: 0.22),
                          ConnectiveTheme.accent.withValues(alpha: 0.06),
                        ]),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                            color:
                                ConnectiveTheme.accent.withValues(alpha: 0.24)),
                      ),
                      child:
                          Icon(icon, size: 19, color: ConnectiveTheme.accent),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title,
                              style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: -0.2)),
                          if (subtitle != null) ...[
                            const SizedBox(height: 2),
                            Text(subtitle!,
                                style: const TextStyle(
                                    fontSize: 11.5,
                                    color: ConnectiveTheme.textSecondary)),
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
              ),
              Container(height: 1, color: ConnectiveTheme.borderSubtle),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                  child: child,
                ),
              ),
              Container(height: 1, color: ConnectiveTheme.borderSubtle),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 13),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    for (var i = 0; i < actions.length; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      actions[i],
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
