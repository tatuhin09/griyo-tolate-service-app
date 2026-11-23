import 'package:flutter/material.dart';

import '../core/localization/app_language.dart';
import '../theme/app_colors.dart';

/// One tab in [GriyoBottomNav].
class GriyoNavItem {
  const GriyoNavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
}

/// Bottom navigation with a raised centre "+" button.
///
/// Ported from the original purple `MainNavigation` so it can be used by the
/// Supabase home shell. Exactly 4 [items] are expected: two on the left of the
/// centre button and two on the right. [selectedIndex] is an index into
/// [items] (0..3), NOT counting the centre button.
class GriyoBottomNav extends StatelessWidget {
  const GriyoBottomNav({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    required this.onPost,
  }) : assert(items.length == 4);

  final List<GriyoNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback onPost;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.navBackground,
        border: const Border(top: BorderSide(color: AppColors.border)),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow.withValues(alpha: 0.07),
            blurRadius: 26,
            offset: const Offset(0, -8),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(10, 7, 10, 7),
        child: SizedBox(
          height: 66,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _item(0),
              _item(1),
              _postButton(context),
              _item(2),
              _item(3),
            ],
          ),
        ),
      ),
    );
  }

  Widget _item(int index) {
    final item = items[index];
    final selected = selectedIndex == index;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: item.label,
        child: InkWell(
          onTap: () => onSelected(index),
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  width: selected ? 42 : 34,
                  height: 31,
                  decoration: BoxDecoration(
                    color: selected
                        ? AppColors.primaryLight
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    selected ? item.activeIcon : item.icon,
                    size: selected ? 21 : 20,
                    color: selected ? AppColors.primary : AppColors.navInactive,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    height: 1.1,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: selected
                        ? AppColors.primaryDark
                        : AppColors.navInactive,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _postButton(BuildContext context) {
    return SizedBox(
      width: 68,
      child: Semantics(
        button: true,
        label: context.tr('Create post', 'পোস্ট দিন'),
        child: InkWell(
          onTap: onPost,
          borderRadius: BorderRadius.circular(22),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [AppColors.primary, AppColors.primaryDark],
                    ),
                    borderRadius: BorderRadius.circular(17),
                    border: Border.all(color: Colors.white, width: 3),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.28),
                        blurRadius: 16,
                        offset: const Offset(0, 7),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.add_rounded,
                    color: Colors.white,
                    size: 28,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet opened by the centre "+" button. Each callback should push the
/// matching existing Supabase screen (see the redesign prompt for the wiring).
Future<void> showGriyoPostSheet(
  BuildContext context, {
  required VoidCallback onRental,
  required VoidCallback onNeed,
  required VoidCallback onServiceRequest,
  required VoidCallback onOfferService,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) {
      Widget option(
        IconData icon,
        String title,
        String subtitle,
        VoidCallback action,
      ) {
        return ListTile(
          leading: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: AppColors.primary),
          ),
          title: Text(
            title,
            style: Theme.of(sheetContext).textTheme.labelLarge,
          ),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_right, color: AppColors.textLight),
          onTap: () {
            Navigator.pop(sheetContext);
            action();
          },
        );
      }

      return SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              option(
                Icons.home_work_outlined,
                context.tr('Post a rental', 'ভাড়ার পোস্ট দিন'),
                context.tr(
                  'List your house, flat, room or shop',
                  'বাসা, ফ্ল্যাট, রুম বা দোকান ভাড়া দিন',
                ),
                onRental,
              ),
              option(
                Icons.person_search_outlined,
                context.tr('Looking for a home', 'বাসা খুঁজছি'),
                context.tr(
                  'Post what you need and let owners reach you',
                  'আপনার চাহিদা জানান, মালিকরাই যোগাযোগ করবেন',
                ),
                onNeed,
              ),
              option(
                Icons.assignment_outlined,
                context.tr('Request a service', 'সেবার অনুরোধ করুন'),
                context.tr(
                  'Plumber, electrician, cleaning and more',
                  'প্লাম্বার, ইলেকট্রিশিয়ান, পরিচ্ছন্নতা ও আরও',
                ),
                onServiceRequest,
              ),
              option(
                Icons.handyman_outlined,
                context.tr('Offer services', 'সেবা দিন'),
                context.tr(
                  'Become a provider and get jobs',
                  'সেবাদাতা হয়ে কাজ পান',
                ),
                onOfferService,
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      );
    },
  );
}
