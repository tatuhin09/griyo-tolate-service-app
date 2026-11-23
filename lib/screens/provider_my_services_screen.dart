import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../core/localization/app_language.dart';
import '../services/auth_service.dart';
import '../services/user_profile_service.dart';
import '../theme/app_colors.dart';
import 'post_type_screen.dart';
import 'service_details_screen.dart';

class ProviderMyServicesScreen extends StatefulWidget {
  const ProviderMyServicesScreen({super.key});

  @override
  State<ProviderMyServicesScreen> createState() =>
      _ProviderMyServicesScreenState();
}

class _ProviderMyServicesScreenState extends State<ProviderMyServicesScreen> {
  String _filter = 'all';
  final Set<String> _busyIds = <String>{};

  Stream<QuerySnapshot<Map<String, dynamic>>> get _servicesStream {
    final uid = AuthService.uid?.trim() ?? '';
    if (uid.isEmpty) return const Stream.empty();

    return FirebaseFirestore.instance
        .collection('service_posts')
        .where('providerId', isEqualTo: uid)
        .snapshots();
  }

  Future<void> _openCreate() async {
    await PostTypeScreen.openServicePost(context);
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _setStatus(
    QueryDocumentSnapshot<Map<String, dynamic>> document,
    String status,
  ) async {
    if (_busyIds.contains(document.id)) return;
    setState(() => _busyIds.add(document.id));

    try {
      await UserProfileService.updateContentStatus(
        collection: 'service_posts',
        documentId: document.id,
        status: status,
      );
      _message(
        status == 'active'
            ? 'Service is active.'
            : status == 'paused'
            ? 'Service paused.'
            : 'Service archived.',
      );
    } catch (_) {
      _message('Service status update করা যায়নি।');
    } finally {
      if (mounted) setState(() => _busyIds.remove(document.id));
    }
  }

  Future<void> _relist(
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) async {
    if (_busyIds.contains(document.id)) return;
    setState(() => _busyIds.add(document.id));

    try {
      await UserProfileService.relistContent(
        collection: 'service_posts',
        documentId: document.id,
      );
      _message('Service নতুন post হিসেবে relist হয়েছে।');
    } catch (_) {
      _message('Service relist করা যায়নি।');
    } finally {
      if (mounted) setState(() => _busyIds.remove(document.id));
    }
  }

  Future<void> _handleAction(
    String action,
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) async {
    if (action == 'view') {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              ServiceDetailsScreen(postId: document.id, data: document.data()),
        ),
      );
      return;
    }

