import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../core/localization/app_language.dart';
import '../services/auth_service.dart';
import '../services/message_policy.dart';
import '../services/report_service.dart';
import '../services/user_profile_service.dart';
import '../widgets/content_report.dart';
import 'chat_context.dart';
import '../services/message_service.dart';
import '../theme/app_colors.dart';

class MessageScreen extends StatefulWidget {
  const MessageScreen({super.key});

  @override
  State<MessageScreen> createState() => _MessageScreenState();
}

class _MessageScreenState extends State<MessageScreen> {
  Stream<QuerySnapshot<Map<String, dynamic>>> _conversations =
      MessageService.conversationsStream();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.textDark,
        elevation: 0,
        centerTitle: false,
        title: Text(
          context.tr('Messages', 'মেসেজ'),
          style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800),
        ),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _conversations,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            );
          }

          if (snapshot.hasError) {
            return _ErrorState(
              onRetry: () => setState(
                () => _conversations = MessageService.conversationsStream(),
              ),
            );
          }

          final docs =
              snapshot.data?.docs
                  .where(
                    (doc) => !MessageService.isHiddenForCurrentUser(doc.data()),
                  )
                  .toList() ??
              [];

          docs.sort((a, b) {
            final aTime = _timestamp(a.data()['updatedAt']);

            final bTime = _timestamp(b.data()['updatedAt']);

            if (aTime == null && bTime == null) {
              return 0;
            }

            if (aTime == null) {
              return 1;
            }

            if (bTime == null) {
              return -1;
            }

            return bTime.compareTo(aTime);
          });

          if (docs.isEmpty) {
            return const _EmptyMessages();
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
            itemCount: docs.length,
            separatorBuilder: (_, index) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final doc = docs[index];

              return _ConversationTile(
                conversationId: doc.id,
                data: doc.data(),
              );
            },
          );
        },
      ),
    );
  }

  static DateTime? _timestamp(dynamic value) {
    if (value is Timestamp) {
      return value.toDate();
    }

    if (value is DateTime) {
      return value;
    }

    return null;
  }
}

// ============================================================
// EMPTY STATE
// ============================================================

