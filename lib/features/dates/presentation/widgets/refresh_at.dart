import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:eros_app/core/time/server_clock.dart';

/// Calls [onReached] once [time] passes while [child] is on screen, for a date the server moves on
/// by itself at a known time.
///
/// - Checks the server's clock at least once a minute rather than sleeping until [time], because
///   timers stop while the phone sleeps.
/// - Keeps calling once a minute while it's still shown, so a refresh that failed is tried again.
/// - Never calls while building: a [time] already past is first reported a minute later.
class RefreshAt extends StatefulWidget {
  final DateTime time;
  final VoidCallback onReached;
  final Widget child;

  const RefreshAt({super.key, required this.time, required this.onReached, required this.child});

  @override
  State<RefreshAt> createState() => _RefreshAtState();
}

class _RefreshAtState extends State<RefreshAt> {
  static const Duration _interval = Duration(minutes: 1);

  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(RefreshAt oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.time != widget.time) _schedule();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _schedule() {
    _timer?.cancel();
    final left = widget.time.difference(ServerClock.instance.now());
    _timer = Timer(left > Duration.zero && left < _interval ? left : _interval, _check);
  }

  void _check() {
    if (!ServerClock.instance.now().isBefore(widget.time)) widget.onReached();
    if (mounted) _schedule();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
