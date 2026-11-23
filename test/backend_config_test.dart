import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tolet_app/core/backend/backend_config.dart';

void main() {
  const url = 'https://griyo-test.supabase.co';
  const key = 'sb_publishable_abcdefghijklmnopqrstuvwxyz';

  String jwt(String role) {
    String part(Object value) =>
        base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
    return '${part({'alg': 'HS256'})}.${part({'role': role})}.signature';
  }

  BackendConfig config({String endpoint = url, String publicKey = key}) =>
      BackendConfig.fromValues(
        enabledValue: 'true',
        url: endpoint,
        publicKey: publicKey,
      );

  test('Firebase-only configuration is the default', () {
    final value = BackendConfig.fromValues();
    expect(value.enabled, isFalse);
    expect(value.url, isEmpty);
    expect(value.publicKey, isEmpty);
  });

  test(
    'accepts public project configuration and normalizes trailing slash',
    () {
      final value = config(endpoint: ' $url/ ', publicKey: ' $key ');
      expect(value.enabled, isTrue);
      expect(value.url, url);
      expect(value.publicKey, key);
    },
  );

  test('accepts legacy anon JWT but rejects privileged and user tokens', () {
    expect(config(publicKey: jwt('anon')).enabled, isTrue);
    for (final role in ['service_role', 'authenticated', 'admin']) {
      expect(() => config(publicKey: jwt(role)), throwsFormatException);
    }
  });

  test(
    'rejects secret keys and malformed public keys without exposing them',
    () {
      for (final secret in [
        'sb_secret_do_not_log_this_value',
        'not-a-key',
        'e30.invalid.signature',
        'sb_publishable_',
        '',
      ]) {
        try {
          config(publicKey: secret);
          fail('Invalid key was accepted');
        } on FormatException catch (error) {
          if (secret.isNotEmpty) {
            expect(error.toString(), isNot(contains(secret)));
          }
        }
      }
    },
  );

  test(
    'rejects non-HTTPS and endpoints carrying credentials or URL extras',
    () {
      for (final endpoint in [
        '',
        'http://griyo-test.supabase.co',
        'https://user:password@griyo-test.supabase.co',
        '$url/rest/v1',
        '$url?key=secret',
        '$url#fragment',
        'file:///tmp/database',
      ]) {
        expect(() => config(endpoint: endpoint), throwsFormatException);
      }
    },
  );

  test(
    'rejects mistyped enable flag rather than silently changing backend mode',
    () {
      expect(
        () => BackendConfig.fromValues(enabledValue: 'ture'),
        throwsFormatException,
      );
    },
  );
}
