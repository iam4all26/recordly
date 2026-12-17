import 'package:flutter/material.dart';

/// Recordly's own blue. Used before a school is chosen (splash, welcome, school code).
/// After that the school's colour takes over.
const Color kBrandBlue = Color(0xFF4A6BFF);

Color parseHexColor(String? hex, {Color fallback = const Color(0xFF4A6BFF)}) {
  if (hex == null) return fallback;
  final m = RegExp(r'^#?([0-9a-fA-F]{6})$').firstMatch(hex.trim());
  if (m == null) return fallback;
  return Color(0xFF000000 | int.parse(m.group(1)!, radix: 16));
}

ThemeData buildTheme(Color seed, Brightness brightness) {
  final light = brightness == Brightness.light;
  // fromSeed invents its own shade of the colour; the school's colour must be used exactly as chosen.
  // In dark mode only a very dark colour is lightened, so that it can still be seen.
  var primary = seed;
  if (!light && seed.computeLuminance() < 0.12) {
    final h = HSLColor.fromColor(seed);
    primary = h.withLightness(h.lightness < 0.55 ? 0.6 : h.lightness).toColor();
  }
  final onPrimary = primary.computeLuminance() > 0.5 ? Colors.black : Colors.white;
  final surface0 = light ? Colors.white : const Color(0xFF14161C);
  final container = Color.lerp(primary, surface0, light ? 0.84 : 0.7)!;
  final scheme = ColorScheme.fromSeed(seedColor: seed, brightness: brightness).copyWith(
    primary: primary,
    onPrimary: onPrimary,
    primaryContainer: container,
    onPrimaryContainer: Color.lerp(primary, light ? Colors.black : Colors.white, light ? 0.45 : 0.6),
    surfaceTint: Colors.transparent,
  );
  // Light: a faint cool page. Dark: deep midnight with a breath of the school's colour.
  final page = light ? const Color(0xFFF4F6FC) : Color.lerp(const Color(0xFF0A0A14), primary, 0.10)!;
  final cardColor = light ? Colors.white : Color.lerp(const Color(0xFF14131F), primary, 0.14)!.withValues(alpha: 0.92);
  final border = light ? scheme.outlineVariant.withValues(alpha: 0.6) : primary.withValues(alpha: 0.28);

  OutlineInputBorder field(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c, width: w),
      );

  final base = ThemeData(
    useMaterial3: true,
    fontFamily: 'Poppins',
    colorScheme: scheme,
    scaffoldBackgroundColor: page,
    appBarTheme: AppBarTheme(
      centerTitle: false,
      backgroundColor: page,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontFamily: 'Poppins',
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: light ? Colors.white : scheme.surfaceContainerHighest.withValues(alpha: 0.4),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      prefixIconColor: scheme.onSurfaceVariant,
      border: field(border),
      enabledBorder: field(border),
      focusedBorder: field(scheme.primary, 1.8),
      errorBorder: field(scheme.error),
      focusedErrorBorder: field(scheme.error, 1.8),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        elevation: 0,
        shadowColor: primary.withValues(alpha: 0.4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    cardTheme: CardThemeData(
      // Soft, colour-tinted shadow instead of a hard outline: cards float gently above the page.
      elevation: light ? 2 : 0,
      shadowColor: primary.withValues(alpha: 0.16),
      color: cardColor,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: light ? border.withValues(alpha: 0.35) : border),
      ),
      margin: const EdgeInsets.symmetric(vertical: 5),
    ),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      iconColor: scheme.primary,
    ),
    expansionTileTheme: const ExpansionTileThemeData(
      shape: Border(),
      collapsedShape: Border(),
    ),
    chipTheme: ChipThemeData(
      showCheckmark: false,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      side: BorderSide(color: border),
      // The colour must be set here: a theme labelStyle without one makes chip text white on white in light mode.
      labelStyle: TextStyle(fontWeight: FontWeight.w600, color: scheme.onSurface),
      secondaryLabelStyle: TextStyle(fontWeight: FontWeight.w700, color: scheme.primary),
      backgroundColor: light ? Colors.white : scheme.surfaceContainerHighest.withValues(alpha: 0.4),
      selectedColor: scheme.primary.withValues(alpha: light ? 0.14 : 0.28),
      iconTheme: IconThemeData(color: scheme.primary, size: 18),
      deleteIconColor: scheme.onSurfaceVariant,
    ),
    tabBarTheme: TabBarThemeData(
      indicatorSize: TabBarIndicatorSize.tab,
      dividerColor: Colors.transparent,
      labelColor: scheme.primary,
      unselectedLabelColor: scheme.onSurfaceVariant,
      labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
      unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      indicator: UnderlineTabIndicator(
        borderRadius: BorderRadius.circular(3),
        borderSide: BorderSide(color: scheme.primary, width: 3),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: scheme.primary,
      linearTrackColor: scheme.primary.withValues(alpha: 0.12),
      linearMinHeight: 6,
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      elevation: 8,
      shadowColor: primary.withValues(alpha: 0.25),
      backgroundColor: light ? Colors.white : scheme.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: scheme.primary.withValues(alpha: 0.13),
      indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final on = states.contains(WidgetState.selected);
        return IconThemeData(
          size: 26,
          color: on ? scheme.primary : scheme.onSurfaceVariant,
        );
      }),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final on = states.contains(WidgetState.selected);
        return TextStyle(
          fontFamily: 'Poppins',
          fontSize: 12,
          fontWeight: on ? FontWeight.w700 : FontWeight.w500,
          color: on ? scheme.primary : scheme.onSurfaceVariant,
        );
      }),
    ),
        bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: light ? Colors.white : scheme.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: light ? Colors.white : scheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w800,
        color: scheme.onSurface,
      ),
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: light ? Colors.white : scheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      headerBackgroundColor: scheme.primary,
      headerForegroundColor: scheme.onPrimary,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      selectedIcon: const SizedBox.shrink(),
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
        side: WidgetStatePropertyAll(BorderSide(color: border)),
        backgroundColor: WidgetStateProperty.resolveWith<Color?>((states) =>
            states.contains(WidgetState.selected)
                ? scheme.primary
                : (light ? Colors.white : Colors.transparent)),
        foregroundColor: WidgetStateProperty.resolveWith<Color?>((states) =>
            states.contains(WidgetState.selected) ? scheme.onPrimary : scheme.onSurface),
        textStyle: const WidgetStatePropertyAll(TextStyle(fontWeight: FontWeight.w700)),
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      side: WidgetStateBorderSide.resolveWith((states) => BorderSide(
            color: states.contains(WidgetState.selected) ? scheme.primary : scheme.outline,
            width: 1.8,
          )),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith<Color?>((states) =>
          states.contains(WidgetState.selected) ? scheme.onPrimary : scheme.outline),
      trackColor: WidgetStateProperty.resolveWith<Color?>((states) =>
          states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.surfaceContainerHighest),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    dividerTheme: DividerThemeData(color: border, space: 1, thickness: 1),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
  return base.copyWith(
    textTheme: _appText(base.textTheme),
    primaryTextTheme: _appText(base.primaryTextTheme),
  );
}

