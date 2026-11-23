import 'package:flutter/material.dart';

/// Griyo's single source of truth for product colors.
///
/// Keep these values semantic: screens should consume a token based on purpose
/// instead of introducing new one-off hex values.
class AppColors {
  AppColors._();

  // Brand
  static const Color primary = Color(0xFF6D4AFF);
  static const Color primaryDark = Color(0xFF5636E8);
  static const Color primaryLight = Color(0xFFEFEAFF);
  static const Color primarySoft = Color(0xFFF8F5FF);

  // Accent / price / success
  static const Color accent = Color(0xFF0E9F6E);
  static const Color accentDark = Color(0xFF087A55);
  static const Color success = Color(0xFF0E9F6E);
  static const Color successSoft = Color(0xFFECFDF5);
  static const Color successBorder = Color(0xFFA7F3D0);

  // Surfaces
  static const Color background = Color(0xFFF7F7FB);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceMuted = Color(0xFFF2F3F8);
  static const Color surfaceLavender = Color(0xFFFAF8FF);

  // Text
  static const Color textDark = Color(0xFF17142A);
  static const Color textBody = Color(0xFF403B50);
  static const Color textMuted = Color(0xFF746F84);
  static const Color textLight = Color(0xFFA9A4B5);

  // Chips / selected states
  static const Color chipBg = Color(0xFFEFEAFF);
  static const Color chipText = Color(0xFF5636E8);

  // Navigation
  static const Color navBackground = Color(0xFFFFFFFF);
  static const Color navInactive = Color(0xFF9B96A8);

  // Borders / dividers
  static const Color border = Color(0xFFE7E4ED);
  static const Color borderStrong = Color(0xFFD8D4E1);

  // Status
  static const Color info = Color(0xFF3B82F6);
  static const Color warning = Color(0xFFF59E0B);
  static const Color warningSoft = Color(0xFFFFF7E8);
  static const Color danger = Color(0xFFE5484D);
  static const Color dangerSoft = Color(0xFFFFEFF0);

  // Utility
  static const Color shadow = Color(0xFF241D45);
  static const Color overlay = Color(0xFF111827);
}
