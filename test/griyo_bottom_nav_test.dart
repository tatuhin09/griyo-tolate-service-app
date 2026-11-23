import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tolet_app/theme/app_theme.dart';
import 'package:tolet_app/widgets/griyo_bottom_nav.dart';

void main() {
  for (final language in ['en', 'bn']) {
    testWidgets('compact navigation opens the post menu in $language', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(360, 600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var action = '';
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(language),
          supportedLocales: const [Locale('en'), Locale('bn')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              bottomNavigationBar: GriyoBottomNav(
                items: [
                  for (final label
                      in language == 'bn'
                          ? ['হোম', 'সেবা', 'সেভ করা', 'প্রোফাইল']
                          : ['Home', 'Services', 'Saved', 'Profile'])
                    GriyoNavItem(
                      icon: Icons.circle_outlined,
                      activeIcon: Icons.circle,
                      label: label,
                    ),
                ],
                selectedIndex: 0,
                onSelected: (index) => action = 'tab $index',
                onPost: () => showGriyoPostSheet(
                  context,
                  onRental: () => action = 'rental',
                  onNeed: () => action = 'need',
                  onServiceRequest: () => action = 'service',
                  onOfferService: () => action = 'offer',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text(language == 'bn' ? 'প্রোফাইল' : 'Profile'));
      expect(action, 'tab 3');
      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(
        find.text(language == 'bn' ? 'বাসা খুঁজছি' : 'Looking for a home'),
      );
      await tester.pumpAndSettle();
      expect(action, 'need');
    });
  }
}
