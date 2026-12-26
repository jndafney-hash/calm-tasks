import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_nav.dart';
import '../../data/task_store.dart';
import '../hub/tools_hub.dart';
import '../store_scope.dart';
import '../projects/idea_flow.dart' show showNewIdea;
import 'bug_report.dart';

/// Build 306: names the page on top ("Gaming device page"), for the bug
/// report's screen chip. Root pages report their tab ([rootTab]).
class BugScreenObserver extends NavigatorObserver {
  BugScreenObserver() {
    rootTab.addListener(_show);
  }
  final _stack = <String>[];

  /// Build 378: each page's project, next to its name in [_stack].
  final _lists = <int?>[];

  /// The project a page is about (its `listId`), if it has one.
  static int? listOf(Route<dynamic> r, BuildContext? context) {
    if (r is! MaterialPageRoute || context == null) return null;
    try {
      final dynamic page = r.builder(context);
      final Object? id = page.listId;
      return id is int ? id : null;
    } catch (_) {
      return null;
    }
  }

  /// The bottom bar's tab, when no page is on top.
  static final rootTab = ValueNotifier<String>('Home');

  static String nameOf(Route<dynamic> r, BuildContext? context) {
    final n = r.settings.name;
    if (n != null && n.isNotEmpty && n != '/') return n;
    if (r is MaterialPageRoute && context != null) {
      try {
        return words(r.builder(context).runtimeType.toString());
      } catch (_) {}
    }
    return '';
  }

  /// "GamingDevicePage" → "Gaming device page"; private names lose "_".
  static String words(String type) {
    final t = type.replaceAll(RegExp(r'^_+|<.*$'), '');
    final parts = RegExp(r'[A-Z]?[a-z0-9]+|[A-Z]+(?![a-z])')
        .allMatches(t)
        .map((m) => m.group(0)!)
        .toList();
    if (parts.isEmpty) return '';
    return [
      parts.first,
      for (final p in parts.skip(1))
        p.length > 1 && p == p.toUpperCase() ? p : p.toLowerCase(),
    ].join(' ');
  }

  void _show() {
    bugScreenName.value = _stack.lastWhere(
      (s) => s.isNotEmpty,
      orElse: () => rootTab.value,
    );
    bugScreenList.value = _lists.lastWhere(
      (l) => l != null,
      orElse: () => null,
    );
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) return;
    _stack.add(previousRoute == null ? '' : nameOf(route, navigator?.context));
    _lists.add(
      previousRoute == null ? null : listOf(route, navigator?.context),
    );
    _show();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) return;
    if (_stack.isNotEmpty) _stack.removeLast();
    if (_lists.isNotEmpty) _lists.removeLast();
    _show();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      didPop(route, previousRoute);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (newRoute is PopupRoute) return;
    if (_stack.isNotEmpty) _stack.removeLast();
    if (_lists.isNotEmpty) _lists.removeLast();
    _stack.add(newRoute == null ? '' : nameOf(newRoute, navigator?.context));
    _lists.add(
      newRoute == null ? null : listOf(newRoute, navigator?.context),
    );
    _show();
  }
}

/// Pref `bubble.shortcuts`: up to two Tools ids ("shopping,vault").
const bubbleShortcutsPref = 'bubble.shortcuts';
const maxBubbleShortcuts = 2;

List<String> bubbleShortcuts(TaskStore s) => [
  for (final id in (s.pref(bubbleShortcutsPref) ?? '').split(','))
    if (id.trim().isNotEmpty && allTools.any((t) => t.id == id.trim()))
      id.trim(),
].take(maxBubbleShortcuts).toList();

const _blue = Color(0xFF2F6BFF);

/// Build 334: the always-there bubble (render r-always-there, option C).
/// Hold = Today, Report a bug and your two shortcuts bloom out. A single
/// tap does nothing (build 376, user's request); it only closes the open
/// menu. Drag it anywhere; it snaps to a side.
/// Pref `bug.button` (default on, Settings › Bug reports), place
/// `bug.pos` ("x,y" as parts of the screen).
class BugButton extends StatefulWidget {
  const BugButton({super.key});

  @override
  State<BugButton> createState() => _BugButtonState();
}

