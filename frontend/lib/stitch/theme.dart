import 'package:flutter/material.dart';

// Font families: the generated code used google_fonts (runtime network
// fetches — unusable offline on the Windows target and non-deterministic
// in goldens). Families map onto the app's bundled faces with the same
// fallback chain as ConnectiveTheme: Vazirmatn is primary everywhere
// (deterministic on every machine), mono falls back to it when the
// system JetBrains Mono is absent, and emoji markers in server names
// (⭐/♾️) fall back to the bundled/system emoji faces.
const List<String> _stitchTextFallback = <String>[
  'Inter',
  'Noto Color Emoji',
  'Segoe UI Emoji',
  'Noto Sans Symbols 2',
];
const List<String> _stitchMonoFallback = <String>[
  'Vazirmatn',
  'Noto Color Emoji',
  'Segoe UI Emoji',
  'Noto Sans Symbols 2',
];

/// Exact tokens from the Tailwind config embedded in all four HTML files
/// (`tailwind.config`, identical in code1..code4.html).
abstract final class C {
  static const primary = Color(0xFF93C5FD);
  static const onPrimary = Color(0xFF0B2545);
  static const primaryContainer = Color(0xFF2563EB);
  static const onPrimaryContainer = Color(0xFFEFF6FF);
  static const secondary = Color(0xFF7DD3FC);
  static const onSecondary = Color(0xFF082F49);
  static const secondaryContainer = Color(0xFF0284C7);
  static const onSecondaryContainer = Color(0xFF131415);
  static const tertiary = Color(0xFF34D399);
  static const onTertiary = Color(0xFF022C22);
  static const tertiaryContainer = Color(0xFF059669);
  static const onTertiaryContainer = Color(0xFF1B1C1C);
  static const error = Color(0xFFFCA5A5);
  static const onError = Color(0xFF450A0A);
  static const errorContainer = Color(0xFF991B1B);
  static const onErrorContainer = Color(0xFFFEF2F2);
  static const background = Color(0xFF0F0F12);
  static const onBackground = Color(0xFFF4F4F5);
  static const surface = Color(0xFF151619);
  static const surfaceDim = Color(0xFF0F0F12);
  static const surfaceBright = Color(0xFF34363D);
  static const surfaceContainerLowest = Color(0xFF0F0F12);
  static const surfaceContainerLow = Color(0xFF1B1C20);
  static const surfaceContainer = Color(0xFF23252A);
  static const surfaceContainerHigh = Color(0xFF2C2E34);
  static const surfaceContainerHighest = Color(0xFF363840);
  static const onSurface = Color(0xFFF4F4F5);
  static const surfaceVariant = Color(0xFF2C2E34);
  static const onSurfaceVariant = Color(0xFFA1A1AA);
  static const outline = Color(0xFF71717A);
  static const outlineVariant = Color(0xFF2E3037);
  static const inverseSurface = Color(0xFFF1F5F9);
  static const inverseOnSurface = Color(0xFF1E293B);
  static const inversePrimary = Color(0xFF1D4ED8);

  // spacing: gutter-xs/sm/md/lg/xl/section/page-margin
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;

  // borderRadius xs/sm/DEFAULT/md/lg/full
  static const rXs = 4.0;
  static const rSm = 6.0;
  static const rDefault = 8.0;
  static const rMd = 10.0;
  static const rLg = 12.0;

  static const stateChange = Duration(milliseconds: 120);
  static const tabSlide = Duration(milliseconds: 200);
  static const pulseRing = Duration(milliseconds: 2400);

  // transitionTimingFunction state-change: cubic-bezier(0.2, 0, 0, 1)
  static const easeStateChange = Cubic(0.2, 0, 0, 1);
  static const easeTabSlide = Cubic(0.2, 0, 0, 1);
  static const easePulseRing = Curves.easeInOut;
  // bento EASE = cubic-bezier(.2,.8,.2,1)
  static const easeBento = Cubic(0.2, 0.8, 0.2, 1);

