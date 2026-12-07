import 'package:flutter/material.dart';

/// Connective design tokens and theme wiring.
///
/// The visual language is a calm, compact, native-feeling desktop utility:
/// neutral surfaces, soft corners, a single blue accent for selection and
/// primary actions, and semantic status colours. Everything here is derived
/// from the design spec's token tables.
///
/// `ConnectiveTheme` is a [ThemeExtension] so screens can read tokens with
/// `ConnectiveTheme.of(context)` and stay theme-aware (light/dark).
class ConnectiveTheme extends ThemeExtension<ConnectiveTheme> {
  // ---------------------------------------------------------------------------
  // Design tokens (spec section 1)
  //
  // The public token getters live in the `ConnectiveThemeTokens` extension at
  // the bottom of this file. They are declared as private fields here because
  // Dart forbids a static member and an instance member sharing a name, and
  // the legacy compatibility statics below must keep their historical names
  // (surface, border, textPrimary, accent, ...). The extension keeps the
  // instance API (`theme.surface`) identical to a regular final field.
  // ---------------------------------------------------------------------------

  final Color _bg;
  final Color _sidebar;
  final Color _surface;
  final Color _surfaceHover;
  final Color _surfacePressed;
  final Color _border;
  final Color _divider;
  final Color _textPrimary;
  final Color _textSecondary;
  final Color _textTertiary;
  final Color _accent;
  final Color _accentHover;
  final Color _accentPressed;
  final Color _accentTint;
  final Color _onAccent;
  final Color _success;
  final Color _successTint;
  final Color _warning;
  final Color _warningTint;
  final Color _warningBorder;
  final Color _danger;
  final Color _dangerTint;
  final Color _neutralChip;
  final Color _favorite;
  final Color _chartDown;
  final Color _chartUp;
  final Color _scrim;
  final Color _switchOff;

  const ConnectiveTheme._({
    required Color bg,
    required Color sidebar,
    required Color surface,
    required Color surfaceHover,
    required Color surfacePressed,
    required Color border,
    required Color divider,
    required Color textPrimary,
    required Color textSecondary,
    required Color textTertiary,
    required Color accent,
    required Color accentHover,
    required Color accentPressed,
    required Color accentTint,
    required Color onAccent,
    required Color success,
    required Color successTint,
    required Color warning,
    required Color warningTint,
    required Color warningBorder,
    required Color danger,
    required Color dangerTint,
    required Color neutralChip,
    required Color favorite,
    required Color chartDown,
    required Color chartUp,
    required Color scrim,
    required Color switchOff,
  })  : _bg = bg,
        _sidebar = sidebar,
        _surface = surface,
        _surfaceHover = surfaceHover,
        _surfacePressed = surfacePressed,
        _border = border,
        _divider = divider,
        _textPrimary = textPrimary,
        _textSecondary = textSecondary,
        _textTertiary = textTertiary,
        _accent = accent,
        _accentHover = accentHover,
        _accentPressed = accentPressed,
        _accentTint = accentTint,
        _onAccent = onAccent,
        _success = success,
        _successTint = successTint,
        _warning = warning,
        _warningTint = warningTint,
        _warningBorder = warningBorder,
        _danger = danger,
        _dangerTint = dangerTint,
        _neutralChip = neutralChip,
        _favorite = favorite,
        _chartDown = chartDown,
        _chartUp = chartUp,
        _scrim = scrim,
        _switchOff = switchOff;

  /// Soft light theme — cool grey.
  factory ConnectiveTheme.light() {
    return const ConnectiveTheme._(
      bg: Color(0xFFF5F6F8),
      sidebar: Color(0xFFEEF0F3),
      surface: Color(0xFFFFFFFF),
      surfaceHover: Color(0xFFF6F7F9),
      surfacePressed: Color(0xFFEEF0F3),
      border: Color(0xFFE2E5EA),
      divider: Color(0xFFECEEF2),
      textPrimary: Color(0xFF1B1F27),
      textSecondary: Color(0xFF5B6472),
      textTertiary: Color(0xFF8A93A1),
      accent: Color(0xFF2F6FEB),
      accentHover: Color(0xFF2A63D4),
      accentPressed: Color(0xFF2458BC),
      accentTint: Color(0xFFE8F0FD),
      onAccent: Color(0xFFFFFFFF),
      success: Color(0xFF1E8E5A),
      successTint: Color(0xFFE4F4EC),
      warning: Color(0xFF9A6A12),
      warningTint: Color(0xFFFBF1DC),
      warningBorder: Color(0xFFF0DDB0),
      danger: Color(0xFFC93C3C),
      dangerTint: Color(0xFFFBE8E8),
      neutralChip: Color(0xFFEEF0F3),
      favorite: Color(0xFFE0A526),
      chartDown: Color(0xFF2F6FEB),
      chartUp: Color(0xFF0E9F8E),
      scrim: Color(0x66000000),
      switchOff: Color(0xFFC9CED6),
    );
  }

