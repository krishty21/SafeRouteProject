// lib/features/checkpoints/places_service.dart
//
// Google Places Nearby Search API wrapper.
// Used as a fallback when no local Firestore checkpoint is within 2 km.
//
// Required: Google Places API must be ENABLED in Google Cloud Console.
// The same API key as google_maps_flutter is used.

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;

import '../../core/constants/api_keys.dart';

class PlaceResult {
  const PlaceResult({
    required this.name,
    required this.location,
    required this.placeId,
    this.vicinity,
  });

  final String name;
  final LatLng location;
  final String placeId;
  final String? vicinity;
}

class PlacesService {
  PlacesService({http.Client? client}) : _client = client ?? http.Client();

  static const _baseUrl =
      'https://maps.googleapis.com/maps/api/place/nearbysearch/json';

  final http.Client _client;

  /// Searches for the nearest place of [placeType] within [radiusMeters]
  /// of [origin]. [placeType] should be a valid Google Places type such as
  /// 'police', 'hospital', 'pharmacy'.
  ///
  /// Returns the closest result, or null if none found or on error.
  Future<PlaceResult?> findNearestPlace({
    required LatLng origin,
    required String placeType,
    int radiusMeters = 5000,
  }) async {
    final uri = Uri.parse(_baseUrl).replace(
      queryParameters: {
        'location': '${origin.latitude},${origin.longitude}',
        'radius': '$radiusMeters',
        'type': placeType,
        'key': kGoogleMapsApiKey,
      },
    );

    try {
      final response = await _client
          .get(uri)
          .timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        debugPrint('[PlacesService] HTTP ${response.statusCode}');
        return null;
      }

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final status = json['status'] as String?;

      if (status != 'OK') {
        debugPrint('[PlacesService] API status: $status');
        return null;
      }

      final results = json['results'] as List<dynamic>?;
      if (results == null || results.isEmpty) return null;

      // Return the first result (Places API returns by proximity by default).
      final place = results.first as Map<String, dynamic>;
      final geometry = place['geometry'] as Map<String, dynamic>;
      final loc = geometry['location'] as Map<String, dynamic>;

      return PlaceResult(
        name: place['name'] as String? ?? placeType,
        location: LatLng(
          (loc['lat'] as num).toDouble(),
          (loc['lng'] as num).toDouble(),
        ),
        placeId: place['place_id'] as String? ?? '',
        vicinity: place['vicinity'] as String?,
      );
    } catch (e) {
      debugPrint('[PlacesService] Error: $e');
      return null;
    }
  }
}
