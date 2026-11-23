import 'package:flutter/material.dart';

import '../models/service_models.dart';

class ServiceData {
  static const List<ServiceDefinition> categories = [
    ServiceDefinition(
      id: 'home_repair',
      title: 'Home Repair',
      serviceCount: '12+ Services',
      icon: Icons.home_repair_service_outlined,
      color: Color(0xFFFF5C7A),
    ),
    ServiceDefinition(
      id: 'painting',
      title: 'Painting',
      serviceCount: '8+ Services',
      icon: Icons.format_paint_outlined,
      color: Color(0xFF6A5CFF),
    ),
    ServiceDefinition(
      id: 'cleaning',
      title: 'Cleaning',
      serviceCount: '10+ Services',
      icon: Icons.cleaning_services_outlined,
      color: Color(0xFF18A957),
    ),
    ServiceDefinition(
      id: 'appliance_repair',
      title: 'Appliance Repair',
      serviceCount: '7+ Services',
      icon: Icons.local_laundry_service_outlined,
      color: Color(0xFF2F6FED),
    ),
    ServiceDefinition(
      id: 'electrical',
      title: 'Electrical',
      serviceCount: '6+ Services',
      icon: Icons.flash_on_outlined,
      color: Color(0xFFFFB000),
    ),
  ];

  static const List<ServiceDefinition> popularServices = [
    ServiceDefinition(
      id: 'ac_repair',
      title: 'AC Repair',
      serviceCount: '24+ Providers',
      icon: Icons.ac_unit,
      color: Color(0xFF2F6FED),
      categoryId: 'appliance_repair',
    ),
    ServiceDefinition(
      id: 'plumbing',
      title: 'Plumbing',
      serviceCount: '31+ Providers',
      icon: Icons.plumbing,
      color: Color(0xFF1D74F5),
      categoryId: 'home_repair',
    ),
    ServiceDefinition(
      id: 'electrical',
      title: 'Electrical',
      serviceCount: '28+ Providers',
      icon: Icons.bolt,
      color: Color(0xFFFFB000),
      categoryId: 'electrical',
    ),
    ServiceDefinition(
      id: 'painting',
      title: 'Painting',
      serviceCount: '18+ Providers',
      icon: Icons.format_paint,
      color: Color(0xFF6A5CFF),
      categoryId: 'painting',
    ),
    ServiceDefinition(
      id: 'home_repair',
      title: 'Home Repair',
      serviceCount: '42+ Providers',
      icon: Icons.handyman,
      color: Color(0xFFFF5C7A),
    ),
    ServiceDefinition(
      id: 'cleaning',
      title: 'Cleaning',
      serviceCount: '36+ Providers',
      icon: Icons.clean_hands,
      color: Color(0xFF18A957),
      categoryId: 'cleaning',
    ),
    ServiceDefinition(
      id: 'appliance',
      title: 'Appliance',
      serviceCount: '21+ Providers',
      icon: Icons.local_laundry_service,
      color: Color(0xFF2F6FED),
      categoryId: 'appliance_repair',
    ),
    ServiceDefinition(
      id: 'pest_control',
      title: 'Pest Control',
      serviceCount: '14+ Providers',
      icon: Icons.pest_control,
      color: Color(0xFFFF4D4F),
      categoryId: 'home_repair',
    ),
    ServiceDefinition(
      id: 'shifting',
      title: 'Shifting',
      serviceCount: '16+ Providers',
      icon: Icons.local_shipping,
      color: Color(0xFFFF7A00),
      categoryId: 'home_repair',
    ),
    ServiceDefinition(
      id: 'salon',
      title: 'Salon',
      serviceCount: '20+ Providers',
      icon: Icons.content_cut,
      color: Color(0xFFFF4FA0),
    ),
    ServiceDefinition(
      id: 'cooking',
      title: 'Cooking',
      serviceCount: '11+ Providers',
      icon: Icons.soup_kitchen,
      color: Color(0xFFFF7A00),
    ),
    ServiceDefinition(
      id: 'more',
      title: 'More',
      serviceCount: 'All Services',
      icon: Icons.more_horiz,
      color: Color(0xFF64748B),
    ),
  ];

