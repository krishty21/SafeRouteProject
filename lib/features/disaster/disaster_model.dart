// lib/features/disaster/disaster_model.dart

import 'package:google_maps_flutter/google_maps_flutter.dart';

class DisasterAlert {
  const DisasterAlert({
    required this.eventName,
    required this.description,
    required this.start,
    required this.end,
    this.epicenter,
  });

  /// Name of the weather event, e.g. "Cyclone Warning" or "Flood Advisory".
  final String eventName;

  /// Full description from the alert API.
  final String description;

  /// When the alert started.
  final DateTime start;

  /// When the alert is expected to end.
  final DateTime end;

  /// Optional approximate epicenter coordinate for map overlay.
  final LatLng? epicenter;

  bool get isActive => DateTime.now().isBefore(end);

  factory DisasterAlert.fromOpenWeatherMap({
    required Map<String, dynamic> alertData,
    required LatLng defaultLocation,
  }) {
    return DisasterAlert(
      eventName: alertData['event'] as String? ?? 'Weather Alert',
      description: alertData['description'] as String? ?? '',
      start: DateTime.fromMillisecondsSinceEpoch(
        ((alertData['start'] as int? ?? 0) * 1000),
      ),
      end: DateTime.fromMillisecondsSinceEpoch(
        ((alertData['end'] as int? ?? 0) * 1000),
      ),
      epicenter: defaultLocation,
    );
  }
}
