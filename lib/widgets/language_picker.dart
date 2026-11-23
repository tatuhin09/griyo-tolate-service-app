import 'dart:async';

import 'package:flutter/material.dart';

import '../core/localization/app_language.dart';

class LanguagePicker extends StatelessWidget {
  const LanguagePicker({super.key, this.enabled = true});

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final language = AppLanguageScope.maybeOf(context);
    if (language == null) return const SizedBox.shrink();

    final active = Localizations.localeOf(context);

    return Semantics(
      label: context.tr('App language', 'অ্যাপের ভাষা'),
      child: Wrap(
        alignment: WrapAlignment.end,
        spacing: 8,
        children: [
          for (final (locale, label) in const [
            (AppLanguage.bangla, 'বাংলা'),
            (AppLanguage.english, 'English'),
          ])
            ChoiceChip(
              label: Text(label),
              showCheckmark: false,
              selected: active == locale,
              onSelected: enabled
                  ? (_) => unawaited(language.select(locale))
                  : null,
            ),
        ],
      ),
    );
  }
}
