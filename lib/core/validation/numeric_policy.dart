class NumericPolicy {
  NumericPolicy._();

  static bool isFinite(double value) => value.isFinite;

  static bool isPositiveFinite(double value) => value.isFinite && value > 0;

  static bool isInRange(
    double value, {
    required double min,
    required double max,
  }) {
    return value.isFinite && value >= min && value <= max;
  }

  static double finiteOrZero(dynamic value) {
    final parsed = value is num
        ? value.toDouble()
        : double.tryParse(value?.toString() ?? '');

    if (parsed == null || !parsed.isFinite) {
      return 0;
    }

    return parsed;
  }
}
