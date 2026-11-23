import 'package:flutter/material.dart';

import '../core/localization/app_language.dart';
import '../services/supabase_chat.dart';
import '../widgets/griyo_ui.dart';
import 'supabase_service_ui.dart';

class SupabaseBlockedContactsScreen extends StatefulWidget {
  const SupabaseBlockedContactsScreen({super.key});

  @override
  State<SupabaseBlockedContactsScreen> createState() =>
      _SupabaseBlockedContactsScreenState();
}

class _SupabaseBlockedContactsScreenState
    extends State<SupabaseBlockedContactsScreen> {
  late Future<List<ChatRow>> _contacts = SupabaseChat.blockedContacts();
  bool _busy = false;

  void _reload() => setState(() => _contacts = SupabaseChat.blockedContacts());

  Future<void> _unblock(ChatRow contact) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await SupabaseChat.unblock(contact['blocked_id'] as String);
      if (mounted) {
        _reload();
        serviceToast(
          context,
          'Contact unblocked.',
          'ব্যক্তিটিকে আনব্লক করা হয়েছে।',
        );
      }
    } catch (_) {
      if (mounted) {
        serviceToast(
          context,
          'Could not unblock this contact.',
          'আনব্লক করা যায়নি।',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(context.tr('Blocked accounts', 'ব্লক করা অ্যাকাউন্ট')),
    ),
    body: FutureBuilder(
      future: _contacts,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: serviceMessage(
              context,
              'Could not load blocked accounts.',
              'ব্লক করা অ্যাকাউন্ট দেখা যাচ্ছে না।',
              retry: _reload,
            ),
          );
        }
        final rows = snapshot.data ?? [];
        if (rows.isEmpty) {
          return GriyoEmptyState(
            icon: Icons.block_outlined,
            title: context.tr(
              'No blocked accounts',
              'কোনো অ্যাকাউন্ট ব্লক করা নেই',
            ),
            subtitle: context.tr(
              'Accounts you block will appear here.',
              'যেসব অ্যাকাউন্ট ব্লক করবেন, সেগুলো এখানে দেখা যাবে।',
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: () async => _reload(),
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            physics: const AlwaysScrollableScrollPhysics(),
            itemCount: rows.length,
            itemBuilder: (context, index) {
              final contact = rows[index];
              return GriyoSurface(
                margin: const EdgeInsets.only(bottom: 8),
                padding: EdgeInsets.zero,
                child: ListTile(
                  leading: const Icon(Icons.block_outlined),
                  title: Text(contact['display_name'] as String),
                  trailing: TextButton(
                    onPressed: _busy ? null : () => _unblock(contact),
                    child: Text(context.tr('Unblock', 'আনব্লক করুন')),
                  ),
                ),
              );
            },
          ),
        );
      },
    ),
  );
}
