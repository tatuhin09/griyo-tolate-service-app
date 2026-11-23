import 'dart:convert';

/// Public build configuration only. Dart defines are embedded in the app and
/// are NOT a place for server secrets, even when Supabase is disabled.
class BackendConfig {
  const BackendConfig._({
    required this.enabled,
    required this.url,
    required this.publicKey,
  });

  final bool enabled;
  final String url;
  final String publicKey;

  factory BackendConfig.fromEnvironment() => BackendConfig.fromValues(
    enabledValue: const String.fromEnvironment(
      'GRIYO_SUPABASE_ENABLED',
      defaultValue: 'false',
    ),
    url: const String.fromEnvironment('SUPABASE_URL'),
    publicKey: const String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
  );

  factory BackendConfig.fromValues({
    String enabledValue = 'false',
    String url = '',
    String publicKey = '',
  }) {
    if (enabledValue != 'true' && enabledValue != 'false') {
      throw const FormatException(
        'GRIYO_SUPABASE_ENABLED must be true or false.',
      );
    }
    if (enabledValue == 'false') {
      return const BackendConfig._(enabled: false, url: '', publicKey: '');
    }

    final endpoint = url.trim();
    final uri = Uri.tryParse(endpoint);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        (uri.path.isNotEmpty && uri.path != '/') ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const FormatException(
        'SUPABASE_URL must be an HTTPS project origin without credentials.',
      );
    }

    final key = publicKey.trim();
    if (!_isPublicKey(key)) {
      // Never include the supplied value in diagnostics.
      throw const FormatException(
        'SUPABASE_PUBLISHABLE_KEY must be a publishable key or legacy anon key.',
      );
    }
    return BackendConfig._(
      enabled: true,
      url: endpoint.endsWith('/')
          ? endpoint.substring(0, endpoint.length - 1)
          : endpoint,
      publicKey: key,
    );
  }

  static bool _isPublicKey(String key) {
    if (RegExp(r'^sb_publishable_[A-Za-z0-9_-]{20,}$').hasMatch(key)) {
      return true;
    }
    final parts = key.split('.');
    if (parts.length != 3 || parts.any((part) => part.isEmpty)) return false;
    try {
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      // This guards accidental use of privileged credentials, not JWT trust.
      // Authentication and signature validation belong to Supabase.
      return payload is Map<String, dynamic> && payload['role'] == 'anon';
    } on FormatException {
      return false;
    }
  }
}
