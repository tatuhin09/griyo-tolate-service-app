import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'free service requests and offers keep ratings and remaining numeric inputs bounded',
    () {
      final request = File(
        'lib/services/service_request_service.dart',
      ).readAsStringSync();
      final offer = File(
        'lib/services/service_need_offer_service.dart',
      ).readAsStringSync();
      final need = File(
        'lib/services/service_need_service.dart',
      ).readAsStringSync();
      final fee = File(
        'lib/services/provider_fee_service.dart',
      ).readAsStringSync();

      expect(request, contains("'amount': null"));
      expect(request, contains("'acceptedJobAmount': null"));
      expect(
        request,
        contains('NumericPolicy.isInRange(rating, min: 1, max: 5)'),
      );
      expect(offer, contains("'amount': 0"));
      expect(
        need,
        contains("'budget': {'type': 'free', 'min': null, 'max': null}"),
      );
      expect(fee, contains('NumericPolicy.isFinite(amount)'));
    },
  );
}
