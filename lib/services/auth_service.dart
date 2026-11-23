import '../core/backend/native_supabase_auth.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'rental_alerts_service.dart';

class AuthService {
  AuthService._();

  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static final GoogleSignIn _googleSignIn = GoogleSignIn.instance;
  static final _preparingSession = ValueNotifier(false);
  static bool _googleInitialized = false;

  static ValueListenable<bool> get preparingSession => _preparingSession;

  static Future<T> _prepareSession<T>(Future<T> Function() prepare) async {
    if (_preparingSession.value || currentUser != null) {
      throw FirebaseAuthException(code: 'auth-in-progress');
    }
    _preparingSession.value = true;
    try {
      if (_auth.currentUser != null) await _auth.signOut();
      return await prepare();
    } catch (_) {
      if (_auth.currentUser != null) await _auth.signOut();
      rethrow;
    } finally {
      _preparingSession.value = false;
    }
  }

  // ============================================================
  // CURRENT USER
  // ============================================================

  static User? get currentUser {
    final user = _auth.currentUser;
    if (user == null || _preparingSession.value) return null;

    // A phone-only session may remain after the app closes during signup.
    // The account can be resumed by verifying the number again.
    final providers = user.providerData;
    if (providers.length == 1 && providers.first.providerId == 'phone') {
      return null;
    }
    return user;
  }

  static String? get uid => NativeSupabaseAuth.enabled
      ? NativeSupabaseAuth.profileId
      : currentUser?.uid;

  static bool get isSignedIn => uid != null;

  static Stream<User?> get authStateChanges => _auth.userChanges();

  static String get displayName {
    if (NativeSupabaseAuth.enabled) return NativeSupabaseAuth.displayName;
    final user = currentUser;

    if (user == null) return 'Griyo User';

    final name = user.displayName?.trim();

    if (name != null && name.isNotEmpty) {
      return name;
    }

    return 'Griyo User';
  }

  static String? get photoUrl => NativeSupabaseAuth.enabled
      ? NativeSupabaseAuth.photoUrl
      : currentUser?.photoURL;

  static String? get email => NativeSupabaseAuth.enabled
      ? NativeSupabaseAuth.user?.email
      : currentUser?.email;

  // Compatibility for existing services.
  static Future<User?> ensureSignedIn() async {
    return currentUser;
  }

  // ============================================================
  // PHONE HELPERS
  // ============================================================

  static String normalizeBangladeshPhone(String value) {
    final compact = value.trim().replaceAll(RegExp(r'[\s()-]'), '');
    final digits = compact.replaceAllMapped(
      RegExp(r'[০-৯]'),
      (match) => (match[0]!.codeUnitAt(0) - '০'.codeUnitAt(0)).toString(),
    );
    final match = RegExp(r'^(?:\+?880|0)?(1[3-9]\d{8})$').firstMatch(digits);
    if (match == null) {
      throw const FormatException('Invalid Bangladesh mobile number');
    }
    return '+880${match[1]}';
  }

  static String _phoneToInternalEmail(String phone) {
    final normalized = normalizeBangladeshPhone(phone);

    final digits = normalized.replaceAll('+', '');

    return '$digits@griyo.app';
  }

  static Future<void> verifyPhoneNumber({
    required String phoneNumber,
    required void Function(PhoneAuthCredential credential) onAutoVerified,
    required void Function(String verificationId, int? resendToken) onCodeSent,
    required void Function(FirebaseAuthException error) onVerificationFailed,
    required void Function(String verificationId) onCodeAutoRetrievalTimeout,
    FirebaseAuth? auth,
    int? resendToken,
  }) {
    return (auth ?? _auth).verifyPhoneNumber(
      phoneNumber: normalizeBangladeshPhone(phoneNumber),
      verificationCompleted: onAutoVerified,
      verificationFailed: onVerificationFailed,
      codeSent: onCodeSent,
      codeAutoRetrievalTimeout: onCodeAutoRetrievalTimeout,
      forceResendingToken: resendToken,
      timeout: const Duration(seconds: 60),
    );
  }