/// Poppins with a clear weight ladder: big headings bold, titles semi-bold, body regular, small labels medium.
/// Letter spacing is reset so the wider Poppins letters stay compact.
TextTheme _appText(TextTheme t) {
  TextStyle? s(TextStyle? x, FontWeight w) => x?.copyWith(fontFamily: 'Poppins', fontWeight: w, letterSpacing: 0);
  return t.copyWith(
    displayLarge: s(t.displayLarge, FontWeight.w700),
    displayMedium: s(t.displayMedium, FontWeight.w700),
    displaySmall: s(t.displaySmall, FontWeight.w700),
    headlineLarge: s(t.headlineLarge, FontWeight.w700),
    headlineMedium: s(t.headlineMedium, FontWeight.w700),
    headlineSmall: s(t.headlineSmall, FontWeight.w700),
    titleLarge: s(t.titleLarge, FontWeight.w700),
    titleMedium: s(t.titleMedium, FontWeight.w600),
    titleSmall: s(t.titleSmall, FontWeight.w600),
    bodyLarge: s(t.bodyLarge, FontWeight.w400),
    bodyMedium: s(t.bodyMedium, FontWeight.w400),
    bodySmall: s(t.bodySmall, FontWeight.w400),
    labelLarge: s(t.labelLarge, FontWeight.w600),
    labelMedium: s(t.labelMedium, FontWeight.w500),
    labelSmall: s(t.labelSmall, FontWeight.w500),
  );
}
