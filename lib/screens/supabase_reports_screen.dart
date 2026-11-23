import 'package:flutter/material.dart';
import '../widgets/griyo_ui.dart';

import '../core/localization/app_language.dart';
import '../services/report_service.dart';
import '../widgets/content_report.dart';

typedef _Report = Map<String, dynamic>;

String _kindLabel(BuildContext context, Object? kind) => switch (kind) {
  'property' => context.tr('Rental post', 'ভাড়ার পোস্ট'),
  'looking_for' => context.tr('Home request', 'বাসার চাহিদা'),
  'service' => context.tr('Service post', 'সেবার পোস্ট'),
  'service_provider' => context.tr('Service provider', 'সেবাদাতা'),
  'chat' => context.tr('Chat or message', 'চ্যাট বা মেসেজ'),
  _ => context.tr('Report', 'রিপোর্ট'),
};

String _statusLabel(BuildContext context, Object? status) => switch (status) {
  'in_review' => context.tr('In review', 'যাচাই চলছে'),
  'resolved' => context.tr('Resolved', 'সমাধান হয়েছে'),
  'dismissed' => context.tr('Closed', 'বন্ধ করা হয়েছে'),
  _ => context.tr('Submitted', 'জমা হয়েছে'),
};

String _decisionLabel(BuildContext context, Object? action) => switch (action) {
  'hide' => context.tr('Content hidden', 'কনটেন্ট লুকানো হয়েছে'),
  'restore' => context.tr(
    'Moderation restriction lifted',
    'মডারেশনের নিষেধাজ্ঞা তুলে নেওয়া হয়েছে',
  ),
  'dismiss' => context.tr('Closed without action', 'রিপোর্ট বন্ধ করা হয়েছে'),
  _ => context.tr('Review completed', 'যাচাই শেষ হয়েছে'),
};

String _reportTime(BuildContext context, Object? value) {
  final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
  if (date == null) return '';
  final localizations = MaterialLocalizations.of(context);
  return '${localizations.formatMediumDate(date)} · '
      '${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
}

class SupabaseReportsScreen extends StatefulWidget {
  const SupabaseReportsScreen({super.key});

  @override
  State<SupabaseReportsScreen> createState() => _SupabaseReportsScreenState();
}

class _SupabaseReportsScreenState extends State<SupabaseReportsScreen> {
  final _reports = <_Report>[];
  bool _loading = false;
  bool _more = true;
  bool _failed = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool reset = false}) async {
    if (!reset && (_loading || !_more)) return;
    final generation = ++_generation;
    setState(() {
      if (reset) _reports.clear();
      _loading = true;
      _failed = false;
    });
    try {
      final rows = await ReportService.supabaseReportPage(
        before: _reports.lastOrNull,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _reports.addAll(rows);
        _more = rows.length == ReportService.reportPageSize;
      });
    } catch (_) {
      if (mounted && generation == _generation) setState(() => _failed = true);
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(context.tr('My reports', 'আমার রিপোর্ট')),
      actions: [
        IconButton(
          tooltip: context.tr('Refresh', 'রিফ্রেশ'),
          onPressed: _loading ? null : () => _load(reset: true),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: Column(
      children: [
        if (_loading && _reports.isEmpty)
          const Expanded(child: Center(child: CircularProgressIndicator()))
        else if (_reports.isEmpty && !_failed)
          Expanded(
            child: Center(
              child: Text(
                context.tr('No reports yet.', 'এখনো কোনো রিপোর্ট নেই।'),
              ),
            ),
          )
        else
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
              itemCount: _reports.length + (_more || _failed ? 1 : 0),
              itemBuilder: (context, index) {
                if (index == _reports.length) {
                  if (_loading) {
                    return const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  return Center(
                    child: TextButton(
                      onPressed: () => _load(reset: _reports.isEmpty),
                      child: Text(
                        _failed
                            ? context.tr(
                                'Could not load reports. Retry',
                                'রিপোর্ট লোড হয়নি। আবার চেষ্টা করুন',
                              )
                            : context.tr(
                                'Load earlier reports',
                                'আগের রিপোর্ট দেখুন',
                              ),
                      ),
                    ),
                  );
                }
                final row = _reports[index];
                return GriyoSurface(
                  padding: EdgeInsets.zero,
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: const Icon(Icons.flag_outlined),
                    title: Text(
                      row['target_title'] as String,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      [
                        _kindLabel(context, row['kind']),
                        reportReasonLabel(context, row['reason'] as String),
                        _statusLabel(context, row['status']),
                      ].join(' · '),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      await Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => _ReportDetail(report: row),
                        ),
                      );
                      if (mounted) await _load(reset: true);
                    },
                  ),
                );
              },
            ),
          ),
      ],
    ),
  );
}

class _ReportDetail extends StatefulWidget {
  const _ReportDetail({required this.report});

  final _Report report;

  @override
  State<_ReportDetail> createState() => _ReportDetailState();
}

class _ReportDetailState extends State<_ReportDetail> {
  late final _live = ReportService.watchSupabaseReport(
    widget.report['id'] as String,
  );

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: _live,
    builder: (context, snapshot) =>
        _buildReport(context, snapshot.data?.firstOrNull ?? widget.report),
  );

  Widget _buildReport(BuildContext context, _Report row) {
    final details = row['details'] as String;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Report details', 'রিপোর্টের বিবরণ')),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            row['target_title'] as String,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              Chip(label: Text(_kindLabel(context, row['kind']))),
              Chip(label: Text(_statusLabel(context, row['status']))),
            ],
          ),
          _Field(
            context.tr('Reason', 'কারণ'),
            reportReasonLabel(context, row['reason'] as String),
          ),
          _Field(
            context.tr('Submitted', 'জমা দেওয়ার সময়'),
            _reportTime(context, row['created_at']),
          ),
          if (details.isNotEmpty)
            _Field(
              context.tr('Report description', 'রিপোর্টের বিবরণ'),
              details,
            ),
          if (row['decision_action'] != null) ...[
            const Divider(height: 32),
            _Field(
              context.tr('Decision', 'সিদ্ধান্ত'),
              _decisionLabel(context, row['decision_action']),
            ),
            _Field(
              context.tr('Reason from review team', 'যাচাই দলের ব্যাখ্যা'),
              row['decision_note'],
            ),
            _Field(
              context.tr('Decision time', 'সিদ্ধান্তের সময়'),
              _reportTime(context, row['decided_at']),
            ),
          ],
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field(this.label, this.value);

  final String label;
  final Object? value;

  @override
  Widget build(BuildContext context) {
    final text = value?.toString() ?? '';
    if (text.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelLarge),
          SelectableText(text),
        ],
      ),
    );
  }
}