class _EmptyMessages extends StatelessWidget {
  const _EmptyMessages();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 78,
              height: 78,
              decoration: const BoxDecoration(
                color: AppColors.primaryLight,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.chat_bubble_outline_rounded,
                size: 36,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              context.tr('No messages yet', 'এখনো কোনো মেসেজ নেই'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textDark,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              context.tr(
                'Chats from listings and bookings will appear here.',
                'পোস্ট ও বুকিং থেকে শুরু করা চ্যাট এখানে দেখা যাবে।',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 13,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// ERROR STATE
// ============================================================

class _ErrorState extends StatelessWidget {
  final VoidCallback onRetry;

  const _ErrorState({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              size: 44,
              color: AppColors.textLight,
            ),
            const SizedBox(height: 14),
            Text(
              context.tr('Messages could not be loaded', 'মেসেজ লোড করা যায়নি'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textDark,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: onRetry,
              child: Text(context.tr('Try again', 'আবার চেষ্টা করুন')),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// CONVERSATION TILE
// ============================================================

class _ConversationTile extends StatelessWidget {
  final String conversationId;
  final Map<String, dynamic> data;

  const _ConversationTile({required this.conversationId, required this.data});

  @override
  Widget build(BuildContext context) {
    final currentUid = AuthService.uid;

    final participants = _stringList(data['participants']);

    final otherUserId = participants.firstWhere(
      (id) => id != currentUid,
      orElse: () => '',
    );

    final postTitle = data['postTitle']?.toString().trim();

    final title = postTitle?.isNotEmpty == true
        ? postTitle!
        : chatContextLabel(context, chatContextType(data));

    final lastMessage = data['lastMessage']?.toString().trim() ?? '';

    final unreadCount = MessagePolicy.unreadCount(data, currentUid);

    final postImage = data['postImage']?.toString();

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: otherUserId.isEmpty
            ? null
            : () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ChatScreen(
                      conversationId: conversationId,
                      title: title,
                      otherUserId: otherUserId,
                    ),
                  ),
                );
              },
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Row(
            children: [
              _ConversationAvatar(imageUrl: postImage),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textDark,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _TimeText(timestamp: data['updatedAt']),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            lastMessage.isEmpty
                                ? context.tr(
                                    'Start a conversation',
                                    'চ্যাট শুরু করুন',
                                  )
                                : lastMessage,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: unreadCount > 0
                                  ? AppColors.textDark
                                  : AppColors.textMuted,
                              fontSize: 12.5,
                              fontWeight: unreadCount > 0
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                        if (unreadCount > 0) ...[
                          const SizedBox(width: 8),
                          _UnreadBadge(count: unreadCount),
                        ],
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

  static List<String> _stringList(dynamic value) {
    if (value is! List) {
      return <String>[];
    }

    return value
        .whereType<String>()
        .where((item) => item.trim().isNotEmpty)
        .toList();
  }
}

// ============================================================
// AVATAR
// ============================================================

class _ConversationAvatar extends StatelessWidget {
  final String? imageUrl;

  const _ConversationAvatar({this.imageUrl});

  @override
  Widget build(BuildContext context) {
    final image = imageUrl?.trim();

    return Container(
      width: 54,
      height: 54,
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: image == null || image.isEmpty
          ? const Icon(
              Icons.home_work_outlined,
              color: AppColors.primary,
              size: 25,
            )
          : Image.network(
              image,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) {
                return const Icon(
                  Icons.home_work_outlined,
                  color: AppColors.primary,
                  size: 25,
                );
              },
            ),
    );
  }
}

// ============================================================
// UNREAD BADGE
// ============================================================

class _UnreadBadge extends StatelessWidget {
  final int count;

  const _UnreadBadge({required this.count});

  @override
  Widget build(BuildContext context) {
    final text = count > 99 ? '99+' : '$count';

    return Container(
      constraints: const BoxConstraints(minWidth: 21, minHeight: 21),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: const BoxDecoration(
        color: AppColors.primary,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

// ============================================================
// TIME
// ============================================================

class _TimeText extends StatelessWidget {
  final dynamic timestamp;

  const _TimeText({required this.timestamp});

  @override
  Widget build(BuildContext context) {
    final date = _parseTimestamp(timestamp);

    if (date == null) {
      return const SizedBox.shrink();
    }

    return Text(
      _formatTime(date),
      style: const TextStyle(color: AppColors.textLight, fontSize: 10.5),
    );
  }

  static DateTime? _parseTimestamp(dynamic value) {
    if (value is Timestamp) {
      return value.toDate();
    }

    if (value is DateTime) {
      return value;
    }

    return null;
  }

  static String _formatTime(DateTime date) {
    final now = DateTime.now();
    final difference = now.difference(date);

    if (difference.inMinutes < 1) {
      return 'now';
    }

    if (difference.inHours < 1) {
      return '${difference.inMinutes}m';
    }

    if (difference.inHours < 24) {
      return '${difference.inHours}h';
    }

    if (difference.inDays < 7) {
      return '${difference.inDays}d';
    }

    return '${date.day}/${date.month}';
  }
}

// ============================================================
// CHAT SCREEN
// ============================================================

final chatRouteObserver = RouteObserver<ModalRoute<dynamic>>();

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.conversationId,
    required this.title,
    this.otherUserId,
    this.otherUserName,
    this.serviceRequestId,
  });

  final String conversationId;
  final String title;
  final String? otherUserId;
  final String? otherUserName;
  final String? serviceRequestId;

  static String? get visibleConversation =>
      _ChatScreenState._visible?.widget.conversationId;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen>
    with RouteAware, WidgetsBindingObserver {
  static _ChatScreenState? _visible;
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  late final _conversation = MessageService.conversationStream(
    widget.conversationId,
  );
  late final _messages = MessageService.messagesStream(widget.conversationId);
  ModalRoute<dynamic>? _route;
  String? _peer;
  Stream<bool>? _myBlock;
  Stream<bool>? _peerBlock;
  Stream<DocumentSnapshot<Map<String, dynamic>>>? _peerProfile;
  String? _readAttempt;
  bool _sending = false;
  bool _working = false;
  bool _openingContext = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route == _route || route == null) return;
    chatRouteObserver.unsubscribe(this);
    _route = route;
    chatRouteObserver.subscribe(this, route);
  }

  @override
  void didPush() => _show();

  @override
  void didPopNext() => _show();

  @override
  void didPushNext() => _hide();

  @override
  void didPop() => _hide();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _route?.isCurrent == true) {
      _show();
    } else {
      _hide();
    }
  }

  void _show() {
    _visible = this;
    if (mounted) setState(() => _readAttempt = null);
  }

  void _hide() {
    if (_visible == this) _visible = null;
  }

  @override
  void dispose() {
    _hide();
    chatRouteObserver.unsubscribe(this);
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _bindPeer(String me, String peer) {
    if (_peer == peer) return;
    _peer = peer;
    _myBlock = MessageService.blockStream(me, peer);
    _peerBlock = MessageService.blockStream(peer, me);
    _peerProfile = UserProfileService.publicProfileStream(peer);
  }

  void _markRead(
    QueryDocumentSnapshot<Map<String, dynamic>> head,
    Map<String, dynamic> conversation,
    String uid,
  ) {
    final date = head.data()['createdAt'];
    if (_visible != this ||
        _route?.isCurrent != true ||
        _readAttempt == head.id ||
        MessagePolicy.unreadCount(conversation, uid) == 0 ||
        date is! Timestamp) {
      return;
    }
    _readAttempt = head.id;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted ||
          _visible != this ||
          _route?.isCurrent != true ||
          AuthService.uid != uid) {
        return;
      }
      try {
        await MessageService.markConversationAsRead(
          widget.conversationId,
          throughMessageId: head.id,
          throughDate: date,
        );
      } catch (_) {
        // Reopening the chat retries acknowledgement.
      }
    });
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await MessageService.sendMessage(
        conversationId: widget.conversationId,
        text: text,
      );
      if (!mounted) return;
      // Preserve anything typed while the previous send was in progress.
      if (_controller.text.trim() == text) _controller.clear();
      if (_scroll.hasClients) _scroll.jumpTo(0);
    } catch (_) {
      if (mounted) {
        _toast(
          'Message could not be sent. Check the chat status and try again.',
          'মেসেজ পাঠানো যায়নি। চ্যাটের অবস্থা দেখে আবার চেষ্টা করুন।',
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _toast(String english, String bangla) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(context.tr(english, bangla))));
  }

  Future<void> _context(Map<String, dynamic> data) async {
    if (_openingContext) return;
    setState(() => _openingContext = true);
    try {
      await openChatContext(
        context,
        chat: data,
        conversationId: widget.conversationId,
        serviceRequestId: widget.serviceRequestId,
      );
    } finally {
      if (mounted) setState(() => _openingContext = false);
    }
  }

  Future<void> _report([String? messageId]) => showContentReport(
    context,
    target: ReportTarget.chat,
    targetId: widget.conversationId,
    messageId: messageId,
  );

  Future<void> _incomingMessageMenu(String messageId) async {
    final report = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListTile(
          leading: const Icon(Icons.flag_outlined),
          title: Text(
            context.tr('Report this message', 'এই মেসেজ রিপোর্ট করুন'),
          ),
          onTap: () => Navigator.pop(context, true),
        ),
      ),
    );
    if (report == true && mounted) await _report(messageId);
  }

  Future<void> _handleMenu(String action, String peer) async {
    if (_working) return;
    if (action == 'report') {
      await _report();
      return;
    }
    final (title, subtitle, label) = switch (action) {
      'block' => (
        context.tr('Block this user?', 'এই ইউজারকে ব্লক করবেন?'),
        context.tr(
          'You and this user will be unable to send each other messages in Griyo.',
          'আপনি ও এই ইউজার Griyo-তে একে অপরকে মেসেজ পাঠাতে পারবেন না।',
        ),
        context.tr('Block', 'ব্লক করুন'),
      ),
      'unblock' => (
        context.tr('Unblock this user?', 'এই ইউজারকে আনব্লক করবেন?'),
        context.tr(
          'You can chat again if the other user allows it.',
          'অন্য ইউজার ব্লক না করে থাকলে আবার চ্যাট করা যাবে।',
        ),
        context.tr('Unblock', 'আনব্লক করুন'),
      ),
      _ => (
        context.tr('Hide conversation?', 'চ্যাট লুকিয়ে রাখবেন?'),
        context.tr(
          'It will return to your inbox if you receive a new message.',
          'নতুন মেসেজ এলে চ্যাটটি আবার ইনবক্সে দেখা যাবে।',
        ),
        context.tr('Hide', 'লুকিয়ে রাখুন'),
      ),
    };
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(subtitle),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('Cancel', 'ফিরে যান')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(label),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _working) return;
    setState(() => _working = true);
    try {
      switch (action) {
        case 'block':
          await MessageService.blockUser(
            conversationId: widget.conversationId,
            userId: peer,
          );
        case 'unblock':
          await MessageService.unblockUser(
            conversationId: widget.conversationId,
          );
        case 'hide':
          await MessageService.deleteConversation(widget.conversationId);
          if (mounted) Navigator.pop(context);
      }
    } catch (_) {
      if (mounted) {
        _toast('Could not update this chat.', 'চ্যাটের পরিবর্তন করা যায়নি।');
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _conversation,
      builder: (context, snapshot) {
        final uid = AuthService.uid;
        final data = snapshot.data?.data();
        final peer = uid != null && data != null
            ? MessagePolicy.counterpartId(data, uid)
            : null;
        if (data == null ||
            uid == null ||
            peer == null ||
            snapshot.hasError ||
            (widget.otherUserId != null && widget.otherUserId != peer)) {
          return Scaffold(
            appBar: AppBar(title: Text(widget.title)),
            body: Center(
              child:
                  snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasError
                  ? const CircularProgressIndicator()
                  : Text(
                      context.tr(
                        'This conversation is unavailable.',
                        'চ্যাটটি পাওয়া যাচ্ছে না।',
                      ),
                    ),
            ),
          );
        }
        _bindPeer(uid, peer);
        return StreamBuilder<bool>(
          stream: _myBlock,
          builder: (context, mine) => StreamBuilder<bool>(
            stream: _peerBlock,
            builder: (context, other) {
              final legacy = data['blockedBy'];
              final iBlocked =
                  mine.data == true || (legacy is Map && legacy[uid] == true);
              final unavailable =
                  other.data == true ||
                  (legacy is Map && legacy[peer] == true) ||
                  mine.hasError ||
                  other.hasError;
              final waiting =
                  !mine.hasData && !mine.hasError ||
                  !other.hasData && !other.hasError;
              return _buildChat(
                data,
                uid,
                peer,
                iBlocked: iBlocked,
                unavailable: unavailable,
                waiting: waiting,
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildChat(
    Map<String, dynamic> data,
    String uid,
    String peer, {
    required bool iBlocked,
    required bool unavailable,
    required bool waiting,
  }) {
    final type = chatContextType(data);
    final subject = data['postTitle']?.toString().trim() ?? '';
    final canOpen =
        const {
          'property',
          'looking_for',
          'service',
          'service_request',
        }.contains(type) &&
        (type == 'service_request' ||
            (data['postId']?.toString().isNotEmpty ?? false));
    final contextLabel = chatContextLabel(context, type);
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: AppColors.textDark,
        titleSpacing: 0,
        title: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: _peerProfile,
          builder: (context, profile) {
            final name =
                profile.data?.data()?['displayName']?.toString().trim() ?? '';
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty
                      ? (widget.otherUserName ??
                            context.tr('Griyo user', 'Griyo ইউজার'))
                      : name,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  contextLabel,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            );
          },
        ),
        actions: [
          PopupMenuButton<String>(
            enabled: !_working,
            onSelected: (action) => _handleMenu(action, peer),
            itemBuilder: (context) => [
              PopupMenuItem(
                value: iBlocked ? 'unblock' : 'block',
                enabled: !waiting && _myBlock != null,
                child: Text(
                  iBlocked
                      ? context.tr('Unblock user', 'আনব্লক করুন')
                      : context.tr('Block user', 'ইউজার ব্লক করুন'),
                ),
              ),
              PopupMenuItem(
                value: 'report',
                child: Text(context.tr('Report chat', 'চ্যাট রিপোর্ট করুন')),
              ),
              PopupMenuItem(
                value: 'hide',
                child: Text(context.tr('Hide conversation', 'চ্যাট লুকান')),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          if (subject.isNotEmpty && canOpen)
            Material(
              color: AppColors.primaryLight,
              child: ListTile(
                dense: true,
                leading: const Icon(
                  Icons.link_rounded,
                  color: AppColors.primary,
                ),
                title: Text(
                  subject,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _openingContext ? null : () => _context(data),
              ),
            ),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _messages,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Text(
                      context.tr(
                        'Messages could not be loaded.',
                        'মেসেজ লোড করা যায়নি।',
                      ),
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final messages = snapshot.data!.docs;
                if (messages.isEmpty) return const _StartConversation();
                _markRead(messages.first, data, uid);
                return ListView.builder(
                  controller: _scroll,
                  reverse: true,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final doc = messages[index];
                    final message = doc.data();
                    final isMe = message['senderId'] == uid;
                    return _MessageBubble(
                      text: message['text']?.toString() ?? '',
                      isMe: isMe,
                      timestamp: message['createdAt'],
                      onLongPress: isMe
                          ? null
                          : () => _incomingMessageMenu(doc.id),
                    );
                  },
                );
              },
            ),
          ),
          if (waiting)
            const LinearProgressIndicator()
          else if (iBlocked || unavailable)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  iBlocked
                      ? context.tr(
                          'You blocked this user.',
                          'আপনি এই ইউজারকে ব্লক করেছেন।',
                        )
                      : context.tr(
                          'Messaging is unavailable for this chat.',
                          'এই চ্যাটে মেসেজ পাঠানো যাচ্ছে না।',
                        ),
                ),
              ),
            )
          else
            _Composer(
              controller: _controller,
              sending: _sending,
              onSend: _send,
            ),
        ],
      ),
    );
  }
}

// ============================================================
// START CONVERSATION
// ============================================================

class _StartConversation extends StatelessWidget {
  const _StartConversation();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Text(
          context.tr('Start the conversation', 'কথা শুরু করুন'),
          style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
        ),
      ),
    );
  }
}