  /// Soft dark theme — graphite.
  factory ConnectiveTheme.dark() {
    return const ConnectiveTheme._(
      bg: Color(0xFF15171B),
      sidebar: Color(0xFF1A1D22),
      surface: Color(0xFF1E2227),
      surfaceHover: Color(0xFF242930),
      surfacePressed: Color(0xFF2A2F37),
      border: Color(0xFF2E333B),
      divider: Color(0xFF272B32),
      textPrimary: Color(0xFFE8EAEE),
      textSecondary: Color(0xFFA3ABB8),
      textTertiary: Color(0xFF727A88),
      accent: Color(0xFF5B8DEF),
      accentHover: Color(0xFF6F9BF2),
      accentPressed: Color(0xFF4A7BDD),
      accentTint: Color(0xFF1F2D4A),
      onAccent: Color(0xFF0F1420),
      success: Color(0xFF4CC38A),
      successTint: Color(0xFF1A2E25),
      warning: Color(0xFFE0B050),
      warningTint: Color(0xFF33291A),
      warningBorder: Color(0xFF4A3B20),
      danger: Color(0xFFEE7272),
      dangerTint: Color(0xFF35201F),
      neutralChip: Color(0xFF2A2F37),
      favorite: Color(0xFFE0B050),
      chartDown: Color(0xFF5B8DEF),
      chartUp: Color(0xFF3CC3B0),
      scrim: Color(0x8C000000),
      switchOff: Color(0xFF3A404A),
    );
  }

  // ---------------------------------------------------------------------------
  // Radii (spec section 1)
  // ---------------------------------------------------------------------------

  static const double rXxs = 3;
  static const double rCheck = 5;
  static const double rXs = 6;
  static const double rSm = 8;
  static const double rFocus = 9;
  static const double rMd = 10;
  static const double rLg = 14;
  static const double rXl = 16;
  static const double rPill = 999;

  /// Fully transparent, so no widget file needs a raw colour literal.
  static const Color transparent = Color(0x00000000);

  /// Neutral shade for hairlines drawn over photographic content (flags),
  /// where a palette colour would not stay neutral in both themes.
  static const Color photoBorder = Color(0xFF000000);

  /// Focus ring geometry (spec section 1): 2px accent at 45% alpha, offset 2.
  static const double focusRingWidth = 2;
  static const double focusRingOffset = 2;

  // ---------------------------------------------------------------------------
  // Spacing scale: 4px base (spec section 1)
  // ---------------------------------------------------------------------------

  static const double s1 = 1;
  static const double s2 = 2;
  static const double s3 = 3;
  static const double s4 = 4;
  static const double s5 = 5;
  static const double s6 = 6;
  static const double s7 = 7;
  static const double s8 = 8;
  static const double s9 = 9;
  static const double s10 = 10;
  static const double s11 = 11;
  static const double s12 = 12;
  static const double s13 = 13;
  static const double s14 = 14;
  static const double s15 = 15;
  static const double s16 = 16;
  static const double s18 = 18;
  static const double s20 = 20;
  static const double s24 = 24;
  static const double s28 = 28;
  static const double s32 = 32;
  static const double s36 = 36;

  // ---------------------------------------------------------------------------
  // Type scale (logical pixels). Widgets must not hard-code font sizes; use
  // these constants, or a semantic text style from the getters below.
  // ---------------------------------------------------------------------------

  static const double fs0 = 0;
  static const double fs10 = 10;
  static const double fs10_5 = 10.5;
  static const double fs11 = 11;
  static const double fs11_5 = 11.5;
  static const double fs12 = 12;
  static const double fs12_5 = 12.5;
  static const double fs13 = 13;
  static const double fs13_5 = 13.5;
  static const double fs14 = 14;
  static const double fs15 = 15;
  static const double fs16 = 16;
  static const double fs18 = 18;
  static const double fs20 = 20;
  static const double fs22 = 22;

  // ---------------------------------------------------------------------------
  // Layout metrics shared by the shell and pages (spec sections 0 and 2).
  // ---------------------------------------------------------------------------

  static const double sidebarWidth = 208;
  static const double contentMaxWidth = 840;
  static const double pagePadH = 24;
  static const double pagePadTop = 20;

  // ---------------------------------------------------------------------------
  // Typography (spec section 1)
  // ---------------------------------------------------------------------------

