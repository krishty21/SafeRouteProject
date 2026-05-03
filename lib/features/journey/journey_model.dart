import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

class JourneySession {
  JourneySession({
    required this.id,
    required this.userId,
    required this.startLocation,
    required this.destination,
    required this.startedAt,
    required this.etaMinutes,
    required this.status,
    required this.alertTriggered,
    this.completedAt,
    this.startAddress,
    this.destinationAddress,
  });

  final String id;
  final String userId;
  final LatLng startLocation;
  final LatLng destination;
  final DateTime startedAt;
  final int etaMinutes;
  final String status;
  final bool alertTriggered;
  final DateTime? completedAt;
  final String? startAddress;
  final String? destinationAddress;

  DateTime get expectedArrival => startedAt.add(Duration(minutes: etaMinutes));

  /// Actual travel duration — only available when the journey is completed.
  Duration? get actualDuration {
    if (completedAt == null) return null;
    return completedAt!.difference(startedAt);
  }

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'startLocation': GeoPoint(
        startLocation.latitude,
        startLocation.longitude,
      ),
      'destination': GeoPoint(destination.latitude, destination.longitude),
      'startedAt': Timestamp.fromDate(startedAt),
      'etaMinutes': etaMinutes,
      'status': status,
      'alertTriggered': alertTriggered,
    };
  }

  factory JourneySession.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final data = snapshot.data()!;
    final start = data['startLocation'] as GeoPoint;
    final dest = data['destination'] as GeoPoint;
    final completedRaw = data['completedAt'];
    return JourneySession(
      id: snapshot.id,
      userId: data['userId'] as String,
      startLocation: LatLng(start.latitude, start.longitude),
      destination: LatLng(dest.latitude, dest.longitude),
      startedAt: (data['startedAt'] as Timestamp).toDate(),
      etaMinutes: (data['etaMinutes'] as num).toInt(),
      status: data['status'] as String,
      alertTriggered: (data['alertTriggered'] as bool?) ?? false,
      completedAt: completedRaw is Timestamp ? completedRaw.toDate() : null,
      startAddress: data['startAddress'] as String?,
      destinationAddress: data['destinationAddress'] as String?,
    );
  }
}
