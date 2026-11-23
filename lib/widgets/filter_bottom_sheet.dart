import 'package:flutter/material.dart';

import '../core/property/rental_search.dart';
import 'rental_filter_sheet.dart';

class FilterBottomSheet extends StatelessWidget {
  const FilterBottomSheet({
    super.key,
    this.filters = const RentalSearchFilters(),
  });

  final RentalSearchFilters filters;

  static Future<RentalSearchFilters?> show(
    BuildContext context, {
    RentalSearchFilters filters = const RentalSearchFilters(),
  }) => showRentalFilters(context, filters);

  @override
  Widget build(BuildContext context) => RentalFilterSheet(filters: filters);
}
