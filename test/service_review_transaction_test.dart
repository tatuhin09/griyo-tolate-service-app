import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String source;

  setUpAll(() {
    source = File(
      'lib/services/service_request_service.dart',
    ).readAsStringSync();
  });

  test('review transaction validates authoritative request state', () {
    final start = source.indexOf('static Future<String> submitReview');
    final end = source.indexOf('static Future<void> _transition', start);

    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));

    final body = source.substring(start, end);

    expect(body, contains('ServiceRequestRecord.fromMap(request.id, data)'));
    expect(body, contains('latestRequest.isRequester(uid)'));
    expect(
      body,
      contains('latestRequest.status != ServiceRequestStatus.completed'),
    );
    expect(body, contains('!latestRequest.reviewEligible'));
    expect(body, contains('latestRequest.reviewSubmitted'));
  });

  test('review document copies identities from the transaction snapshot', () {
    final start = source.indexOf('static Future<String> submitReview');
    final end = source.indexOf('static Future<void> _transition', start);
    final body = source.substring(start, end);

    expect(body, contains("'providerId': latestRequest.providerId"));
    expect(body, contains("'reviewerId': latestRequest.requesterId"));
    expect(body, contains("'serviceTitle': latestRequest.serviceTitle"));
    expect(body, isNot(contains("'providerId': request.providerId")));
    expect(body, isNot(contains("'reviewerId': request.requesterId")));
  });
}
