import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

class Checkpoint {
  Checkpoint({
    required this.id,
    required this.name,
    required this.type,
    required this.description,
    required this.location,
    required this.createdBy,
    required this.createdAt,
    required this.verificationCount,
    required this.isVerified,
    this.photoUrl,
    required this.verifiedBy,
  });

  final String id;
  final String name;
  final String type;
  final String description;
  final LatLng location;
  final String createdBy;
  final DateTime createdAt;
  final int verificationCount;
  final bool isVerified;
  final String? photoUrl;
  final List<String> verifiedBy;

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'type': type,
      'description': description,
      'location': GeoPoint(location.latitude, location.longitude),
      'createdBy': createdBy,
      'createdAt': Timestamp.fromDate(createdAt),
      'verificationCount': verificationCount,
      'isVerified': isVerified,
      'photoUrl': photoUrl,
      'verifiedBy': verifiedBy,
    };
  }

  factory Checkpoint.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data()!;
    final point = data['location'] as GeoPoint;

    return Checkpoint(
      id: doc.id,
      name: data['name'] as String,
      type: data['type'] as String,
      description: data['description'] as String? ?? '',
      location: LatLng(point.latitude, point.longitude),
      createdBy: data['createdBy'] as String,
      createdAt: (data['createdAt'] as Timestamp).toDate(),
      verificationCount: (data['verificationCount'] as num?)?.toInt() ?? 0,
      isVerified: (data['isVerified'] as bool?) ?? false,
      photoUrl: data['photoUrl'] as String?,
      verifiedBy: (data['verifiedBy'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(),
    );
  }
}
