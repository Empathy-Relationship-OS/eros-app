import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:logger/logger.dart';
import 'package:eros_app/core/navigation/app_navigator.dart';
import 'package:eros_app/core/notifications/messaging_client.dart';

/// Whether chat pushes open the chat screen (CH-F2). When false, they open date detail instead,
/// where the chat button is.
const bool dateChatRouteEnabled = true;

/// Route name of the chat screen, registered by CH-F2. Takes the date id as a String.
const String dateChatRoute = '/date-chat';

/// Route name of date detail. Takes the date id as a String.
const String dateDetailRoute = '/dates/detail';

/// Route name of the signed-in user's own verification status (RFC-008 VF-F3). Takes no
/// arguments.
const String verificationStatusRoute = '/verification/status';

/// Push `data.type` values (RFC-006 §4.6).
abstract final class PushType {
  static const chatOpened = 'chat_opened';
  static const chatMessage = 'chat_message';
  static const dateCancelled = 'date_cancelled';

  /// The user still has to confirm a date, or they lose their deposit.
  static const confirmReminder = 'confirm_reminder';

  /// A new match, a step of a date that is waiting for the user, a booking, a new venue, or a
  /// date that's off.
  static const dateUpdate = 'date_update';

  /// The user hasn't looked at today's people yet. Opens Matches.
  static const dailyBatch = 'daily_batch';

  /// Staff decided the user's own selfie (RFC-008 §7, VF-B6). The payload carries nothing else:
  /// the app refetches the status rather than reading it from the push (primer rule 22).
  static const verificationDecided = 'VERIFICATION_DECIDED';

  /// Someone the user spoke to was banned for fraud (RFC-009 §5.7, CF-B6). Opens no route: the
  /// app refetches its notices and shows the unread one in a sheet (CF-F5).
  static const safetyNotice = 'SAFETY_NOTICE';

  static bool isChat(String? type) => type == chatOpened || type == chatMessage;

  /// Pushes that open date detail, because something about the date has changed or is waiting.
  static bool isDate(String? type) =>
      type == dateUpdate || type == dateCancelled || type == confirmReminder;
}

/// Where a push opens.
@immutable
class NotificationTarget {
  const NotificationTarget(this.routeName, this.dateId);

  final String routeName;

  /// Null for a route that takes no date, such as [verificationStatusRoute].
  final String? dateId;

  @override
  bool operator ==(Object other) =>
      other is NotificationTarget && other.routeName == routeName && other.dateId == dateId;

  @override
  int get hashCode => Object.hash(routeName, dateId);

  @override
  String toString() => 'NotificationTarget($routeName, $dateId)';
}

/// Opens the screen a push is about, from a tap in any app state (RFC-006 §6.4): killed
/// (`getInitialMessage`), background (`onMessageOpenedApp`) and foreground (the in-app banner).
///
/// A tap that arrives before the user has reached home (on a cold start the auth screen is still
/// deciding where to go, and would replace whatever was pushed) waits, and opens once home is in
/// the stack. Only the latest waiting tap is kept.
class NotificationRouter {
  NotificationRouter({
    GlobalKey<NavigatorState>? navigatorKey,
    ValueListenable<bool>? isHomeInStack,
    this.chatRouteEnabled = dateChatRouteEnabled,
    Logger? logger,
  })  : _navigatorKey = navigatorKey ?? appNavigatorKey,
        _isHomeInStack = isHomeInStack ?? appRouteObserver.isHomeInStack,
        _logger = logger ?? Logger() {
    _isHomeInStack.addListener(_openPending);
  }

  final GlobalKey<NavigatorState> _navigatorKey;
  final ValueListenable<bool> _isHomeInStack;
  final bool chatRouteEnabled;
  final Logger _logger;

  NotificationTarget? _pending;

  /// The tap waiting for home, if any.
  NotificationTarget? get pending => _pending;

  /// Where [message] opens, or null for a type the app doesn't route (or a date push with no
  /// date id).
  NotificationTarget? targetFor(PushMessage message) {
    final type = message.type;
    if (type == PushType.verificationDecided) {
      return const NotificationTarget(verificationStatusRoute, null);
    }
    if (type == PushType.dailyBatch) {
      return const NotificationTarget(homeRoute, null);
    }
    final dateId = message.dateId;
    if (dateId == null || dateId.isEmpty) return null;
    if (PushType.isChat(type)) {
      return NotificationTarget(chatRouteEnabled ? dateChatRoute : dateDetailRoute, dateId);
    }
    if (PushType.isDate(type)) {
      return NotificationTarget(dateDetailRoute, dateId);
    }
    return null;
  }

  /// Opens the screen for a tapped [message]. Does nothing for a type it doesn't route.
  void open(PushMessage message) {
    final target = targetFor(message);
    _logger.i('🔔 Push tapped: type=${message.type} dateId=${message.dateId} -> ${target?.routeName}');
    if (target == null) return;
    final navigator = _navigatorKey.currentState;
    if (navigator == null || !_isHomeInStack.value) {
      _pending = target;
      return;
    }
    _push(navigator, target);
  }

  void _openPending() {
    final target = _pending;
    final navigator = _navigatorKey.currentState;
    if (target == null || navigator == null || !_isHomeInStack.value) return;
    _pending = null;
    // It has just opened on Matches, which is loading the batch. A second home would load it twice.
    if (target.routeName == homeRoute) return;
    // Home has just been pushed; let that navigation finish first.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final navigator = _navigatorKey.currentState;
      if (navigator != null) _push(navigator, target);
    });
  }

  void _push(NavigatorState navigator, NotificationTarget target) {
    // A fresh home, even if it is already showing: it opens on Matches and loads today's people,
    // where the old one may be on another tab or still showing yesterday's.
    if (target.routeName == homeRoute) {
      navigator.pushNamedAndRemoveUntil(homeRoute, (_) => false);
      return;
    }
    // Already showing it (say, the chat was open when the app went to the background).
    final top = topRoute(navigator)?.settings;
    if (top?.name == target.routeName && top?.arguments == target.dateId) return;
    navigator.pushNamed(target.routeName, arguments: target.dateId);
  }

  /// Forgets a waiting tap, for sign-out.
  void clearPending() => _pending = null;

  void dispose() => _isHomeInStack.removeListener(_openPending);
}
