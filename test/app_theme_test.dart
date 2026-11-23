import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tolet_app/theme/app_colors.dart';
import 'package:tolet_app/theme/app_theme.dart';
import 'package:tolet_app/widgets/griyo_ui.dart';

void main() {
  testWidgets('Griyo light theme exposes the production brand system', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: Center(child: GriyoBrandMark())),
      ),
    );

    final context = tester.element(find.byType(Scaffold));
    final theme = Theme.of(context);

    expect(theme.useMaterial3, isTrue);
    expect(theme.colorScheme.primary, AppColors.primary);
    expect(theme.scaffoldBackgroundColor, AppColors.background);
    expect(find.text('Griyo'), findsOneWidget);
  });
}
