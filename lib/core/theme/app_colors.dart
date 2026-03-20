// lib/core/theme/app_colors.dart
import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // Brand palette — deep teal/indigo for trust, safety, authority
  static const Color primary = Color(0xFF1A237E);       // deep indigo
  static const Color primaryDark = Color(0xFF0D1457);
  static const Color primaryLight = Color(0xFF3949AB);
  static const Color accent = Color(0xFF00BCD4);        // teal accent

  // Safety status
  static const Color safe = Color(0xFF10B981);
  static const Color moderate = Color(0xFFF59E0B);
  static const Color unsafe = Color(0xFFEF4444);
  static const Color noData = Color(0xFF9CA3AF);

  // Semantic
  static const Color success = Color(0xFF10B981);
  static const Color warning = Color(0xFFF59E0B);
  static const Color error = Color(0xFFEF4444);
  static const Color info = Color(0xFF3B82F6);

  // Surfaces
  static const Color background = Color(0xFFF0F4FF);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceVariant = Color(0xFFE8EDF9);
  static const Color cardSurface = Color(0xFFFFFFFF);

  // Text
  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF475569);
  static const Color textDisabled = Color(0xFF94A3B8);
  static const Color textOnPrimary = Color(0xFFFFFFFF);

  // Borders
  static const Color border = Color(0xFFCBD5E1);
  static const Color divider = Color(0xFFE2E8F0);

  // Emergency
  static const Color emergencyRed = Color(0xFFDC2626);
  static const Color emergencyRedLight = Color(0xFFFEE2E2);

  // Gradients
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [primary, primaryLight],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient heroGradient = LinearGradient(
    colors: [Color(0xFF1A237E), Color(0xFF283593), Color(0xFF00BCD4)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient safeGradient = LinearGradient(
    colors: [Color(0xFF059669), Color(0xFF10B981)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient warningGradient = LinearGradient(
    colors: [Color(0xFFD97706), Color(0xFFF59E0B)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient dangerGradient = LinearGradient(
    colors: [Color(0xFFDC2626), Color(0xFFEF4444)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // Overlay
  static Color overlay(double opacity) =>
      Colors.black.withValues(alpha: opacity);

  static Color getSafetyColor(double score) {
    if (score == 0) return noData;
    if (score >= 4.0) return safe;
    if (score >= 2.5) return moderate;
    return unsafe;
  }

  static LinearGradient getSafetyGradient(double score) {
    if (score >= 4.0) return safeGradient;
    if (score >= 2.5) return warningGradient;
    return dangerGradient;
  }
}