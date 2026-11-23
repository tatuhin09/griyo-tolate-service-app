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
}
