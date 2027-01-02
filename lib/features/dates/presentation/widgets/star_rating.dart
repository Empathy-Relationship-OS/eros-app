import 'package:flutter/material.dart';
import 'package:eros_app/core/theme/app_colors.dart';

/// A labelled row of five stars to tap. Drops the stars under the label when they don't fit beside it.
class StarRating extends StatelessWidget {
  final String label;

  /// 1 to 5, or null before they choose.
  final int? value;
  final ValueChanged<int>? onChanged;

  const StarRating({super.key, required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final chosen = value ?? 0;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodyLarge),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var star = 1; star <= 5; star++)
              Semantics(
                selected: star == chosen,
                child: IconButton(
                  onPressed: onChanged == null ? null : () => onChanged!(star),
                  tooltip: '$label, $star out of 5',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    star <= chosen ? Icons.star_rounded : Icons.star_outline_rounded,
                    color: star <= chosen ? AppColors.primaryDeep : AppColors.textTertiary,
                    size: 30,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
