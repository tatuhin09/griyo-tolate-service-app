import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class RentalAlertsService {
  RentalAlertsService._();

  static const _deviceKey = 'griyo.rentalAlerts.device';
  static final _random = Random.secure();
  static Future<void> _operations = Future.value();
  static String? _boundUser;
  static String _language = 'bn';
  static bool _listening = false;
  static (String, String, String)? _registered;

  static bool get supportsPhoneAlerts =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static CollectionReference<Map<String, dynamic>> _userAlerts(String userId) =>
      FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('rental_match_notifications');

  static Stream<QuerySnapshot<Map<String, dynamic>>> alerts(String userId) =>
      _userAlerts(
        userId,
      ).orderBy('createdAt', descending: true).limit(60).snapshots();

  static Stream<int> unreadCount(String userId) => _userAlerts(userId)
      .where('readAt', isNull: true)
      .limit(100)
      .snapshots()
      .map((snapshot) => snapshot.size);

  static Future<void> markRead(
    DocumentReference<Map<String, dynamic>> notification,
  ) async {
    try {
      await notification.update({'readAt': FieldValue.serverTimestamp()});
    } catch (_) {
      // The alert can still be opened offline.
    }
  }

  static bool isRentalPushFor(RemoteMessage message, String? userId) =>
      userId != null &&
      message.data['type'] == 'rental_match' &&
      message.data['recipientId'] == userId;

  static void bind(String userId, String language) {
    if (!supportsPhoneAlerts) return;
    _boundUser = userId;
    _language = language == 'en' ? 'en' : 'bn';
    if (!_listening) {
      _listening = true;
      FirebaseMessaging.instance.onTokenRefresh.listen(
        (token) => unawaited(_queue(() => _sync(token: token))),
        onError: (_) {},
      );
    }
    unawaited(_queue(_sync));
  }

  static Future<bool> enablePhoneAlerts() async {
    if (!supportsPhoneAlerts) return false;
    try {
      await FirebaseMessaging.instance.requestPermission();
      return await _queue(_sync);
    } catch (_) {
      return false;
    }
  }

  static Future<T> _queue<T>(Future<T> Function() action) {
    final next = _operations.then((_) => action());
    _operations = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  static Future<bool> _sync({String? token}) async {
    final uid = _boundUser;
    if (uid == null || FirebaseAuth.instance.currentUser?.uid != uid) {
      return false;
    }
    try {
      final messaging = FirebaseMessaging.instance;
      final permission = await messaging.getNotificationSettings().timeout(
        const Duration(seconds: 3),
      );
      if (permission.authorizationStatus != AuthorizationStatus.authorized &&
          permission.authorizationStatus != AuthorizationStatus.provisional) {
        return false;
      }

      final currentToken =
          token ??
          await messaging.getToken().timeout(const Duration(seconds: 5));
      if (currentToken == null ||
          currentToken.isEmpty ||
          _boundUser != uid ||
          FirebaseAuth.instance.currentUser?.uid != uid) {
        return false;
      }
      final registration = (uid, currentToken, _language);
      if (_registered == registration) return true;

      final prefs = await SharedPreferences.getInstance();
      var device = prefs.getString(_deviceKey);
      if (device == null) {
        device = base64UrlEncode(
          List.generate(16, (_) => _random.nextInt(256)),
        ).replaceAll('=', '');
        await prefs.setString(_deviceKey, device);
      }
      if (_boundUser != uid || FirebaseAuth.instance.currentUser?.uid != uid) {
        return false;
      }

      await _device(uid, device)
          .set({
            'token': currentToken,
            'language': registration.$3,
            'updatedAt': FieldValue.serverTimestamp(),
          })
          .timeout(const Duration(seconds: 4));
      _registered = registration;
      return true;
    } catch (_) {
      return false;
    }
  }

  static DocumentReference<Map<String, dynamic>> _device(
    String userId,
    String device,
  ) => FirebaseFirestore.instance
      .collection('users')
      .doc(userId)
      .collection('rental_push_devices')
      .doc(device);

  static Future<void> detach(String? userId) async {
    if (!supportsPhoneAlerts || userId == null) return;
    _boundUser = null;
    _registered = null;
    await _queue(() async {
      try {
        final prefs = await SharedPreferences.getInstance();
        final device = prefs.getString(_deviceKey);
        if (device != null &&
            FirebaseAuth.instance.currentUser?.uid == userId) {
          await _device(
            userId,
            device,
          ).delete().timeout(const Duration(seconds: 3));
        }
      } catch (_) {
        // Revoking the device's messaging token also stops stale delivery.
        try {
          await FirebaseMessaging.instance.deleteToken().timeout(
            const Duration(seconds: 3),
          );
        } catch (_) {}
      }
    });
  }
}
