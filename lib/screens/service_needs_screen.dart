import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../core/localization/app_language.dart';
import '../data/service_data.dart';
import '../models/service_need_offer.dart';
import '../models/service_need_post.dart';
import '../services/service_booking_backend_service.dart';
import '../services/service_need_offer_service.dart';
import '../services/service_need_service.dart';
import '../theme/app_colors.dart';
import 'service_providers_screen.dart';
import 'service_request_details_screen.dart';

class ServiceNeedsScreen extends StatelessWidget {
  const ServiceNeedsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(context.tr('Service needs', 'সার্ভিস চাহিদা')),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: ServiceNeedService.myNeedsStream(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Text(
                context.tr(
                  'Your requests could not be loaded.',
                  'আপনার চাহিদা লোড করা যায়নি।',
                ),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final needs =
              snapshot.data!.docs.map(ServiceNeedPost.fromDocument).toList()
                ..sort(
                  (a, b) => (b.createdAt?.millisecondsSinceEpoch ?? 0)
                      .compareTo(a.createdAt?.millisecondsSinceEpoch ?? 0),
                );
          if (needs.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  context.tr(
                    'Post what you need from a service category to see replies here.',
                    'সার্ভিস ক্যাটাগরি থেকে চাহিদা পোস্ট করলে এখানে উত্তর দেখতে পাবেন।',
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: needs.length,
            itemBuilder: (context, index) {
              final need = needs[index];
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.handyman_outlined),
                  title: Text(need.title),
                  subtitle: Text(
                    need.isOpen
                        ? context.tr(
                            '${need.offerCount} replies',
                            '${need.offerCount}টি উত্তর',
                          )
                        : need.status.label,
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => ServiceNeedDetailsScreen(needId: need.id),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class ServiceNeedDetailsScreen extends StatefulWidget {
  const ServiceNeedDetailsScreen({super.key, required this.needId});

  final String needId;

  @override
  State<ServiceNeedDetailsScreen> createState() =>
      _ServiceNeedDetailsScreenState();
}

class _ServiceNeedDetailsScreenState extends State<ServiceNeedDetailsScreen> {
  late final _need = ServiceNeedService.needStream(widget.needId);
  late final _offers = ServiceNeedOfferService.offersForNeedStream(
    widget.needId,
  );
  bool _busy = false;

  Future<void> _select(ServiceNeedOffer offer) async {
    final confirmed = await _confirm(
      context.tr(
        'Book ${offer.providerName}?',
        '${offer.providerName}-কে বুক করবেন?',
      ),
      context.tr(
        'Booking is free. The provider will confirm the time in your booking.',
        'বুকিং ফ্রি। প্রোভাইডার বুকিংয়ে সময় ঠিক করে দেবেন।',
      ),
    );
    if (!confirmed || !mounted) return;
    await _run(() async {
      final request = await ServiceBookingBackendService.selectOffer(
        needId: widget.needId,
        offerId: offer.id,
      );
      if (mounted) _openBooking(request);
    });
  }

  Future<bool> _confirm(String title, String description) async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(title),
            content: Text(description),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(context.tr('Go back', 'ফিরে যান')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(context.tr('Confirm', 'নিশ্চিত করুন')),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr(
              'Could not update the request. Check its status and try again.',
              'চাহিদা আপডেট হয়নি। বর্তমান অবস্থা দেখে আবার চেষ্টা করুন।',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openBooking(String id) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ServiceRequestDetailsScreen(requestId: id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(context.tr('Service request', 'সার্ভিস চাহিদা')),
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _need,
        builder: (context, snapshot) {
          if (snapshot.hasError || snapshot.data?.exists == false) {
            return Center(
              child: Text(
                context.tr('Request unavailable', 'চাহিদাটি পাওয়া যায়নি'),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final need = ServiceNeedPost.fromDocument(snapshot.data!);
          final bookingId = need.raw['sourceDirectRequestId'];
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                need.title,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(need.area),
              const SizedBox(height: 8),
              Text(need.description),
              const SizedBox(height: 20),
              if (_busy) const LinearProgressIndicator(),
              if (bookingId is String && bookingId.isNotEmpty)
                FilledButton.icon(
                  onPressed: () => _openBooking(bookingId),
                  icon: const Icon(Icons.event_available_outlined),
                  label: Text(context.tr('View booking', 'বুকিং দেখুন')),
                ),
              if (!need.isOpen && bookingId == null) Text(need.status.label),
              if (need.isOpen) ...[
                Text(
                  context.tr('Provider replies', 'প্রোভাইডারের উত্তর'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                _buildOffers(need),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: _busy
                      ? null
                      : () async {
                          final cancel = await _confirm(
                            context.tr(
                              'Close this request?',
                              'চাহিদাটি বন্ধ করবেন?',
                            ),
                            context.tr(
                              'Providers will stop seeing it in their open jobs.',
                              'প্রোভাইডারদের খোলা কাজের তালিকা থেকে এটি সরে যাবে।',
                            ),
                          );
                          if (cancel && mounted) {
                            await _run(
                              () => ServiceNeedService.cancelNeed(need.id),
                            );
                          }
                        },
                  child: Text(context.tr('Close request', 'চাহিদা বন্ধ করুন')),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildOffers(ServiceNeedPost need) {
    final matching = need.raw['matching'];
    final matchingStatus = matching is Map ? matching['status'] : null;
    if (matchingStatus == 'pending') {
      return Text(
        context.tr(
          'Finding providers in your area…',
          'আপনার এলাকায় প্রোভাইডার খোঁজা হচ্ছে…',
        ),
      );
    }
    if (matchingStatus == 'no_match' || matchingStatus == 'error') {
      final services = ServiceData.allServices.where(
        (service) => service.id == need.categoryId,
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            matchingStatus == 'no_match'
                ? context.tr(
                    'No matching providers found in this area yet.',
                    'এই এলাকায় এখনও মিল আছে এমন প্রোভাইডার পাওয়া যায়নি।',
                  )
                : context.tr(
                    'Matching could not finish.',
                    'প্রোভাইডার খোঁজা শেষ হয়নি।',
                  ),
          ),
          if (services.isNotEmpty)
            TextButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => ServiceProvidersScreen(
                    service: services.first,
                    location: need.area,
                  ),
                ),
              ),
              icon: const Icon(Icons.search_rounded),
              label: Text(context.tr('Browse providers', 'প্রোভাইডার দেখুন')),
            ),
        ],
      );
    }

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _offers,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Text(
            context.tr('Replies could not be loaded.', 'উত্তর লোড করা যায়নি।'),
          );
        }
        if (!snapshot.hasData) return const LinearProgressIndicator();
        final offers = snapshot.data!.docs
            .map(ServiceNeedOffer.fromDocument)
            .where((offer) => offer.isActive)
            .toList();
        if (offers.isEmpty) {
          return Text(
            context.tr(
              'Replies will appear here when a matched provider offers to help.',
              'মিল পাওয়া প্রোভাইডার আগ্রহ জানালে এখানে দেখতে পাবেন।',
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final offer in offers)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        offer.providerName,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(offer.message),
                      const SizedBox(height: 6),
                      Text(
                        context.tr(
                          'Estimated duration: ${offer.estimatedDuration}',
                          'আনুমানিক সময়: ${offer.estimatedDuration}',
                        ),
                      ),
                      const SizedBox(height: 8),
                      FilledButton(
                        onPressed: _busy ? null : () => _select(offer),
                        child: Text(
                          context.tr('Book for free', 'ফ্রি বুক করুন'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