  static Future<void> completePhonePasswordRegistration({
    required String firstName,
    required String lastName,
    required String phoneNumber,
    required String password,
    required PhoneAuthCredential phoneCredential,
  }) {
    return _prepareSession(() async {
      final phone = normalizeBangladeshPhone(phoneNumber);
      final result = await _auth.signInWithCredential(phoneCredential);
      final user = result.user;
      if (user == null || user.phoneNumber != phone) {
        throw FirebaseAuthException(code: 'phone-mismatch');
      }
      if (user.providerData.any((entry) => entry.providerId != 'phone')) {
        throw FirebaseAuthException(code: 'account-exists');
      }

      final fullName = '$firstName $lastName'.trim();
      final userRef = _firestore.collection('users').doc(user.uid);
      final internalEmail = _phoneToInternalEmail(phone);
      // Create the profile before linking the password. Retrying a partial
      // registration reuses this profile without resetting its fields.
      await _firestore.runTransaction((transaction) async {
        if ((await transaction.get(userRef)).exists) return;
        transaction.set(userRef, {
          'uid': user.uid,
          'firstName': firstName.trim(),
          'lastName': lastName.trim(),
          'displayName': fullName,
          'phone': phone,
          'phoneVerified': true,
          'internalEmail': internalEmail,
          'authMethod': 'phone_password',
          'photoUrl': user.photoURL,
          'status': 'active',
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      });
      if (user.displayName?.isNotEmpty != true) {
        await user.updateDisplayName(fullName);
      }
      await user.linkWithCredential(
        EmailAuthProvider.credential(email: internalEmail, password: password),
      );
    });
  }

  static Future<UserCredential> signInWithPhonePassword({
    required String phoneNumber,
    required String password,
  }) {
    return _auth.signInWithEmailAndPassword(
      email: _phoneToInternalEmail(phoneNumber),
      password: password,
    );
  }

  static Future<UserCredential?> signInWithGoogle() async {
    if (!_googleInitialized) {
      await _googleSignIn.initialize();
      _googleInitialized = true;
    }

    try {
      final googleUser = await _googleSignIn.authenticate();
      final token = googleUser.authentication.idToken;
      if (token == null) {
        throw FirebaseAuthException(code: 'invalid-credential');
      }

      return await _prepareSession(() async {
        final result = await _auth.signInWithCredential(
          GoogleAuthProvider.credential(idToken: token),
        );
        final user = result.user!;
        final userRef = _firestore.collection('users').doc(user.uid);
        await _firestore.runTransaction((transaction) async {
          if ((await transaction.get(userRef)).exists) return;
          transaction.set(userRef, {
            'uid': user.uid,
            'displayName': user.displayName ?? 'Griyo User',
            'firstName': null,
            'lastName': null,
            'phone': user.phoneNumber,
            'phoneVerified': user.phoneNumber != null,
            'email': user.email,
            'internalEmail': null,
            'authMethod': 'google',
            'photoUrl': user.photoURL,
            'status': 'active',
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          });
        });
        return result;
      });
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
  }

  // ============================================================
  // USER PROFILE
  // ============================================================

  static Future<DocumentSnapshot<Map<String, dynamic>>> getUserProfile() async {
    final user = currentUser;

    if (user == null) {
      throw Exception('User is not signed in');
    }

    return _firestore.collection('users').doc(user.uid).get();
  }

  static Stream<DocumentSnapshot<Map<String, dynamic>>> userProfileStream() {
    final user = currentUser;

    if (user == null) {
      throw Exception('User is not signed in');
    }

    return _firestore.collection('users').doc(user.uid).snapshots();
  }

  // ============================================================
  // SIGN OUT
  // ============================================================

  static Future<void> signOut() async {
    await RentalAlertsService.detach(_auth.currentUser?.uid);
    try {
      await _googleSignIn.signOut();
    } catch (_) {}

    await _auth.signOut();
  }
}

// A recovery credential never signs the main app in or replaces its user.
class PasswordRecovery {
  PasswordRecovery._(this._app, this.auth);

  final FirebaseApp _app;
  final FirebaseAuth auth;
  User? _verifiedUser;

  static Future<PasswordRecovery> open() async {
    final app = await Firebase.initializeApp(
      name: 'griyo-recovery-${DateTime.now().microsecondsSinceEpoch}',
      options: Firebase.app().options,
    );
    return PasswordRecovery._(app, FirebaseAuth.instanceFor(app: app));
  }

  Future<void> verify(
    String phoneNumber,
    PhoneAuthCredential credential,
  ) async {
    final phone = AuthService.normalizeBangladeshPhone(phoneNumber);
    final result = await auth.signInWithCredential(credential);
    final user = result.user!;

    // Firebase phone sign-in also creates an identity for an unregistered
    // number. Remove only that provisional identity, before any profile write.
    if (result.additionalUserInfo?.isNewUser == true) {
      try {
        await user.delete();
      } finally {
        await auth.signOut();
      }
      throw FirebaseAuthException(code: 'recovery-unavailable');
    }

    final hasPhonePassword = user.providerData.any(
      (entry) =>
          entry.providerId == 'password' &&
          entry.email == AuthService._phoneToInternalEmail(phone),
    );
    final primaryUser = AuthService.currentUser;
    if (user.phoneNumber != phone ||
        !hasPhonePassword ||
        (primaryUser != null && primaryUser.uid != user.uid)) {
      await auth.signOut();
      throw FirebaseAuthException(code: 'recovery-unavailable');
    }
    _verifiedUser = user;
  }

  Future<void> updatePassword(String password) async {
    final user = _verifiedUser;
    if (user == null) {
      throw FirebaseAuthException(code: 'requires-recent-login');
    }
    await user.updatePassword(password);
  }

  Future<void> close() async {
    _verifiedUser = null;
    try {
      await auth.signOut();
    } finally {
      await _app.delete();
    }
  }
}
