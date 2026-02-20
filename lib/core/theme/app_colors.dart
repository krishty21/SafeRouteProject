import 'package:flutter/material.dart';

/// SafeRoute color palette optimized for safety-focused UI
class AppColors {
  AppColors._();

  // Primary Colors
  static const Color primary = Color(0xFF6200EA);
  static const Color primaryDark = Color(0xFF4A00B8);
  static const Color primaryLight = Color(0xFF7C4DFF);

  // Safety Status Colors
  static const Color safe = Color(0xFF10B981); // Emerald green
  static const Color moderate = Color(0xFFF59E0B); // Amber
  static const Color unsafe = Color(0xFFEF4444); // Red
  static const Color noData = Color(0xFF9CA3AF); // Gray

  // Semantic Colors
  static const Color success = Color(0xFF10B981);
  static const Color warning = Color(0xFFF59E0B);
  static const Color error = Color(0xFFEF4444);
  static const Color info = Color(0xFF3B82F6);

  // Background Colors
  static const Color background = Color(0xFFF9FAFB);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceVariant = Color(0xFFF3F4F6);

  // Text Colors
  static const Color textPrimary = Color(0xFF111827);
  static const Color textSecondary = Color(0xFF6B7280);
  static const Color textDisabled = Color(0xFF9CA3AF);
  static const Color textOnPrimary = Color(0xFFFFFFFF);

  // Border & Divider
  static const Color border = Color(0xFFE5E7EB);
  static const Color divider = Color(0xFFE5E7EB);

  // Gradients
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [primary, primaryLight],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient backgroundGradient = LinearGradient(
    colors: [Color(0xFFF9FAFB), Color(0xFFE0E7FF)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  static const LinearGradient safeGradient = LinearGradient(
    colors: [Color(0xFF10B981), Color(0xFF34D399)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient warningGradient = LinearGradient(
    colors: [Color(0xFFF59E0B), Color(0xFFFBBF24)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient dangerGradient = LinearGradient(
    colors: [Color(0xFFEF4444), Color(0xFFF87171)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // Overlay Colors
  static Color overlay(double opacity) =>
      Colors.black.withValues(alpha: opacity);
  static const Color scrim = Color(0x80000000);

  // Map Colors
  static const Color currentLocationMarker = Color(0xFF3B82F6);
  static const Color destinationMarker = Color(0xFFEF4444);

  /// Get safety color based on score (0-5)
  static Color getSafetyColor(double score) {
    if (score == 0) return noData;
    if (score >= 4.0) return safe;
    if (score >= 2.5) return moderate;
    return unsafe;
  }

  /// Get gradient for safety score
  static LinearGradient getSafetyGradient(double score) {
    if (score >= 4.0) return safeGradient;
    if (score >= 2.5) return warningGradient;
    return dangerGradient;
  }
}
