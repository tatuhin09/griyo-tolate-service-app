import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../widgets/griyo_ui.dart';
import '../core/localization/app_language.dart';
import '../services/supabase_chat.dart';
import '../services/report_service.dart';
import '../widgets/content_report.dart';
import 'supabase_service_ui.dart';

Future<void> openGriyoChat(
  BuildContext context,
  String kind,
  String source,
) async {
  try {
    final thread = await SupabaseChat.open(kind, source);
    if (context.mounted) {
      await openServicePage(context, SupabaseChatScreen(threadId: thread));
    }
  } on PostgrestException catch (error) {
    if (error.code != 'G0005') rethrow;
    if (context.mounted) {
      serviceToast(
        context,
        'This chat is currently unavailable.',
        'এই চ্যাটটি এখন খোলা যাচ্ছে না।',
      );
    }
  }
}

class SupabaseChatScreen extends StatefulWidget {
  const SupabaseChatScreen({super.key, required this.threadId});

  final String threadId;

  @override
  State<SupabaseChatScreen> createState() => _SupabaseChatScreenState();
}

class _SupabaseChatScreenState extends State<SupabaseChatScreen>
    with WidgetsBindingObserver {
  final _composer = TextEditingController();
  final _scroll = ScrollController();
  final _history = <String, ChatRow>{};
  late var _thread = SupabaseChat.thread(widget.threadId);
  late var _messages = SupabaseChat.messages(widget.threadId);
  (String, String)? _draft;
  ChatRow? _visibleIncoming;
  String? _readThrough;
  bool _sending = false;
  bool _reading = false;
  bool _loadingOlder = false;
  bool _hasOlder = true;
  ChatAccess? _access;
  int _accessRequest = 0;
  bool _accessFailed = false;
  bool _sendingUnavailable = false;
  bool _changingBlock = false;

  bool get _canSend =>
      _access?.canSend == true && !_sendingUnavailable && !_changingBlock;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(_markVisible);
    unawaited(_refreshAccess());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _composer.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_markVisible());
      unawaited(_refreshAccess());
    }
  }

  Future<void> _refreshAccess() async {
    final request = ++_accessRequest;
    try {
      final access = await SupabaseChat.access(widget.threadId);
      if (!mounted || request != _accessRequest) return;
      setState(() {
        _access = access;
        _accessFailed = false;
        _sendingUnavailable = false;
      });
    } catch (_) {
      if (!mounted || request != _accessRequest) return;
      setState(() => _accessFailed = true);
    }
  }

  Future<void> _changeBlock(ChatRow thread, {required bool block}) async {
    if (_changingBlock || _sending) return;
    if (block) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            context.tr('Block this person?', 'এই ব্যক্তিকে ব্লক করবেন?'),
          ),
          content: Text(
            context.tr(
              'Neither of you will be able to start a new chat or send new messages to each other. Previous messages remain in your inbox.',
              'তোমরা আর একে অপরকে নতুন মেসেজ পাঠাতে বা নতুন চ্যাট খুলতে পারবে না। আগের মেসেজ ইনবক্সে থাকবে।',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.tr('Cancel', 'ফিরে যান')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(context.tr('Block', 'ব্লক করুন')),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted || _changingBlock || _sending) return;
    }
    setState(() => _changingBlock = true);
    try {
      if (block) {
        await SupabaseChat.block(widget.threadId);
      } else {
        final peer = thread['starter_id'] == SupabaseChat.me
            ? thread['other_id']
            : thread['starter_id'];
        await SupabaseChat.unblock(peer as String);
      }
      if (!mounted) return;
      setState(() {
        _access = (canSend: false, blockedByMe: block);
        _sendingUnavailable = true;
      });
      await _refreshAccess();
      if (mounted) {
        if (block) {
          serviceToast(
            context,
            'Contact blocked.',
            'ব্যক্তিটিকে ব্লক করা হয়েছে।',
          );
        } else {
          serviceToast(
            context,
            'Contact unblocked.',
            'ব্যক্তিটিকে আনব্লক করা হয়েছে।',
          );
        }
      }
    } catch (_) {
      if (mounted) {
        serviceToast(
          context,
          'Could not update the block. Try again.',
          'ব্লক সেটিং বদলানো যায়নি। আবার চেষ্টা করুন।',
        );
      }
    } finally {
      if (mounted) setState(() => _changingBlock = false);
    }
  }

  Future<void> _markVisible() async {
    if (!mounted ||
        _reading ||
        ModalRoute.of(context)?.isCurrent != true ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
        !_scroll.hasClients ||
        _scroll.offset > 24) {
      return;
    }
    final message = _visibleIncoming?['id'] as String?;
    if (message == null || message == _readThrough) return;
    _reading = true;
    try {
      await SupabaseChat.readThrough(widget.threadId, message);
      _readThrough = message;
      if (mounted && _visibleIncoming?['id'] != message) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _markVisible());
      }
    } catch (_) {
      // A later snapshot or app resume can retry the same read.
    } finally {
      _reading = false;
    }
  }

  Future<void> _send() async {
    final body = _composer.text.trim();
    if (body.isEmpty || _sending || !_canSend) return;
    final draft = _draft;
    final id = draft != null && draft.$1 == body
        ? draft.$2
        : SupabaseChat.draftId();
    _draft = (body, id);
    setState(() => _sending = true);
    try {
      await SupabaseChat.send(widget.threadId, id, body);
      if (!mounted) return;
      _composer.clear();
      _draft = null;
      if (_scroll.hasClients) _scroll.jumpTo(0);
    } on PostgrestException catch (error) {
      if (!mounted) return;
      if (error.code == '42501' || error.code == 'G0005') {
        setState(() => _sendingUnavailable = true);
        await _refreshAccess();
      } else {
        serviceToast(
          context,
          'Could not send. Tap send to try again.',
          'মেসেজ পাঠানো যায়নি। আবার পাঠানোর চেষ্টা করুন।',
        );
      }
    } catch (_) {
      if (mounted) {
        serviceToast(
          context,
          'Could not send. Tap send to try again.',
          'মেসেজ পাঠানো যায়নি। আবার পাঠানোর চেষ্টা করুন।',
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _loadOlder(int before) async {
    setState(() => _loadingOlder = true);
    try {
      final rows = await SupabaseChat.olderMessages(widget.threadId, before);
      if (!mounted) return;
      setState(() {
        for (final row in rows) {
          _history[row['id'] as String] = row;
        }
        _hasOlder = rows.length == SupabaseChat.pageSize;
      });
    } catch (_) {
      if (mounted) {
        serviceToast(
          context,
          'Could not load older messages.',
          'পুরোনো মেসেজ লোড করা যায়নি।',
        );
      }
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _thread,
    builder: (context, snapshot) {
      final thread = snapshot.data;
      return Scaffold(
        appBar: AppBar(
          title: Text(
            thread?['title'] as String? ?? context.tr('Chat', 'চ্যাট'),
          ),
          actions: [
            if (thread != null)
              PopupMenuButton<String>(
                tooltip: context.tr('Chat options', 'চ্যাটের অপশন'),
                enabled: !_changingBlock,
                onSelected: (action) {
                  if (action == 'report') {
                    unawaited(
                      showContentReport(
                        context,
                        target: ReportTarget.chat,
                        targetId: widget.threadId,
                      ),
                    );
                  } else {
                    unawaited(_changeBlock(thread, block: action == 'block'));
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'report',
                    child: Text(
                      context.tr('Report chat', 'চ্যাট রিপোর্ট করুন'),
                    ),
                  ),
                  if (_access != null)
                    PopupMenuItem(
                      value: _access!.blockedByMe ? 'unblock' : 'block',
                      enabled: !_sending,
                      child: Text(
                        _access!.blockedByMe
                            ? context.tr('Unblock this person', 'আনব্লক করুন')
                            : context.tr(
                                'Block this person',
                                'ব্যক্তিকে ব্লক করুন',
                              ),
                      ),
                    ),
                ],
              ),
          ],
        ),
        body: snapshot.hasError
            ? Center(
                child: serviceMessage(
                  context,
                  'Could not open chat.',
                  'চ্যাট খোলা যায়নি।',
                  retry: () => setState(
                    () => _thread = SupabaseChat.thread(widget.threadId),
                  ),
                ),
              )
            : snapshot.connectionState != ConnectionState.done
            ? const Center(child: CircularProgressIndicator())
            : thread == null
            ? Center(
                child: serviceMessage(
                  context,
                  'Chat unavailable.',
                  'এই চ্যাটটি পাওয়া যায়নি।',
                ),
              )
            : _buildChat(context),
      );
    },
  );

  Widget _sendRestriction(BuildContext context) {
    if (_changingBlock || (_access == null && !_accessFailed)) {
      return const Center(child: LinearProgressIndicator());
    }
    if (_accessFailed) {
      return TextButton(
        onPressed: _refreshAccess,
        child: Text(
          context.tr(
            'Check chat status again',
            'চ্যাটের অবস্থা আবার যাচাই করুন',
          ),
        ),
      );
    }
    return Text(
      _access?.blockedByMe == true
          ? context.tr(
              'You blocked this person.',
              'তুমি এই ব্যক্তিকে ব্লক করেছ।',
            )
          : context.tr(
              'New messages are unavailable in this conversation.',
              'এই চ্যাটে এখন নতুন মেসেজ পাঠানো যাচ্ছে না।',
            ),
    );
  }

  Widget _buildChat(BuildContext context) => Column(
    children: [
      Expanded(
        child: StreamBuilder(
          stream: _messages,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: serviceMessage(
                  context,
                  'Could not load messages.',
                  'মেসেজ লোড করা যায়নি।',
                  retry: () => setState(
                    () => _messages = SupabaseChat.messages(widget.threadId),
                  ),
                ),
              );
            }
            final live = snapshot.data;
            if (live == null) {
              return const Center(child: CircularProgressIndicator());
            }
            if (live.isEmpty) {
              return GriyoEmptyState(
                icon: Icons.chat_bubble_outline,
                title: context.tr(
                  'Send the first message',
                  'প্রথম মেসেজটি পাঠান',
                ),
                subtitle: context.tr(
                  'Messages in this conversation will appear here.',
                  'এই কথোপকথনের মেসেজগুলো এখানে দেখা যাবে।',
                ),
              );
            }
            // Keep messages already shown when newer rows enter the live window.
            for (final row in live) {
              _history[row['id'] as String] = row;
            }
            final rows = _history.values.toList()
              ..sort(
                (a, b) =>
                    (b['sequence'] as int).compareTo(a['sequence'] as int),
              );
            _visibleIncoming = live
                .where(
                  (row) =>
                      row['recipient_id'] == SupabaseChat.me &&
                      row['read_at'] == null,
                )
                .firstOrNull;
            if (_visibleIncoming != null) {
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => _markVisible(),
              );
            }
            final canPage = _hasOlder && live.length >= SupabaseChat.pageSize;
            return ListView.builder(
              controller: _scroll,
              reverse: true,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              itemCount: rows.length + (canPage ? 1 : 0),
              itemBuilder: (context, index) {
                if (index == rows.length) {
                  return Center(
                    child: TextButton(
                      onPressed: _loadingOlder
                          ? null
                          : () => _loadOlder(rows.last['sequence'] as int),
                      child: Text(
                        context.tr('Load earlier messages', 'আগের মেসেজ দেখুন'),
                      ),
                    ),
                  );
                }
                return _MessageBubble(row: rows[index]);
              },
            );
          },
        ),
      ),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
          child: !_canSend
              ? _sendRestriction(context)
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _composer,
                        readOnly: _sending,
                        minLines: 1,
                        maxLines: 4,
                        maxLength: 2000,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          hintText: context.tr(
                            'Write a message',
                            'মেসেজ লিখুন',
                          ),
                          counterText: '',
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                    ValueListenableBuilder(
                      valueListenable: _composer,
                      builder: (context, value, _) => IconButton(
                        tooltip: context.tr('Send', 'পাঠান'),
                        onPressed: _sending || value.text.trim().isEmpty
                            ? null
                            : _send,
                        icon: _sending
                            ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.send_rounded),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    ],
  );
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.row});

  final ChatRow row;

  @override
  Widget build(BuildContext context) {
    final mine = row['sender_id'] == SupabaseChat.me;
    final color = Theme.of(context).colorScheme;
    final time = DateTime.parse(row['created_at'] as String).toLocal();
    final format = MaterialLocalizations.of(context);
    final date = format.formatShortDate(time);
    final clock = format.formatTimeOfDay(TimeOfDay.fromDateTime(time));
    final read = row['read_at'] != null;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * .78,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: mine ? color.primaryContainer : color.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(row['body'] as String),
            const SizedBox(height: 4),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              children: [
                Text(
                  '$date · $clock${mine ? ' · ${read ? context.tr('Read', 'পড়া হয়েছে') : context.tr('Sent', 'পাঠানো হয়েছে')}' : ''}',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
                if (!mine)
                  IconButton(
                    tooltip: context.tr(
                      'Report this message',
                      'এই মেসেজ রিপোর্ট করুন',
                    ),
                    visualDensity: VisualDensity.compact,
                    iconSize: 16,
                    icon: const Icon(Icons.flag_outlined),
                    onPressed: () => showContentReport(
                      context,
                      target: ReportTarget.chat,
                      targetId: row['thread_id'] as String,
                      messageId: row['id'] as String,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
