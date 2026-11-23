import 'package:flutter/material.dart';

class ServiceDefinition {
  const ServiceDefinition({
    required this.id,
    required this.title,
    required this.icon,
    required this.color,
    required this.serviceCount,
    this.categoryId,
  });

  final String id;
  final String title;
  final IconData icon;
  final Color color;
  final String serviceCount;
  final String? categoryId;
}

class ServiceProvider {
  const ServiceProvider({
    required this.id,
    required this.name,
    required this.handle,
    required this.rating,
    required this.reviews,
    required this.distanceKm,
    required this.yearsExperience,
    required this.jobsCompleted,
    required this.priceFrom,
    required this.availability,
    required this.imageUrl,
    required this.serviceIds,
    this.verified = false,
    this.topRated = false,
    this.fastResponse = false,
    this.goodReviews = false,
    this.emergencyService = false,
    this.atHomeService = true,
    this.offer = false,
  });

  final String id;
  final String name;
  final String handle;

  final double rating;
  final int reviews;
  final double distanceKm;

  final int yearsExperience;
  final int jobsCompleted;
  final int priceFrom;

  final String availability;
  final String imageUrl;

  /// Services this provider can perform.
  final List<String> serviceIds;

  final bool verified;
  final bool topRated;
  final bool fastResponse;
  final bool goodReviews;
  final bool emergencyService;
  final bool atHomeService;
  final bool offer;
}

class ActiveServiceRequest {
  const ActiveServiceRequest({
    required this.id,
    required this.serviceTitle,
    required this.location,
    required this.providerName,
    required this.status,
    required this.statusNote,
    required this.color,
  });

  final String id;
  final String serviceTitle;
  final String location;
  final String providerName;
  final String status;
  final String statusNote;
  final Color color;
}

/// This is the information the recommendation engine uses.
///
/// Later this object can be populated from Firebase/API/user profile.
/// The UI does not need to change.
class ServiceUserContext {
  const ServiceUserContext({
    required this.location,
    required this.preferredServiceIds,
    required this.recentServiceIds,
    required this.savedProviderIds,
    required this.budgetMax,
    required this.prefersVerified,
  });

  final String location;

  final List<String> preferredServiceIds;
  final List<String> recentServiceIds;
  final List<String> savedProviderIds;

  final int budgetMax;
  final bool prefersVerified;
}
