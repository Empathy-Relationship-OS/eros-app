import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eros_app/core/theme/app_colors.dart';
import 'package:eros_app/core/theme/app_radius.dart';
import 'package:eros_app/core/widgets/app_prompt_card.dart';
import 'package:eros_app/features/dates/presentation/providers/after_date_prompt_provider.dart';
import 'package:eros_app/features/dates/presentation/widgets/dates_copy.dart';

/// "How was your date with Sam?", at the top of the Dates tab for a week after a date. Opens it, where
/// the "After your date" section is.
///
/// Several dates make a stack, so they take the room of one: the latest is on top, and reviewing or
/// closing it brings up the next.
class AfterDatePromptCard extends ConsumerWidget {
  const AfterDatePromptCard({super.key});

  /// How many cards show behind the top one, and how far each sticks out below the one in front.
  static const _maxBehind = 2;
  static const _peek = 7.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dates = ref.watch(afterDatePromptsProvider);
    if (dates.isEmpty) return const SizedBox.shrink();

    final top = dates.first;
    final waiting = dates.length - 1;
    final behind = min(waiting, _maxBehind);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Stack(
        children: [
          for (var depth = behind; depth > 0; depth--)
            Positioned(
              left: 12.0 * depth,
              right: 12.0 * depth,
              top: 12,
              bottom: _peek * (behind - depth),
              child: _CardEdge(depth: depth),
            ),
          Padding(
            padding: EdgeInsets.only(bottom: _peek * behind),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: AppPromptCard(
                key: ValueKey(top.dateId),
                icon: Icons.favorite_border,
                title: DatesCopy.afterDatePromptTitle(top.partnerName),
                subtitle: DatesCopy.afterDatePromptBody(waiting: waiting),
                onTap: () => Navigator.of(context).pushNamed('/dates/detail', arguments: top.dateId.toString()),
                onDismiss: () => ref
                    .read(afterDatePromptClosedProvider.notifier)
                    .update((closed) => {...closed, top.dateId}),
                dismissTooltip: DatesCopy.afterDatePromptClose,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The edge of a card further down the stack, darker the further back it is.
class _CardEdge extends StatelessWidget {
  final int depth;

  const _CardEdge({required this.depth});

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: Color.alphaBlend(AppColors.primaryDeep.withValues(alpha: 0.15 * depth), AppColors.primaryTint),
          borderRadius: BorderRadius.circular(AppRadius.input),
        ),
      );
}
