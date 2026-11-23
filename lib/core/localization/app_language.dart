import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppLanguage extends ValueNotifier<Locale> {
  AppLanguage() : super(bangla);

  static const bangla = Locale('bn');
  static const english = Locale('en');
  static const supported = [bangla, english];
  static const _key = 'griyo.language';

  SharedPreferences? _preferences;

  Future<void> restore() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      _preferences = preferences;
      value = preferences.getString(_key) == 'en' ? english : bangla;
    } catch (_) {
      // Keep the app usable when device storage is unavailable.
    }
  }

  Future<void> select(Locale locale) async {
    if (!supported.contains(locale) || locale == value) return;
    value = locale;
    try {
      final preferences = _preferences ??=
          await SharedPreferences.getInstance();
      await preferences.setString(_key, value.languageCode);
    } catch (_) {
      // The active session can still use the selected language.
    }
  }
}

class AppLanguageScope extends InheritedWidget {
  const AppLanguageScope({
    super.key,
    required this.language,
    required super.child,
  });

  final AppLanguage language;

  static AppLanguage? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppLanguageScope>()?.language;

  @override
  bool updateShouldNotify(AppLanguageScope oldWidget) =>
      language != oldWidget.language;
}

extension GriyoTranslation on BuildContext {
  String tr(String english, String bangla) =>
      Localizations.maybeLocaleOf(this)?.languageCode == 'bn'
      ? bangla
      : english;
}