  static const String _textFamily = 'Adwaita Sans';
  static const List<String> _textFallback = <String>[
    'Cantarell',
    'Red Hat Text',
    'Vazirmatn',
    // Server names carry ⭐ / ♾️ markers that must draw on Linux and in
    // headless goldens; the colour-emoji face supplies those glyphs.
    'Noto Color Emoji',
  ];
  static const String _monoFamily = 'JetBrains Mono';
  static const List<String> _monoFallback = <String>['Adwaita Mono'];

  TextStyle _style({
    required double size,
    required FontWeight weight,
    double? height,
    Color? color,
    bool mono = false,
    bool tabular = false,
  }) {
    return TextStyle(
      fontSize: size,
      fontWeight: weight,
      height: height,
      color: color,
      fontFamily: mono ? _monoFamily : _textFamily,
      fontFamilyFallback: mono ? _monoFallback : _textFallback,
      fontFeatures:
          tabular ? const <FontFeature>[FontFeature.tabularFigures()] : null,
    );
  }

  TextStyle get pageTitle => _style(
        size: 20,
        weight: FontWeight.w600,
        height: 28 / 20,
        color: _textPrimary,
      );

  TextStyle get sectionLabel => _style(
        size: 12,
        weight: FontWeight.w600,
        height: 16 / 12,
        color: _textSecondary,
      );

  TextStyle get rowTitle => _style(
        size: 13,
        weight: FontWeight.w500,
        height: 18 / 13,
        color: _textPrimary,
      );

  TextStyle get body => _style(
        size: 13,
        weight: FontWeight.w400,
        height: 18 / 13,
        color: _textPrimary,
      );

  TextStyle get caption => _style(
        size: 12,
        weight: FontWeight.w400,
        height: 16 / 12,
        color: _textSecondary,
      );

  TextStyle get statValue => _style(
        size: 18,
        weight: FontWeight.w600,
        height: 24 / 18,
        color: _textPrimary,
        tabular: true,
      );

  TextStyle get statusTitle => _style(
        size: 18,
        weight: FontWeight.w600,
        height: 24 / 18,
        color: _textPrimary,
      );

  TextStyle get chipText => _style(
        size: 11.5,
        weight: FontWeight.w500,
      );

  TextStyle get logText => _style(
        size: 12,
        weight: FontWeight.w400,
        color: _textPrimary,
        mono: true,
      );

  TextStyle get buttonText => _style(
        size: 13,
        weight: FontWeight.w500,
      );

  // ---------------------------------------------------------------------------
  // ThemeExtension plumbing
  // ---------------------------------------------------------------------------

  static ConnectiveTheme of(BuildContext context) {
    final theme = Theme.of(context);
    // The desktop app always installs the extension, but widget tests and
    // isolated previews may mount a bare MaterialApp. Fall back to the
    // matching palette instead of crashing so shared widgets stay usable.
    return theme.extension<ConnectiveTheme>() ??
        (theme.brightness == Brightness.dark
            ? ConnectiveTheme.dark()
            : ConnectiveTheme.light());
  }

  @override
  ConnectiveTheme copyWith({
    Color? bg,
    Color? sidebar,
    Color? surface,
    Color? surfaceHover,
    Color? surfacePressed,
    Color? border,
    Color? divider,
    Color? textPrimary,
    Color? textSecondary,
    Color? textTertiary,
    Color? accent,
    Color? accentHover,
    Color? accentPressed,
    Color? accentTint,
    Color? onAccent,
    Color? success,
    Color? successTint,
    Color? warning,
    Color? warningTint,
    Color? warningBorder,
    Color? danger,
    Color? dangerTint,
    Color? neutralChip,
    Color? favorite,
    Color? chartDown,
    Color? chartUp,
    Color? scrim,
    Color? switchOff,
  }) {
    return ConnectiveTheme._(
      bg: bg ?? _bg,
      sidebar: sidebar ?? _sidebar,
      surface: surface ?? _surface,
      surfaceHover: surfaceHover ?? _surfaceHover,
      surfacePressed: surfacePressed ?? _surfacePressed,
      border: border ?? _border,
      divider: divider ?? _divider,
      textPrimary: textPrimary ?? _textPrimary,
      textSecondary: textSecondary ?? _textSecondary,
      textTertiary: textTertiary ?? _textTertiary,
      accent: accent ?? _accent,
      accentHover: accentHover ?? _accentHover,
      accentPressed: accentPressed ?? _accentPressed,
      accentTint: accentTint ?? _accentTint,
      onAccent: onAccent ?? _onAccent,
      success: success ?? _success,
      successTint: successTint ?? _successTint,
      warning: warning ?? _warning,
      warningTint: warningTint ?? _warningTint,
      warningBorder: warningBorder ?? _warningBorder,
      danger: danger ?? _danger,
      dangerTint: dangerTint ?? _dangerTint,
      neutralChip: neutralChip ?? _neutralChip,
      favorite: favorite ?? _favorite,
      chartDown: chartDown ?? _chartDown,
      chartUp: chartUp ?? _chartUp,
      scrim: scrim ?? _scrim,
      switchOff: switchOff ?? _switchOff,
    );
  }

