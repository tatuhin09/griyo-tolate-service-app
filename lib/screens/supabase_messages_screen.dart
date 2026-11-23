import 'package:flutter/material.dart';
import '../widgets/griyo_ui.dart';

import '../core/localization/app_language.dart';
import '../services/supabase_chat.dart';
import '../services/supabase_rental_requests.dart';
import 'supabase_chat_screen.dart';
import 'supabase_service_ui.dart';

class GriyoMessagesButton extends StatelessWidget {
  const GriyoMessagesButton({super.key, required this.inbox});

  final Stream<GriyoInbox> inbox;

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: inbox,
    builder: (context, snapshot) {
      final unread = snapshot.data?.unreadMessages ?? 0;
      return IconButton(
        tooltip: context.tr('Messages', 'মেসেজ'),
        icon: Badge(
          isLabelVisible: unread > 0,
          label: Text(unread > 99 ? '99+' : '$unread'),
          child: const Icon(Icons.chat_bubble_outline),
        ),
        onPressed: () =>
            openServicePage(context, _MessagesScreen(inbox: inbox)),
      );
    },
  );
}

class _MessagesScreen extends StatefulWidget {
  const _MessagesScreen({required this.inbox});

  final Stream<GriyoInbox> inbox;

  @override
  State<_MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<_MessagesScreen> {
  late var _threads = SupabaseChat.threads();
  bool _onlyUnread = false;

  int _unread(ChatRow row) =>
      row[row['starter_id'] == SupabaseChat.me
              ? 'starter_unread'
              : 'other_unread']
          as int;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.tr('Messages', 'মেসেজ'))),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: StreamBuilder(
            stream: widget.inbox,
            builder: (context, snapshot) {
              final count = snapshot.data;
              return Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: Text(context.tr('All chats', 'সব চ্যাট')),
                    selected: !_onlyUnread,
                    onSelected: (selected) {
                      if (selected) setState(() => _onlyUnread = false);
                    },
                  ),
                  ChoiceChip(
                    label: Text(
                      count == null
                          ? context.tr('Unread', 'অপঠিত')
                          : context.tr(
                              'Unread ${count.unreadMessages}',
                              'অপঠিত ${count.unreadMessages}',
                            ),
                    ),
                    selected: _onlyUnread,
                    onSelected: (selected) {
                      if (selected) setState(() => _onlyUnread = true);
                    },
                  ),
                  if (count != null) ...[
                    Chip(
                      label: Text(
                        context.tr(
                          'Received ${count.messages}',
                          'পেয়েছেন ${count.messages}',
                        ),
                      ),
                    ),
                    Chip(
                      label: Text(
                        context.tr(
                          'Read ${count.messages - count.unreadMessages}',
                          'পড়া ${count.messages - count.unreadMessages}',
                        ),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
        Expanded(
          child: StreamBuilder(
            stream: _threads,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: serviceMessage(
                    context,
                    'Could not load chats.',
                    'চ্যাট লোড করা যায়নি।',
                    retry: () =>
                        setState(() => _threads = SupabaseChat.threads()),
                  ),
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final rows = snapshot.data!
                  .where(
                    (row) =>
                        row['last_message'] != null &&
                        (!_onlyUnread || _unread(row) > 0),
                  )
                  .toList();
              if (rows.isEmpty) {
                return Center(
                  child: serviceMessage(
                    context,
                    'No conversations here yet.',
                    'এখানে এখনো কোনো কথোপকথন নেই।',
                  ),
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: rows.length,
                itemBuilder: (context, index) {
                  final row = rows[index];
                  final unread = _unread(row);
                  final label = switch (row['kind']) {
                    'booking' => context.tr('Service booking', 'সেবার বুকিং'),
                    'property' => context.tr('Rental post', 'ভাড়ার পোস্ট'),
                    _ => context.tr('Home request', 'বাসার চাহিদা'),
                  };
                  return GriyoSurface(
                    padding: EdgeInsets.zero,
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: Icon(
                        row['kind'] == 'booking'
                            ? Icons.handyman_outlined
                            : Icons.home_outlined,
                      ),
                      title: Text(
                        row['title'] as String,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(label),
                          Text(
                            row['last_message'] as String,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                      trailing: unread == 0
                          ? const Icon(Icons.chevron_right)
                          : Chip(label: Text('$unread')),
                      onTap: () => openServicePage(
                        context,
                        SupabaseChatScreen(threadId: row['id'] as String),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    ),
  );
}
