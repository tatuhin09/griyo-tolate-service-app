import 'package:cloud_functions/cloud_functions.dart';

class ServiceBookingBackendService {
  ServiceBookingBackendService._();

  static final _functions = FirebaseFunctions.instanceFor(
    region: 'asia-south1',
  );

  static Future<void> update({
    required String requestId,
    required String action,
    Map<String, dynamic> details = const {},
  }) async {
    await _functions.httpsCallable('updateFreeServiceBooking').call({
      'requestId': requestId,
      'action': action,
      ...details,
    });
  }

  static Future<String> selectOffer({
    required String needId,
    required String offerId,
  }) async {
    final result = await _functions
        .httpsCallable('bookServiceNeedOffer')
        .call<Map<String, dynamic>>({'needId': needId, 'offerId': offerId});
    return result.data['requestId'] as String;
  }
}
