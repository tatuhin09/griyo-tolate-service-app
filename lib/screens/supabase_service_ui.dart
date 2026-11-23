import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../core/localization/app_language.dart';
import '../services/supabase_services.dart';
import '../services/griyo_managed_content.dart';
import 'location_picker_screen.dart';

Future<LatLng?> pickServicePoint(
  BuildContext context,
  LatLng? initial, {
  bool coverage = false,
}) async {
  final hint = coverage
      ? context.tr(
          'Choose the center of your service area. Only an approximate location is saved.',
          'সেবার এলাকার কেন্দ্র বাছুন। শুধু আনুমানিক অবস্থান সেভ হবে।',
        )
      : context.tr(
          'Choose the area where you want to find a service. You can also use your location.',
          'যে এলাকায় সেবা খুঁজছেন সেটি বাছুন। চাইলে নিজের অবস্থান ব্যবহার করুন।',
        );
  final picked = await Navigator.push<LocationResult>(
    context,
    MaterialPageRoute(
      builder: (_) => LocationPickerScreen(
        initialLocation: initial,
        choosingSearchArea: true,
        serviceAreaHint: hint,
      ),
    ),
  );
  return picked?.latLng;
}

String serviceStatus(BuildContext context, Object? status) => switch (status) {
  'pending' => context.tr('Awaiting reply', 'উত্তরের অপেক্ষায়'),
  'accepted' => context.tr('Accepted', 'গৃহীত'),
  'scheduled' => context.tr('Scheduled', 'সময় ঠিক হয়েছে'),
  'in_progress' => context.tr('Work started', 'কাজ শুরু হয়েছে'),
  'completion_pending' => context.tr(
    'Awaiting customer confirmation',
    'গ্রাহকের নিশ্চিতকরণের অপেক্ষায়',
  ),
  'completed' => context.tr('Completed', 'সম্পন্ন'),
  'rejected' => context.tr('Declined', 'প্রত্যাখ্যাত'),
  'cancelled' => context.tr('Cancelled', 'বাতিল'),
  'open' => context.tr('Open', 'চালু'),
  'closed' => context.tr('Closed', 'বন্ধ'),
  'booked' => context.tr('Booked', 'বুকিং হয়েছে'),
  _ => '',
};

String serviceScore(BuildContext context, ServiceRow row) {
  final count = row['review_count'] ?? 0;
  final jobs = row['completed_jobs'] ?? 0;
  final rating = (row['average_rating'] as num?)?.toStringAsFixed(1) ?? '0.0';
  return count == 0
      ? context.tr(
          '$jobs completed · No reviews yet',
          '$jobsটি কাজ সম্পন্ন · এখনো রিভিউ নেই',
        )
      : context.tr(
          '$jobs completed · ★ $rating ($count)',
          '$jobsটি কাজ সম্পন্ন · ★ $rating ($count)',
        );
}

class ServiceField {
  const ServiceField(
    this.key,
    this.label, {
    this.initial = '',
    this.min = 0,
    this.max = 120,
    this.lines = 1,
    this.options,
  });

  final String key;
  final String label;
  final String initial;
  final int min;
  final int max;
  final int lines;
  final Map<String, String>? options;
}

ServiceField categoryField(BuildContext context, [String? initial]) =>
    ServiceField(
      'category',
      context.tr('Category', 'ক্যাটাগরি'),
      initial: initial ?? SupabaseServices.categories.firstOrNull ?? '',
      options: {
        ?initial: serviceCategoryLabel(context, initial),
        for (final id in SupabaseServices.categories)
          id: serviceCategoryLabel(context, id),
      },
    );

Future<bool> serviceForm(
  BuildContext context, {
  required String title,
  required String action,
  required List<ServiceField> fields,
  required Future<void> Function(Map<String, String>, LatLng?) submit,
  bool chooseCoverage = false,
  LatLng? initialCoverage,
}) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ServiceForm(
        title: title,
        action: action,
        fields: fields,
        submit: submit,
        chooseCoverage: chooseCoverage,
        initialCoverage: initialCoverage,
      ),
    ) ==
    true;

class _ServiceForm extends StatefulWidget {
  const _ServiceForm({
    required this.title,
    required this.action,
    required this.fields,
    required this.submit,
    required this.chooseCoverage,
    required this.initialCoverage,
  });

  final String title;
  final String action;
  final List<ServiceField> fields;
  final Future<void> Function(Map<String, String>, LatLng?) submit;
  final bool chooseCoverage;
  final LatLng? initialCoverage;

  @override
  State<_ServiceForm> createState() => _ServiceFormState();
}

