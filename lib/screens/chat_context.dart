import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../core/localization/app_language.dart';
import '../core/property/property_repositories.dart';
import '../services/auth_service.dart';
import 'details_screen.dart';
import 'looking_for_details_screen.dart';
import 'service_details_screen.dart';
import 'service_request_details_screen.dart';

Object? chatContextType(Map<String, dynamic> chat) =>
    chat['type'] ?? (chat['postId'] != null ? 'property' : 'profile');

String chatContextLabel(BuildContext context, Object? type) => switch (type) {
  'property' => context.tr('Rental listing', 'ভাড়ার বিজ্ঞাপন'),
  'looking_for' => context.tr('Home request', 'বাসা খোঁজার পোস্ট'),
  'service' => context.tr('Service post', 'সার্ভিস পোস্ট'),
  'service_request' => context.tr('Service booking', 'সার্ভিস বুকিং'),
  _ => context.tr('Direct chat', 'সরাসরি চ্যাট'),
};

Future<void> openChatContext(
  BuildContext context, {
  required Map<String, dynamic> chat,
  required String conversationId,
  String? serviceRequestId,
}) async {
  final type = chatContextType(chat);
  final id = type == 'service_request'
      ? serviceRequestId ?? chat['postId']
      : chat['postId'];
  final participants = chat['participants'];
  final target = id is String && id.isNotEmpty && !id.contains('/') ? id : null;
  if (participants is! List) return;
  if (target == null && type != 'service_request') return;

  try {
    final firestore = FirebaseFirestore.instance;
    Widget? screen;
    switch (type) {
      case 'property':
        final property = await PropertyRepositories.current.fetchById(target!);
        final post = property?.toPost();
        if (post != null && participants.contains(post.ownerId)) {
          screen = DetailsScreen(post: post);
        }
      case 'looking_for':
        final data =
            (await firestore.collection('looking_for_posts').doc(target!).get())
                .data();
        if (data != null && participants.contains(data['userId'])) {
          screen = LookingForDetailsScreen(postId: target, data: data);
        }
      case 'service':
        final data =
            (await firestore.collection('service_posts').doc(target!).get())
                .data();
        if (data != null && participants.contains(data['providerId'])) {
          screen = ServiceDetailsScreen(postId: target, data: data);
        }
      case 'service_request':
        final bookingId = await _linkedBooking(
          firestore,
          conversationId,
          target,
          participants,
          useFallback: serviceRequestId == null,
        );
        if (bookingId != null) {
          screen = ServiceRequestDetailsScreen(requestId: bookingId);
        }
    }
    if (!context.mounted) return;
    if (screen != null) {
      await Navigator.push<void>(
        context,
        MaterialPageRoute(builder: (_) => screen!),
      );
      return;
    }
  } catch (_) {
    // The source can have been archived or become private.
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.tr(
            'This post or booking is unavailable.',
            'পোস্ট বা বুকিংটি এখন পাওয়া যাচ্ছে না।',
          ),
        ),
      ),
    );
  }
}

Future<String?> _linkedBooking(
  FirebaseFirestore firestore,
  String conversationId,
  String? matchingId,
  List<dynamic> participants, {
  required bool useFallback,
}) async {
  final bookings = firestore.collection('service_requests');
  bool matches(Map<String, dynamic>? data) =>
      data != null &&
      data['conversationId'] == conversationId &&
      participants.contains(data['providerId']) &&
      participants.contains(data['requesterId']);

  if (matchingId != null) {
    try {
      if (matches((await bookings.doc(matchingId).get()).data())) {
        return matchingId;
      }
    } on FirebaseException catch (error) {
      // Older chat records may store a service listing id instead.
      if (!useFallback || error.code != 'permission-denied') rethrow;
    }
  }
  final uid = AuthService.uid;
  if (!useFallback || uid == null) return null;
  final pages = await Future.wait([
    for (final role in ['requesterId', 'providerId'])
      bookings
          .where(role, isEqualTo: uid)
          .where('conversationId', isEqualTo: conversationId)
          .limit(2)
          .get(),
  ]);
  final ids = {
    for (final page in pages)
      for (final doc in page.docs)
        if (matches(doc.data())) doc.id,
  };
  // Some previous versions shared a chat across several bookings.
  return ids.length == 1 && AuthService.uid == uid ? ids.single : null;
}
