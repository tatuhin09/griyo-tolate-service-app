import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

class PropertyCategoryRow extends StatelessWidget {
  const PropertyCategoryRow({super.key});

  static const List<(IconData, String)> _items = [
    (Icons.home_rounded, 'All'),
    (Icons.villa_rounded, 'House'),
    (Icons.apartment_rounded, 'Flat'),
    (Icons.bed_rounded, 'Room'),
    (Icons.business_center_rounded, 'Office'),
    (Icons.storefront_rounded, 'Shop'),
    (Icons.apps_rounded, 'More'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: List.generate(_items.length, (index) {
            final item = _items[index];
            final bool selected = index == 0;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected
                          ? AppColors.primaryLight
                          : Colors.transparent,
                    ),
                    child: Icon(
                      item.$1,
                      color: selected ? AppColors.primary : AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(item.$2, style: const TextStyle(fontSize: 12)),
                ],
              ),
            );
          }),
        ),
      ),
    );
  }
}
