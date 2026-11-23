import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/backend/backend_bootstrap.dart';
import 'core/backend/native_supabase_auth.dart';
import 'core/localization/app_language.dart';
import 'screens/auth_gate.dart';
import 'screens/supabase_auth_gate.dart';
import 'screens/supabase_rental_requests_screen.dart';
import 'screens/message_screen.dart';
import 'screens/notifications_screen.dart';
import 'services/auth_service.dart';
import 'services/message_service.dart';
import 'services/rental_alerts_service.dart';
import 'services/supabase_phone_push.dart';
import 'services/supabase_rental_requests.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!NativeSupabaseAuth.enabled) {
    await Firebase.initializeApp();
  } else if (SupabasePhonePush.isAndroid) {
    try {
      await Firebase.initializeApp();
    } catch (_) {
      // Supabase sign-in and the in-app inbox work without Firebase.
    }
  }

  final language = AppLanguage();
  await language.restore();
  runApp(ToLetApp(language: language));
  // Optional infrastructure must not delay the existing Firebase UI.
  unawaited(BackendBootstrap.initialize());
}

class ToLetApp extends StatefulWidget {
  const ToLetApp({super.key, required this.language});

  final AppLanguage language;

  @override
  State<ToLetApp> createState() => _ToLetAppState();
}