class _BugButtonState extends State<BugButton>
    with SingleTickerProviderStateMixin {
  Offset? _drag;
  var _busy = false;
  late final _bloom = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    reverseDuration: const Duration(milliseconds: 180),
  );
  bool get _open => _bloom.status != AnimationStatus.dismissed;

  @override
  void initState() {
    super.initState();
    // Rebuild when it finishes closing (the items and scrim go away).
    _bloom.addStatusListener((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _bloom.dispose();
    super.dispose();
  }

  Offset _saved(String? v) {
    final p = (v ?? '').split(',').map(double.tryParse).toList();
    if (p.length == 2 && p[0] != null && p[1] != null) {
      return Offset(p[0]!.clamp(0, 1), p[1]!.clamp(0, 1));
    }
    return const Offset(1, 0.62);
  }

  Future<void> _close() async {
    if (_open) await _bloom.reverse();
  }

  Future<void> _grab() async {
    if (_busy) return;
    await _close();
    final nav = appNavigator.currentState;
    if (nav == null) return;
    setState(() => _busy = true);
    // The bubble is outside the picture, so it never shows in it.
    final path = await grabScreen();
    if (!mounted) return;
    final ctx = appNavigator.currentContext;
    if (ctx != null && ctx.mounted) {
      await openBugReport(
        ctx,
        files: [?path],
        screen: bugScreenName.value,
        listId: bugScreenList.value,
      );
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _idea() async {
    await _close();
    final ctx = appNavigator.currentContext;
    if (ctx != null && ctx.mounted) {
      await showNewIdea(ctx, screen: bugScreenName.value);
    }
  }

  Future<void> _today() async {
    await _close();
    appNavigator.currentState?.popUntil((r) => r.isFirst);
    showRootTab(0);
  }

  Future<void> _tool(ToolDef t) async {
    await _close();
    final ctx = appNavigator.currentContext;
    if (ctx != null && ctx.mounted) t.open(ctx);
  }

  Future<void> _edit() async {
    await _close();
    final ctx = appNavigator.currentContext;
    if (ctx != null && ctx.mounted) await editBubbleShortcuts(ctx);
  }

  void _toggle() {
    if (_open) {
      _bloom.reverse();
    } else {
      HapticFeedback.mediumImpact();
      // Tests: one forward, no repeat (FLUTTER_TEST).
      _bloom.forward();
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    if (store.pref('bug.button') == 'off') return const SizedBox.shrink();
    const size = 46.0;
    final tools = [
      for (final id in bubbleShortcuts(store))
        allTools.firstWhere((t) => t.id == id),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final pad = MediaQuery.paddingOf(context);
        final w = box.maxWidth - size - 8,
            h = box.maxHeight - size - pad.bottom - 90;
        final at = _saved(store.pref('bug.pos'));
        final pos =
            _drag ??
            Offset(
              4 + at.dx * (w - 4),
              pad.top + 60 + at.dy * (h - pad.top - 60),
            );
        final right = pos.dx > box.maxWidth / 2;
        // Bloom upward unless the bubble sits near the top.
        final up = pos.dy > box.maxHeight * 0.42;
        final items = <(String, Widget, VoidCallback, Key)>[
          (
            'Today',
            const Icon(Icons.home_rounded, color: _blue, size: 22),
            _today,
            const ValueKey('bubble-today'),
          ),
          (
            'Report a bug',
            const Text('🐞', style: TextStyle(fontSize: 20)),
            _grab,
            const ValueKey('bug-button'),
          ),
          // Build 347: always here, like Report a bug.
          (
            'New idea',
            const Text('💡', style: TextStyle(fontSize: 20)),
            _idea,
            const ValueKey('bubble-idea'),
          ),
          for (final t in tools)
            (
              t.label,
              Icon(t.icon, color: t.color, size: 22),
              () => _tool(t),
              ValueKey('bubble-tool-${t.id}'),
            ),
          (
            tools.length < maxBubbleShortcuts ? 'Add a shortcut' : 'Shortcuts',
            Icon(
              tools.length < maxBubbleShortcuts
                  ? Icons.add_link_rounded
                  : Icons.tune_rounded,
              color: const Color(0xFF5F6577),
              size: 20,
            ),
            _edit,
            const ValueKey('bubble-edit'),
          ),
        ];
        return Stack(
          children: [
            if (_open)
              Positioned.fill(
                child: GestureDetector(
                  key: const ValueKey('bubble-scrim'),
                  behavior: HitTestBehavior.opaque,
                  onTap: _close,
                  child: FadeTransition(
                    opacity: _bloom,
                    child: const ColoredBox(color: Color(0x8CFFFFFF)),
                  ),
                ),
              ),
            if (_open)
              for (final (i, (label, icon, onTap, key)) in items.indexed)
                Positioned(
                  top: up ? null : pos.dy + (i + 1) * 58.0,
                  bottom: up ? box.maxHeight - pos.dy + i * 58.0 + 6 : null,
                  left: right ? null : pos.dx + 2,
                  right: right ? box.maxWidth - pos.dx - size + 2 : null,
                  child: _BloomItem(
                    anim: CurvedAnimation(
                      parent: _bloom,
                      curve: Interval(
                        (i * 0.08).clamp(0, 0.5),
                        1,
                        curve: Curves.elasticOut,
                      ),
                      reverseCurve: Curves.easeIn,
                    ),
                    label: label,
                    icon: icon,
                    right: right,
                    onTap: onTap,
                    itemKey: key,
                  ),
                ),
            Positioned(
              left: pos.dx,
              top: pos.dy,
              child: GestureDetector(
                key: const ValueKey('quick-bubble'),
                onTap: _open ? _close : null,
                onLongPress: _toggle,
                onPanUpdate: (d) => setState(
                  () => _drag = Offset(
                    (pos.dx + d.delta.dx).clamp(4, w),
                    (pos.dy + d.delta.dy).clamp(pad.top + 60, h),
                  ),
                ),
                onPanEnd: (_) {
                  final d = _drag;
                  if (d == null) return;
                  // Snaps to the nearer side.
                  final x = d.dx < w / 2 ? 0.0 : 1.0;
                  final y = ((d.dy - pad.top - 60) / (h - pad.top - 60)).clamp(
                    0,
                    1,
                  );
                  setState(() => _drag = null);
                  unawaited(
                    store.setPref('bug.pos', '$x,${y.toStringAsFixed(3)}'),
                  );
                },
                child: Semantics(
                  button: true,
                  label: 'Hold for Today, Report a bug and shortcuts',
                  child: AnimatedBuilder(
                    animation: _bloom,
                    builder: (context, child) => Transform.rotate(
                      // The + turns into an ×.
                      angle: _bloom.value.clamp(0, 1) * 0.785,
                      child: child,
                    ),
                    child: Container(
                      width: size,
                      height: size,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _blue,
                        border: Border.all(color: Colors.white, width: 2),
                        boxShadow: [
                          BoxShadow(
                            color: _blue.withValues(alpha: 0.35),
                            blurRadius: 14,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.add_rounded,
                        color: Colors.white,
                        size: 30,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _BloomItem extends StatelessWidget {
  const _BloomItem({
    required this.anim,
    required this.label,
    required this.icon,
    required this.right,
    required this.onTap,
    required this.itemKey,
  });
  final Animation<double> anim;
  final String label;
  final Widget icon;
  final bool right;
  final VoidCallback onTap;
  final Key itemKey;

  @override
  Widget build(BuildContext context) {
    final tag = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: const Color(0xFFE6E9F0)),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: Color(0xFF334055),
        ),
      ),
    );
    final dot = Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFFDFE3EC)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1F141E3C),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: icon,
    );
    return AnimatedBuilder(
      animation: anim,
      builder: (context, child) => Opacity(
        opacity: anim.value.clamp(0, 1),
        child: Transform.scale(scale: anim.value.clamp(0, 1.3), child: child),
      ),
      child: GestureDetector(
        key: itemKey,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Material(
          type: MaterialType.transparency,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: right
                ? [tag, const SizedBox(width: 8), dot]
                : [dot, const SizedBox(width: 8), tag],
          ),
        ),
      ),
    );
  }
}

/// Pick up to two shortcuts for the bubble (any Tools page), or hide it.
Future<void> editBubbleShortcuts(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => const _ShortcutPicker(),
    );

class _ShortcutPicker extends StatefulWidget {
  const _ShortcutPicker();

  @override
  State<_ShortcutPicker> createState() => _ShortcutPickerState();
}

class _ShortcutPickerState extends State<_ShortcutPicker> {
  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final picked = bubbleShortcuts(store);
    final scheme = Theme.of(context).colorScheme;
    Future<void> set(List<String> l) async {
      await store.setPref(bubbleShortcutsPref, l.join(','));
      if (mounted) setState(() {});
    }

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            Text(
              'Bubble shortcuts',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 8),
              child: Text(
                'Hold the + bubble: Today and Report a bug are always '
                'there. Pick up to $maxBubbleShortcuts more '
                '(${picked.length} of $maxBubbleShortcuts).',
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
              ),
            ),
            for (final t in allTools)
              CheckboxListTile(
                key: ValueKey('bubble-pick-${t.id}'),
                contentPadding: EdgeInsets.zero,
                secondary: Icon(t.icon, color: t.color),
                title: Text(t.label),
                value: picked.contains(t.id),
                onChanged:
                    !picked.contains(t.id) &&
                        picked.length >= maxBubbleShortcuts
                    ? null
                    : (on) => set(
                        on == true
                            ? [...picked, t.id]
                            : [
                                for (final x in picked)
                                  if (x != t.id) x,
                              ],
                      ),
              ),
            const Divider(),
            ListTile(
              key: const ValueKey('bubble-hide'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.visibility_off_rounded),
              title: const Text('Hide the bubble'),
              subtitle: const Text('Settings › Bug reports brings it back'),
              onTap: () async {
                await store.setPref('bug.button', 'off');
                if (context.mounted) Navigator.pop(context);
              },
            ),
          ],
        ),
      ),
    );
  }
}
