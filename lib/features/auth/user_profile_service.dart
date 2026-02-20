import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class UserProfileService {
  UserProfileService({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  Future<DocumentSnapshot<Map<String, dynamic>>?>
  getCurrentUserProfile() async {
    final user = _auth.currentUser;
    if (user == null) return null;
    return _firestore.collection('users').doc(user.uid).get();
  }

  Future<bool> hasCompletedProfile() async {
    final snapshot = await getCurrentUserProfile();
    if (snapshot == null || !snapshot.exists) return false;

    final data = snapshot.data();
    if (data == null) return false;

    final name = (data['name'] as String?)?.trim() ?? '';
    final contacts = (data['emergencyContacts'] as List<dynamic>?)
        ?.whereType<String>()
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    return name.isNotEmpty && contacts != null && contacts.length >= 3;
  }

  Future<List<String>> getEmergencyContacts() async {
    final snapshot = await getCurrentUserProfile();
    if (snapshot == null || !snapshot.exists) return [];
    final data = snapshot.data();
    if (data == null) return [];

    return (data['emergencyContacts'] as List<dynamic>? ?? const [])
        .whereType<String>()
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }
}
