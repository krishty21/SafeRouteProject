import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'safety_model.dart';

class SafetyService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Grid size in degrees (approximately 500m at equator)
  static const double gridSize = 0.0045;

  /// Calculate grid ID from latitude and longitude
  String calculateGridId(double lat, double lng) {
    final gridLat = (lat / gridSize).floor();
    final gridLng = (lng / gridSize).floor();
    return '${gridLat}_$gridLng';
  }

  /// Calculate current time slot (0–7 representing 3-hour periods)
  /// 0: 12–3am, 1: 3–6am, 2: 6–9am, 3: 9am–12pm
  /// 4: 12–3pm, 5: 3–6pm, 6: 6–9pm, 7: 9pm–12am
  int calculateTimeSlot([DateTime? dateTime]) {
    return (dateTime ?? DateTime.now()).hour ~/ 3;
  }

  String getTimeSlotDescription(int slot) {
    const descriptions = [
      '12am–3am', '3am–6am', '6am–9am', '9am–12pm',
      '12pm–3pm', '3pm–6pm', '6pm–9pm', '9pm–12am',
    ];
    return descriptions[slot.clamp(0, 7)];
  }

  // ── Submit a rating ─────────────────────────────────────────────────────────

  Future<void> submitRating({
    required double latitude,
    required double longitude,
    required int rating,
    required String tags,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw Exception('You must be signed in to submit a rating.');
    }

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
      userId: user.uid, // required by Firestore rules
    );

    await _firestore.collection('safety_ratings').add(ratingData.toMap());
  }

  // ── Read ratings ────────────────────────────────────────────────────────────

  Future<Map<String, double>> getAggregatedRatings({
    required String gridId,
    int? timeSlot,
  }) async {
    final slot = timeSlot ?? calculateTimeSlot();

    final query = await _firestore
        .collection('safety_ratings')
        .where('gridId', isEqualTo: gridId)
        .where('timeSlot', isEqualTo: slot)
        .get();

    if (query.docs.isEmpty) {
      return {'score': 0.0, 'count': 0.0};
    }

    double totalWeightedScore = 0;
    double totalWeight = 0;
    final now = DateTime.now();

    for (final doc in query.docs) {
      final data = doc.data();
      final rating = (data['rating'] as num).toDouble();
      final timestamp = (data['timestamp'] as Timestamp).toDate();
      final ageInDays = now.difference(timestamp).inDays;
      final weight = ageInDays > 30 ? 0 : max(0.1, 1.0 - (ageInDays / 30));
      totalWeightedScore += rating * weight;
      totalWeight += weight;
    }

    final averageScore =
        totalWeight > 0 ? totalWeightedScore / totalWeight : 0.0;
    return {'score': averageScore, 'count': query.docs.length.toDouble()};
  }

  Future<double> calculateSafetyScore({
    required double latitude,
    required double longitude,
    int? timeSlot,
  }) async {
    final gridId = calculateGridId(latitude, longitude);
    final result =
        await getAggregatedRatings(gridId: gridId, timeSlot: timeSlot);
    return result['score'] ?? 0.0;
  }

  Color getSafetyColor(double score) {
    if (score == 0) return Colors.grey.shade400;
    if (score >= 4.0) return Colors.green;
    if (score >= 2.5) return Colors.orange;
    return Colors.red;
  }

  String getSafetyDescription(double score) {
    if (score == 0) return 'No safety data available';
    if (score >= 4.0) return 'Safe area (${score.toStringAsFixed(1)}/5)';
    if (score >= 2.5) return 'Moderate safety (${score.toStringAsFixed(1)}/5)';
    return 'Caution advised (${score.toStringAsFixed(1)}/5)';
  }

  /// Get safety colour-coded data for each segment along a route.
  /// Each entry has: 'point', 'score', 'color'.
  Future<List<Map<String, dynamic>>> getRouteSafetyData({
    required List<LatLng> routePoints,
    int? timeSlot,
  }) async {
    final List<Map<String, dynamic>> safetyData = [];

    // Sample ~20 points along the route to avoid too many Firestore reads.
    final sampleInterval = max(1, (routePoints.length / 20).floor());

    for (int i = 0; i < routePoints.length; i += sampleInterval) {
      final point = routePoints[i];
      try {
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
      } catch (_) {
        // If a single sample fails (e.g. network), use no-data grey.
        safetyData.add({
          'point': point,
          'score': 0.0,
          'color': Colors.grey.shade400,
        });
      }
    }

    return safetyData;
  }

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
        .where('timestamp',
            isGreaterThan: Timestamp.fromDate(cutoffDate))
        .get();

    return query.docs.length;
  }
}
