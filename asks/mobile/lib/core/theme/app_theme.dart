// ASKS — Look of the whole app (paper Requirement 18 "Shopkeeper View":
// large buttons, simple words, icons, simple colors; Usability: low text).
// One seed colour (deep Khata green) gives every screen the same calm
// palette; a few fixed colours mean the same thing everywhere:
//   money in = green, Udhaar = amber, warning / blocked = red.
// Change [seed] to re-colour the app.

import 'package:flutter/material.dart';

class AppColors {
  static const seed = Color(0xFF0B6E4F); // deep Khata green
  static const brandDark = Color(0xFF074D37);
  static const brandLight = Color(0xFF13A26F);

  static const cash = Color(0xFF2E7D32);
  static const easypaisa = Color(0xFF00A651);
  static const jazzcash = Color(0xFFE53935);
  static const bank = Color(0xFF1E5AA8);
  static const udhaar = Color(0xFFE08A00);

  /// Colour per payment method code.
  static const method = {
    'cash': cash,
    'easypaisa': easypaisa,
    'jazzcash': jazzcash,
    'bank': bank,
    'udhaar': udhaar,
  };

  /// Stock lost: damaged = yellow (amber), expired = red.
  static const damaged = Color(0xFFF2A900);
  static const damagedDark = Color(0xFF8A6100);
  static const expired = Color(0xFFD32F2F);

  /// True while the app shows the dark theme (set by AsksApp). [ink],
  /// [muted] and [surfaceTint] follow it, so screens that use them read
  /// well in both Light and Dark mode.
  static bool isDark = false;

  static const inkLight = Color(0xFF1B2A24);
  static const inkDark = Color(0xFFE3ECE7);
  static const mutedLight = Color(0xFF5F6F68);
  static const mutedDark = Color(0xFFA3B3AB);

  static Color get ink => isDark ? inkDark : inkLight; // main text
  static Color get muted => isDark ? mutedDark : mutedLight; // secondary

  /// Soft green panel behind banners / selected rows.
  static Color get surfaceTint =>
      isDark ? const Color(0xFF16342A) : const Color(0xFFE8F5EE);

  /// Card / entry field background.
  static Color get card => isDark ? const Color(0xFF1A2420) : Colors.white;

  static const brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [brandDark, seed, brandLight],
  );
}

/// Icon per payment method code.
const methodIcons = <String, IconData>{
  'cash': Icons.payments_rounded,
  'easypaisa': Icons.phone_android_rounded,
  'jazzcash': Icons.smartphone_rounded,
  'bank': Icons.account_balance_rounded,
  'udhaar': Icons.menu_book_rounded,
};

class AppTheme {
  static const _radius = 16.0;

  /// Poppins (bundled in assets/fonts) for every text, including what the
  /// shopkeeper types in entry fields.
  static const fontFamily = 'Poppins';

  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final ink = dark ? AppColors.inkDark : AppColors.inkLight;
    final muted = dark ? AppColors.mutedDark : AppColors.mutedLight;
    final cardColor = dark ? const Color(0xFF1A2420) : Colors.white;
    final scheme = dark
        ? ColorScheme.fromSeed(
            seedColor: AppColors.seed,
            brightness: Brightness.dark,
            primary: AppColors.brandLight,
            surface: const Color(0xFF101714),
          )
        : ColorScheme.fromSeed(
            seedColor: AppColors.seed,
            primary: AppColors.seed,
            surface: const Color(0xFFF7FAF8),
          );
    // Accent for focused fields, cursors, outlines: brighter on dark.
    final accent = dark ? AppColors.brandLight : AppColors.seed;
    final shape =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(_radius));
    // Styles start from the theme's own text styles so they keep its font.
    final base = ThemeData(
            useMaterial3: true,
            brightness: brightness,
            colorScheme: scheme,
            fontFamily: fontFamily)
        .textTheme;
    final text = base.apply(bodyColor: ink, displayColor: ink).copyWith(
          // Typed text in entry fields: smooth, medium weight, clear.
          bodyLarge: base.bodyLarge!.copyWith(
              fontSize: 17,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.15,
              height: 1.35,
              color: ink),
        );
    final fieldLabel = text.bodyMedium!
        .copyWith(fontSize: 16, color: muted, fontWeight: FontWeight.w400);
    final bigText =
        text.titleLarge!.copyWith(fontSize: 20, fontWeight: FontWeight.w600);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: fontFamily,
      textTheme: text,
      scaffoldBackgroundColor: scheme.surface,
      visualDensity: VisualDensity.standard,
      appBarTheme: AppBarTheme(
        backgroundColor: dark ? const Color(0xFF0E3B2C) : AppColors.seed,
        foregroundColor: Colors.white,
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 2,
        titleTextStyle: text.titleLarge!.copyWith(
            fontSize: 22, fontWeight: FontWeight.w700, color: Colors.white),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: cardColor,
        surfaceTintColor: Colors.transparent,
        margin: const EdgeInsets.symmetric(vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(_radius),
          side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: cardColor,
        labelStyle: fieldLabel,
        floatingLabelStyle:
            fieldLabel.copyWith(color: accent, fontWeight: FontWeight.w600),
        hintStyle: fieldLabel.copyWith(color: Colors.grey.shade500),
        helperStyle: text.bodySmall!.copyWith(color: muted),
        errorStyle: text.bodySmall!
            .copyWith(color: dark ? Colors.red.shade300 : Colors.red.shade700),
        prefixIconColor: muted,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: accent, width: 2),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.seed,
          foregroundColor: Colors.white,
          disabledBackgroundColor: scheme.surfaceContainerHighest,
          elevation: 0,
          shape: shape,
          textStyle: bigText,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(shape: shape, textStyle: bigText),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: shape,
          side: BorderSide(color: accent, width: 1.4),
          textStyle: bigText,
        ),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: accent,
        selectionColor: accent.withValues(alpha: 0.25),
        selectionHandleColor: accent,
      ),
      tabBarTheme: TabBarThemeData(
        labelStyle: text.titleSmall!
            .copyWith(fontSize: 15, fontWeight: FontWeight.w600),
        unselectedLabelStyle: text.titleSmall!.copyWith(fontSize: 15),
      ),
      chipTheme: ChipThemeData(
        labelStyle: text.bodyMedium!.copyWith(fontWeight: FontWeight.w500),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: accent,
        contentPadding: EdgeInsets.symmetric(horizontal: 12),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: dark ? const Color(0xFF2B3B34) : null,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        contentTextStyle:
            text.bodyLarge!.copyWith(fontSize: 17, color: Colors.white),
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 16),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.seed,
        foregroundColor: Colors.white,
      ),
    );
  }
}
