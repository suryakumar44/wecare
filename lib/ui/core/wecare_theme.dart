import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Warm Clarity theme tokens — Stitch-redesigned colourful, joyful,
/// WCAG AAA (>= 7:1) high-contrast palette crafted for elderly ease of use.
class WeCareColors {
  WeCareColors._();

  // Warm sunlit cream surfaces (replaces harsh clinical whites)
  static const Color warmIvory = Color(0xFFFEF8F1);
  static const Color studioLinen = Color(0xFFF3EDE6);
  static const Color cardWhite = Color(0xFFFFFFFF);
  static const Color surfaceSubtle = Color(0xFFF3EDE6);
  static const Color warmBorder = Color(0xFFE5DDD3);
  static const Color strongBorder = Color(0xFF6F7A74);

  // Golden sunrise tokens
  static const Color sunriseStart = Color(0xFFFFFDF7);
  static const Color sunriseEnd = Color(0xFFFFF0D4);

  // Deep charcoal typography ink (>14:1 contrast on #FEF8F1)
  static const Color charcoalInk = Color(0xFF1D1B17);
  static const Color inkMuted = Color(0xFF3F4944);

  // Emergency SOS Crimson (strictly reserved for SOS & Danger)
  static const Color sosCrimson = Color(0xFFBA1A1A);
  static const Color sosCrimsonDark = Color(0xFFA61B1B);
  static const Color sosSoftBg = Color(0xFFFFDAD6);

  // Health & Medicine Emerald Teal
  static const Color deepSage = Color(0xFF0F6E56);
  static const Color deepSageAccessible = Color(0xFF005440);
  static const Color sageSoftBg = Color(0xFFE3F7EE);
  static const Color sageFixedMint = Color(0xFFA0F3D4);
  static const Color sageBorderTint = Color(0xFF9ADCCB);

  // Jose AI & Community Warm Coral Tangerine
  static const Color warmTerracotta = Color(0xFFD95326);
  static const Color terracottaDark = Color(0xFFAC3404);
  static const Color terracottaSoftBg = Color(0xFFFFEAE2);
  static const Color coralPillBg = Color(0xFFFFDBD0);
  static const Color coralBorderTint = Color(0xFFF4B8A3);

  // Family Calls & Digital Safety Royal Cobalt Blue
  static const Color calmIndigo = Color(0xFF003BBB);
  static const Color cobaltBright = Color(0xFF1D4ED8);
  static const Color indigoSoftBg = Color(0xFFE8EEFF);
  static const Color cobaltPillBg = Color(0xFFDCE1FF);
  static const Color cobaltBorderTint = Color(0xFFB3C4FF);

  // WhatsApp dispatch accent for Zero-App Linked Neighbours
  static const Color whatsAppGreen = Color(0xFF0E5A2B);
  static const Color whatsAppSoftBg = Color(0xFFE7F7ED);

  // Golden Amber for Daily Check-In & Notices
  static const Color amberBorder = Color(0xFF9A5200);
  static const Color amberSoftBg = Color(0xFFFFF1D6);
  static const Color amberBorderTint = Color(0xFFF0C674);
}

class WeCareDecorations {
  WeCareDecorations._();

  static List<BoxShadow> get softCardShadow => [
        BoxShadow(
          color: WeCareColors.charcoalInk.withValues(alpha: 0.06),
          blurRadius: 16,
          offset: const Offset(0, 4),
        ),
      ];

  static BoxDecoration calmCard({
    Color color = WeCareColors.cardWhite,
    Color borderColor = WeCareColors.warmBorder,
    double borderWidth = 1.5,
    double radius = 24,
  }) {
    return BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: borderColor, width: borderWidth),
      boxShadow: softCardShadow,
    );
  }

  static BoxDecoration tintedDomainCard({
    required Color startColor,
    required Color endColor,
    required Color borderColor,
    double borderWidth = 1.5,
    double radius = 24,
  }) {
    return BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [startColor, endColor],
      ),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: borderColor, width: borderWidth),
      boxShadow: softCardShadow,
    );
  }

  static BoxDecoration emeraldCard() => tintedDomainCard(
        startColor: const Color(0xFFF6FCF9),
        endColor: WeCareColors.sageSoftBg,
        borderColor: WeCareColors.sageBorderTint,
      );

  static BoxDecoration coralCard() => tintedDomainCard(
        startColor: const Color(0xFFFFF8F5),
        endColor: WeCareColors.terracottaSoftBg,
        borderColor: WeCareColors.coralBorderTint,
      );

  static BoxDecoration cobaltCard() => tintedDomainCard(
        startColor: const Color(0xFFF7F9FF),
        endColor: WeCareColors.indigoSoftBg,
        borderColor: WeCareColors.cobaltBorderTint,
      );

  static BoxDecoration goldenCard() => tintedDomainCard(
        startColor: WeCareColors.sunriseStart,
        endColor: WeCareColors.sunriseEnd,
        borderColor: WeCareColors.amberBorderTint,
      );

  static BoxDecoration sunriseHero() => goldenCard();

  static BoxDecoration crimsonSosBanner({double radius = 24}) => BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFB81D1D), WeCareColors.sosCrimsonDark],
        ),
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: WeCareColors.sosCrimsonDark.withValues(alpha: 0.28),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      );
}

class WeCareTheme {
  WeCareTheme._();

  static TextStyle monoStyle({
    double fontSize = 18,
    FontWeight fontWeight = FontWeight.w700,
    Color color = WeCareColors.charcoalInk,
  }) {
    return GoogleFonts.atkinsonHyperlegibleMono(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
    );
  }

