import 'package:flutter/material.dart';
import '../widgets/griyo_ui.dart';

import '../core/localization/app_language.dart';
import '../services/supabase_services.dart';
import 'supabase_service_bookings_screen.dart';
import 'supabase_service_providers_screen.dart';
import 'supabase_service_ui.dart';

class SupabaseServiceMarketplaceScreen extends StatefulWidget {
  const SupabaseServiceMarketplaceScreen({super.key});

  @override
  State<SupabaseServiceMarketplaceScreen> createState() =>
      _SupabaseServiceMarketplaceScreenState();
}

class _SupabaseServiceMarketplaceScreenState
    extends State<SupabaseServiceMarketplaceScreen> {
  bool _mine = true;
  late var _requests = _load();

  Future<(List<ServiceRow>, bool)> _load() async {
    if (_mine) return (await SupabaseServices.needs(mine: true), true);
    final profile = await SupabaseServices.ownProvider();
    if (profile?['published'] != true) return (<ServiceRow>[], false);
    return (await SupabaseServices.needs(mine: false), true);
  }

  void _refresh() => setState(() => _requests = _load());

  Future<void> _post() async {
    if (SupabaseServices.categories.isEmpty) {
      serviceToast(
        context,
        'No service categories are available.',
        'এখন কোনো সেবার বিভাগ চালু নেই।',
      );
      return;
    }
    final posted = await serviceForm(
      context,
      title: context.tr('Post a service request', 'সেবার অনুরোধ পোস্ট করুন'),
      action: context.tr('Publish request', 'অনুরোধ প্রকাশ করুন'),
      fields: [
        ServiceField(
          'title',
          context.tr('What service do you need?', 'কী সেবা দরকার?'),
          min: 3,
        ),
        categoryField(context),
        ServiceField('area', context.tr('Area', 'এলাকা'), min: 2, max: 100),
        ServiceField('city', context.tr('City', 'শহর'), min: 2, max: 100),
        ServiceField(
          'description',
          context.tr('Describe the work', 'কাজের বিবরণ'),
          min: 10,
          max: 1500,
          lines: 3,
        ),
      ],
      submit: (fields, _) => SupabaseServices.postNeed(
        title: fields['title']!,
        category: fields['category']!,
        area: fields['area']!,
        city: fields['city']!,
        description: fields['description']!,
      ),
    );
    if (mounted && posted) {
      setState(() {
        _mine = true;
        _requests = _load();
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.tr('Service requests', 'সেবার অনুরোধ'))),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Center(
          child: SegmentedButton<bool>(
            segments: [
              ButtonSegment(
                value: true,
                label: Text(context.tr('My requests', 'আমার অনুরোধ')),
              ),
              ButtonSegment(
                value: false,
                label: Text(context.tr('Jobs in my city', 'আমার শহরের কাজ')),
              ),
            ],
            selected: {_mine},
            onSelectionChanged: (selected) => setState(() {
              _mine = selected.single;
              _requests = _load();
            }),
          ),
        ),
        const SizedBox(height: 12),
        if (_mine)
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: _post,
              icon: const Icon(Icons.add),
              label: Text(context.tr('Post a request', 'অনুরোধ পোস্ট করুন')),
            ),
          ),
        FutureBuilder(
          future: _requests,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator();
            }
            if (snapshot.hasError) {
              return serviceMessage(
                context,
                'Could not load requests.',
                'অনুরোধের তালিকা খোলা যায়নি।',
                retry: _refresh,
              );
            }
            final (requests, eligible) = snapshot.data!;
            if (!eligible) {
              return Column(
                children: [
                  serviceMessage(
                    context,
                    'Publish a provider profile to see work in your city.',
                    'নিজের শহরের কাজ দেখতে সেবাদাতা প্রোফাইল প্রকাশ করুন।',
                  ),
                  OutlinedButton(
                    onPressed: () async {
                      await openServicePage(
                        context,
                        const SupabaseProviderCenter(),
                      );
                      if (mounted) _refresh();
                    },
                    child: Text(
                      context.tr(
                        'Open provider profile',
                        'সেবাদাতা প্রোফাইল খুলুন',
                      ),
                    ),
                  ),
                ],
              );
            }
            if (requests.isEmpty) {
              return serviceMessage(
                context,
                'No requests here yet.',
                'এখনো কোনো অনুরোধ নেই।',
                retry: _refresh,
              );
            }
            return Column(
              children: [
                for (final request in requests)
                  GriyoSurface(
                    padding: EdgeInsets.zero,
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      title: Text(request['title'] as String),
                      subtitle: Text(
                        [
                          serviceCategoryLabel(
                            context,
                            request['category'] as String,
                          ),
                          request['area'],
                          request['city'],
                          serviceStatus(context, request['status']),
                        ].join(' · '),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () async {
                        await openServicePage(
                          context,
                          ServiceRequestDetails(request: request),
                        );
                        if (mounted) _refresh();
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );
}

class ServiceRequestDetails extends StatefulWidget {
  const ServiceRequestDetails({super.key, required this.request});

  final ServiceRow request;

  @override
  State<ServiceRequestDetails> createState() => _ServiceRequestDetailsState();
}

class _ServiceRequestDetailsState extends State<ServiceRequestDetails> {
  String get _id => widget.request['id'] as String;
  bool get _mine => widget.request['customer_id'] == SupabaseServices.me;
  late String _status = widget.request['status'] as String;
  late var _offers = SupabaseServices.offers(_id);
  Future<ServiceRow?>? _booking;
  final _names = <String, Future<String?>>{};
  bool _busy = false;

  Future<void> _reply(ServiceRow? offer) async {
    setState(() => _busy = true);
    try {
      final listings = await SupabaseServices.listings(SupabaseServices.me);
      if (!mounted) return;
      final matching = listings.where(
        (listing) => listing['category'] == widget.request['category'],
      );
      if (matching.isEmpty) {
        serviceToast(
          context,
          'Post an active service in this category to reply.',
          'উত্তর দিতে এই ক্যাটাগরিতে একটি সেবা পোস্ট করে চালু রাখুন।',
        );
        await openServicePage(context, const SupabaseProviderCenter());
        return;
      }
      final posted = await serviceForm(
        context,
        title: context.tr('Reply to the request', 'অনুরোধের উত্তর দিন'),
        action: context.tr('Send reply', 'উত্তর পাঠান'),
        fields: [
          ServiceField(
            'listing',
            context.tr('Your service', 'আপনার সেবা'),
            initial: offer?['listing_id'] as String? ?? '',
            options: {
              for (final row in matching)
                row['id'] as String: row['title'] as String,
            },
          ),
          ServiceField(
            'message',
            context.tr('How can you help?', 'কীভাবে সাহায্য করতে পারবেন?'),
            initial: offer?['message'] as String? ?? '',
            min: 5,
            max: 600,
            lines: 3,
          ),
        ],
        submit: (fields, _) =>
            SupabaseServices.reply(_id, fields['listing']!, fields['message']!),
      );
      if (posted && mounted) {
        setState(() => _offers = SupabaseServices.offers(_id));
      }
    } catch (_) {
      if (mounted) {
        serviceToast(
          context,
          'Could not load your services.',
          'আপনার সেবার তালিকা খোলা যায়নি।',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _choose(String offerId) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          context.tr('Book this provider?', 'এই সেবাদাতাকে বুক করবেন?'),
        ),
        content: Text(
          context.tr(
            'The provider can then set an appointment.',
            'এরপর সেবাদাতা কাজের সময় ঠিক করতে পারবেন।',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('Go back', 'ফিরে যান')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              context.tr('Confirm free booking', 'ফ্রি বুকিং নিশ্চিত করুন'),
            ),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final booking = await SupabaseServices.chooseOffer(offerId);
      if (!mounted) return;
      setState(() => _status = 'booked');
      await openServicePage(
        context,
        SupabaseServiceBookingDetails(id: booking),
      );
    } catch (_) {
      if (mounted) {
        serviceToast(
          context,
          'This reply could not be booked. It may no longer be available.',
          'এই উত্তর থেকে বুকিং করা যায়নি। সেবাটি হয়তো এখন আর চালু নেই।',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _close() async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('Close this request?', 'অনুরোধটি বন্ধ করবেন?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('Go back', 'ফিরে যান')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('Close request', 'অনুরোধ বন্ধ করুন')),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await SupabaseServices.closeNeed(_id);
      if (mounted) setState(() => _status = 'closed');
    } catch (_) {
      if (mounted) {
        serviceToast(
          context,
          'Could not close the request. Try again.',
          'অনুরোধ বন্ধ করা যায়নি। আবার চেষ্টা করুন।',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Request details', 'অনুরোধের বিবরণ')),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card.filled(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    request['title'] as String,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Text(
                    [
                      serviceCategoryLabel(
                        context,
                        request['category'] as String,
                      ),
                      request['area'],
                      request['city'],
                    ].join(' · '),
                  ),
                  Chip(label: Text(serviceStatus(context, _status))),
                  Text(request['description'] as String),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_mine && _status == 'booked')
            FutureBuilder(
              future: _booking ??= SupabaseServices.needBooking(_id),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return serviceMessage(
                    context,
                    'Could not load the booking.',
                    'বুকিং খোলা যায়নি।',
                    retry: () => setState(
                      () => _booking = SupabaseServices.needBooking(_id),
                    ),
                  );
                }
                final id = snapshot.data?['id'] as String?;
                return id == null
                    ? const SizedBox.shrink()
                    : FilledButton(
                        onPressed: () => openServicePage(
                          context,
                          SupabaseServiceBookingDetails(id: id),
                        ),
                        child: Text(context.tr('Open booking', 'বুকিং খুলুন')),
                      );
              },
            ),
          if (_mine && _status == 'open')
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                onPressed: _busy ? null : _close,
                child: Text(context.tr('Close request', 'অনুরোধ বন্ধ করুন')),
              ),
            ),
          Text(
            _mine
                ? context.tr('Provider replies', 'সেবাদাতাদের উত্তর')
                : context.tr('Your reply', 'আপনার উত্তর'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          StreamBuilder(
            stream: _offers,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting &&
                  !snapshot.hasData) {
                return const LinearProgressIndicator();
              }
              if (snapshot.hasError) {
                return serviceMessage(
                  context,
                  'Could not load replies.',
                  'উত্তরগুলো খোলা যায়নি।',
                  retry: () =>
                      setState(() => _offers = SupabaseServices.offers(_id)),
                );
              }
              final replies = snapshot.data ?? [];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_mine && replies.isEmpty)
                    serviceMessage(
                      context,
                      'No replies yet.',
                      'এখনো কোনো উত্তর আসেনি।',
                    ),
                  for (final reply in replies)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_mine)
                              FutureBuilder(
                                future: _names.putIfAbsent(
                                  reply['provider_id'] as String,
                                  () => SupabaseServices.displayName(
                                    reply['provider_id'] as String,
                                  ),
                                ),
                                builder: (context, name) => TextButton(
                                  onPressed: () => openServicePage(
                                    context,
                                    SupabaseServiceProviderProfile(
                                      id: reply['provider_id'] as String,
                                    ),
                                  ),
                                  child: Text(
                                    name.data ??
                                        context.tr(
                                          'View provider profile',
                                          'সেবাদাতার প্রোফাইল দেখুন',
                                        ),
                                  ),
                                ),
                              ),
                            Text(reply['message'] as String),
                            if (reply['status'] == 'selected')
                              Text(
                                context.tr('Selected', 'বাছাই করা হয়েছে'),
                                style: Theme.of(context).textTheme.labelLarge,
                              ),
                            if (_mine &&
                                _status == 'open' &&
                                reply['status'] == 'active')
                              FilledButton(
                                onPressed: _busy
                                    ? null
                                    : () => _choose(reply['id'] as String),
                                child: Text(
                                  context.tr(
                                    'Book this provider',
                                    'এই সেবাদাতাকে বুক করুন',
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  if (!_mine && _status == 'open')
                    FilledButton(
                      onPressed: _busy
                          ? null
                          : () => _reply(replies.firstOrNull),
                      child: Text(
                        replies.isEmpty
                            ? context.tr('Send a reply', 'উত্তর দিন')
                            : context.tr('Edit reply', 'উত্তর সম্পাদনা করুন'),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
