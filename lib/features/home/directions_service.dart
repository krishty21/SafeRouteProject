import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:flutter_polyline_points/flutter_polyline_points.dart';

class DirectionsService {
  static const String _apiKey = "AIzaSyAu1oHQyjlJ1cSQU2Py5CccPYlqq79lN9U";
  Future<Map<String, dynamic>> getDirections({
    required LatLng origin,
    required LatLng destination,
  }) async {
    final String url =
        'https://maps.googleapis.com/maps/api/directions/json?'
        'origin=${origin.latitude},${origin.longitude}&'
        'destination=${destination.latitude},${destination.longitude}&'
        'mode=driving&'
        'key=$_apiKey';

    try {
      final response = await http.get(Uri.parse(url));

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
          return {
            'success': false,
            'error': 'No routes found: ${data['status']}',
          };
        }
      } else {
        return {
          'success': false,
          'error': 'HTTP ${response.statusCode}: ${response.body}',
        };
      }
    } catch (e) {
      return {'success': false, 'error': 'Error fetching directions: $e'};
    }
  }
}
