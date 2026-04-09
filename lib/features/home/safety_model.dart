import 'package:cloud_firestore/cloud_firestore.dart';

class SafetyRating {
  final String id;
  final double latitude;
  final double longitude;
  final int rating; // 1 to 5 (1=Unsafe, 5=Safe)
  final String tags; // e.g., "Lighting, Crowd"
  final DateTime timestamp;
  final String gridId; // Grid-based area identifier (e.g., "123_456")
  final int timeSlot;
  final String
      userId; // UID of the submitting user (required by Firestore rules)
  SafetyRating({
    required this.id,
    required this.latitude,
    required this.longitude,
    required this.rating,
    required this.tags,
    required this.timestamp,
    required this.gridId,
    required this.timeSlot,
    required this.userId,
  });

  // Convert to Map for Firestore
  Map<String, dynamic> toMap() {
    return {
      'latitude': latitude,
      'longitude': longitude,
      'rating': rating,
      'tags': tags,
      'timestamp':
          Timestamp.fromDate(timestamp), // ← store as Firestore Timestamp
      'gridId': gridId,
      'timeSlot': timeSlot,
      'userId': userId,
    };
  }

  factory SafetyRating.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return SafetyRating(
      id: doc.id,
      latitude: (data['latitude'] as num).toDouble(),
      longitude: (data['longitude'] as num).toDouble(),
      rating: data['rating'] as int,
      tags: data['tags'] as String? ?? '',
      timestamp: (data['timestamp'] as Timestamp).toDate(),
      gridId: data['gridId'] as String,
      timeSlot: data['timeSlot'] as int,
      userId: data['userId'] as String? ?? '',
    );
  }
}
