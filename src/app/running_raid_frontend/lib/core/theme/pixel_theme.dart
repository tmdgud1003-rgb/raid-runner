import 'package:flutter/material.dart';

class PixelTheme {
  static const Color deepForest = Color(0xFF121D1A);
  static const Color darkSlate = Color(0xFF1A2623);
  static const Color panel = Color(0xE6121D1A);
  static const Color mint = Color(0xFF4ADE80);
  static const Color aqua = Color(0xFF38BDF8);
  static const Color amber = Color(0xFFF59E0B);
  static const Color ivory = Color(0xFFF3E8D2);

  static const Color bronze = Color(0xFFCD7F32);
  static const Color silver = Color(0xFF94A3B8);
  static const Color gold = Color(0xFFFBBF24);
  static const Color platinum = Color(0xFF22D3EE);
  static const Color fire = Color(0xFFEF4444);
  static const Color frost = Color(0xFF38BDF8);
  static const Color abyss = Color(0xFFA855F7);
  static const Color mapSlateGreen = Color(0xFF22332F);
  static const Color mapGoldBorder = Color(0xFFC89D54);
  static const Color mapDarkBorder = Color(0xFF1E160D);

  static const String fontFamily = 'NeoDunggeunmo';

  static const TextStyle numericStyle = TextStyle(
    fontFamily: fontFamily,
    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
    fontWeight: FontWeight.w700,
    letterSpacing: 0.3,
  );

  static ThemeData get theme {
    final scheme = ColorScheme.fromSeed(
      seedColor: aqua,
      brightness: Brightness.dark,
      surface: darkSlate,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: fontFamily,
      colorScheme: scheme,
      scaffoldBackgroundColor: deepForest,
      appBarTheme: const AppBarTheme(
        backgroundColor: deepForest,
        foregroundColor: ivory,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: darkSlate,
        enabledBorder: const OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: mint, width: 1.5),
        ),
        focusedBorder: const OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: amber, width: 2),
        ),
        border: const OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: mint),
        ),
        labelStyle: const TextStyle(color: ivory),
        hintStyle: const TextStyle(color: Color(0xFF9AA9A2)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: mint,
          foregroundColor: deepForest,
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: amber,
          foregroundColor: deepForest,
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ivory,
          side: const BorderSide(color: mint),
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        ),
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: darkSlate,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.zero,
          side: BorderSide(color: mint, width: 2),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: darkSlate,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      ),
    );
  }

  static Color tierColor(String tier) {
    final value = tier.toUpperCase();
    if (value.startsWith('BRONZE')) return bronze;
    if (value.startsWith('SILVER')) return silver;
    if (value.startsWith('GOLD')) return gold;
    if (value.startsWith('PLATINUM')) return platinum;
    if (value.startsWith('DIAMOND') || value.startsWith('CHALLENGER')) {
      return abyss;
    }
    return mint;
  }

  static const String mapStyle = '''
[
  {"elementType":"labels.icon","stylers":[{"visibility":"off"}]},
  {"featureType":"poi","elementType":"labels","stylers":[{"visibility":"off"}]},
  {"featureType":"transit","stylers":[{"visibility":"off"}]},
    {"featureType":"landscape.natural","elementType":"geometry.fill","stylers":[{"color":"#355E3B"}]},
    {"featureType":"landscape.natural.terrain","elementType":"geometry.fill","stylers":[{"color":"#568249"}]},
    {"featureType":"landscape.natural.terrain","elementType":"geometry.stroke","stylers":[{"color":"#1E3F26"},{"weight":1}]},
    {"featureType":"landscape.natural.landcover","elementType":"geometry.fill","stylers":[{"color":"#1E3F26"}]},
    {"featureType":"poi.park","elementType":"geometry.fill","stylers":[{"color":"#568249"}]},
    {"featureType":"poi.park","elementType":"geometry.stroke","stylers":[{"color":"#1E3F26"},{"weight":1}]},
    {"featureType":"landscape.man_made","elementType":"geometry.fill","stylers":[{"color":"#D8C39E"}]},
    {"featureType":"landscape.man_made","elementType":"geometry.stroke","stylers":[{"color":"#6D5139"},{"weight":1}]},
    {"featureType":"poi.business","elementType":"geometry.fill","stylers":[{"color":"#B87348"}]},
    {"featureType":"poi.school","elementType":"geometry.fill","stylers":[{"color":"#7A8288"}]},
    {"featureType":"poi.government","elementType":"geometry.fill","stylers":[{"color":"#D8C39E"}]},
    {"featureType":"poi.medical","elementType":"geometry.fill","stylers":[{"color":"#B87348"}]},
    {"featureType":"water","elementType":"geometry.fill","stylers":[{"color":"#2B7BB9"}]},
    {"featureType":"water","elementType":"geometry.stroke","stylers":[{"color":"#78B8DC"},{"weight":2}]},
    {"featureType":"road.highway","elementType":"geometry.fill","stylers":[{"color":"#D98A3C"}]},
    {"featureType":"road.arterial","elementType":"geometry.fill","stylers":[{"color":"#D98A3C"}]},
    {"featureType":"road.highway","elementType":"geometry.stroke","stylers":[{"color":"#3B2410"},{"weight":3}]},
    {"featureType":"road.arterial","elementType":"geometry.stroke","stylers":[{"color":"#3B2410"},{"weight":2}]},
  {"featureType":"road.local","elementType":"geometry.fill","stylers":[{"color":"#E5D3B3"}]},
  {"featureType":"road.local","elementType":"geometry.stroke","stylers":[{"color":"#3B2410"},{"weight":1}]},
  {"featureType":"road","elementType":"labels.text.fill","stylers":[{"color":"#F3E8D2"}]},
  {"featureType":"road","elementType":"labels.text.stroke","stylers":[{"color":"#26332A"},{"weight":3}]},
  {"featureType":"administrative.locality","elementType":"labels.text.fill","stylers":[{"color":"#F3E8D2"}]},
  {"featureType":"administrative.locality","elementType":"labels.text.stroke","stylers":[{"color":"#26332A"},{"weight":3}]}
]
''';
}
