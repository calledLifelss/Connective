import 'package:flutter/material.dart';

/// Connective visual language: warm charcoal, honey light, quiet luxury.
///
/// The interface should feel like a well-made object: deep espresso
/// surfaces, a single amber accent that behaves like warm light, cream
/// type, and motion that settles rather than announces itself. Every
/// spacing, radius and colour decision lives here.
class ConnectiveTheme {
  // Core surfaces — warm, never blue-black.
  static const Color background = Color(0xFF0B0A08);
  static const Color surface = Color(0xFF14110D);
  static const Color surfaceElevated = Color(0xFF1C1813);
  static const Color surfaceHigh = Color(0xFF241F18);
  static const Color border = Color(0xFF352D22);
  static const Color borderSubtle = Color(0xFF241F18);

  // Type: cream, warm grey, quiet metadata.
  static const Color textPrimary = Color(0xFFF7F1E6);
  static const Color textSecondary = Color(0xFFC3B6A3);
  static const Color textMuted = Color(0xFF958875);

  // Honey is the brand light: primary actions, selection, warmth.
  static const Color accent = Color(0xFFE9B15C);
  static const Color accentHover = Color(0xFFFFC978);
  static const Color accentDim = Color(0xFF3A2A16);
  static const Color onAccent = Color(0xFF201407);

  // Status colours stay distinguishable without shouting.
  static const Color success = Color(0xFF8FD7B5);
  static const Color warning = Color(0xFFE8B05A);
  static const Color danger = Color(0xFFE77C72);
  static const Color info = Color(0xFF8CB4D9);

  // Legacy aliases kept so call sites don't churn.
  static const Color surface2 = surfaceElevated;
  static const Color accentSoft = accentDim;

  static const double radius = 18;
  static const double radiusSmall = 12;
  static const double radiusLarge = 26;
  static const double pad = 22;
  static const double gap = 10;