  @override
  ConnectiveTheme lerp(covariant ConnectiveTheme? other, double t) {
    if (other == null) return this;
    return ConnectiveTheme._(
      bg: Color.lerp(_bg, other._bg, t)!,
      sidebar: Color.lerp(_sidebar, other._sidebar, t)!,
      surface: Color.lerp(_surface, other._surface, t)!,
      surfaceHover: Color.lerp(_surfaceHover, other._surfaceHover, t)!,
      surfacePressed: Color.lerp(_surfacePressed, other._surfacePressed, t)!,
      border: Color.lerp(_border, other._border, t)!,
      divider: Color.lerp(_divider, other._divider, t)!,
      textPrimary: Color.lerp(_textPrimary, other._textPrimary, t)!,
      textSecondary: Color.lerp(_textSecondary, other._textSecondary, t)!,
      textTertiary: Color.lerp(_textTertiary, other._textTertiary, t)!,
      accent: Color.lerp(_accent, other._accent, t)!,
      accentHover: Color.lerp(_accentHover, other._accentHover, t)!,
      accentPressed: Color.lerp(_accentPressed, other._accentPressed, t)!,
      accentTint: Color.lerp(_accentTint, other._accentTint, t)!,
      onAccent: Color.lerp(_onAccent, other._onAccent, t)!,
      success: Color.lerp(_success, other._success, t)!,
      successTint: Color.lerp(_successTint, other._successTint, t)!,
      warning: Color.lerp(_warning, other._warning, t)!,
      warningTint: Color.lerp(_warningTint, other._warningTint, t)!,
      warningBorder: Color.lerp(_warningBorder, other._warningBorder, t)!,
      danger: Color.lerp(_danger, other._danger, t)!,
      dangerTint: Color.lerp(_dangerTint, other._dangerTint, t)!,
      neutralChip: Color.lerp(_neutralChip, other._neutralChip, t)!,
      favorite: Color.lerp(_favorite, other._favorite, t)!,
      chartDown: Color.lerp(_chartDown, other._chartDown, t)!,
      chartUp: Color.lerp(_chartUp, other._chartUp, t)!,
      scrim: Color.lerp(_scrim, other._scrim, t)!,
      switchOff: Color.lerp(_switchOff, other._switchOff, t)!,
    );
  }

  // ---------------------------------------------------------------------------
  // ThemeData builders
  // ---------------------------------------------------------------------------

  static ThemeData buildLightTheme() =>
      _build(ConnectiveTheme.light(), Brightness.light);

  static ThemeData buildDarkTheme() =>
      _build(ConnectiveTheme.dark(), Brightness.dark);