    if (action == 'edit') {
      await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => ServicePostScreen.edit(
            postId: document.id,
            initial: document.data(),
          ),
        ),
      );
      return;
    }

    if (action == 'relist') {
      await _relist(document);
      return;
    }

    await _setStatus(document, action);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text(
          'My Services',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        foregroundColor: AppColors.textDark,
        actions: [
          IconButton(
            tooltip: 'Add service',
            onPressed: _openCreate,
            icon: const Icon(Icons.add_rounded),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _servicesStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return const _ProviderServicesState(
              icon: Icons.cloud_off_outlined,
              title: 'Services could not be loaded',
              subtitle: 'Check your connection and try again.',
            );
          }

          final documents = [...?snapshot.data?.docs]
            ..sort((a, b) => _dateOf(b.data()).compareTo(_dateOf(a.data())));
          final visible = documents.where((document) {
            if (_filter == 'all') return true;
            return _statusOf(document.data()) == _filter;
          }).toList();

          return Column(
            children: [
              _filters(documents),
              Expanded(
                child: visible.isEmpty
                    ? _ProviderServicesState(
                        icon: Icons.home_repair_service_outlined,
                        title: _filter == 'all'
                            ? 'No services yet'
                            : 'No ${_filterLabel(_filter).toLowerCase()} services',
                        subtitle: _filter == 'all'
                            ? 'Create a service to appear in provider search.'
                            : 'Choose another status to see your services.',
                        actionText: _filter == 'all' ? 'Add Service' : null,
                        onAction: _filter == 'all' ? _openCreate : null,
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
                        itemCount: visible.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final document = visible[index];
                          return _serviceCard(document);
                        },
                      ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreate,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'Add Service',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
    );
  }

  Widget _filters(List<QueryDocumentSnapshot<Map<String, dynamic>>> documents) {
    const filters = ['all', 'active', 'paused', 'archived'];

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      child: SizedBox(
        height: 38,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: filters.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final value = filters[index];
            final selected = value == _filter;
            final count = value == 'all'
                ? documents.length
                : documents
                      .where((document) => _statusOf(document.data()) == value)
                      .length;

            return ChoiceChip(
              selected: selected,
              onSelected: (_) => setState(() => _filter = value),
              label: Text('${_filterLabel(value)}  $count'),
              selectedColor: AppColors.primaryLight,
              side: BorderSide(
                color: selected ? const Color(0xFFC7D2FE) : AppColors.border,
              ),
              labelStyle: TextStyle(
                color: selected ? AppColors.primary : AppColors.textMuted,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _serviceCard(QueryDocumentSnapshot<Map<String, dynamic>> document) {
    final data = document.data();
    final status = _statusOf(data);
    final busy = _busyIds.contains(document.id);
    final title = _text(data['title'], fallback: 'Home Service');
    final category = _text(data['category'], fallback: 'Service');
    final area = _text(
      data['serviceArea'] ?? data['location'] ?? data['area'],
      fallback: 'Area not specified',
    );

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: busy ? null : () => _handleAction('view', document),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(
                  Icons.home_repair_service_outlined,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textDark,
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _statusChip(status),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '$category  •  $area',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 9),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            context.tr('Free booking', 'ফ্রি বুকিং'),
                            style: const TextStyle(
                              color: AppColors.success,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        if (busy)
                          const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        else
                          PopupMenuButton<String>(
                            tooltip: 'Manage service',
                            onSelected: (action) =>
                                _handleAction(action, document),
                            itemBuilder: (_) => [
                              const PopupMenuItem(
                                value: 'view',
                                child: Text('View details'),
                              ),
                              PopupMenuItem(
                                value: 'edit',
                                child: Text(
                                  context.tr(
                                    'Edit service',
                                    'সার্ভিস সম্পাদনা',
                                  ),
                                ),
                              ),
                              if (status == 'active')
                                const PopupMenuItem(
                                  value: 'paused',
                                  child: Text('Pause service'),
                                ),
                              if (status == 'paused')
                                const PopupMenuItem(
                                  value: 'active',
                                  child: Text('Make active'),
                                ),
                              if (status != 'archived')
                                const PopupMenuItem(
                                  value: 'archived',
                                  child: Text('Archive'),
                                ),
                              if (status == 'archived')
                                const PopupMenuItem(
                                  value: 'relist',
                                  child: Text('Relist as new'),
                                ),
                            ],
                            icon: const Icon(Icons.more_horiz_rounded),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statusChip(String status) {
    final color = status == 'active'
        ? AppColors.success
        : status == 'paused'
        ? const Color(0xFFEA580C)
        : AppColors.textMuted;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        _filterLabel(status),
        style: TextStyle(
          color: color,
          fontSize: 9.5,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }

  static String _statusOf(Map<String, dynamic> data) {
    final value = data['status']?.toString().trim().toLowerCase() ?? '';
    return value.isEmpty ? 'active' : value;
  }

  static String _filterLabel(String value) {
    switch (value) {
      case 'active':
        return 'Active';
      case 'paused':
        return 'Paused';
      case 'archived':
        return 'Archived';
      default:
        return 'All';
    }
  }

  static DateTime _dateOf(Map<String, dynamic> data) {
    final value = data['updatedAt'] ?? data['createdAt'];
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  static String _text(dynamic value, {required String fallback}) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? fallback : text;
  }
}

class _ProviderServicesState extends StatelessWidget {
  const _ProviderServicesState({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionText,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionText;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 54, color: AppColors.textLight),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textDark,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textMuted, height: 1.4),
            ),
            if (actionText != null && onAction != null) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onAction,
                icon: const Icon(Icons.add_rounded),
                label: Text(actionText!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
