import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/app_user.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Stream<User?> get authStateChanges => _auth.authStateChanges();

  User? get currentUser => _auth.currentUser;

  Future<AppUser?> register({
    required String fullName,
    required String email,
    required String password,
    required UserRole role,
  }) async {
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );

    final uid = credential.user!.uid;
    final appUser = AppUser(
      uid: uid,
      fullName: fullName,
      email: email,
      role: role,
    );

    await _db.collection('users').doc(uid).set(appUser.toMap());
    return appUser;
  }

  Future<AppUser?> login({
    required String email,
    required String password,
  }) async {
    final credential = await _auth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );

    final uid = credential.user!.uid;
    final doc = await _db.collection('users').doc(uid).get();
    if (!doc.exists) return null;
    return AppUser.fromMap(uid, doc.data()!);
  }

  Future<AppUser?> getCurrentAppUser() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return null;

    final doc = await _db.collection('users').doc(uid).get();
    if (!doc.exists) return null;
    return AppUser.fromMap(uid, doc.data()!);
  }

  /// Used when the Firestore profile has no name yet.
  /// Falls back to the Auth display name, then the part of the email before "@".
  String? get fallbackName {
    final u = _auth.currentUser;
    final dn = u?.displayName;
    if (dn != null && dn.trim().isNotEmpty) return dn.trim();
    final email = u?.email;
    if (email != null && email.contains('@')) return email.split('@').first;
    return null;
  }

  /// Saves editable profile fields. Creates the users/{uid} doc if it's missing.
  Future<void> updateProfile({
    required String fullName,
    required String location,
  }) async {
    final user = _auth.currentUser;
    if (user == null) return;
    await _db.collection('users').doc(user.uid).set({
      'fullName': fullName,
      'location': location,
      'email': user.email ?? '',
    }, SetOptions(merge: true));
  }

  Future<void> logout() async {
    await _auth.signOut();
  }

  Future<void> resetPassword(String email) async {
    await _auth.sendPasswordResetEmail(email: email);
  }
}
