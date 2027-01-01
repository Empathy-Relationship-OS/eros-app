import 'package:flutter/material.dart';

/// How every page scrolls. The platform defaults, without Android's stretch effect: dragging past
/// the end of a page there stretches everything on it, and on a page that only just scrolls that is
/// nearly all a drag does. Pages simply stop at the end instead. iPhone keeps its bounce.
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) =>
      child;
}
