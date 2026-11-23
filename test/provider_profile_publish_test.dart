import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('saving provider profile publishes the draft explicitly', () {
    final source = File(
      'lib/screens/provider_profile_edit_screen.dart',
    ).readAsStringSync();

    final start = source.indexOf("final profile = <String, dynamic>{");
    final end = source.indexOf("final ref = FirebaseFirestore.instance", start);

    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));

    final body = source.substring(start, end);
    expect(body, contains("'enabled': true"));
    expect(body, contains("'profileStatus': 'published'"));
  });
}
