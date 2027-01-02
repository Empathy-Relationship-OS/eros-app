import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eros_app/core/widgets/app_prompt_card.dart';
import 'package:eros_app/features/dates/presentation/providers/after_date_prompt_provider.dart';
import 'package:eros_app/features/dates/presentation/widgets/dates_copy.dart';

/// "How was your date with Sam?", at the top of the Dates tab for a week after a date. Opens it, where
/// the "After your date" section is.
class AfterDatePromptCard extends ConsumerWidget {
  const AfterDatePromptCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final date = ref.watch(afterDatePromptProvider).valueOrNull;
    if (date == null || ref.watch(afterDatePromptClosedProvider).contains(date.dateId)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: AppPromptCard(
        icon: Icons.favorite_border,
        title: DatesCopy.afterDatePromptTitle(date.partnerName),
        subtitle: DatesCopy.afterDatePromptBody,
        onTap: () => Navigator.of(context).pushNamed('/dates/detail', arguments: date.dateId.toString()),
        onDismiss: () =>
            ref.read(afterDatePromptClosedProvider.notifier).update((closed) => {...closed, date.dateId}),
        dismissTooltip: DatesCopy.afterDatePromptClose,
      ),
    );
  }
}
