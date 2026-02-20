import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:flutter/material.dart';
import 'safety_model.dart';

class SafetyService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Grid size in degrees (approximately 500m at equator)
  static const double gridSize = 0.0045;

  /// Calculate grid ID from latitude and longitude
  /// This groups nearby locations into the same area for privacy and aggregation
  String calculateGridId(double lat, double lng) {
    int gridLat = (lat / gridSize).floor();
    int gridLng = (lng / gridSize).floor();
    return '${gridLat}_$gridLng';
  }

  /// Calculate current time slot (0-7 representing 3-hour periods)
  /// 0: 0-3am, 1: 3-6am, 2: 6-9am, 3: 9am-12pm
  /// 4: 12-3pm, 5: 3-6pm, 6: 6-9pm, 7: 9pm-12am
  int calculateTimeSlot([DateTime? dateTime]) {
    final time = dateTime ?? DateTime.now();
    return time.hour ~/ 3;
  }

  /// Get time slot description
  String getTimeSlotDescription(int slot) {
    const descriptions = [
      '12am-3am',
      '3am-6am',
      '6am-9am',
      '9am-12pm',
      '12pm-3pm',
      '3pm-6pm',
      '6pm-9pm',
      '9pm-12am',
    ];
    return descriptions[slot];
  }

  /// Submit a safety rating
  Future<void> submitRating({
    required double latitude,
    required double longitude,
    required int rating,
    required String tags,
  }) async {
    final gridId = calculateGridId(latitude, longitude);
    final timeSlot = calculateTimeSlot();
    final timestamp = DateTime.now();

    final ratingData = SafetyRating(
      id: timestamp.millisecondsSinceEpoch.toString(),
      latitude: latitude,
      longitude: longitude,
      rating: rating,
      tags: tags,
      timestamp: timestamp,
      gridId: gridId,
      timeSlot: timeSlot,
    );

    await _firestore.collection('safety_ratings').add(ratingData.toMap());
  }

  /// Get aggregated safety ratings for a specific area and time slot
  Future<Map<String, double>> getAggregatedRatings({
    required String gridId,
    int? timeSlot,
  }) async {
    final slot = timeSlot ?? calculateTimeSlot();

    // Query ratings for this grid and time slot
    final query = await _firestore
        .collection('safety_ratings')
        .where('gridId', isEqualTo: gridId)
        .where('timeSlot', isEqualTo: slot)
        .get();

    if (query.docs.isEmpty) {
      return {'score': 0.0, 'count': 0.0};
    }

    // Calculate weighted average (more recent ratings have more weight)
    double totalWeightedScore = 0;
    double totalWeight = 0;
    final now = DateTime.now();

    for (var doc in query.docs) {
      final data = doc.data();
      final rating = (data['rating'] as num).toDouble();
      final timestamp = (data['timestamp'] as Timestamp).toDate();

      // Calculate weight based on age (max 30 days, older = less weight)
      final ageInDays = now.difference(timestamp).inDays;
      final weight = ageInDays > 30 ? 0 : max(0.1, 1.0 - (ageInDays / 30));

      totalWeightedScore += rating * weight;
      totalWeight += weight;
    }

    final averageScore = totalWeight > 0
        ? totalWeightedScore / totalWeight
        : 0.0;

    return {'score': averageScore, 'count': query.docs.length.toDouble()};
  }

  /// Calculate safety score for a specific location
  Future<double> calculateSafetyScore({
    required double latitude,
    required double longitude,
    int? timeSlot,
  }) async {
    final gridId = calculateGridId(latitude, longitude);
    final result = await getAggregatedRatings(
      gridId: gridId,
      timeSlot: timeSlot,
    );
    return result['score'] ?? 0.0;
  }

  /// Get color for safety score (for polyline visualization)
  Color getSafetyColor(double score) {
    if (score == 0) {
      return Colors.grey.shade400; // No data
    } else if (score >= 4.0) {
      return Colors.green; // Safe
    } else if (score >= 2.5) {
      return Colors.orange; // Moderate
    } else {
      return Colors.red; // Unsafe
    }
  }

  /// Get safety description
  String getSafetyDescription(double score) {
    if (score == 0) {
      return 'No safety data available';
    } else if (score >= 4.0) {
      return 'Safe area (${score.toStringAsFixed(1)}/5)';
    } else if (score >= 2.5) {
      return 'Moderate safety (${score.toStringAsFixed(1)}/5)';
    } else {
      return 'Caution advised (${score.toStringAsFixed(1)}/5)';
    }
  }

  /// Get safety ratings for multiple points along a route
  Future<List<Map<String, dynamic>>> getRouteSafetyData({
    required List<LatLng> routePoints,
    int? timeSlot,
  }) async {
    final List<Map<String, dynamic>> safetyData = [];

    // Sample points along the route (every ~10 points to avoid too many queries)
    final sampleInterval = max(1, (routePoints.length / 20).floor());

    for (int i = 0; i < routePoints.length; i += sampleInterval) {
      final point = routePoints[i];
      final score = await calculateSafetyScore(
        latitude: point.latitude,
        longitude: point.longitude,
        timeSlot: timeSlot,
      );

      safetyData.add({
        'point': point,
        'score': score,
        'color': getSafetyColor(score),
      });
    }

    return safetyData;
  }

  /// Get recent ratings count for a location (for user feedback)
  Future<int> getRecentRatingsCount({
    required double latitude,
    required double longitude,
    int daysBack = 7,
  }) async {
    final gridId = calculateGridId(latitude, longitude);
    final cutoffDate = DateTime.now().subtract(Duration(days: daysBack));

    final query = await _firestore
        .collection('safety_ratings')
        .where('gridId', isEqualTo: gridId)
        .where('timestamp', isGreaterThan: Timestamp.fromDate(cutoffDate))
        .get();

    return query.docs.length;
  }
}