  // Shared gradients. Amber light should feel diffused, not neon.
  static const LinearGradient honeyGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFFCE82), accent, Color(0xFFC9863E)],
  );

  static const LinearGradient panelGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF1E1913), Color(0xFF14110D)],
  );

  static const LinearGradient sidebarGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF16120E), Color(0xFF0E0C09)],
  );

  static ThemeData dark() {
    const scheme = ColorScheme.dark(
      primary: accent,
      onPrimary: onAccent,
      secondary: info,
      onSecondary: textPrimary,
      surface: background,
      onSurface: textPrimary,
      surfaceContainerHighest: surfaceElevated,
      error: danger,
      onError: textPrimary,
      outline: border,
      outlineVariant: borderSubtle,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      canvasColor: background,
      dividerColor: borderSubtle,
      splashFactory: InkRipple.splashFactory,
      visualDensity: VisualDensity.standard,
      textTheme: const TextTheme(
        displaySmall: TextStyle(
            fontSize: 34,
            height: 1.08,
            fontWeight: FontWeight.w700,
            letterSpacing: -1.0,
            color: textPrimary),
        headlineMedium: TextStyle(
            fontSize: 24,
            height: 1.15,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
            color: textPrimary),
        headlineSmall: TextStyle(
            fontSize: 18,
            height: 1.25,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
            color: textPrimary),
        titleLarge: TextStyle(
            fontSize: 16,
            height: 1.3,
            fontWeight: FontWeight.w600,
            color: textPrimary),
        titleMedium: TextStyle(
            fontSize: 14,
            height: 1.35,
            fontWeight: FontWeight.w600,
            color: textPrimary),
        titleSmall: TextStyle(
            fontSize: 13,
            height: 1.35,
            fontWeight: FontWeight.w600,
            color: textPrimary),
        bodyLarge: TextStyle(fontSize: 14, color: textPrimary, height: 1.5),
        bodyMedium: TextStyle(fontSize: 13, color: textPrimary, height: 1.5),
        bodySmall:
            TextStyle(fontSize: 12, color: textSecondary, height: 1.45),
        labelLarge: TextStyle(
            fontSize: 13, fontWeight: FontWeight.w600, color: textPrimary),
        labelMedium: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
            color: textSecondary),
        labelSmall: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.25,
            color: textMuted),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: const EdgeInsets.symmetric(vertical: 6),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: const BorderSide(color: border, width: 1),
        ),
      ),
      navigationRailTheme: const NavigationRailThemeData(
        backgroundColor: surface,
        selectedIconTheme: IconThemeData(color: accent, size: 20),
        unselectedIconTheme: IconThemeData(color: textSecondary, size: 20),
        selectedLabelTextStyle: TextStyle(color: textPrimary, fontSize: 12),
        unselectedLabelTextStyle:
            TextStyle(color: textSecondary, fontSize: 12),
      ),
      dividerTheme:
          const DividerThemeData(color: borderSubtle, thickness: 1, space: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceElevated,
        hintStyle: const TextStyle(color: textMuted, fontSize: 13),
        labelStyle: const TextStyle(color: textSecondary, fontSize: 13),
        floatingLabelStyle: const TextStyle(color: accent, fontSize: 13),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSmall),
          borderSide: const BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSmall),
          borderSide: const BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSmall),
          borderSide: const BorderSide(color: accent, width: 1.3),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSmall),
          borderSide: const BorderSide(color: danger),
        ),
      ),
      searchBarTheme: SearchBarThemeData(
        backgroundColor: WidgetStateProperty.all(surfaceElevated),
        overlayColor: WidgetStateProperty.all(Colors.transparent),
        side: WidgetStateProperty.resolveWith((states) => BorderSide(
            color: states.contains(WidgetState.focused)
                ? accent.withValues(alpha: 0.65)
                : border)),
        shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
        hintStyle:
            WidgetStateProperty.all(const TextStyle(color: textMuted, fontSize: 13)),
        textStyle:
            WidgetStateProperty.all(const TextStyle(color: textPrimary, fontSize: 13)),
        elevation: WidgetStateProperty.all(0),
        constraints: const BoxConstraints(minHeight: 44),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return const Color(0xFF2B251D);
            }
            if (states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.pressed)) {
              return accentHover;
            }
            return accent;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) return textMuted;
            return onAccent;
          }),
          textStyle: WidgetStateProperty.all(const TextStyle(
              fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 0.1)),
          padding: WidgetStateProperty.all(
              const EdgeInsets.symmetric(horizontal: 18, vertical: 13)),
          minimumSize: WidgetStateProperty.all(const Size(96, 42)),
          shape: WidgetStateProperty.all(RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radiusSmall))),
          elevation: WidgetStateProperty.all(0),
          shadowColor: WidgetStateProperty.all(accent.withValues(alpha: 0.25)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.all(textPrimary),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.hovered)) {
              return surfaceHigh;
            }
            return Colors.transparent;
          }),
          side: WidgetStateProperty.resolveWith((states) => BorderSide(
              color: states.contains(WidgetState.hovered)
                  ? accent.withValues(alpha: 0.55)
                  : border)),
          textStyle: WidgetStateProperty.all(const TextStyle(
              fontSize: 13, fontWeight: FontWeight.w600)),
          padding: WidgetStateProperty.all(
              const EdgeInsets.symmetric(horizontal: 15, vertical: 11)),
          shape: WidgetStateProperty.all(RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radiusSmall))),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) return textMuted;
            return accent;
          }),
          textStyle: WidgetStateProperty.all(const TextStyle(
              fontSize: 13, fontWeight: FontWeight.w600)),
          padding: WidgetStateProperty.all(
              const EdgeInsets.symmetric(horizontal: 10, vertical: 8)),
          shape: WidgetStateProperty.all(RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10))),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.hovered)) return accent;
            return textSecondary;
          }),
          iconSize: WidgetStateProperty.all(18),
          shape: WidgetStateProperty.all(RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10))),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return onAccent;
          return textSecondary;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return accent;
          return const Color(0xFF2C251C);
        }),
        trackOutlineColor:
            WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected)
                ? Colors.transparent
                : border),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return accent;
          return textMuted;
        }),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return accent;
          return Colors.transparent;
        }),
        checkColor: WidgetStateProperty.all(onAccent),
        side: const BorderSide(color: border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: accent,
        linearTrackColor: Color(0xFF2B251D),
        circularTrackColor: Color(0xFF2B251D),
        linearMinHeight: 5,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: surfaceHigh,
        contentTextStyle: const TextStyle(color: textPrimary, fontSize: 13),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusSmall),
          side: const BorderSide(color: border),
        ),
        behavior: SnackBarBehavior.floating,
        insetPadding: const EdgeInsets.all(18),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 24,
        shadowColor: Colors.black.withValues(alpha: 0.55),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: border),
        ),
        titleTextStyle: const TextStyle(
            color: textPrimary, fontSize: 17, fontWeight: FontWeight.w700),
        contentTextStyle: const TextStyle(
            color: textSecondary, fontSize: 13, height: 1.55),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surfaceHigh,
        surfaceTintColor: Colors.transparent,
        elevation: 18,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: border),
        ),
        textStyle: const TextStyle(color: textPrimary, fontSize: 13),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: surfaceHigh,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: border),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 18,
                offset: const Offset(0, 8)),
          ],
        ),
        textStyle: const TextStyle(color: textPrimary, fontSize: 12),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: textPrimary,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
            color: textPrimary, fontSize: 16, fontWeight: FontWeight.w700),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStateProperty.all(border),
        radius: const Radius.circular(999),
        thickness: WidgetStateProperty.all(6),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: accentDim,
        elevation: 0,
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: states.contains(WidgetState.selected)
                ? textPrimary
                : textMuted)),
        iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
            size: 21,
            color: states.contains(WidgetState.selected)
                ? accent
                : textMuted)),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: surface,
        selectedItemColor: accent,
        unselectedItemColor: textMuted,
        selectedLabelStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
        unselectedLabelStyle: TextStyle(fontSize: 11),
        type: BottomNavigationBarType.fixed,
        elevation: 0,
      ),
    );
  }

  static String rate(int bps) {
    if (bps <= 0) return '—';
    if (bps < 1024) return '$bps B/s';
    if (bps < 1024 * 1024) return '${(bps / 1024).toStringAsFixed(1)} KB/s';
    return '${(bps / 1048576).toStringAsFixed(1)} MB/s';
  }

  static String total(int bytes) {
    if (bytes <= 0) return '—';
    if (bytes < 1048576) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    if (bytes < 1073741824) {
      return '${(bytes / 1048576).toStringAsFixed(1)} MB';
    }
    return '${(bytes / 1073741824).toStringAsFixed(2)} GB';
  }

  static String duration(int ms) {
    if (ms <= 0) return '—';
    final s = ms ~/ 1000;
    final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
    if (h > 0) return '${h}h ${m}m';
    if (m > 0) return '${m}m ${sec}s';
    return '${sec}s';
  }
}