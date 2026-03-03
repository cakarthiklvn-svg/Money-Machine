import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/user_model.dart';

/// Auth provider — uses Firebase Authentication + Firestore user profiles.
///
/// After sign-in, loads the user profile from Firestore to determine role & status.
/// The first user to ever register is auto-promoted to admin.
class AuthProvider extends ChangeNotifier {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  bool _isLoading = false;
  String? _error;
  AppUser? _appUser;

  bool get isLoggedIn => _auth.currentUser != null;
  bool get isLoading => _isLoading;
  String? get userId => _auth.currentUser?.uid;
  String? get email => _auth.currentUser?.email;
  String? get displayName => _auth.currentUser?.displayName;
  String? get photoUrl => _auth.currentUser?.photoURL;
  String? get error => _error;

  /// Role & status
  AppUser? get appUser => _appUser;
  bool get isAdmin => _appUser?.isAdmin ?? false;
  bool get isApproved => _appUser?.isApproved ?? false;
  bool get isPending => _appUser?.isPending ?? true;
  String get userRole => _appUser?.role ?? 'user';
  String get userStatus => _appUser?.status ?? 'pending';

  /// The hardcoded admin email
  static const String adminEmail = 'meekarthik143@gmail.com';

  AuthProvider() {
    _auth.authStateChanges().listen((user) async {
      if (user != null) {
        await loadUserProfile();
      } else {
        _appUser = null;
      }
      notifyListeners();
    });
  }

  /// Load or create user profile in Firestore
  Future<void> loadUserProfile() async {
    final user = _auth.currentUser;
    if (user == null) return;

    try {
      final doc = await _db.collection('users').doc(user.uid).get();

      if (doc.exists) {
        _appUser = AppUser.fromMap(doc.data()!);
      } else {
        // First-time user — determine role
        final isFirstAdmin = user.email?.toLowerCase() == adminEmail.toLowerCase();

        _appUser = AppUser(
          uid: user.uid,
          email: user.email ?? '',
          displayName: user.displayName ?? user.email?.split('@').first ?? 'User',
          role: isFirstAdmin ? 'admin' : 'user',
          status: isFirstAdmin ? 'approved' : 'pending',
          createdAt: DateTime.now(),
        );

        await _db.collection('users').doc(user.uid).set(_appUser!.toMap());
      }
    } catch (e) {
      print('[AuthProvider] Error loading user profile: $e');
      // Fallback: treat as pending user
      _appUser = AppUser(
        uid: user.uid,
        email: user.email ?? '',
        displayName: user.displayName ?? 'User',
        role: 'user',
        status: 'pending',
        createdAt: DateTime.now(),
      );
    }
    notifyListeners();
  }

  /// Refresh user profile from Firestore (e.g. after admin approves)
  Future<void> refreshProfile() async {
    await loadUserProfile();
  }

  // ─── Admin Functions ──────────────────────────────────────────────────

  /// Get all users (admin only)
  Future<List<AppUser>> getAllUsers() async {
    try {
      // Fetch without orderBy to avoid needing a Firestore composite index
      final snapshot = await _db.collection('users').get();
      final users = snapshot.docs
          .map((doc) => AppUser.fromMap(doc.data()))
          .toList();
      // Sort client-side by createdAt descending
      users.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return users;
    } catch (e) {
      print('[AuthProvider] Error fetching users: $e');
      return [];
    }
  }


  /// Approve a user (admin only)
  Future<void> approveUser(String uid) async {
    try {
      await _db.collection('users').doc(uid).update({'status': 'approved'});
    } catch (e) {
      print('[AuthProvider] Error approving user: $e');
    }
  }

  /// Reject a user (admin only)
  Future<void> rejectUser(String uid) async {
    try {
      await _db.collection('users').doc(uid).update({'status': 'rejected'});
    } catch (e) {
      print('[AuthProvider] Error rejecting user: $e');
    }
  }

  // ─── Email Auth ───────────────────────────────────────────────────────

  Future<bool> signInWithEmail(String email, String password) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      await _auth.signInWithEmailAndPassword(email: email, password: password);
      await loadUserProfile();
      _isLoading = false;
      notifyListeners();
      return true;
    } on FirebaseAuthException catch (e) {
      _error = _getErrorMessage(e.code);
      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> signUpWithEmail(String email, String password, String name) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      await credential.user?.updateDisplayName(name);
      await loadUserProfile();
      _isLoading = false;
      notifyListeners();
      return true;
    } on FirebaseAuthException catch (e) {
      _error = _getErrorMessage(e.code);
      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> signInWithGoogle() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final GoogleSignInAccount? googleUser = await GoogleSignIn().signIn();
      if (googleUser == null) {
        _isLoading = false;
        notifyListeners();
        return false;
      }
      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      await _auth.signInWithCredential(credential);
      await loadUserProfile();
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> signOut() async {
    await _auth.signOut();
    await GoogleSignIn().signOut();
    _appUser = null;
    _error = null;
    notifyListeners();
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  String _getErrorMessage(String code) {
    switch (code) {
      case 'user-not-found':
        return 'No user found with this email.';
      case 'wrong-password':
        return 'Wrong password provided.';
      case 'email-already-in-use':
        return 'An account already exists with this email.';
      case 'weak-password':
        return 'The password is too weak.';
      case 'invalid-email':
        return 'The email address is invalid.';
      default:
        return 'Authentication failed. Please try again.';
    }
  }
}
