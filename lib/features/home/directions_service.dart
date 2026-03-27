// lib/features/home/directions_service.dart
// BUG FIX: Removed hardcoded API key. Uses kGoogleMapsApiKey from api_keys.dart.
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:flutter_polyline_points/flutter_polyline_points.dart';

import '../../core/constants/api_keys.dart';

class DirectionsService {
  Future<Map<String, dynamic>> getDirections({
    required LatLng origin,
    required LatLng destination,
  }) async {
    final uri =
        Uri.https('maps.googleapis.com', '/maps/api/directions/json', {
      'origin': '${origin.latitude},${origin.longitude}',
      'destination': '${destination.latitude},${destination.longitude}',
      'mode': 'driving',
      'key': kGoogleMapsApiKey,
    });

    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 12));

      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;

        if (data['status'] == 'OK' &&
            (data['routes'] as List).isNotEmpty) {
          final route =
              (data['routes'] as List).first as Map<String, dynamic>;

          final leg = (route['legs'] as List).first as Map<String, dynamic>;
          final bounds = route['bounds'] as Map<String, dynamic>;

          // ── Use STEP-LEVEL polylines, not overview_polyline ──────────────
          // overview_polyline is aggressively simplified by Google and will
          // appear to cut through fields/buildings when zoomed in.
          // Concatenating each step's precise polyline gives road-accurate
          // coordinates at any zoom level.
          final steps = leg['steps'] as List<dynamic>;
          final routeCoordinates = <LatLng>[];
          final decoder = PolylinePoints();
          for (final rawStep in steps) {
            final step = rawStep as Map<String, dynamic>;
            final encoded =
                (step['polyline'] as Map<String, dynamic>)['points'] as String;
            final decoded = decoder.decodePolyline(encoded);
            routeCoordinates
                .addAll(decoded.map((p) => LatLng(p.latitude, p.longitude)));
          }



          return {
            'success': true,
            'points': routeCoordinates,
            'distance':
                (leg['distance'] as Map)['text'] as String,
            'duration':
                (leg['duration'] as Map)['text'] as String,
            'bounds': {
              'northeast': LatLng(
                ((bounds['northeast'] as Map)['lat'] as num).toDouble(),
                ((bounds['northeast'] as Map)['lng'] as num).toDouble(),
              ),
              'southwest': LatLng(
                ((bounds['southwest'] as Map)['lat'] as num).toDouble(),
                ((bounds['southwest'] as Map)['lng'] as num).toDouble(),
              ),
            },
          };
        } else {
          final status = data['status']?.toString() ?? 'UNKNOWN';
          final apiMsg = data['error_message']?.toString() ?? '';
          if (_isBillingOrAuthFailure(status: status, reason: apiMsg)) {
            return {
              'success': false,
              'error':
                  'Google Directions unavailable: check billing / API key. Showing straight-line estimate.',
            };
          }
          return _fallbackRoute(
              origin: origin,
              destination: destination,
              reason: '$status $apiMsg');
        }
      } else if (response.statusCode == 401 ||
          response.statusCode == 403) {
        return _fallbackRoute(
            origin: origin,
            destination: destination,
            reason: 'HTTP ${response.statusCode}');
      } else {
        return _fallbackRoute(
            origin: origin,
            destination: destination,
            reason: 'HTTP ${response.statusCode}');
      }
    } catch (e) {
      return _fallbackRoute(
          origin: origin, destination: destination, reason: e.toString());
    }
  }

  bool _isBillingOrAuthFailure(
      {required String status, required String reason}) {
    final normalized = '$status $reason'.toLowerCase();
    return normalized.contains('billing') ||
        normalized.contains('request_denied') ||
        normalized.contains('api key') ||
        normalized.contains('not authorized') ||
        normalized.contains('forbidden');
  }

  Map<String, dynamic> _fallbackRoute({
    required LatLng origin,
    required LatLng destination,
    required String reason,
  }) {
    final distM = _haversineMeters(origin.latitude, origin.longitude,
        destination.latitude, destination.longitude);
    final distKm = distM / 1000;
    final etaMins = math.max(1, (distKm / 30.0 * 60).round());
    final warning = kIsWeb
        ? 'Approximate straight-line route shown. Enable Directions API for exact path.'
        : 'Approximate route. Enable Directions API for accuracy.';

    return {
      'success': true,
      'points': <LatLng>[origin, destination],
      'distance': '${distKm.toStringAsFixed(1)} km (est.)',
      'duration': '$etaMins min (est.)',
      'bounds': _calculateBounds(origin, destination),
      'isFallback': true,
      'warning': warning,
      'debugReason': reason,
    };
  }

  Map<String, LatLng> _calculateBounds(LatLng a, LatLng b) {
    const margin = 0.002;
    return {
      'southwest': LatLng(
          math.min(a.latitude, b.latitude) - margin,
          math.min(a.longitude, b.longitude) - margin),
      'northeast': LatLng(
          math.max(a.latitude, b.latitude) + margin,
          math.max(a.longitude, b.longitude) + margin),
    };
  }

  double _haversineMeters(
      double lat1, double lon1, double lat2, double lon2) {
    const r = 6371000.0;
    final dLat = _toRad(lat2 - lat1);
    final dLon = _toRad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_toRad(lat1)) *
            math.cos(_toRad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    return 2 * r * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  double _toRad(double deg) => deg * (math.pi / 180.0);
}