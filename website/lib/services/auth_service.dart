import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import '../models/app_user.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Stream<User?> get authStateChanges => _auth.authStateChanges();

  User? get currentUser => _auth.currentUser;

  /// Registers a new Firebase account and saves its profile in Firestore.
  Future<AppUser?> register({
    required String fullName,
    required String email,
    required String password,
    required UserRole role,
  }) async {
    final normalizedName = fullName.trim();
    final normalizedEmail = email.trim();

    final credential = await _auth.createUserWithEmailAndPassword(
      email: normalizedEmail,
      password: password,
    );

    final user = credential.user;

    if (user == null) {
      throw FirebaseAuthException(
        code: 'user-creation-failed',
        message: 'Firebase did not return a user after registration.',
      );
    }

    await user.updateDisplayName(normalizedName);

    final appUser = AppUser(
      uid: user.uid,
      fullName: normalizedName,
      email: normalizedEmail,
      role: role,
    );

    await _db.collection('users').doc(user.uid).set(appUser.toMap());

    return appUser;
  }

  /// Signs in and retrieves the user's Firestore profile.
  Future<AppUser?> login({
    required String email,
    required String password,
  }) async {
    final credential = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );

    final user = credential.user;

    if (user == null) {
      throw FirebaseAuthException(
        code: 'user-not-found',
        message: 'No authenticated user was returned.',
      );
    }

    final doc = await _db.collection('users').doc(user.uid).get();

    if (!doc.exists || doc.data() == null) {
      return null;
    }

    return AppUser.fromMap(user.uid, doc.data()!);
  }

  /// Retrieves the currently signed-in user's Firestore profile.
  Future<AppUser?> getCurrentAppUser() async {
    final user = _auth.currentUser;

    if (user == null) return null;

    final doc = await _db.collection('users').doc(user.uid).get();

    if (!doc.exists || doc.data() == null) {
      return null;
    }

    return AppUser.fromMap(user.uid, doc.data()!);
  }

  /// Provides a fallback name if the Firestore profile has no name.
  String? get fallbackName {
    final user = _auth.currentUser;
    final displayName = user?.displayName;

    if (displayName != null && displayName.trim().isNotEmpty) {
      return displayName.trim();
    }

    final email = user?.email;

    if (email != null && email.contains('@')) {
      return email.split('@').first;
    }

    return null;
  }

  /// Updates the user's name without overwriting their role or photo.
  Future<void> updateProfile({
    required String fullName,
  }) async {
    final user = _auth.currentUser;

    if (user == null) {
      throw FirebaseAuthException(
        code: 'not-authenticated',
        message: 'Please log in before updating your profile.',
      );
    }

    final normalizedName = fullName.trim();

    if (normalizedName.isEmpty) {
      throw ArgumentError('Full name cannot be empty.');
    }

    await _db.collection('users').doc(user.uid).set({
      'fullName': normalizedName,
      'email': user.email ?? '',
    }, SetOptions(merge: true));

    await user.updateDisplayName(normalizedName);
  }

  /// Saves a small profile photo directly in Firestore.
  /// This does not use Firebase Storage.
  Future<void> uploadProfilePhoto(XFile image) async {
    final user = _auth.currentUser;

    if (user == null) {
      throw FirebaseAuthException(
        code: 'not-authenticated',
        message: 'Please log in before updating your profile photo.',
      );
    }

    final bytes = await image.readAsBytes();

    if (bytes.isEmpty) {
      throw ArgumentError('The selected image could not be read.');
    }

    // Keep the Base64 data small enough for a Firestore document.
    // Base64 increases the original file size by approximately 33%.
    if (bytes.length > 600 * 1024) {
      throw ArgumentError(
        'The photo is too large. Please choose a smaller image.',
      );
    }

    final encodedPhoto = base64Encode(bytes);

    // Store the actual image data. Merge preserves name, email and role.
    await _db.collection('users').doc(user.uid).set({
      'photoUrl': 'data:image/jpeg;base64,$encodedPhoto',
    }, SetOptions(merge: true));

    // Refresh the local profile data if needed by Firebase Auth consumers.
    await user.reload();
  }

  /// Signs out the current user.
  Future<void> logout() async {
    await _auth.signOut();
  }

  /// Sends a password-reset email.
  Future<void> resetPassword(String email) async {
    final normalizedEmail = email.trim();

    if (normalizedEmail.isEmpty) {
      throw ArgumentError('Email cannot be empty.');
    }

    await _auth.sendPasswordResetEmail(email: normalizedEmail);
  }
}
