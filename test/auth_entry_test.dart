import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tolet_app/core/localization/app_language.dart';
import 'package:tolet_app/screens/welcome_screen.dart';
import 'package:tolet_app/services/auth_service.dart';
import 'package:tolet_app/theme/app_theme.dart';
import 'package:tolet_app/widgets/griyo_ui.dart';

void main() {
  test('Bangladeshi mobile formats use the same existing login identity', () {
    for (final input in [
      '01712345678',
      '+8801712345678',
      '8801712345678',
      '1712345678',
      '০১৭১২৩৪৫৬৭৮',
      '+880 1712-345678',
    ]) {
      expect(AuthService.normalizeBangladeshPhone(input), '+8801712345678');
    }
    for (final input in ['0171x2345678', '+4401712345678', '017123456789']) {
      expect(
        () => AuthService.normalizeBangladeshPhone(input),
        throwsFormatException,
      );
    }
  });

  test('the language choice is restored from device preferences', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    final first = AppLanguage();
    await first.restore();
    expect(first.value, AppLanguage.bangla);
    await first.select(AppLanguage.english);

    final reopened = AppLanguage();
    await reopened.restore();
    expect(reopened.value, AppLanguage.english);
    first.dispose();
    reopened.dispose();
  });

  testWidgets('the Home brand uses the supplied logo and Griyo wordmark', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: GriyoBrandMark())),
    );
    expect(find.text('Griyo'), findsOneWidget);
    final image = tester.widget<Image>(find.byType(Image));
    final provider = image.image as ResizeImage;
    expect(
      (provider.imageProvider as AssetImage).assetName,
      'assets/images/griyo_logo.jpg',
    );
  });

  testWidgets('login is usable at a narrow width with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 620);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final language = AppLanguage();
    addTearDown(language.dispose);
    await tester.pumpWidget(
      AppLanguageScope(
        language: language,
        child: ValueListenableBuilder<Locale>(
          valueListenable: language,
          builder: (context, locale, _) => MaterialApp(
            locale: locale,
            supportedLocales: AppLanguage.supported,
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: AppTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(1.3)),
              child: child!,
            ),
            home: const WelcomeScreen(),
          ),
        ),
      ),
    );
    await tester.tap(find.text('লগইন করুন'));
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2));

    final submit = find.text('লগইন করুন');
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('মোবাইল নম্বর দিন।'), findsOneWidget);

    await tester.ensureVisible(find.text('English'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('Log in to Griyo'), findsOneWidget);

    final phone = find.byType(TextFormField).first;
    await tester.ensureVisible(phone);
    await tester.enterText(phone, '01712345678');
    await tester.ensureVisible(find.text('বাংলা'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('বাংলা'));
    await tester.pumpAndSettle();
    expect(find.text('Griyo-তে লগইন'), findsOneWidget);
    expect(find.text('01712345678'), findsOneWidget);

    final signup = find.text('নতুন অ্যাকাউন্ট খুলুন');
    await tester.ensureVisible(signup);
    await tester.pumpAndSettle();
    await tester.tap(signup);
    await tester.pumpAndSettle();
    expect(find.text('অ্যাকাউন্ট খুলুন'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
