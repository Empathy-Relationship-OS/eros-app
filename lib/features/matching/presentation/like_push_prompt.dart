import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eros_app/core/notifications/push_host.dart';
import 'package:eros_app/core/notifications/push_prompt_store.dart';
import 'package:eros_app/features/dates/presentation/widgets/push_permission_prompt.dart';

/// After liking [name], who hasn't liked the user back yet: asks once to turn on notifications, as
/// that's how they'd hear. Call once the like is saved. The card or screen that calls this goes with
/// the like, so the question opens on the navigator.
void askToHearIfLikedBack(BuildContext context, WidgetRef ref, String name) {
  final uid = ref.read(signedInUidProvider);
  if (uid == null) return;
  unawaited(maybeShowPushPermissionPrompt(
    Navigator.of(context).context,
    ref,
    uid: uid,
    partnerName: name,
    reason: PushPromptReason.liked,
  ));
}
