import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

class CreateRequestCard extends StatelessWidget {
  const CreateRequestCard({super.key, this.onCreateTap});

  final VoidCallback? onCreateTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.successSoft,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.real_estate_agent_rounded,
            color: AppColors.accent,
            size: 40,
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Looking for a home?\nCreate a request and get matched.',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: AppColors.textDark,
              ),
            ),
          ),
          FilledButton(
            onPressed: onCreateTap,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.accent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Create Request'),
          ),
        ],
      ),
    );
  }
}
