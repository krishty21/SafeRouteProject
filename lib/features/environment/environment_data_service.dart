// lib/features/environment/environment_data_service.dart
//
// Fetches real-time AQI and temperature data from OpenWeatherMap.
// Uses the existing `http` package — no new dependencies required.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;

import '../../core/constants/api_keys.dart';
import 'environment_model.dart';

class EnvironmentDataService {
  EnvironmentDataService({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;

  static const _baseUrl = 'https://api.openweathermap.org/data/2.5';

  /// Fetches AQI + temperature for [location].
  /// Returns null on network error — UI should handle gracefully.
  Future<EnvironmentData?> fetchForLocation(LatLng location) async {
    try {
      final results = await Future.wait([
        _fetchAqi(location),
        _fetchWeather(location),
      ]);

      final aqiIndex = results[0] as int? ?? 1;
      final tempCelsius = results[1] as double? ?? 0.0;

      final color = _colorForAqi(aqiIndex);
      final description =
          'AQI: ${_aqiLabel(aqiIndex)} · ${tempCelsius.toStringAsFixed(0)}°C';

      return EnvironmentData(
        aqiIndex: aqiIndex,
        tempCelsius: tempCelsius,
        description: description,
        bannerColor: color,
      );
    } catch (e) {
      debugPrint('[EnvironmentDataService] Fetch error: $e');
      return EnvironmentData(
        aqiIndex: 6, // custom for error
        tempCelsius: 0,
        description: kOpenWeatherApiKey.contains('YOUR_')
            ? 'OpenWeather API Key Missing in api_keys.dart'
            : 'Failed to fetch AQI data. Check network or API Key.',
        bannerColor: Colors.grey,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Private
  // ---------------------------------------------------------------------------

  Future<int?> _fetchAqi(LatLng location) async {
    final uri = Uri.parse(
      '$_baseUrl/air_pollution'
      '?lat=${location.latitude}&lon=${location.longitude}'
      '&appid=$kOpenWeatherApiKey',
    );

    final response = await _client.get(uri).timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) {
      throw Exception('AQI Fetch Failed: ${response.statusCode}');
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final list = json['list'] as List<dynamic>?;
    if (list == null || list.isEmpty) return null;

    final main =
        (list.first as Map<String, dynamic>)['main'] as Map<String, dynamic>?;
    return main?['aqi'] as int?;
  }

  Future<double?> _fetchWeather(LatLng location) async {
    final uri = Uri.parse(
      '$_baseUrl/weather'
      '?lat=${location.latitude}&lon=${location.longitude}'
      '&units=metric&appid=$kOpenWeatherApiKey',
    );

    final response = await _client.get(uri).timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) {
      throw Exception('Weather Fetch Failed: ${response.statusCode}');
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final main = json['main'] as Map<String, dynamic>?;
    final temp = main?['temp'];
    if (temp == null) return null;
    return (temp as num).toDouble();
  }

  Color _colorForAqi(int index) {
    switch (index) {
      case 1:
        return const Color(0xFF4CAF50); // green
      case 2:
        return const Color(0xFF8BC34A); // light green
      case 3:
        return const Color(0xFFFFC107); // amber
      case 4:
        return const Color(0xFFFF9800); // orange
      case 5:
        return const Color(0xFFF44336); // red
      default:
        return const Color(0xFF9E9E9E); // grey
    }
  }

  String _aqiLabel(int index) {
    switch (index) {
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
}