  static ThemeData _build(ConnectiveTheme t, Brightness brightness) {
    final scheme = brightness == Brightness.dark
        ? ColorScheme.dark(
            primary: t.accent,
            onPrimary: t.onAccent,
            secondary: t.accent,
            onSecondary: t.onAccent,
            surface: t.surface,
            onSurface: t.textPrimary,
            surfaceContainerHighest: t.surfaceHover,
            error: t.danger,
            onError: t.onAccent,
            outline: t.border,
            outlineVariant: t.divider,
          )
        : ColorScheme.light(
            primary: t.accent,
            onPrimary: t.onAccent,
            secondary: t.accent,
            onSecondary: t.onAccent,
            surface: t.surface,
            onSurface: t.textPrimary,
            surfaceContainerHighest: t.surfaceHover,
            error: t.danger,
            onError: t.onAccent,
            outline: t.border,
            outlineVariant: t.divider,
          );

    const buttonTextStyle = TextStyle(
      fontSize: fs13,
      fontWeight: FontWeight.w500,
      fontFamily: _textFamily,
      fontFamilyFallback: _textFallback,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: _textFamily,
      fontFamilyFallback: _textFallback,
      scaffoldBackgroundColor: t.bg,
      canvasColor: t.bg,
      extensions: <ThemeExtension<dynamic>>[t],
      splashFactory: NoSplash.splashFactory,
      dividerColor: t.divider,
      hoverColor: t.surfaceHover,
      highlightColor: t.surfacePressed,
      visualDensity: VisualDensity.standard,
      iconTheme: IconThemeData(color: t.textSecondary, size: 18),
      textTheme: TextTheme(
        titleLarge: t.pageTitle,
        titleMedium: t.rowTitle,
        titleSmall: t.rowTitle,
        bodyLarge: t.body,
        bodyMedium: t.body,
        bodySmall: t.caption,
        labelLarge: t.buttonText,
        labelMedium: t.chipText,
        labelSmall: t.caption,
      ),
      dividerTheme: DividerThemeData(
        color: t.divider,
        thickness: 1,
        space: 1,
      ),
      cardTheme: CardThemeData(
        color: t.surface,
        elevation: 0,
        margin: const EdgeInsets.symmetric(vertical: s6),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(rLg),
          side: BorderSide(color: t.border, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: t.surface,
        isDense: true,
        hintStyle: TextStyle(
          color: t.textTertiary,
          fontSize: fs13,
          fontFamily: _textFamily,
          fontFamilyFallback: _textFallback,
        ),
        labelStyle: TextStyle(
          color: t.textSecondary,
          fontSize: fs13,
          fontFamily: _textFamily,
          fontFamilyFallback: _textFallback,
        ),
        floatingLabelStyle: TextStyle(
          color: t.accent,
          fontSize: fs13,
          fontFamily: _textFamily,
          fontFamilyFallback: _textFallback,
        ),
        errorStyle: TextStyle(
          color: t.danger,
          fontSize: fs12,
          fontFamily: _textFamily,
          fontFamilyFallback: _textFallback,
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: s12, vertical: s12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(rMd),
          borderSide: BorderSide(color: t.border, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(rMd),
          borderSide: BorderSide(color: t.border, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(rMd),
          borderSide: BorderSide(color: t.accent, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(rMd),
          borderSide: BorderSide(color: t.danger, width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(rMd),
          borderSide: BorderSide(color: t.danger, width: 1.5),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(rMd),
          borderSide: BorderSide(
            color: t.border.withValues(alpha: 0.45),
            width: 1,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return t.accent.withValues(alpha: 0.45);
            }
            if (states.contains(WidgetState.pressed)) return t.accentPressed;
            if (states.contains(WidgetState.hovered)) return t.accentHover;
            return t.accent;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return t.onAccent.withValues(alpha: 0.45);
            }
            return t.onAccent;
          }),
          overlayColor: WidgetStateProperty.all(Colors.transparent),
          elevation: WidgetStateProperty.all(0),
          shadowColor: WidgetStateProperty.all(Colors.transparent),
          textStyle: WidgetStateProperty.all(buttonTextStyle),
          padding: WidgetStateProperty.all(
            const EdgeInsets.symmetric(horizontal: s14, vertical: s8),
          ),
          minimumSize: WidgetStateProperty.all(const Size(0, 36)),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(rMd)),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return t.textTertiary.withValues(alpha: 0.45);
            }
            return t.textPrimary;
          }),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return t.surface.withValues(alpha: 0.45);
            }
            if (states.contains(WidgetState.pressed)) return t.surfacePressed;
            if (states.contains(WidgetState.hovered)) return t.surfaceHover;
            return t.surface;
          }),
          overlayColor: WidgetStateProperty.all(Colors.transparent),
          side: WidgetStateProperty.resolveWith((states) {
            return BorderSide(
              color: states.contains(WidgetState.disabled)
                  ? t.border.withValues(alpha: 0.45)
                  : t.border,
              width: 1,
            );
          }),
          elevation: WidgetStateProperty.all(0),
          textStyle: WidgetStateProperty.all(buttonTextStyle),
          padding: WidgetStateProperty.all(
            const EdgeInsets.symmetric(horizontal: s14, vertical: s8),
          ),
          minimumSize: WidgetStateProperty.all(const Size(0, 36)),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(rMd)),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return t.textTertiary.withValues(alpha: 0.45);
            }
            if (states.contains(WidgetState.hovered)) return t.accentHover;
            return t.accent;
          }),
          overlayColor: WidgetStateProperty.all(Colors.transparent),
          elevation: WidgetStateProperty.all(0),
          textStyle: WidgetStateProperty.all(buttonTextStyle),
          padding: WidgetStateProperty.all(
            const EdgeInsets.symmetric(horizontal: s8, vertical: s8),
          ),
          minimumSize: WidgetStateProperty.all(const Size(0, 36)),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(rMd)),
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return t.textTertiary.withValues(alpha: 0.45);
            }
            if (states.contains(WidgetState.hovered)) return t.textPrimary;
            return t.textSecondary;
          }),
          overlayColor: WidgetStateProperty.all(Colors.transparent),
          iconSize: WidgetStateProperty.all(18),
          minimumSize: WidgetStateProperty.all(const Size(32, 32)),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(rSm)),
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return t.textTertiary.withValues(alpha: 0.45);
          }
          if (states.contains(WidgetState.selected)) return t.onAccent;
          return t.surface;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return t.switchOff.withValues(alpha: 0.45);
          }
          if (states.contains(WidgetState.selected)) return t.accent;
          return t.switchOff;
        }),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
        overlayColor: WidgetStateProperty.all(Colors.transparent),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return t.textTertiary.withValues(alpha: 0.45);
          }
          if (states.contains(WidgetState.selected)) return t.accent;
          return t.textTertiary;
        }),
        overlayColor: WidgetStateProperty.all(Colors.transparent),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return t.textTertiary.withValues(alpha: 0.45);
          }
          if (states.contains(WidgetState.selected)) return t.accent;
          return Colors.transparent;
        }),
        checkColor: WidgetStateProperty.all(t.onAccent),
        side: BorderSide(color: t.border, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(rCheck)),
        overlayColor: WidgetStateProperty.all(Colors.transparent),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: t.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shadowColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(rXl),
          side: BorderSide(color: t.border, width: 1),
        ),
        titleTextStyle: TextStyle(
          color: t.textPrimary,
          fontSize: fs16,
          fontWeight: FontWeight.w600,
          fontFamily: _textFamily,
          fontFamilyFallback: _textFallback,
        ),
        contentTextStyle: TextStyle(
          color: t.textSecondary,
          fontSize: fs13,
          height: 18 / 13,
          fontFamily: _textFamily,
          fontFamilyFallback: _textFallback,
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: t.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shadowColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(rMd),
          side: BorderSide(color: t.border, width: 1),
        ),
        textStyle: TextStyle(
          color: t.textPrimary,
          fontSize: fs13,
          fontFamily: _textFamily,
          fontFamilyFallback: _textFallback,
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: BorderRadius.circular(rPill),
          border: Border.all(color: t.border, width: 1),
        ),
        textStyle: TextStyle(
          color: t.textPrimary,
          fontSize: fs12,
          fontFamily: _textFamily,
          fontFamilyFallback: _textFallback,
        ),
        padding: const EdgeInsets.symmetric(horizontal: s8, vertical: s4),
        waitDuration: ConnectiveMotion.tooltipWait,
        exitDuration: ConnectiveMotion.tooltipFade,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: t.accent,
        linearTrackColor: t.neutralChip,
        circularTrackColor: t.neutralChip,
        linearMinHeight: 4,
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStateProperty.all(t.border),
        radius: const Radius.circular(rPill),
        thickness: WidgetStateProperty.all(6),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: t.surface,
        contentTextStyle: TextStyle(
          color: t.textPrimary,
          fontSize: fs13,
          fontFamily: _textFamily,
          fontFamilyFallback: _textFallback,
        ),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(rMd),
          side: BorderSide(color: t.border, width: 1),
        ),
        behavior: SnackBarBehavior.floating,
        insetPadding: const EdgeInsets.all(s16),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: t.textPrimary,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: t.textPrimary,
          fontSize: fs16,
          fontWeight: FontWeight.w600,
          fontFamily: _textFamily,
          fontFamilyFallback: _textFallback,
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: t.sidebar,
        selectedIconTheme: IconThemeData(color: t.accent, size: 18),
        unselectedIconTheme: IconThemeData(color: t.textSecondary, size: 18),
        selectedLabelTextStyle: TextStyle(
          color: t.accent,
          fontSize: fs13,
          fontWeight: FontWeight.w500,
          fontFamily: _textFamily,
          fontFamilyFallback: _textFallback,
        ),
        unselectedLabelTextStyle: TextStyle(
          color: t.textSecondary,
          fontSize: fs13,
          fontWeight: FontWeight.w500,
          fontFamily: _textFamily,
          fontFamilyFallback: _textFallback,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: t.sidebar,
        indicatorColor: t.accentTint,
        elevation: 0,
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          return TextStyle(
            fontSize: fs11,
            fontWeight: FontWeight.w500,
            color: states.contains(WidgetState.selected)
                ? t.accent
                : t.textSecondary,
            fontFamily: _textFamily,
            fontFamilyFallback: _textFallback,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          return IconThemeData(
            size: 18,
            color: states.contains(WidgetState.selected)
                ? t.accent
                : t.textSecondary,
          );
        }),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: t.sidebar,
        selectedItemColor: t.accent,
        unselectedItemColor: t.textSecondary,
        selectedLabelStyle: const TextStyle(
          fontSize: fs11,
          fontWeight: FontWeight.w500,
        ),
        unselectedLabelStyle: const TextStyle(fontSize: fs11),
        type: BottomNavigationBarType.fixed,
        elevation: 0,
      ),
      searchBarTheme: SearchBarThemeData(
        backgroundColor: WidgetStateProperty.all(t.surface),
        overlayColor: WidgetStateProperty.all(Colors.transparent),
        side: WidgetStateProperty.resolveWith((states) {
          return BorderSide(
            color: states.contains(WidgetState.focused) ? t.accent : t.border,
            width: states.contains(WidgetState.focused) ? 1.5 : 1,
          );
        }),
        shape: WidgetStateProperty.all(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(rMd)),
        ),
        hintStyle: WidgetStateProperty.all(
          TextStyle(
            color: t.textTertiary,
            fontSize: fs13,
            fontFamily: _textFamily,
            fontFamilyFallback: _textFallback,
          ),
        ),
        textStyle: WidgetStateProperty.all(
          TextStyle(
            color: t.textPrimary,
            fontSize: fs13,
            fontFamily: _textFamily,
            fontFamilyFallback: _textFallback,
          ),
        ),
        elevation: WidgetStateProperty.all(0),
        constraints: const BoxConstraints(minHeight: 36),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Legacy compatibility aliases.
  //
  // legacy-compat, do not use in new code. They exist only so older screens
  // keep compiling while they are migrated to `ConnectiveTheme.of(context)`.
  // ---------------------------------------------------------------------------

  // Legacy surfaces — re-pointed at the spec's dark values.
  static const Color background = Color(0xFF15171B);
  static const Color surface = Color(0xFF1E2227);
  static const Color surfaceElevated = Color(0xFF242930);
  static const Color surfaceHigh = Color(0xFF2A2F37);
  static const Color border = Color(0xFF2E333B);
  static const Color borderSubtle = Color(0xFF272B32);

  // Legacy type colours.
  static const Color textPrimary = Color(0xFFE8EAEE);
  static const Color textSecondary = Color(0xFFA3ABB8);
  static const Color textMuted = Color(0xFF727A88);

  // Legacy accent and status colours.
  static const Color accent = Color(0xFF5B8DEF);
  static const Color accentHover = Color(0xFF6F9BF2);
  static const Color accentDim = Color(0xFF1F2D4A);
  static const Color onAccent = Color(0xFF0F1420);
  static const Color success = Color(0xFF4CC38A);
  static const Color warning = Color(0xFFE0B050);
  static const Color danger = Color(0xFFEE7272);
  static const Color info = Color(0xFF5B8DEF);

  // Legacy aliases kept so call sites don't churn.
  static const Color surface2 = surfaceElevated;
  static const Color accentSoft = accentDim;

  static const double radius = 14;
  static const double radiusSmall = 8;
  static const double radiusLarge = 16;
  static const double pad = 22;
  static const double gap = 10;

  // ---------------------------------------------------------------------------
  // Formatting helpers
  // ---------------------------------------------------------------------------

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

