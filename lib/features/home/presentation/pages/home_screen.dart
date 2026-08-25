import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../widgets/create_request_card.dart';
import '../widgets/hero_banner_card.dart';
import '../widgets/home_section_title.dart';
import '../widgets/home_top_header.dart';
import '../widgets/location_selector_row.dart';
import '../widgets/property_card.dart';
import '../widgets/property_category_row.dart';
import '../widgets/search_map_row.dart';
import '../widgets/service_banner_card.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  static const HomePropertyData _featured = HomePropertyData(
    title: 'Modern 3 Bed Flat',
    location: 'Dhanmondi, Dhaka',
    price: '৳ 45,000 / মাস',
    badge: 'Featured',
  );

  static const List<HomePropertyData> _recommended = [
    HomePropertyData(
      title: 'Duplex House',
      location: 'Uttara, Dhaka',
      price: '৳ 60,000 / মাস',
      badge: 'Verified',
    ),
    HomePropertyData(
      title: '2 Bed Apartment',
      location: 'Mirpur, Dhaka',
      price: '৳ 35,000 / মাস',
      badge: 'Popular',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        children: [
          const HomeTopHeader(),
          const SizedBox(height: 14),
          const SearchMapRow(),
          const SizedBox(height: 12),
          const LocationSelectorRow(location: 'Dhaka, Bangladesh'),
          const SizedBox(height: 14),
          const HeroBannerCard(),
          const SizedBox(height: 14),
          const PropertyCategoryRow(),
          const SizedBox(height: 14),
          const CreateRequestCard(),
          const SizedBox(height: 18),
          const HomeSectionTitle(title: 'Featured Properties'),
          const SizedBox(height: 10),
          const PropertyCard(property: _featured),
          const SizedBox(height: 18),
          const HomeSectionTitle(title: 'Recommended for You'),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final bool stackCards = constraints.maxWidth < 385;
              if (stackCards) {
                return Column(
                  children: const [
                    PropertyCard(property: _recommended[0], compact: true),
                    SizedBox(height: 10),
                    PropertyCard(property: _recommended[1], compact: true),
                  ],
                );
              }
              return const Row(
                children: [
                  Expanded(
                    child: PropertyCard(property: _recommended[0], compact: true),
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: PropertyCard(property: _recommended[1], compact: true),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          const ServiceBannerCard(),
          const SizedBox(height: 8),
          const Text(
            'Your trusted home discovery partner',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.textMuted,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
