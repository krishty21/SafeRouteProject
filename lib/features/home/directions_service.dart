import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:flutter_polyline_points/flutter_polyline_points.dart';

class DirectionsService {
  static const String _apiKey = "AIzaSyAu1oHQyjlJ1cSQU2Py5CccPYlqq79lN9U";
  Future<Map<String, dynamic>> getDirections({
    required LatLng origin,
    required LatLng destination,
  }) async {
    final uri = Uri.https('maps.googleapis.com', '/maps/api/directions/json', {
      'origin': '${origin.latitude},${origin.longitude}',
      'destination': '${destination.latitude},${destination.longitude}',
      'mode': 'driving',
      'key': _apiKey,
    });

    try {
      final response = await http.get(uri);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);

        if (data['status'] == 'OK' && data['routes'].isNotEmpty) {
          final route = data['routes'][0];
          final polylinePoints = route['overview_polyline']['points'];

          // Decode polyline
          final points = PolylinePoints().decodePolyline(polylinePoints);
          final routeCoordinates = points
              .map((point) => LatLng(point.latitude, point.longitude))
              .toList();

          return {
            'success': true,
            'points': routeCoordinates,
            'distance': route['legs'][0]['distance']['text'],
            'duration': route['legs'][0]['duration']['text'],
            'bounds': {
              'northeast': LatLng(
                route['bounds']['northeast']['lat'],
                route['bounds']['northeast']['lng'],
              ),
              'southwest': LatLng(
                route['bounds']['southwest']['lat'],
                route['bounds']['southwest']['lng'],
              ),
            },
          };
        } else {
          final status = data['status']?.toString() ?? 'UNKNOWN';
          final apiMessage = data['error_message']?.toString();
          final reason = apiMessage != null && apiMessage.isNotEmpty
              ? '$status: $apiMessage'
              : status;

          if (_isBillingOrAuthFailure(status: status, reason: reason)) {
            return {
              'success': false,
              'error':
                  'Google Directions unavailable: billing/API key not configured. Enable billing and Directions API for a real route.',
            };
          }

          return _fallbackRoute(
            origin: origin,
            destination: destination,
            reason: reason,
          );
        }
      } else {
        if (response.statusCode == 401 || response.statusCode == 403) {
          return {
            'success': false,
            'error':
                'Google Directions unavailable: API key/billing authorization failed.',
          };
        }
        return _fallbackRoute(
          origin: origin,
          destination: destination,
          reason: 'HTTP ${response.statusCode}',
        );
      }
    } catch (e) {
      return _fallbackRoute(
        origin: origin,
        destination: destination,
        reason: e.toString(),
      );
    }
  }

  bool _isBillingOrAuthFailure({
    required String status,
    required String reason,
  }) {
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
    final distanceMeters = _haversineMeters(
      origin.latitude,
      origin.longitude,
      destination.latitude,
      destination.longitude,
    );
    final distanceKm = distanceMeters / 1000;
    // Conservative urban speed estimate for fallback.
    final etaMinutes = math.max(1, (distanceKm / 30.0 * 60).round());

    final bounds = _calculateBounds(origin, destination);
    final warning = kIsWeb
        ? 'Using approximate route on web. Enable billing + Directions API + key referrers for exact path.'
        : 'Using approximate route.';

    return {
      'success': true,
      'points': <LatLng>[origin, destination],
      'distance': '${distanceKm.toStringAsFixed(1)} km (est.)',
      'duration': '$etaMinutes min (est.)',
      'bounds': bounds,
      'isFallback': true,
      'warning': warning,
      'debugReason': reason,
    };
  }

  Map<String, LatLng> _calculateBounds(LatLng origin, LatLng destination) {
    final minLat = math.min(origin.latitude, destination.latitude);
    final maxLat = math.max(origin.latitude, destination.latitude);
    final minLng = math.min(origin.longitude, destination.longitude);
    final maxLng = math.max(origin.longitude, destination.longitude);

    // Add a tiny margin to avoid zero-area bounds edge case.
    const margin = 0.001;
    return {
      'southwest': LatLng(minLat - margin, minLng - margin),
      'northeast': LatLng(maxLat + margin, maxLng + margin),
    };
  }

  double _haversineMeters(double lat1, double lon1, double lat2, double lon2) {
    const earthRadius = 6371000.0;
    final dLat = _toRadians(lat2 - lat1);
    final dLon = _toRadians(lon2 - lon1);
    final a =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_toRadians(lat1)) *
            math.cos(_toRadians(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadius * c;
  }

  double _toRadians(double degree) => degree * (math.pi / 180.0);
}