/// Public instance accessors for [ConnectiveTheme]'s colour tokens.
///
/// These live in an extension because the legacy static compatibility aliases
/// (`ConnectiveTheme.surface`, `ConnectiveTheme.accent`, ...) occupy the same
/// names inside the class. Instance access (`theme.surface`) resolves here and
/// static access (`ConnectiveTheme.surface`) resolves to the legacy constant.
extension ConnectiveThemeTokens on ConnectiveTheme {
  Color get bg => _bg;
  Color get sidebar => _sidebar;
  Color get surface => _surface;
  Color get surfaceHover => _surfaceHover;
  Color get surfacePressed => _surfacePressed;
  Color get border => _border;
  Color get divider => _divider;
  Color get textPrimary => _textPrimary;
  Color get textSecondary => _textSecondary;
  Color get textTertiary => _textTertiary;
  Color get accent => _accent;
  Color get accentHover => _accentHover;
  Color get accentPressed => _accentPressed;
  Color get accentTint => _accentTint;
  Color get onAccent => _onAccent;
  Color get success => _success;
  Color get successTint => _successTint;
  Color get warning => _warning;
  Color get warningTint => _warningTint;
  Color get warningBorder => _warningBorder;
  Color get danger => _danger;
  Color get dangerTint => _dangerTint;
  Color get neutralChip => _neutralChip;
  Color get favorite => _favorite;
  Color get chartDown => _chartDown;
  Color get chartUp => _chartUp;
  Color get scrim => _scrim;
  Color get switchOff => _switchOff;