  static ThemeData buildTheme({bool extraLargeText = false}) {
    // Scaling is handled cleanly once in MaterialApp.builder TextScaler.
    const double scale = 1.0;

    final baseTextTheme = GoogleFonts.atkinsonHyperlegibleNextTextTheme();
    final headingStyle = GoogleFonts.atkinsonHyperlegibleNext(
      color: WeCareColors.charcoalInk,
    );

    return ThemeData(
      useMaterial3: true,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      scaffoldBackgroundColor: WeCareColors.warmIvory,
      colorScheme: const ColorScheme(
        brightness: Brightness.light,
        primary: WeCareColors.deepSageAccessible,
        onPrimary: Colors.white,
        primaryContainer: WeCareColors.sageSoftBg,
        onPrimaryContainer: Color(0xFF002117),
        secondary: WeCareColors.terracottaDark,
        onSecondary: Colors.white,
        secondaryContainer: WeCareColors.terracottaSoftBg,
        onSecondaryContainer: Color(0xFF3A0B00),
        tertiary: WeCareColors.calmIndigo,
        onTertiary: Colors.white,
        tertiaryContainer: WeCareColors.cobaltPillBg,
        onTertiaryContainer: Color(0xFF001551),
        error: WeCareColors.sosCrimsonDark,
        onError: Colors.white,
        errorContainer: WeCareColors.sosSoftBg,
        onErrorContainer: Color(0xFF690007),
        surface: WeCareColors.warmIvory,
        onSurface: WeCareColors.charcoalInk,
        surfaceContainerHighest: WeCareColors.surfaceSubtle,
        onSurfaceVariant: WeCareColors.inkMuted,
        outline: WeCareColors.warmBorder,
      ),
      textTheme: baseTextTheme.copyWith(
        headlineLarge: headingStyle.copyWith(
          fontSize: 28 * scale,
          fontWeight: FontWeight.w700,
          height: 1.28,
        ),
        headlineMedium: headingStyle.copyWith(
          fontSize: 24 * scale,
          fontWeight: FontWeight.w700,
          height: 1.32,
        ),
        titleLarge: headingStyle.copyWith(
          fontSize: 21 * scale,
          fontWeight: FontWeight.w700,
          height: 1.32,
        ),
        titleMedium: headingStyle.copyWith(
          fontSize: 19 * scale,
          fontWeight: FontWeight.w700,
          height: 1.35,
        ),
        bodyLarge: GoogleFonts.atkinsonHyperlegibleNext(
          fontSize: 19 * scale,
          fontWeight: FontWeight.w400,
          height: 1.5,
          color: WeCareColors.charcoalInk,
        ),
        bodyMedium: GoogleFonts.atkinsonHyperlegibleNext(
          fontSize: 17 * scale,
          fontWeight: FontWeight.w400,
          height: 1.48,
          color: WeCareColors.inkMuted,
        ),
        bodySmall: GoogleFonts.atkinsonHyperlegibleNext(
          fontSize: 15 * scale,
          fontWeight: FontWeight.w500,
          height: 1.4,
          color: WeCareColors.inkMuted,
        ),
        labelLarge: GoogleFonts.atkinsonHyperlegibleNext(
          fontSize: 18 * scale,
          fontWeight: FontWeight.w700,
          height: 1.3,
          color: WeCareColors.charcoalInk,
        ),
        labelMedium: GoogleFonts.atkinsonHyperlegibleNext(
          fontSize: 16 * scale,
          fontWeight: FontWeight.w600,
          height: 1.3,
          color: WeCareColors.charcoalInk,
        ),
        labelSmall: GoogleFonts.atkinsonHyperlegibleNext(
          fontSize: 14 * scale,
          fontWeight: FontWeight.w600,
          height: 1.3,
          color: WeCareColors.inkMuted,
        ),
      ),
      cardTheme: CardThemeData(
        color: WeCareColors.cardWhite,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(
            color: WeCareColors.warmBorder,
            width: 1.5,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(64, 56),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          backgroundColor: WeCareColors.deepSageAccessible,
          foregroundColor: Colors.white,
          disabledBackgroundColor: WeCareColors.surfaceSubtle,
          disabledForegroundColor: WeCareColors.charcoalInk,
          elevation: 0,
          textStyle: GoogleFonts.atkinsonHyperlegibleNext(
            fontSize: 18 * scale,
            fontWeight: FontWeight.w700,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 56),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          foregroundColor: WeCareColors.charcoalInk,
          backgroundColor: WeCareColors.cardWhite,
          disabledBackgroundColor: WeCareColors.surfaceSubtle,
          disabledForegroundColor: WeCareColors.charcoalInk,
          side: const BorderSide(color: WeCareColors.strongBorder, width: 1.5),
          textStyle: GoogleFonts.atkinsonHyperlegibleNext(
            fontSize: 18 * scale,
            fontWeight: FontWeight.w700,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(56, 56),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          foregroundColor: WeCareColors.calmIndigo,
          textStyle: GoogleFonts.atkinsonHyperlegibleNext(
            fontSize: 17 * scale,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(56, 56),
        ),
      ),
      chipTheme: ChipThemeData(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        labelStyle: GoogleFonts.atkinsonHyperlegibleNext(
          fontSize: 16 * scale,
          fontWeight: FontWeight.w700,
          color: WeCareColors.charcoalInk,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: WeCareColors.cardWhite,
        contentPadding: const EdgeInsets.all(18),
        labelStyle: GoogleFonts.atkinsonHyperlegibleNext(
          fontSize: 17 * scale,
          fontWeight: FontWeight.w600,
          color: WeCareColors.inkMuted,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(
            color: WeCareColors.strongBorder,
            width: 1.5,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(
            color: WeCareColors.strongBorder,
            width: 1.5,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(
            color: WeCareColors.calmIndigo,
            width: 2.5,
          ),
        ),
      ),
    );
  }
}
