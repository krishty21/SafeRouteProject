import 'package:cloud_firestore/cloud_firestore.dart';

class SafetyRating {
  final String id;
  final double latitude;
  final double longitude;
  final int rating; // 1 to 5 (1=Unsafe, 5=Safe)
  final String tags; // e.g., "Lighting", "Crowd"
  final DateTime timestamp;

  SafetyRating({
    required this.id,
    required this.latitude,
    required this.longitude,
    required this.rating,
    required this.tags,
    required this.timestamp,
  });

  // Convert to Map for Firestore
  Map<String, dynamic> toMap() {
    return {
      'latitude': latitude,
      'longitude': longitude,
      'rating': rating,
      'tags': tags,
      'timestamp': timestamp,
    };
  }
}