import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../auth/user_profile_service.dart';
import '../emergency/emergency_alert_service.dart';
import 'journey_model.dart';

class JourneyService {
  JourneyService({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    UserProfileService? userProfileService,
    EmergencyAlertService? emergencyAlertService,
  }) : _auth = auth ?? FirebaseAuth.instance,
       _firestore = firestore ?? FirebaseFirestore.instance,
       _userProfileService = userProfileService ?? UserProfileService(),
       _emergencyAlertService =
           emergencyAlertService ?? EmergencyAlertService();

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final UserProfileService _userProfileService;
  final EmergencyAlertService _emergencyAlertService;

  CollectionReference<Map<String, dynamic>> get _journeys =>
      _firestore.collection('journeys');

  Future<JourneySession> startJourney({
    required LatLng startLocation,
    required LatLng destination,
    required int etaMinutes,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('User not signed in.');
    }

    final current = await getActiveJourney();
    if (current != null) {
      await completeJourney(current.id);
    }

    final payload = JourneySession(
      id: '',
      userId: user.uid,
      startLocation: startLocation,
      destination: destination,
      startedAt: DateTime.now(),
      etaMinutes: etaMinutes,
      status: 'active',
      alertTriggered: false,
    );

    final ref = await _journeys.add(payload.toMap());
    final doc = await ref.get();
    return JourneySession.fromSnapshot(doc);
  }

  Future<JourneySession?> getActiveJourney() async {
    final user = _auth.currentUser;
    if (user == null) return null;

    final query = await _journeys
        .where('userId', isEqualTo: user.uid)
        .where('status', isEqualTo: 'active')
        .limit(1)
        .get();

    if (query.docs.isEmpty) return null;
    return JourneySession.fromSnapshot(query.docs.first);
  }

  Stream<JourneySession?> watchActiveJourney() {
    final user = _auth.currentUser;
    if (user == null) return const Stream<JourneySession?>.empty();

    return _journeys
        .where('userId', isEqualTo: user.uid)
        .where('status', isEqualTo: 'active')
        .limit(1)
        .snapshots()
        .map((snapshot) {
          if (snapshot.docs.isEmpty) return null;
          return JourneySession.fromSnapshot(snapshot.docs.first);
        });
  }

  Future<void> completeJourney(String journeyId) async {
    await _journeys.doc(journeyId).update({
      'status': 'completed',
      'completedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Stream of completed journeys for the signed-in user, newest first.
  ///
  /// ⚠️ Requires a composite Firestore index:
  ///    Collection: journeys
  ///    Fields:     userId (ASC), status (ASC), completedAt (DESC)
  /// Firebase Console → Firestore → Indexes → Add composite index.
  Stream<List<JourneySession>> watchCompletedJourneys() {
    final user = _auth.currentUser;
    if (user == null) return const Stream.empty();

    return _journeys
        .where('userId', isEqualTo: user.uid)
        .where('status', isEqualTo: 'completed')
        .orderBy('completedAt', descending: true)
        .limit(50)
        .snapshots()
        .map((snap) => snap.docs
            .map(JourneySession.fromSnapshot)
            .toList());
  }

  /// Permanently deletes a journey log entry.
  Future<void> deleteJourney(String journeyId) async {
    await _journeys.doc(journeyId).delete();
  }

  Future<void> checkAndTriggerOverdueAlert(JourneySession journey) async {
    if (journey.status != 'active' || journey.alertTriggered) return;

    final threshold = journey.expectedArrival.add(const Duration(minutes: 5));
    if (DateTime.now().isBefore(threshold)) return;

    final contacts = await _userProfileService.getEmergencyContacts();
    if (contacts.isEmpty) return;

    await _emergencyAlertService.triggerEmergency(
      contacts: contacts,
      triggerSource: 'Journey overdue',
    );

    await _journeys.doc(journey.id).update({
      'alertTriggered': true,
      'alertTriggeredAt': FieldValue.serverTimestamp(),
    });
  }
}