  /// Keyboard focus ring: accent at 45% alpha (spec section 1).
  Color get focusRing => _accent.withValues(alpha: 0.45);

}

/// Motion tokens (spec section 9.1 and 9.2). Every duration and curve used by
/// the UI lives here so no screen hard-codes one. Call [ConnectiveMotion.dur]
/// to collapse a duration to zero when the platform asks for reduced motion.
class ConnectiveMotion {
  // 9.1 base scale.
  static const Duration fast = Duration(milliseconds: 120);
  static const Duration base = Duration(milliseconds: 180);
  static const Duration slow = Duration(milliseconds: 240);

  static const Curve standard = Cubic(0.2, 0.0, 0.0, 1.0);
  static const Curve enter = Cubic(0.05, 0.7, 0.1, 1.0);
  static const Curve exit = Cubic(0.3, 0.0, 0.8, 0.15);

  static const SpringDescription spring =
      SpringDescription(mass: 1, stiffness: 500, damping: 44.7);

  // Power button and status.
  static const Duration press = Duration(milliseconds: 90);
  static const Duration pressRelease = Duration(milliseconds: 120);
  static const Duration powerColor = Duration(milliseconds: 220);
  static const Duration iconSwap = Duration(milliseconds: 150);
  static const Duration ringFade = Duration(milliseconds: 120);
  static const Duration connectingRing = Duration(milliseconds: 1100);
  static const Duration ripple = Duration(milliseconds: 500);
  static const Duration failureCrossFade = Duration(milliseconds: 200);
  static const Duration statusSwitch = Duration(milliseconds: 160);
  static const Duration chipColor = Duration(milliseconds: 200);

