import 'package:flutter_test/flutter_test.dart';
import 'package:tolet_app/core/validation/numeric_policy.dart';

void main() {
  test('finite validation rejects NaN and infinities', () {
    expect(NumericPolicy.isFinite(double.nan), isFalse);
    expect(NumericPolicy.isFinite(double.infinity), isFalse);
    expect(NumericPolicy.isFinite(double.negativeInfinity), isFalse);
    expect(NumericPolicy.isFinite(1250.5), isTrue);
  });

  test('positive and ranged validation require finite values', () {
    expect(NumericPolicy.isPositiveFinite(double.nan), isFalse);
    expect(NumericPolicy.isPositiveFinite(0), isFalse);
    expect(NumericPolicy.isPositiveFinite(1), isTrue);

    expect(NumericPolicy.isInRange(double.nan, min: 1, max: 5), isFalse);
    expect(NumericPolicy.isInRange(4.5, min: 1, max: 5), isTrue);
    expect(NumericPolicy.isInRange(6, min: 1, max: 5), isFalse);
  });

  test('finiteOrZero sanitizes persisted numeric values', () {
    expect(NumericPolicy.finiteOrZero(double.nan), 0);
    expect(NumericPolicy.finiteOrZero(double.infinity), 0);
    expect(NumericPolicy.finiteOrZero('125.50'), 125.5);
    expect(NumericPolicy.finiteOrZero('invalid'), 0);
  });
}