  // Panel shadow-[0_18px_40px_-14px_rgba(0,0,0,0.75),inset_0_1px_0_rgba(255,255,255,0.08)]
  static const panelShadow = <BoxShadow>[
    BoxShadow(
        color: Color(0xBF000000),
        blurRadius: 40,
        offset: Offset(0, 18),
        spreadRadius: -14),
  ];

  static Color alpha(Color c, double o) => c.withValues(alpha: o);
  static Color onSurfaceA(double o) => onSurface.withValues(alpha: o);
}

/// Font families from the HTML <head> links:
/// Inter 400;500;600;700, JetBrains Mono 400;500;600, Space Grotesk 500;600;700.
abstract final class T {
  static TextStyle displayLg({Color color = C.onSurface}) =>
      _sg(36, 42, -0.5, FontWeight.w700, color);
  static TextStyle displayLgMobile({Color color = C.onSurface}) =>
      _sg(28, 34, -0.25, FontWeight.w700, color);
  static TextStyle headlineLg({Color color = C.onSurface}) =>
      _sg(24, 30, -0.25, FontWeight.w600, color);
  static TextStyle headlineMd({Color color = C.onSurface}) =>
      _sg(18, 24, -0.15, FontWeight.w600, color);
  static TextStyle titleMd({Color color = C.onSurface}) =>
      _inter(15, 21, 0, FontWeight.w600, color);
  static TextStyle bodyMd({Color color = C.onSurface}) =>
      _inter(14, 20, 0, FontWeight.w400, color);
  static TextStyle bodySm({Color color = C.onSurfaceVariant}) =>
      _inter(13, 18, 0, FontWeight.w400, color);
  static TextStyle labelLg({Color color = C.onSurface}) =>
      _inter(14, 20, 0, FontWeight.w500, color);
  static TextStyle labelSm({Color color = C.onSurface}) =>
      _inter(12, 16, 0.2, FontWeight.w500, color);
  static TextStyle monoLg({Color color = C.onSurface}) =>
      _jb(20, 26, -0.25, FontWeight.w600, color);
  static TextStyle monoMd({Color color = C.onSurface}) =>
      _jb(13, 18, 0.1, FontWeight.w500, color);
  static TextStyle monoSm({Color color = C.onSurfaceVariant}) =>
      _jb(12, 16, 0.1, FontWeight.w500, color);

  static TextStyle _sg(
          double size, double lh, double ls, FontWeight w, Color color) =>
      TextStyle(
          fontSize: size,
          height: lh / size,
          letterSpacing: ls,
          fontWeight: w,
          color: color,
          fontFamily: 'Vazirmatn',
          fontFamilyFallback: _stitchTextFallback);
  static TextStyle _inter(
          double size, double lh, double ls, FontWeight w, Color color) =>
      TextStyle(
          fontSize: size,
          height: lh / size,
          letterSpacing: ls,
          fontWeight: w,
          color: color,
          fontFamily: 'Vazirmatn',
          fontFamilyFallback: _stitchTextFallback);
  static TextStyle _jb(
          double size, double lh, double ls, FontWeight w, Color color) =>
      TextStyle(
          fontSize: size,
          height: lh / size,
          letterSpacing: ls,
          fontWeight: w,
          color: color,
          fontFamily: 'JetBrains Mono',
          fontFamilyFallback: _stitchMonoFallback);
}

/// Page background: bg-background + radial gradients (top-left blue .08,
/// bottom-right emerald .05, both transparent 55%).
class ConnectiveBackground extends StatelessWidget {
  final Widget child;
  const ConnectiveBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(color: C.background),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment.topLeft,
                radius: 1.4,
                colors: [Color(0x142563EB), Color(0x002563EB)],
                stops: [0, 0.55],
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment.bottomRight,
                radius: 1.4,
                colors: [Color(0x0D34D399), Color(0x0034D399)],
                stops: [0, 0.55],
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}