  static const List<ServiceProvider> providers = [
    ServiceProvider(
      id: 'rahim_air_care',
      name: 'Rahim Air Care',
      handle: '@rahimaircare',
      rating: 4.8,
      reviews: 324,
      distanceKm: 4.2,
      yearsExperience: 7,
      jobsCompleted: 100,
      priceFrom: 300,
      availability: 'Available Now',
      imageUrl:
          'https://images.unsplash.com/photo-1556761175-b413da4baf72?w=800',
      serviceIds: ['ac_repair', 'appliance', 'appliance_repair'],
      verified: true,
      topRated: true,
      fastResponse: true,
      goodReviews: true,
      emergencyService: true,
      atHomeService: true,
      offer: true,
    ),
    ServiceProvider(
      id: 'cooltech_solutions',
      name: 'CoolTech Solutions',
      handle: '@cooltech.solutions',
      rating: 4.7,
      reviews: 198,
      distanceKm: 3.6,
      yearsExperience: 5,
      jobsCompleted: 200,
      priceFrom: 400,
      availability: 'Available in 2 hrs',
      imageUrl:
          'https://images.unsplash.com/photo-1581094794329-c8112a89af12?w=800',
      serviceIds: ['ac_repair', 'appliance', 'appliance_repair'],
      verified: true,
      fastResponse: true,
      goodReviews: true,
      atHomeService: true,
    ),
    ServiceProvider(
      id: 'air_doctor_bd',
      name: 'Air Doctor BD',
      handle: '@airdoctor.bd',
      rating: 4.6,
      reviews: 156,
      distanceKm: 5.1,
      yearsExperience: 6,
      jobsCompleted: 150,
      priceFrom: 350,
      availability: 'Available Today',
      imageUrl:
          'https://images.unsplash.com/photo-1581578731548-c64695cc6952?w=800',
      serviceIds: ['ac_repair', 'appliance_repair'],
      verified: true,
      goodReviews: true,
      emergencyService: true,
      atHomeService: true,
    ),
    ServiceProvider(
      id: 'dhaka_ac_service',
      name: 'Dhaka AC Service',
      handle: '@dhakaac.service',
      rating: 4.5,
      reviews: 98,
      distanceKm: 6.3,
      yearsExperience: 4,
      jobsCompleted: 120,
      priceFrom: 300,
      availability: 'Available Tomorrow',
      imageUrl:
          'https://images.unsplash.com/photo-1600566753086-00f18fb6b3ea?w=800',
      serviceIds: ['ac_repair'],
      verified: true,
      atHomeService: true,
    ),

    // Plumbing
    ServiceProvider(
      id: 'fixit_plumbing',
      name: 'FixIt Plumbing',
      handle: '@fixitplumbing',
      rating: 4.8,
      reviews: 230,
      distanceKm: 0.8,
      yearsExperience: 8,
      jobsCompleted: 320,
      priceFrom: 250,
      availability: 'Available Now',
      imageUrl:
          'https://images.unsplash.com/photo-1581244277943-fe4a9c777189?w=800',
      serviceIds: ['plumbing', 'home_repair'],
      verified: true,
      topRated: true,
      fastResponse: true,
      goodReviews: true,
      emergencyService: true,
      atHomeService: true,
    ),
    ServiceProvider(
      id: 'plumbpro_bd',
      name: 'PlumbPro BD',
      handle: '@plumbprobd',
      rating: 4.7,
      reviews: 176,
      distanceKm: 2.2,
      yearsExperience: 6,
      jobsCompleted: 210,
      priceFrom: 300,
      availability: 'Available Today',
      imageUrl:
          'https://images.unsplash.com/photo-1607472586893-edb57bdc0e39?w=800',
      serviceIds: ['plumbing'],
      verified: true,
      goodReviews: true,
      atHomeService: true,
    ),

    // Electrical
    ServiceProvider(
      id: 'bright_electricals',
      name: 'Bright Electricals',
      handle: '@brightelectricals',
      rating: 4.7,
      reviews: 198,
      distanceKm: 1.2,
      yearsExperience: 7,
      jobsCompleted: 280,
      priceFrom: 300,
      availability: 'Available Now',
      imageUrl:
          'https://images.unsplash.com/photo-1621905252507-b35492cc74b4?w=800',
      serviceIds: ['electrical', 'home_repair'],
      verified: true,
      topRated: true,
      fastResponse: true,
      emergencyService: true,
      atHomeService: true,
      offer: true,
    ),
    ServiceProvider(
      id: 'powerfix_bd',
      name: 'PowerFix BD',
      handle: '@powerfix.bd',
      rating: 4.6,
      reviews: 112,
      distanceKm: 2.7,
      yearsExperience: 5,
      jobsCompleted: 140,
      priceFrom: 250,
      availability: 'Available Today',
      imageUrl:
          'https://images.unsplash.com/photo-1544724569-5f546fd6f2b5?w=800',
      serviceIds: ['electrical'],
      verified: true,
      goodReviews: true,
      atHomeService: true,
    ),

    // Painting
    ServiceProvider(
      id: 'color_touch',
      name: 'Color Touch',
      handle: '@colortouchbd',
      rating: 4.8,
      reviews: 164,
      distanceKm: 3.1,
      yearsExperience: 9,
      jobsCompleted: 270,
      priceFrom: 1500,
      availability: 'Available Today',
      imageUrl:
          'https://images.unsplash.com/photo-1562259949-e8e7689d7828?w=800',
      serviceIds: ['painting'],
      verified: true,
      topRated: true,
      goodReviews: true,
      atHomeService: true,
    ),
    ServiceProvider(
      id: 'freshcoat_bd',
      name: 'FreshCoat BD',
      handle: '@freshcoatbd',
      rating: 4.5,
      reviews: 88,
      distanceKm: 4.4,
      yearsExperience: 5,
      jobsCompleted: 120,
      priceFrom: 1200,
      availability: 'Available Tomorrow',
      imageUrl:
          'https://images.unsplash.com/photo-1560435650-a3f9fcd1d9a2?w=800',
      serviceIds: ['painting'],
      verified: true,
      offer: true,
      atHomeService: true,
    ),

    // Cleaning
    ServiceProvider(
      id: 'sparkle_cleaning',
      name: 'Sparkle Cleaning',
      handle: '@sparklecleaning',
      rating: 4.8,
      reviews: 156,
      distanceKm: 2.0,
      yearsExperience: 5,
      jobsCompleted: 350,
      priceFrom: 500,
      availability: 'Available Now',
      imageUrl:
          'https://images.unsplash.com/photo-1581578731548-c64695cc6952?w=800',
      serviceIds: ['cleaning'],
      verified: true,
      topRated: true,
      fastResponse: true,
      goodReviews: true,
      atHomeService: true,
      offer: true,
    ),
    ServiceProvider(
      id: 'clean_n_care',
      name: 'Clean N Care',
      handle: '@cleanncare',
      rating: 4.6,
      reviews: 104,
      distanceKm: 3.7,
      yearsExperience: 4,
      jobsCompleted: 180,
      priceFrom: 450,
      availability: 'Available Today',
      imageUrl:
          'https://images.unsplash.com/photo-1581578731548-c64695cc6952?w=800',
      serviceIds: ['cleaning'],
      verified: true,
      goodReviews: true,
      atHomeService: true,
    ),
  ];

