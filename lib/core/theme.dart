import 'package:material_ui/material_ui.dart';

ThemeData groceryTheme(bool dark) {
  final primary = Color(dark ? 0xff86efac : 0xff16803c);
  final bg = Color(dark ? 0xff101713 : 0xfff7f9f6);
  final surface = Color(dark ? 0xff18221b : 0xffffffff);
  final line = Color(dark ? 0xff38483c : 0xffdce5dd);
  final text = Color(dark ? 0xfff1f5f1 : 0xff17251c);
  final muted = Color(dark ? 0xffb2c2b5 : 0xff526057);
  final scheme =
      ColorScheme.fromSeed(
        seedColor: primary,
        brightness: dark ? Brightness.dark : Brightness.light,
      ).copyWith(
        primary: primary,
        onPrimary: Color(dark ? 0xff052e16 : 0xffffffff),
        primaryContainer: Color(dark ? 0xff14532d : 0xffdcfce7),
        onPrimaryContainer: Color(dark ? 0xffdcfce7 : 0xff14532d),
        secondary: Color(dark ? 0xff5eead4 : 0xff0f766e),
        secondaryContainer: Color(dark ? 0xff134e4a : 0xffccfbf1),
        surface: surface,
        onSurface: text,
        onSurfaceVariant: muted,
        outlineVariant: line,
        surfaceContainer: Color(dark ? 0xff243229 : 0xffeef2ed),
        error: Color(dark ? 0xfffca5a5 : 0xffb91c1c),
      );
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide(color: line),
  );
  final style = ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(48, 52)),
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    ),
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: bg,
    dividerColor: line,
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.bold,
        color: text,
      ),
      centerTitle: false,
      scrolledUnderElevation: 0,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      indicatorColor: scheme.primaryContainer,
      height: 72,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontWeight: FontWeight.w500,
          fontSize: 12,
          color: s.contains(WidgetState.selected) ? primary : muted,
        ),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: BorderSide(color: primary, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
    ),
    filledButtonTheme: FilledButtonThemeData(style: style),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: style.copyWith(
        side: WidgetStatePropertyAll(BorderSide(color: line)),
      ),
    ),
    listTileTheme: const ListTileThemeData(
      contentPadding: EdgeInsets.symmetric(horizontal: 12),
      minTileHeight: 56,
    ),
  );
}

const catIcons = [
  Icons.apple_rounded,
  Icons.eco_outlined,
  Icons.water_drop_outlined,
  Icons.bakery_dining_rounded,
  Icons.grain_rounded,
  Icons.set_meal_outlined,
  Icons.cookie_outlined,
  Icons.local_cafe_outlined,
  Icons.ac_unit_rounded,
  Icons.restaurant_rounded,
  Icons.cleaning_services_outlined,
  Icons.spa_outlined,
  Icons.category_outlined,
];
const palette = [
  0xffc2410c,
  0xff15803d,
  0xff1d4ed8,
  0xff92400e,
  0xff854d0e,
  0xffb91c1c,
  0xffbe185d,
  0xff0369a1,
  0xff0e7490,
  0xff9a3412,
  0xff6d28d9,
  0xff9d174d,
  0xff475569,
];
const pastels = [
  0xffffedd5,
  0xffdcfce7,
  0xffdbeafe,
  0xfffef3c7,
  0xfff5e8d8,
  0xfffee2e2,
  0xfffce7f3,
  0xffe0f2fe,
  0xffcffafe,
  0xffffedd5,
  0xffede9fe,
  0xfffce7f3,
  0xfff1f5f9,
];
