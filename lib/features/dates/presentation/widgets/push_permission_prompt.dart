import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eros_app/core/notifications/messaging_client.dart';
import 'package:eros_app/core/notifications/push_prompt_store.dart';
import 'package:eros_app/core/notifications/push_service.dart';
import 'package:eros_app/core/theme/app_colors.dart';
import 'package:eros_app/core/theme/app_theme.dart';
import 'package:eros_app/core/widgets/app_button.dart';
import 'package:eros_app/features/dates/presentation/widgets/dates_copy.dart';

/// Asks for push permission at a moment when the reason is clear: once per user after a first like
/// (or, if that didn't ask, after sending times for a date), once after paying a deposit, and once
/// after confirming a date (RFC-006 §6.4). Never at launch.
///
/// Uses [ref] only before its first wait, so it may be called from a widget that is about to go. Pass
/// a [context] that stays, such as the navigator's.
///
/// "Shown" is stored per uid as soon as the sheet opens, so it never shows twice for that user and
/// [reason] on this device, however it is closed. If notifications are already on, it is stored
/// without showing. Someone who has refused on an iPhone isn't asked: iOS shows its prompt only
/// once, so the button would do nothing.
Future<void> maybeShowPushPermissionPrompt(
  BuildContext context,
  WidgetRef ref, {
  required String uid,
  required String partnerName,
  required PushPromptReason reason,
}) async {
  final store = ref.read(pushPromptStoreProvider);
  if (store.hasShown(uid, reason)) return;
  final push = ref.read(pushServiceProvider);
  final permission = await push.permissionStatus();
  if (permission == PushPermission.denied && defaultTargetPlatform == TargetPlatform.iOS) return;
  await store.markShown(uid, reason);
  if (permission == PushPermission.granted) return;
  if (!context.mounted) return;
  final turnOn = await showModalBottomSheet<bool>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => PushPermissionSheet(
      body: switch (reason) {
        PushPromptReason.liked => DatesCopy.pushPromptLikedBody(partnerName),
        PushPromptReason.timesSent => DatesCopy.pushPromptTimesSentBody(partnerName),
        PushPromptReason.confirmReminders => DatesCopy.pushPromptReminderBody(partnerName),
        PushPromptReason.messages => DatesCopy.pushPromptBody(partnerName),
      },
    ),
  );
  if (turnOn == true) await push.requestPermission();
}

class PushPermissionSheet extends StatelessWidget {
  const PushPermissionSheet({super.key, required this.body});

  final String body;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.notifications_active_outlined, size: 36, color: AppColors.primaryDeep),
            const SizedBox(height: 16),
            Text(
              body,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 24),
            AppButton(
              label: DatesCopy.pushPromptTurnOn,
              onPressed: () => Navigator.of(context).pop(true),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              style: AppTheme.quietLink,
              child: const Text(DatesCopy.pushPromptLater),
            ),
          ],
        ),
      ),
    );
  }
}
