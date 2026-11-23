class EnvConfig {
  EnvConfig._();

  static String get appName {
    const configuredName = String.fromEnvironment('APP_NAME');
    return configuredName.trim().isNotEmpty ? configuredName.trim() : 'Griyo';
  }

  static void initialize() {
    // Kept for source compatibility; public config uses compile-time defines.
  }
}
