import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/vibe_sync.dart';
import '../store_scope.dart';

/// Press and hold a project's logo to check GitHub for everything now:
/// status note, builds, release, Test Run cases, logo (build 227). The
/// logo spins gently while it checks.
class HoldToRefresh extends StatefulWidget {
  const HoldToRefresh({super.key, required this.listId, required this.child});
  final int listId;
  final Widget child;

  @override
  State<HoldToRefresh> createState() => _HoldToRefreshState();
}

class _HoldToRefreshState extends State<HoldToRefresh>
    with SingleTickerProviderStateMixin {
  late final _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  bool _busy = false;

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (_busy) return;
    final store = StoreScope.read(context);
    final sync = VibeSync.of(store);
    if (sync.repoOf(widget.listId) == null) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    HapticFeedback.mediumImpact();
    setState(() => _busy = true);
    _spin.repeat();
    var ok = false;
    try {
      ok = await sync.refreshProject(widget.listId);
      if (ok) await sync.refetchLogo(widget.listId);
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    _spin
      ..stop()
      ..value = 0;
    setState(() => _busy = false);
    messenger?.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        content: Text(
          ok ? 'Checked GitHub: all up to date' : "Couldn't reach GitHub",
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    key: ValueKey('hold-refresh-${widget.listId}'),
    behavior: HitTestBehavior.opaque,
    onLongPress: _go,
    child: RotationTransition(
      turns: CurvedAnimation(parent: _spin, curve: Curves.easeInOut),
      child: widget.child,
    ),
  );
}
