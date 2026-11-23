String normalizeBangladeshMobile(String value) {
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
