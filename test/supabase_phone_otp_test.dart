import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tolet_app/screens/supabase_phone_otp_screen.dart';

void main() {
  testWidgets('OTP normalizes Bengali input and waits before resending', (
    tester,
  ) async {
    final requests = <String>[];
    final verified = <(String, String)>[];
    await tester.pumpWidget(
      MaterialApp(
        home: SupabasePhoneOtpScreen(
          request: (phone) async => requests.add(phone),
          verify: (phone, code) async => verified.add((phone, code)),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), '০১৭১২৩৪৫৬৭৮');
    await tester.tap(find.text('Send code'));
    await tester.pump();
    expect(requests, ['+8801712345678']);
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Resend in 60 s'))
          .onPressed,
      isNull,
    );
    await tester.pump(const Duration(seconds: 60));
    await tester.tap(find.text('Resend code'));
    await tester.pump();
    expect(requests, hasLength(2));
    await tester.enterText(find.byType(TextField), '১২৩৪৫৬');
    await tester.tap(find.text('Verify code'));
    await tester.pump();
    expect(verified, [('+8801712345678', '123456')]);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('linking a phone returns only after the verified callback', (
    tester,
  ) async {
    final requested = <String>[];
    final verified = <(String, String)>[];
    bool? linked;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                linked = await Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (_) => SupabasePhoneOtpScreen(
                      linking: true,
                      request: (phone) async => requested.add(phone),
                      verify: (phone, code) async =>
                          verified.add((phone, code)),
                    ),
                  ),
                );
              },
              child: const Text('Open linking'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open linking'));
    await tester.pumpAndSettle();
    expect(find.text('Link your mobile number'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '01712345678');
    await tester.tap(find.text('Send code'));
    await tester.pump();
    expect(requested, ['+8801712345678']);
    expect(linked, isNull);
    await tester.enterText(find.byType(TextField), '123456');
    await tester.tap(find.text('Verify code'));
    await tester.pumpAndSettle();
    expect(verified, [('+8801712345678', '123456')]);
    expect(linked, isTrue);
  });
}
