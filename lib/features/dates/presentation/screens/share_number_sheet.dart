import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eros_app/core/network/exceptions/api_exception.dart';
import 'package:eros_app/core/theme/app_colors.dart';
import 'package:eros_app/core/theme/app_theme.dart';
import 'package:eros_app/core/widgets/app_button.dart';
import 'package:eros_app/features/dates/presentation/providers/contact_share_provider.dart';
import 'package:eros_app/features/dates/presentation/providers/dates_repository_provider.dart';
import 'package:eros_app/features/dates/presentation/widgets/dates_copy.dart';
import 'package:eros_app/features/profile/presentation/providers/my_profile_provider.dart';
import 'package:eros_app/features/profile/presentation/screens/edit/edit_phone_number_screen.dart';
import 'package:eros_app/features/profile/presentation/widgets/phone_number_field.dart';

/// Shares the viewer's number with their date, once they've seen it and said it's right. Someone with
/// no number adds one first.
Future<void> shareMyNumber(
  BuildContext context,
  WidgetRef ref, {
  required String dateId,
  required String partnerName,
}) async {
  final String? number;
  try {
    number = (await ref.read(myProfileProvider.future)).phoneNumber;
  } catch (_) {
    if (!context.mounted) return;
    ref.invalidate(myProfileProvider); // So the next tap tries again.
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(DatesCopy.shareFailed)));
    return;
  }
  if (!context.mounted) return;
  if (number == null) {
    await _editNumber(context);
    if (!context.mounted || ref.read(myProfileProvider).valueOrNull?.phoneNumber == null) return;
  }
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => ShareNumberSheet(dateId: dateId, partnerName: partnerName),
  );
}

Future<void> _editNumber(BuildContext context) => Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const EditPhoneNumberScreen()),
    );

/// "Share your number with Sam?", with the exact number that will be shared.
class ShareNumberSheet extends ConsumerStatefulWidget {
  final String dateId;
  final String partnerName;

  const ShareNumberSheet({super.key, required this.dateId, required this.partnerName});

  @override
  ConsumerState<ShareNumberSheet> createState() => _ShareNumberSheetState();
}

class _ShareNumberSheetState extends ConsumerState<ShareNumberSheet> {
  bool _sharing = false;
  String? _error;

  Future<void> _share(String number) async {
    setState(() {
      _sharing = true;
      _error = null;
    });
    // The sheet can be closed while this is sent, and the date still has to show the answer.
    final container = ProviderScope.containerOf(context, listen: false);
    try {
      await container.read(datesRepositoryProvider).shareNumber(widget.dateId, number);
      container.invalidate(contactShareProvider(widget.dateId));
      if (mounted) Navigator.of(context).pop();
    } on ConflictException {
      // Their number changed on another phone, or this date's can't be shared any more.
      container.invalidate(contactShareProvider(widget.dateId));
      container.invalidate(myProfileProvider);
      if (mounted) _fail();
    } on ApiException {
      if (mounted) _fail();
    }
  }

  void _fail() => setState(() {
        _sharing = false;
        _error = DatesCopy.shareFailed;
      });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final number = ref.watch(myProfileProvider).valueOrNull?.phoneNumber;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(DatesCopy.shareConfirmTitle(widget.partnerName), style: textTheme.headlineMedium),
            const SizedBox(height: 16),
            if (number != null) PhoneNumberText(number, style: textTheme.headlineSmall),
            const SizedBox(height: 4),
            Text(DatesCopy.shareConfirmCheck, style: textTheme.titleSmall),
            const SizedBox(height: 12),
            Text(
              DatesCopy.shareConfirmBody(widget.partnerName),
              style: textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: textTheme.bodyMedium?.copyWith(color: AppColors.error)),
            ],
            const SizedBox(height: 20),
            AppButton(
              label: DatesCopy.shareConfirm,
              loading: _sharing,
              onPressed: number == null ? null : () => _share(number),
            ),
            const SizedBox(height: 8),
            AppButton(
              label: DatesCopy.shareChangeNumber,
              kind: AppButtonKind.secondary,
              onPressed: _sharing ? null : () => _editNumber(context),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              style: AppTheme.quietLink,
              child: const Text(DatesCopy.shareNotNow),
            ),
          ],
        ),
      ),
    );
  }
}

/// A phone number, formatted for its country.
class PhoneNumberText extends StatefulWidget {
  final String e164;
  final TextStyle? style;

  const PhoneNumberText(this.e164, {super.key, this.style});

  @override
  State<PhoneNumberText> createState() => _PhoneNumberTextState();
}

class _PhoneNumberTextState extends State<PhoneNumberText> {
  late Future<String> _formatted = formatPhoneNumberForDisplay(widget.e164);

  @override
  void didUpdateWidget(PhoneNumberText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.e164 != widget.e164) _formatted = formatPhoneNumberForDisplay(widget.e164);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
        future: _formatted,
        // Not the last number's text while a new one is formatted.
        builder: (context, snapshot) => Text(
          snapshot.connectionState == ConnectionState.done ? snapshot.data ?? widget.e164 : widget.e164,
          style: widget.style,
        ),
      );
}
