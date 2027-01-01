import 'package:flutter/material.dart';
import 'package:eros_app/core/theme/app_colors.dart';
import 'package:eros_app/features/dates/data/models/date_models.dart';
import 'package:eros_app/features/dates/presentation/widgets/dates_copy.dart';
import 'package:eros_app/features/dates/presentation/widgets/venue_links.dart';

/// A venue's price band and "See menu" link, shown under its name (RFC-005 §6.4, D-28)
///
/// - The band's symbol is shown as the server sent it, never derived from the device's currency
/// - The server resolves [menuUrl] (menu link, else website, else null); no link when it's null
/// - Takes no space when there is nothing to show
class VenuePriceAndMenu extends StatelessWidget {
  final PriceRange? priceRange;
  final String? menuUrl;

  const VenuePriceAndMenu({
    super.key,
    required this.priceRange,
    required this.menuUrl,
  });

  @override
  Widget build(BuildContext context) {
    final symbol = priceRange?.symbol;
    final url = menuUrl;

    if (symbol == null && url == null) {
      return const SizedBox.shrink();
    }

    // Wrap, because the symbol's length varies by currency and these sit in narrow columns
    return Wrap(
      spacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (symbol != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              symbol,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                    color: AppColors.textSecondary,
                  ),
            ),
          ),
        if (url != null)
          TextButton(
            onPressed: () => openVenueLink(context, url),
            style: TextButton.styleFrom(
              minimumSize: const Size(44, 44),
              padding: EdgeInsets.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(
              DatesCopy.venueSeeMenu,
              style: TextStyle(decoration: TextDecoration.underline),
            ),
          ),
      ],
    );
  }
}