  static const List<ActiveServiceRequest> activeRequests = [
    ActiveServiceRequest(
      id: 'request_1',
      serviceTitle: 'AC Repair & Servicing',
      location: 'Dhanmondi, Dhaka',
      providerName: 'Rahim Air Care',
      status: 'Provider Confirmed',
      statusNote: 'Arriving in 30 min',
      color: Color(0xFF6A5CFF),
    ),
    ActiveServiceRequest(
      id: 'request_2',
      serviceTitle: 'Home Painting',
      location: 'Mirpur, Dhaka',
      providerName: 'Color Touch',
      status: 'Quotation Pending',
      statusNote: 'Waiting for quote',
      color: Color(0xFFFF7A00),
    ),
    ActiveServiceRequest(
      id: 'request_3',
      serviceTitle: 'Plumbing Repair',
      location: 'Uttara, Dhaka',
      providerName: 'PlumbPro BD',
      status: 'Scheduled',
      statusNote: 'Tomorrow, 11:00 AM',
      color: Color(0xFF18A957),
    ),
  ];

  /// Temporary context.
  ///
  /// This is only a demo source until real account/backend data is connected.
  static const ServiceUserContext demoUserContext = ServiceUserContext(
    location: 'Dhanmondi',
    preferredServiceIds: ['ac_repair', 'plumbing'],
    recentServiceIds: ['ac_repair'],
    savedProviderIds: ['rahim_air_care'],
    budgetMax: 1500,
    prefersVerified: true,
  );

