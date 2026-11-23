import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/localization/app_language.dart';
import '../core/property/rental_search.dart';
import '../theme/app_colors.dart';

Future<RentalSearchFilters?> showRentalFilters(
  BuildContext context,
  RentalSearchFilters filters,
) => showModalBottomSheet<RentalSearchFilters>(
  context: context,
  useSafeArea: true,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => RentalFilterSheet(filters: filters),
);

String rentalBudgetLabel(BuildContext context, RentalSearchFilters filters) {
  final format = NumberFormat.decimalPattern('en');
  final min = filters.minRent;
  final max = filters.maxRent;
  if (min != null && max != null) {
    return '৳${format.format(min)}–${format.format(max)}';
  }
  if (max != null) {
    final amount = format.format(max);
    return context.tr('Up to ৳$amount', '৳$amount পর্যন্ত');
  }
  final amount = format.format(min ?? 0);
  return context.tr('From ৳$amount', '৳$amount থেকে');
}

class RentalFilterSheet extends StatefulWidget {
  const RentalFilterSheet({super.key, required this.filters});

  final RentalSearchFilters filters;

  @override
  State<RentalFilterSheet> createState() => _RentalFilterSheetState();
}

class _RentalFilterSheetState extends State<RentalFilterSheet> {
  final _form = GlobalKey<FormState>();
  late final _area = TextEditingController(text: widget.filters.area);
  late final _min = TextEditingController(
    text: widget.filters.minRent?.toString(),
  );
  late final _max = TextEditingController(
    text: widget.filters.maxRent?.toString(),
  );
  late final _types = {...widget.filters.types};
  late final _tenants = {...widget.filters.tenants};

  @override
  void dispose() {
    _area.dispose();
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  int? _budget(TextEditingController input) {
    final amount = rentalAmount(input.text);
    if (amount == null ||
        amount != amount.truncateToDouble() ||
        amount > 999999999) {
      return null;
    }
    return amount.toInt();
  }

  String? _validateBudget(String? value, TextEditingController controller) {
    if (value?.trim().isEmpty ?? true) return null;
    if (_budget(controller) == null) {
      return context.tr('Enter a whole amount.', 'পূর্ণ টাকার অঙ্ক লিখুন।');
    }
    final min = _budget(_min);
    final max = _budget(_max);
    if (controller == _max && min != null && max != null && min > max) {
      return context.tr(
        'Maximum must be at least the minimum.',
        'সর্বোচ্চ ভাড়া সর্বনিম্নের চেয়ে কম হতে পারবে না।',
      );
    }
    return null;
  }

  void _apply() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(
      context,
      RentalSearchFilters(
        query: widget.filters.query,
        area: _area.text.trim(),
        minRent: _budget(_min),
        maxRent: _budget(_max),
        types: Set.unmodifiable(_types),
        tenants: Set.unmodifiable(_tenants),
      ),
    );
  }

  Widget _amountField(String label, TextEditingController controller) {
    return TextFormField(
      controller: controller,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: label,
        prefixText: '৳ ',
        errorMaxLines: 3,
      ),
      validator: (value) => _validateBudget(value, controller),
    );
  }

  void _toggle<T>(Set<T> values, T value, bool selected) {
    setState(() {
      if (selected) {
        values.add(value);
      } else {
        values.remove(value);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: FractionallySizedBox(
        heightFactor: 0.9,
        child: SafeArea(
          top: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Text(
                  context.tr('Rental filters', 'ভাড়ার ফিল্টার'),
                  style: theme.textTheme.headlineSmall,
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: Form(
                  key: _form,
                  child: ListView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                    children: [
                      TextFormField(
                        controller: _area,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          labelText: context.tr('Area', 'এলাকা'),
                          hintText: context.tr(
                            'e.g. Mirpur 10',
                            'যেমন মিরপুর ১০',
                          ),
                          prefixIcon: const Icon(Icons.location_on_outlined),
                        ),
                      ),
                      const SizedBox(height: 22),
                      Text(
                        context.tr('Monthly rent', 'মাসিক ভাড়া'),
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 5),
                      Text(
                        context.tr(
                          'Budget applies to monthly listings.',
                          'বাজেট শুধু মাসিক ভাড়ার পোস্টে প্রযোজ্য।',
                        ),
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _amountField(
                              context.tr('Minimum', 'সর্বনিম্ন'),
                              _min,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _amountField(
                              context.tr('Maximum', 'সর্বোচ্চ'),
                              _max,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      Text(
                        context.tr('Property type', 'বাসা বা সম্পত্তির ধরন'),
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          for (final type in RentalType.values)
                            FilterChip(
                              label: Text(type.label(context)),
                              selected: _types.contains(type),
                              onSelected: (selected) =>
                                  _toggle(_types, type, selected),
                            ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Text(
                        context.tr('Preferred tenant', 'পছন্দের ভাড়াটিয়া'),
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          for (final tenant in RentalTenant.values)
                            FilterChip(
                              label: Text(tenant.label(context)),
                              selected: _tenants.contains(tenant),
                              onSelected: (selected) =>
                                  _toggle(_tenants, tenant, selected),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(height: 1),
              ColoredBox(
                color: AppColors.surface,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: Row(
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(
                          context,
                          RentalSearchFilters(query: widget.filters.query),
                        ),
                        child: Text(
                          context.tr('Clear filters', 'ফিল্টার মুছুন'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          onPressed: _apply,
                          child: Text(
                            context.tr('Show results', 'ফলাফল দেখুন'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
