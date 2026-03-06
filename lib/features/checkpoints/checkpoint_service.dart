import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:image_picker/image_picker.dart';

import 'checkpoint_model.dart';

class CheckpointService {
  CheckpointService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    FirebaseStorage? storage,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _auth = auth ?? FirebaseAuth.instance,
       _storage = storage ?? FirebaseStorage.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final FirebaseStorage _storage;

  CollectionReference<Map<String, dynamic>> get _checkpoints =>
      _firestore.collection('checkpoints');

  Stream<List<Checkpoint>> streamVerifiedCheckpoints({String? type}) {
    final normalizedType = (type ?? '').trim().toLowerCase();
    final filterByType = normalizedType.isNotEmpty && normalizedType != 'all';

    // Keep this query index-safe for fresh Firestore projects.
    return _checkpoints.where('isVerified', isEqualTo: true).snapshots().map((
      snapshot,
    ) {
      final checkpoints = snapshot.docs.map(Checkpoint.fromSnapshot).where((
        checkpoint,
      ) {
        if (!filterByType) return true;
        return checkpoint.type == normalizedType;
      }).toList();

      checkpoints.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return checkpoints;
    });
  }

  Future<CheckpointSubmissionResult> submitCheckpoint({
    required String name,
    required String type,
    required String description,
    required LatLng location,
    XFile? imageFile,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('User not signed in.');
    }

    final duplicate = await _findDuplicate(
      name: name,
      type: type,
      location: location,
    );
    if (duplicate != null) {
      return CheckpointSubmissionResult(
        checkpoint: duplicate,
        isDuplicate: true,
      );
    }

    String? photoUrl;
    if (imageFile != null) {
      final Uint8List bytes = await imageFile.readAsBytes();
      final ref = _storage.ref().child(
        'checkpoint_photos/${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
      photoUrl = await ref.getDownloadURL();
    }

    final newCheckpoint = Checkpoint(
      id: '',
      name: name.trim(),
      type: type.trim().toLowerCase(),
      description: description.trim(),
      location: location,
      createdBy: user.uid,
      createdAt: DateTime.now(),
      verificationCount: 1,
      isVerified: false,
      photoUrl: photoUrl,
      verifiedBy: [user.uid],
    );

    final ref = await _checkpoints.add(newCheckpoint.toMap());
    final createdDoc = await ref.get();
    return CheckpointSubmissionResult(
      checkpoint: Checkpoint.fromSnapshot(createdDoc),
      isDuplicate: false,
    );
  }

  Future<void> verifyCheckpoint(String checkpointId) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('User not signed in.');
    }

    await _firestore.runTransaction((transaction) async {
      final docRef = _checkpoints.doc(checkpointId);
      final doc = await transaction.get(docRef);
      final data = doc.data();
      if (data == null) return;

      final verifiedBy = (data['verifiedBy'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList();

      if (verifiedBy.contains(user.uid)) return;

      verifiedBy.add(user.uid);
      final verificationCount = verifiedBy.length;
      transaction.update(docRef, {
        'verifiedBy': verifiedBy,
        'verificationCount': verificationCount,
        'isVerified': verificationCount >= 3,
      });
    });
  }

  Future<Checkpoint?> findNearestCheckpoint({
    required LatLng from,
    String? type,
  }) async {
    final normalizedType = (type ?? '').trim().toLowerCase();
    final filterByType = normalizedType.isNotEmpty && normalizedType != 'all';

    final snapshot = await _checkpoints
        .where('isVerified', isEqualTo: true)
        .limit(200)
        .get();
    if (snapshot.docs.isEmpty) return null;

    Checkpoint? nearest;
    double minDistance = double.infinity;

    for (final doc in snapshot.docs) {
      final checkpoint = Checkpoint.fromSnapshot(doc);
      if (filterByType && checkpoint.type != normalizedType) continue;
      final distance = Geolocator.distanceBetween(
        from.latitude,
        from.longitude,
        checkpoint.location.latitude,
        checkpoint.location.longitude,
      );
      if (distance < minDistance) {
        minDistance = distance;
        nearest = checkpoint;
      }
    }

    return nearest;
  }

  Future<Checkpoint?> _findDuplicate({
    required String name,
    required String type,
    required LatLng location,
  }) async {
    final snapshot = await _checkpoints
        .where('type', isEqualTo: type.trim().toLowerCase())
        .limit(50)
        .get();

    final normalizedName = name.trim().toLowerCase();
    for (final doc in snapshot.docs) {
      final checkpoint = Checkpoint.fromSnapshot(doc);
      if (checkpoint.name.trim().toLowerCase() != normalizedName) continue;

      final distance = Geolocator.distanceBetween(
        location.latitude,
        location.longitude,
        checkpoint.location.latitude,
        checkpoint.location.longitude,
      );
      if (distance <= 100) {
        return checkpoint;
      }
    }
    return null;
  }
}

class CheckpointSubmissionResult {
  CheckpointSubmissionResult({
    required this.checkpoint,
    required this.isDuplicate,
  });

  final Checkpoint checkpoint;
  final bool isDuplicate;
}