class _ToLetAppState extends State<ToLetApp> {
  final _navigator = GlobalKey<NavigatorState>();
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  StreamSubscription<RemoteMessage>? _openedPushes;
  StreamSubscription<RemoteMessage>? _foregroundPushes;
  StreamSubscription<Object?>? _authChanges;
  RemoteMessage? _pendingPush;
  bool _scheduledOpen = false;
  String? _openingChat;
  String? _readyNativeProfile;
  RemoteMessage? _openingNativePush;
  static final _uuid = RegExp(r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$');

  @override
  void initState() {
    super.initState();
    final native = NativeSupabaseAuth.enabled;
    if (native
        ? !SupabasePhonePush.available
        : !RentalAlertsService.supportsPhoneAlerts) {
      return;
    }

    _openedPushes = FirebaseMessaging.onMessageOpenedApp.listen(_queuePush);
    _foregroundPushes = FirebaseMessaging.onMessage.listen(
      native ? _showForegroundNativePush : _showForegroundChat,
    );
    if (!native) {
      _authChanges = AuthService.authStateChanges.listen(
        (_) => _schedulePush(),
      );
      AuthService.preparingSession.addListener(_schedulePush);
    }
    unawaited(_checkInitialAlert());
  }

  Future<void> _checkInitialAlert() async {
    try {
      final message = await FirebaseMessaging.instance.getInitialMessage();
      if (mounted && message != null) _queuePush(message);
    } catch (_) {
      // Push support is optional when the app opens from its icon.
    }
  }

  String? _chatId(RemoteMessage message, String uid) {
    final id = message.data['conversationId'];
    return message.data['type'] == 'chat_message' &&
            message.data['recipientId'] == uid &&
            id is String &&
            id.isNotEmpty &&
            !id.contains('/')
        ? id
        : null;
  }

  void _queuePush(RemoteMessage message) {
    if (!mounted ||
        !const {
          'rental_match',
          'chat_message',
          'griyo_supabase',
        }.contains(message.data['type'])) {
      return;
    }
    _pendingPush = message;
    _schedulePush();
  }

  void _schedulePush() {
    if (!mounted || _pendingPush == null || _scheduledOpen) return;
    _scheduledOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduledOpen = false;
      final uid = AuthService.uid;
      final navigator = _navigator.currentState;
      final pending = _pendingPush;
      if (!mounted || uid == null || navigator == null || pending == null) {
        return;
      }
      if (NativeSupabaseAuth.enabled && uid != _readyNativeProfile) return;
      _pendingPush = null;
      if (NativeSupabaseAuth.enabled) {
        unawaited(_openNativePush(pending, uid));
        return;
      }
      final conversation = _chatId(pending, uid);
      if (conversation != null) {
        unawaited(_openChat(conversation, uid));
      } else if (RentalAlertsService.isRentalPushFor(pending, uid)) {
        navigator.push<void>(
          MaterialPageRoute(builder: (_) => const NotificationsScreen()),
        );
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _nativeProfileReady(String? profile) {
    _readyNativeProfile = profile;
    _schedulePush();
  }

  bool _isNativePushFor(RemoteMessage message, String uid) =>
      message.data['type'] == 'griyo_supabase' &&
      message.data['recipientId'] == uid &&
      const {
        'chat',
        'service',
        'rental',
        'announcement',
      }.contains(message.data['source']) &&
      _uuid.hasMatch(message.data['alertId']?.toString() ?? '');

  Future<void> _openNativePush(RemoteMessage message, String uid) async {
    if (!_isNativePushFor(message, uid) || _openingNativePush == message) {
      return;
    }
    _openingNativePush = message;
    try {
      final alert = await SupabaseRentalRequests.pushAlert(
        source: message.data['source'] as String,
        id: message.data['alertId'] as String,
        recipient: uid,
      );
      if (!mounted ||
          _readyNativeProfile != uid ||
          NativeSupabaseAuth.profileId != uid) {
        return;
      }
      final target = alert == null
          ? null
          : await resolveGriyoNotification(alert);
      if (!mounted ||
          _readyNativeProfile != uid ||
          NativeSupabaseAuth.profileId != uid) {
        return;
      }
      if (target != null) {
        _navigator.currentState?.push<void>(
          MaterialPageRoute(builder: (_) => target),
        );
      } else {
        _nativePushUnavailable();
      }
    } catch (_) {
      if (mounted &&
          _readyNativeProfile == uid &&
          NativeSupabaseAuth.profileId == uid) {
        _nativePushUnavailable();
      }
    } finally {
      if (_openingNativePush == message) _openingNativePush = null;
    }
  }

  void _nativePushUnavailable() {
    final context = _navigator.currentContext;
    if (context == null) return;
    _messenger.currentState?.showSnackBar(
      SnackBar(
        content: Text(
          context.tr(
            'This notification could not be opened.',
            'এই নোটিফিকেশনটি খোলা যায়নি।',
          ),
        ),
      ),
    );
  }

  void _showForegroundNativePush(RemoteMessage message) {
    final uid = _readyNativeProfile;
    final context = _navigator.currentContext;
    if (!mounted ||
        uid == null ||
        context == null ||
        NativeSupabaseAuth.profileId != uid ||
        !_isNativePushFor(message, uid)) {
      return;
    }
    final title = switch (message.data['source']) {
      'chat' => context.tr('New Griyo message', 'Griyo-তে নতুন মেসেজ'),
      'announcement' => context.tr('Griyo update', 'Griyo-এর খবর'),
      'rental' => context.tr('New rental match', 'ভাড়ার নতুন মিল পাওয়া গেছে'),
      _ => context.tr('Service update', 'সেবার নতুন খবর'),
    };
    _messenger.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(title),
          action: SnackBarAction(
            label: context.tr('Open', 'খুলুন'),
            onPressed: () => _queuePush(message),
          ),
        ),
      );
  }

  Future<void> _openChat(String id, String uid) async {
    if (ChatScreen.visibleConversation == id || _openingChat == id) return;
    _openingChat = id;
    try {
      final data = await MessageService.openConversation(id);
      if (!mounted ||
          AuthService.uid != uid ||
          _openingChat != id ||
          ChatScreen.visibleConversation == id) {
        return;
      }
      if (data == null) {
        _chatUnavailable();
        return;
      }
      _navigator.currentState?.push<void>(
        MaterialPageRoute(
          builder: (context) => ChatScreen(
            conversationId: id,
            title: context.tr('Griyo chat', 'Griyo চ্যাট'),
          ),
        ),
      );
    } catch (_) {
      if (mounted && AuthService.uid == uid) _chatUnavailable();
    } finally {
      if (_openingChat == id) _openingChat = null;
    }
  }

  void _chatUnavailable() {
    final context = _navigator.currentContext;
    if (context == null) return;
    _messenger.currentState?.showSnackBar(
      SnackBar(
        content: Text(
          context.tr(
            'This conversation is unavailable.',
            'চ্যাটটি এখন পাওয়া যাচ্ছে না।',
          ),
        ),
      ),
    );
  }

  void _showForegroundChat(RemoteMessage message) {
    final uid = AuthService.uid;
    final navContext = _navigator.currentContext;
    final messenger = _messenger.currentState;
    if (!mounted || uid == null || navContext == null || messenger == null) {
      return;
    }
    final id = _chatId(message, uid);
    if (id == null || id == ChatScreen.visibleConversation) return;

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            navContext.tr('New Griyo message', 'Griyo-তে নতুন মেসেজ'),
          ),
          action: SnackBarAction(
            label: navContext.tr('Open', 'খুলুন'),
            onPressed: () {
              if (AuthService.uid == uid) unawaited(_openChat(id, uid));
            },
          ),
        ),
      );
  }

  @override
  void dispose() {
    unawaited(_openedPushes?.cancel());
    unawaited(_foregroundPushes?.cancel());
    unawaited(_authChanges?.cancel());
    if (!NativeSupabaseAuth.enabled) {
      AuthService.preparingSession.removeListener(_schedulePush);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppLanguageScope(
      language: widget.language,
      child: ValueListenableBuilder<Locale>(
        valueListenable: widget.language,
        builder: (context, locale, _) => MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Griyo',
          navigatorKey: _navigator,
          scaffoldMessengerKey: _messenger,
          navigatorObservers: [chatRouteObserver],
          locale: locale,
          supportedLocales: AppLanguage.supported,
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: AppTheme.light,
          themeAnimationDuration: const Duration(milliseconds: 220),
          home: NativeSupabaseAuth.enabled
              ? SupabaseAuthGate(onProfileReady: _nativeProfileReady)
              : const AuthGate(),
        ),
      ),
    );
  }
}
