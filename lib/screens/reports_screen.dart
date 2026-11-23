import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../core/localization/app_language.dart';
import '../services/report_service.dart';
import '../theme/app_colors.dart';
import '../widgets/content_report.dart';

String _statusLabel(BuildContext context, String status) => switch (status) {
  'open' => context.tr('Awaiting review', 'যাচাইয়ের অপেক্ষায়'),
  'needs_review' => context.tr('Needs more review', 'আরও যাচাই হচ্ছে'),
  'dismissed' => context.tr('Closed with no action', 'ব্যবস্থা ছাড়াই বন্ধ'),
  'removed' => context.tr('Post removed', 'পোস্ট সরানো হয়েছে'),
  'restored' => context.tr('Post restored', 'পোস্ট ফিরিয়ে দেওয়া হয়েছে'),
  _ => status,
};

String _targetLabel(BuildContext context, Map<String, dynamic> data) =>
    switch (data['targetType'] ?? data['postType']) {
      'chat' => context.tr('Chat', 'চ্যাট'),
      'property' => context.tr('Rental listing', 'ভাড়ার বিজ্ঞাপন'),
      'looking_for' => context.tr('Looking for a home', 'বাসা খুঁজছি'),
      'service' => context.tr('Service post', 'সার্ভিস পোস্ট'),
      'service_provider' => context.tr(
        'Provider profile',
        'প্রোভাইডার প্রোফাইল',
      ),
      'user_profile' => context.tr('User profile', 'ইউজার প্রোফাইল'),
      _ => context.tr('Report', 'রিপোর্ট'),
    };

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  static const _pageSize = 25;
  final _documents = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
  bool _loading = false;
  bool _hasMore = true;
  bool _failed = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({bool reset = false}) async {
    if (!reset && (_loading || !_hasMore)) return;
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _failed = false;
      if (reset) {
        _documents.clear();
        _hasMore = true;
      }
    });
    try {
      var query = ReportService.reports();
      if (_documents.isNotEmpty) {
        query = query.startAfterDocument(_documents.last);
      }
      final page = await query.limit(_pageSize).get();
      if (!mounted || generation != _generation) return;
      setState(() {
        _documents.addAll(page.docs);
        _hasMore = page.docs.length == _pageSize;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  Future<void> _open(QueryDocumentSnapshot<Map<String, dynamic>> report) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => _ReportDetails(report: report)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(context.tr('My reports', 'আমার রিপোর্ট'))),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => _load(reset: true),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                  children: [
                    for (final report in _documents)
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.flag_outlined),
                          title: Text(
                            report.getValue('targetTitle').isEmpty
                                ? _targetLabel(context, report.data())
                                : report.getValue('targetTitle'),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            _statusLabel(context, report.getValue('status')),
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => _open(report),
                        ),
                      ),
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    if (_failed)
                      TextButton.icon(
                        onPressed: _load,
                        icon: const Icon(Icons.refresh_rounded),
                        label: Text(
                          context.tr(
                            'Could not load reports. Retry',
                            'রিপোর্ট লোড হয়নি। আবার চেষ্টা করুন',
                          ),
                        ),
                      ),
                    if (!_loading && !_failed && _documents.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          context.tr(
                            'No reports here yet.',
                            'এখানে এখনো কোনো রিপোর্ট নেই।',
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    if (!_loading &&
                        !_failed &&
                        _hasMore &&
                        _documents.isNotEmpty)
                      TextButton(
                        onPressed: _load,
                        child: Text(context.tr('Load more', 'আরও দেখুন')),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

extension on QueryDocumentSnapshot<Map<String, dynamic>> {
  String getValue(String key) => data()[key]?.toString().trim() ?? '';
}

class _ReportDetails extends StatelessWidget {
  const _ReportDetails({required this.report});

  final QueryDocumentSnapshot<Map<String, dynamic>> report;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(context.tr('Report details', 'রিপোর্টের বিবরণ')),
    ),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          report.getValue('targetTitle').isEmpty
              ? _targetLabel(context, report.data())
              : report.getValue('targetTitle'),
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        Text(_statusLabel(context, report.getValue('status'))),
        const Divider(height: 28),
        Text(
          reportReasonLabel(context, report.getValue('reason')),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (report.getValue('details').isNotEmpty)
          Text(report.getValue('details')),
      ],
    ),
  );
}
