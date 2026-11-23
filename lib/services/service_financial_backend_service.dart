import 'package:cloud_functions/cloud_functions.dart';

import '../core/validation/numeric_policy.dart';

class ServiceFinancialResult {
  const ServiceFinancialResult({
    required this.requestId,
    required this.status,
    required this.commissionStatus,
    required this.commissionAmount,
    required this.idempotent,
  });

  final String requestId;
  final String status;
  final String commissionStatus;
  final double commissionAmount;
  final bool idempotent;

  factory ServiceFinancialResult.fromMap(Map<Object?, Object?> data) {
    double number(dynamic value) => NumericPolicy.finiteOrZero(value);

    return ServiceFinancialResult(
      requestId: (data['requestId'] ?? '').toString(),
      status: (data['status'] ?? '').toString(),
      commissionStatus: (data['commissionStatus'] ?? '').toString(),
      commissionAmount: number(data['commissionAmount']),
      idempotent: data['idempotent'] == true,
    );
  }
}

class ServiceFinancialBackendService {
  ServiceFinancialBackendService._();

  static final FirebaseFunctions _functions = FirebaseFunctions.instanceFor(
    region: 'asia-south1',
  );

  static Future<ServiceFinancialResult> acceptQuoteAndReserveCommission({
    required String requestId,
  }) async {
    return _call(name: 'acceptQuoteAndReserveCommission', requestId: requestId);
  }

  static Future<ServiceFinancialResult> cancelRequestAndReleaseCommission({
    required String requestId,
    required String reason,
  }) async {
    return _call(
      name: 'cancelRequestAndReleaseCommission',
      requestId: requestId,
      extraData: {'reason': reason.trim()},
    );
  }

  static Future<ServiceFinancialResult> releaseReservedCommission({
    required String requestId,
  }) async {
    return _call(name: 'releaseReservedCommission', requestId: requestId);
  }

  static Future<ServiceFinancialResult> providerFinishJob({
    required String requestId,
  }) async {
    return _call(name: 'providerFinishJob', requestId: requestId);
  }

  static Future<ServiceFinancialResult> confirmCompletionAndCharge({
    required String requestId,
  }) async {
    return _call(name: 'confirmCompletionAndCharge', requestId: requestId);
  }

  static Future<ServiceFinancialResult> _call({
    required String name,
    required String requestId,
    Map<String, dynamic> extraData = const {},
  }) async {
    try {
      final callable = _functions.httpsCallable(name);

      final response = await callable.call<Map<Object?, Object?>>({
        'requestId': requestId.trim(),
        ...extraData,
      });

      return ServiceFinancialResult.fromMap(response.data);
    } on FirebaseFunctionsException catch (error) {
      throw Exception(_messageFor(error));
    } catch (_) {
      throw Exception(
        'Service action could not be completed. Please try again.',
      );
    }
  }

  static String _messageFor(FirebaseFunctionsException error) {
    final message = error.message?.trim();

    final details = error.details;

    if (error.code == 'failed-precondition' && details is Map) {
      final missing = _number(details['missingCredit']);

      final required = _number(details['requiredCommission']);

      if (missing > 0) {
        return 'Provider needs ৳${_money(missing)} more Griyo Fee Credit to confirm this booking.';
      }

      if (required > 0) {
        return 'Provider needs at least ৳${_money(required)} Griyo Fee Credit for this booking.';
      }
    }

    if (message != null && message.isNotEmpty) {
      return message;
    }

    switch (error.code) {
      case 'unauthenticated':
        return 'Please sign in to continue.';
      case 'permission-denied':
        return 'You do not have permission to do this.';
      case 'not-found':
        return 'Service request not found.';
      case 'unavailable':
        return 'Griyo service is temporarily unavailable.';
      default:
        return 'Service action could not be completed. Please try again.';
    }
  }

  static double _number(dynamic value) => NumericPolicy.finiteOrZero(value);

  static String _money(double value) {
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }

    return value.toStringAsFixed(2);
  }
}