  // Stats, chart and screens.
  static const Duration statTween = Duration(milliseconds: 400);
  static const Duration chartGlide = Duration(milliseconds: 1000);
  static const Duration chartPeak = Duration(milliseconds: 300);
  static const Duration pageEnter = Duration(milliseconds: 200);
  static const Duration pageExit = Duration(milliseconds: 100);
  static const Duration sidebarPill = Duration(milliseconds: 200);

  // Lists and selection.
  static const Duration listEntrance = Duration(milliseconds: 420);
  static const Duration listRow = Duration(milliseconds: 180);
  static const Duration listStagger = Duration(milliseconds: 24);
  static const Duration filterSwitch = Duration(milliseconds: 120);
  static const Duration selection = Duration(milliseconds: 150);
  static const Duration radio = Duration(milliseconds: 140);
  static const Duration connectedChip = Duration(milliseconds: 120);
  static const Duration helperSwitch = Duration(milliseconds: 150);

  // Groups, dialogs and controls.
  static const Duration expand = Duration(milliseconds: 200);
  static const Duration expandChildren = Duration(milliseconds: 160);
  static const Duration expandDelay = Duration(milliseconds: 40);
  static const Duration chevron = Duration(milliseconds: 180);
  static const Duration quota = Duration(milliseconds: 400);
  static const Duration refresh = Duration(milliseconds: 800);
  static const Duration dialogScrim = Duration(milliseconds: 150);
  static const Duration dialogEnter = Duration(milliseconds: 200);
  static const Duration dialogExit = Duration(milliseconds: 120);
  static const Duration validation = Duration(milliseconds: 150);
  static const Duration switchThumb = Duration(milliseconds: 160);
  static const Duration checkbox = Duration(milliseconds: 120);

  // Banners, sticky bar, updates, logs and chrome.
  static const Duration bannerExpand = Duration(milliseconds: 220);
  static const Duration bannerFade = Duration(milliseconds: 160);
  static const Duration stickyBar = Duration(milliseconds: 160);
  static const Duration updateSwitch = Duration(milliseconds: 150);
  static const Duration checkDraw = Duration(milliseconds: 180);
  static const Duration logPulse = Duration(milliseconds: 2000);
  static const Duration logRow = Duration(milliseconds: 120);
  static const Duration hover = Duration(milliseconds: 100);
  static const Duration focusRing = Duration(milliseconds: 100);
  static const Duration tooltipWait = Duration(milliseconds: 500);
  static const Duration tooltipFade = Duration(milliseconds: 100);
  static const Duration themeSwitch = Duration(milliseconds: 200);
  static const Duration scroll = Duration(milliseconds: 350);
  static const Duration progressFill = Duration(milliseconds: 340);

  /// Curves used by incidental motion (scrolling, progress, stats) that is not
  /// part of the 9.2 choreography but must still come from the motion class.
  static const Curve scrollCurve = Curves.easeOutCubic;
  static const Curve progressCurve = Curves.easeOutCubic;
  static const Curve logPulseCurve = Curves.easeInOut;
  static const Curve statCurve = Curves.easeOut;
  static const Curve linear = Curves.linear;

  // Distances (logical pixels) and scale factors for the motion choreography.
  static const double pageSlide = 6;
  static const double stickySlide = 6;
  static const double listRise = 8;
  static const double statusSlide = 4;
  static const double dialogScale = 0.97;
  static const double dialogSlide = 8;
  static const double powerPressScale = 0.97;
  static const double rippleScale = 1.3;
  static const double connectedChipScale = 0.92;
  static const double checkboxScale = 0.8;

  /// Returns [d], or [Duration.zero] when the platform asks for reduced motion.
  static Duration dur(BuildContext context, Duration d) {
    if (MediaQuery.of(context).disableAnimations) return Duration.zero;
    return d;
  }

  /// True when the platform asks for reduced motion.
  static bool reduced(BuildContext context) =>
      MediaQuery.maybeOf(context)?.disableAnimations ?? false;
}