  static List<ServiceDefinition> get allServices {
    return popularServices.where((service) => service.id != 'more').toList();
  }

  static ServiceDefinition? findService(String id) {
    for (final service in popularServices) {
      if (service.id == id) {
        return service;
      }
    }

    for (final category in categories) {
      if (category.id == id) {
        return category;
      }
    }

    return null;
  }

  static List<ServiceProvider> providersFor(String serviceId) {
    final service = findService(serviceId);

    if (service == null) {
      return const [];
    }

    return providers.where((provider) {
      final directMatch = provider.serviceIds.contains(serviceId);

      final categoryMatch =
          service.categoryId != null &&
          provider.serviceIds.contains(service.categoryId);

      return directMatch || categoryMatch;
    }).toList();
  }

  /// Recommendation score for a provider.
  ///
  /// Higher score = more suitable for this user.
  static double providerRecommendationScore(
    ServiceProvider provider,
    String serviceId,
    ServiceUserContext context,
  ) {
    double score = 0;

    // Strongest signal: exact requested service.
    if (provider.serviceIds.contains(serviceId)) {
      score += 35;
    }

    // User's previous preferences.
    if (context.preferredServiceIds.contains(serviceId)) {
      score += 18;
    }

    if (context.recentServiceIds.contains(serviceId)) {
      score += 12;
    }

    // Saved provider gets a meaningful boost.
    if (context.savedProviderIds.contains(provider.id)) {
      score += 22;
    }

    // Verification preference.
    if (context.prefersVerified && provider.verified) {
      score += 10;
    }

    // Rating.
    score += provider.rating * 3;

    // Review depth.
    if (provider.reviews >= 250) {
      score += 6;
    } else if (provider.reviews >= 100) {
      score += 3;
    }

    // Experience / reliability.
    if (provider.yearsExperience >= 7) {
      score += 5;
    }

    if (provider.jobsCompleted >= 200) {
      score += 5;
    }

    // Distance is important, but not everything.
    if (provider.distanceKm <= 1) {
      score += 12;
    } else if (provider.distanceKm <= 3) {
      score += 9;
    } else if (provider.distanceKm <= 5) {
      score += 6;
    } else if (provider.distanceKm <= 8) {
      score += 2;
    }

    // Availability.
    if (provider.availability == 'Available Now') {
      score += 12;
    } else if (provider.availability == 'Available Today') {
      score += 7;
    }

    // Budget compatibility.
    if (provider.priceFrom <= context.budgetMax) {
      score += 5;
    }

    // Extra trust signals.
    if (provider.fastResponse) {
      score += 3;
    }

    if (provider.goodReviews) {
      score += 3;
    }

    return score;
  }

  static List<ServiceProvider> recommendedProviders(
    String serviceId,
    ServiceUserContext context,
  ) {
    final result = providersFor(serviceId).toList();

    result.sort((a, b) {
      final scoreA = providerRecommendationScore(a, serviceId, context);
      final scoreB = providerRecommendationScore(b, serviceId, context);

      return scoreB.compareTo(scoreA);
    });

    return result;
  }

  static List<ServiceDefinition> recommendedServices(
    ServiceUserContext context,
  ) {
    final services = allServices.toList();

    services.sort((a, b) {
      double scoreA = 0;
      double scoreB = 0;

      if (context.preferredServiceIds.contains(a.id)) {
        scoreA += 40;
      }

      if (context.preferredServiceIds.contains(b.id)) {
        scoreB += 40;
      }

      if (context.recentServiceIds.contains(a.id)) {
        scoreA += 25;
      }

      if (context.recentServiceIds.contains(b.id)) {
        scoreB += 25;
      }

      final providerCountA = providersFor(a.id).length;
      final providerCountB = providersFor(b.id).length;

      scoreA += providerCountA * 3;
      scoreB += providerCountB * 3;

      return scoreB.compareTo(scoreA);
    });

    return services;
  }
}