class _ServiceFormState extends State<_ServiceForm> {
  final _form = GlobalKey<FormState>();
  final _values = <String, String>{};
  late LatLng? _point = widget.initialCoverage;
  bool _busy = false;
  bool _failed = false;

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    _form.currentState!.save();
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      await widget.submit(_values, _point);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _failed = true;
        });
      }
    }
  }

  Widget _textField(
    BuildContext context,
    ServiceField field, {
    TextEditingController? controller,
    FocusNode? focusNode,
  }) => TextFormField(
    initialValue: controller == null ? field.initial : null,
    controller: controller,
    focusNode: focusNode,
    enabled: !_busy,
    minLines: field.lines,
    maxLines: field.lines + (field.lines == 1 ? 0 : 1),
    maxLength: field.max,
    decoration: InputDecoration(labelText: field.label, counterText: ''),
    validator: (value) => (value ?? '').trim().runes.length < field.min
        ? context.tr(
            'Enter at least ${field.min} characters.',
            'অন্তত ${field.min} অক্ষর লিখুন।',
          )
        : null,
    onSaved: (value) => _values[field.key] = (value ?? '').trim(),
  );

  Widget _inputField(BuildContext context, ServiceField field) {
    if (!const {'city', 'area'}.contains(field.key) ||
        GriyoManagedContent.areas.isEmpty) {
      return _textField(context, field);
    }
    final language = Localizations.localeOf(context).languageCode == 'bn'
        ? 'bn'
        : 'en';
    final column = '${field.key}_$language';
    final suggestions = GriyoManagedContent.areas
        .map((row) => row[column] as String)
        .toSet();
    return Autocomplete<String>(
      initialValue: TextEditingValue(text: field.initial),
      optionsBuilder: (entry) {
        final query = entry.text.trim().toLowerCase();
        return suggestions
            .where((name) => name.toLowerCase().contains(query))
            .take(8);
      },
      fieldViewBuilder: (context, controller, focusNode, _) => _textField(
        context,
        field,
        controller: controller,
        focusNode: focusNode,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      scrollable: true,
      title: Text(widget.title),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final field in widget.fields)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: field.options != null
                    ? DropdownButtonFormField<String>(
                        initialValue: field.options!.containsKey(field.initial)
                            ? field.initial
                            : null,
                        isExpanded: true,
                        decoration: InputDecoration(labelText: field.label),
                        items: [
                          for (final item in field.options!.entries)
                            DropdownMenuItem(
                              value: item.key,
                              child: Text(item.value),
                            ),
                        ],
                        onChanged: _busy ? null : (_) {},
                        validator: (value) => value == null
                            ? context.tr(
                                'Choose an option.',
                                'একটি অপশন বেছে নিন।',
                              )
                            : null,
                        onSaved: (value) => _values[field.key] = value!,
                      )
                    : _inputField(context, field),
              ),
            if (widget.chooseCoverage)
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () async {
                        final next = await pickServicePoint(
                          context,
                          _point,
                          coverage: true,
                        );
                        if (next != null && mounted) {
                          setState(() => _point = next);
                        }
                      },
                icon: const Icon(Icons.location_on_outlined),
                label: Text(
                  _point == null
                      ? context.tr(
                          'Choose service area on map',
                          'ম্যাপে সেবার এলাকা বেছে নিন',
                        )
                      : context.tr(
                          'Change service area pin',
                          'সেবার এলাকার পিন বদলান',
                        ),
                ),
              ),
            if (_failed)
              Text(
                context.tr(
                  'Could not save. Check the details and try again.',
                  'সেভ করা যায়নি। তথ্য মিলিয়ে আবার চেষ্টা করুন।',
                ),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: Text(context.tr('Cancel', 'ফিরে যান')),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: _busy
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(widget.action),
        ),
      ],
    ),
  );
}

void serviceToast(BuildContext context, String english, String bangla) {
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(context.tr(english, bangla))));
}

Future<T?> openServicePage<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

Widget serviceMessage(
  BuildContext context,
  String english,
  String bangla, {
  VoidCallback? retry,
}) => Padding(
  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
  child: Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(context.tr(english, bangla), textAlign: TextAlign.center),
      if (retry != null)
        TextButton(
          onPressed: retry,
          child: Text(context.tr('Try again', 'আবার চেষ্টা করুন')),
        ),
    ],
  ),
);

String serviceRankLabel(BuildContext context, String scope) => switch (scope) {
  'nearby' => context.tr('Nearby', 'কাছাকাছি'),
  'area' => context.tr('Area', 'এলাকা'),
  'city' => context.tr('City', 'শহর'),
  _ => context.tr('Bangladesh', 'বাংলাদেশ'),
};

String serviceCategoryLabel(BuildContext context, String id) =>
    SupabaseServices.managedCategoryLabel(
      id,
      Localizations.localeOf(context).languageCode,
    ) ??
    context.tr(
      SupabaseServices.categoryLabel(id),
      const {
            'home_repair': 'ঘর মেরামত',
            'painting': 'রং করা',
            'cleaning': 'পরিষ্কার',
            'appliance_repair': 'যন্ত্রপাতি মেরামত',
            'electrical': 'বিদ্যুৎ মেরামত',
            'ac_repair': 'এসি মেরামত',
            'plumbing': 'প্লাম্বিং',
            'appliance': 'গৃহস্থালি যন্ত্রপাতি',
            'pest_control': 'পোকামাকড় নিয়ন্ত্রণ',
            'shifting': 'বাসা বদল',
            'salon': 'সেলুন',
            'cooking': 'রান্না',
          }[id] ??
          SupabaseServices.categoryLabel(id),
    );
