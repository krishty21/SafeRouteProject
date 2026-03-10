// lib/features/environment/environment_model.dart

import 'package:flutter/material.dart';

class EnvironmentData {
  const EnvironmentData({
    required this.aqiIndex,
    required this.tempCelsius,
    required this.description,
    required this.bannerColor,
  });

  /// AQI index 1–5 as returned by OpenWeatherMap Air Pollution API.
  /// 1 = Good, 2 = Fair, 3 = Moderate, 4 = Poor, 5 = Very Poor
  final int aqiIndex;

  /// Current temperature in Celsius.
  final double tempCelsius;

  /// Human-readable summary string shown on the map banner.
  final String description;

  /// Color for the map banner based on AQI level.
  final Color bannerColor;

  String get aqiLabel {
    switch (aqiIndex) {
      case 1:
        return 'Good';
      case 2:
        return 'Fair';
      case 3:
        return 'Moderate';
      case 4:
        return 'Poor';
      case 5:
        return 'Very Poor';
      default:
        return 'Unknown';
    }
  }

  String get fullDescription =>
      'Air Quality: $aqiLabel (AQI Level $aqiIndex)\n'
      'Temperature: ${tempCelsius.toStringAsFixed(1)}°C\n\n'
      'AQI Levels:\n'
      '  1 – Good\n'
      '  2 – Fair\n'
      '  3 – Moderate\n'
      '  4 – Poor (consider avoiding outdoor routes)\n'
      '  5 – Very Poor (health risk — rerouting recommended)';
}
