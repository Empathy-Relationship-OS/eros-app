import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eros_app/core/theme/app_colors.dart';
import 'package:eros_app/core/theme/app_radius.dart';
import 'package:eros_app/features/matching/domain/models/match_models.dart';
import 'package:eros_app/features/matching/presentation/like_push_prompt.dart';
import 'package:eros_app/features/matching/presentation/providers/match_provider.dart';
import 'package:eros_app/features/matching/presentation/widgets/match_action_copy.dart';
import 'package:eros_app/features/matching/presentation/widgets/match_card_components.dart';
import 'package:eros_app/features/matching/presentation/screens/public_profile_view_screen.dart';
import 'package:eros_app/features/safety/presentation/profile_safety_flow.dart';

/// Carousel view for match cards using Flutter's built-in CarouselView
///
/// This implementation leverages Material Design 3's CarouselView widget
/// which provides smooth scrolling, peek effects, and better performance
/// than manual PageView implementations.
class MatchCarouselV2 extends StatefulWidget {
  final List<UserMatchProfile> profiles;
  final MatchBatchNotifier notifier;
  final int initialIndex;
  final ValueChanged<int>? onPageChanged;

  const MatchCarouselV2({
    super.key,
    required this.profiles,
    required this.notifier,
    this.initialIndex = 0,
    this.onPageChanged,
  });

  @override
  State<MatchCarouselV2> createState() => _MatchCarouselV2State();
}

class _MatchCarouselV2State extends State<MatchCarouselV2> {
  late CarouselController _carouselController;
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _carouselController = CarouselController(
      initialItem: widget.initialIndex,
    );
  }

  @override
  void didUpdateWidget(MatchCarouselV2 oldWidget) {
    super.didUpdateWidget(oldWidget);

    // If profiles list changed (e.g., after taking action), ensure current index is valid
    if (widget.profiles.length != oldWidget.profiles.length) {
      // If current index is out of bounds, clamp it to valid range
      if (_currentIndex >= widget.profiles.length && widget.profiles.isNotEmpty) {
        _currentIndex = widget.profiles.length - 1;
      }
    }
  }

  @override
  void dispose() {
    _carouselController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Generate a stable key based on the profile IDs to force rebuild when list changes
    final profileIds = widget.profiles.map((p) => p.matchId).join('-');

    return CarouselView(
      key: ValueKey(profileIds),
      itemExtent: MediaQuery.of(context).size.width - 32,
      shrinkExtent: MediaQuery.of(context).size.width - 32,
      elevation: 0,
      // The carousel clips each card to this shape, so the card's look is set here.
      backgroundColor: AppColors.cardBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: const BorderSide(color: AppColors.divider),
      ),
      enableSplash: false, // Disable built-in InkWell to allow child gesture detection
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
      children: List.generate(
        widget.profiles.length,
        (index) => _CarouselCardV2(
          key: ValueKey(widget.profiles[index].matchId),
          profile: widget.profiles[index],
          notifier: widget.notifier,
          index: index,
          isActive: index == _currentIndex,
        ),
      ),
    );
  }
}

/// Individual card in the carousel with its own action buttons
class _CarouselCardV2 extends ConsumerStatefulWidget {
  final UserMatchProfile profile;
  final MatchBatchNotifier notifier;
  final int index;
  final bool isActive;

  const _CarouselCardV2({
    super.key,
    required this.profile,
    required this.notifier,
    required this.index,
    required this.isActive,
  });

  @override
  ConsumerState<_CarouselCardV2> createState() => _CarouselCardV2State();
}

class _CarouselCardV2State extends ConsumerState<_CarouselCardV2> {
  bool _isProcessingAction = false;
  String? _actionError;

  Future<void> _handleAction(bool liked) async {
    if (_isProcessingAction) return;

    setState(() {
      _isProcessingAction = true;
      _actionError = null;
    });

    try {
      final result = await widget.notifier.takeMatchAction(widget.profile.matchId, liked);
      if (!mounted) return;

      final failure = result.failure;
      if (failure != null) {
        final message = MatchActionCopy.failed(failure, name: widget.profile.name);
        if (failure.canRetry) {
          _actionError = message;
        } else {
          // The card goes, so say why somewhere that stays.
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
        }
      } else if (result.mutualMatch != null) {
        _showMutualMatchDialog(result.mutualMatch!);
      } else if (liked) {
        askToHearIfLikedBack(context, ref, widget.profile.name);
      }
    } finally {
      if (mounted) {
        setState(() {
          _isProcessingAction = false;
        });
      }
    }
  }

  void _showMutualMatchDialog(MutualMatchInfo mutualMatch) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => MutualMatchDialog(
        partnerName: widget.profile.name,
        dateId: mutualMatch.dateId,
        onContinue: () {
          Navigator.of(context).pop();
          // UI-11: Navigate to date detail if dateId present
          if (mutualMatch.dateId != null) {
            Navigator.of(context).pushNamed(
              '/dates/detail',
              arguments: mutualMatch.dateId.toString(),
            );
          }
        },
      ),
    );
  }

  /// "Report" (CF-F4): once filed the card leaves the batch, and the batch is refetched.
  Future<void> _report() async {
    final hidden = await openContentReport(
      context,
      userId: widget.profile.userId,
      name: widget.profile.name,
    );
    if (hidden) widget.notifier.hideProfile(widget.profile.matchId);
  }

  void _navigateToPublicProfile() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => PublicProfileViewScreen(
          userId: widget.profile.userId,
          matchId: widget.profile.matchId,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Large profile photo - tappable to open full profile
        Expanded(
          flex: 3,
          child: Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                onTap: _navigateToPublicProfile,
                child: ProfileImageSection(profile: widget.profile),
              ),
              Positioned(
                top: 12,
                right: 12,
                child: ProfileSafetyMenu(overPhoto: true, onReport: _report),
              ),
            ],
          ),
        ),

        // Profile info section - also tappable
        GestureDetector(
          onTap: _navigateToPublicProfile,
          child: ProfileInfoSection(profile: widget.profile),
        ),

        // Action buttons inside the card
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: MatchActionButtons(
            isProcessing: _isProcessingAction,
            errorMessage: _actionError,
            onPass: () => _handleAction(false),
            onLike: () => _handleAction(true),
          ),
        ),
      ],
    );
  }
}
