import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

class ServiceBannerCard extends StatelessWidget {
  const ServiceBannerCard({super.key, this.onExploreTap});

  final VoidCallback? onExploreTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          colors: [Color(0xFFEDE8FF), AppColors.bannerSoft],
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.handyman_rounded, color: AppColors.primary, size: 34),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Need Home Services?\nFind trusted providers.',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.textDark,
              ),
            ),
          ),
          FilledButton(
            onPressed: onExploreTap,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Explore'),
          ),
        ],
      ),
    );
  }
}