// ============================================================
// MESSAGE BUBBLE
// ============================================================

class _MessageBubble extends StatelessWidget {
  final String text;
  final bool isMe;
  final dynamic timestamp;
  final VoidCallback? onLongPress;

  const _MessageBubble({
    required this.text,
    required this.isMe,
    required this.timestamp,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final date = _parseTimestamp(timestamp);

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: onLongPress,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * .78,
          ),
          margin: const EdgeInsets.only(bottom: 7),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: isMe ? AppColors.primary : Colors.white,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(17),
              topRight: const Radius.circular(17),
              bottomLeft: Radius.circular(isMe ? 17 : 5),
              bottomRight: Radius.circular(isMe ? 5 : 17),
            ),
          ),
          child: Column(
            crossAxisAlignment: isMe
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              Text(
                text,
                style: TextStyle(
                  color: isMe ? Colors.white : AppColors.textDark,
                  fontSize: 14,
                  height: 1.35,
                ),
              ),
              if (date != null) ...[
                const SizedBox(height: 4),
                Text(
                  _formatTime(date),
                  style: TextStyle(
                    color: isMe
                        ? Colors.white.withValues(alpha: .70)
                        : AppColors.textLight,
                    fontSize: 9.5,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static DateTime? _parseTimestamp(dynamic value) {
    if (value is Timestamp) {
      return value.toDate();
    }

    if (value is DateTime) {
      return value;
    }

    return null;
  }

  static String _formatTime(DateTime date) {
    final hour = date.hour == 0
        ? 12
        : date.hour > 12
        ? date.hour - 12
        : date.hour;

    final minute = date.minute.toString().padLeft(2, '0');

    final period = date.hour >= 12 ? 'PM' : 'AM';

    return '$hour:$minute $period';
  }
}

// ============================================================
// MESSAGE COMPOSER
// ============================================================

class _Composer extends StatelessWidget {
  final TextEditingController controller;
  final bool sending;
  final VoidCallback onSend;

  const _Composer({
    required this.controller,
    required this.sending,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppColors.border, width: .7)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                minLines: 1,
                maxLines: 5,
                maxLength: MessagePolicy.maxMessageLength,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.newline,
                decoration: InputDecoration(
                  hintText: context.tr('Write a message…', 'মেসেজ লিখুন…'),
                  counterText: '',
                  hintStyle: const TextStyle(
                    color: AppColors.textLight,
                    fontSize: 13,
                  ),
                  filled: true,
                  fillColor: const Color(0xFFF4F6F9),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(22),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 17,
                    vertical: 11,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Material(
              color: sending ? AppColors.textLight : AppColors.primary,
              shape: const CircleBorder(),
              child: InkWell(
                onTap: sending ? null : onSend,
                customBorder: const CircleBorder(),
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Center(
                    child: sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(
                            Icons.send_rounded,
                            size: 20,
                            color: Colors.white,
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
