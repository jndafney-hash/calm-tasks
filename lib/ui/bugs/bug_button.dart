import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_nav.dart';
import '../store_scope.dart';
import 'bug_report.dart';

/// Build 306: names the page on top ("Gaming device page"), for the bug
/// report's screen chip. Root pages report their tab ([rootTab]).
class BugScreenObserver extends NavigatorObserver {
  BugScreenObserver() {
    rootTab.addListener(_show);
  }
  final _stack = <String>[];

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

  void _show() => bugScreenName.value = _stack.lastWhere(
    (s) => s.isNotEmpty,
    orElse: () => rootTab.value,
  );

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) return;
    _stack.add(previousRoute == null ? '' : nameOf(route, navigator?.context));
    _show();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) return;
    if (_stack.isNotEmpty) _stack.removeLast();
    _show();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      didPop(route, previousRoute);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (newRoute is PopupRoute) return;
    if (_stack.isNotEmpty) _stack.removeLast();
    _stack.add(newRoute == null ? '' : nameOf(newRoute, navigator?.context));
    _show();
  }
}

/// The floating bug: tap it and the screen is grabbed into a new bug
/// report (note box open). Drag it anywhere; hold it to hide it
/// (Settings › Bug reports brings it back). Pref `bug.button`
/// (default on), place `bug.pos` ("x,y" as parts of the screen).
class BugButton extends StatefulWidget {
  const BugButton({super.key});

  @override
  State<BugButton> createState() => _BugButtonState();
}

class _BugButtonState extends State<BugButton> {
  Offset? _drag;
  var _busy = false;
  var _pop = false;

  Offset _saved(String? v) {
    final p = (v ?? '').split(',').map(double.tryParse).toList();
    if (p.length == 2 && p[0] != null && p[1] != null) {
      return Offset(p[0]!.clamp(0, 1), p[1]!.clamp(0, 1));
    }
    return const Offset(1, 0.62);
  }

  Future<void> _grab() async {
    if (_busy) return;
    final nav = appNavigator.currentState;
    if (nav == null) return;
    setState(() {
      _busy = true;
      _pop = true;
    });
    final path = await grabScreen();
    if (!mounted) return;
    setState(() => _pop = false);
    final ctx = appNavigator.currentContext;
    if (ctx != null && ctx.mounted) {
      await openBugReport(ctx, files: [?path], screen: bugScreenName.value);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _hide() async {
    final store = StoreScope.read(context);
    await store.setPref('bug.button', 'off');
    appMessenger.currentState?.showSnackBar(
      SnackBar(
        content: const Text('Bug button hidden. Settings › Bug reports.'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => store.setPref('bug.button', 'on'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    if (store.pref('bug.button') == 'off') return const SizedBox.shrink();
    const size = 46.0;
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
        return Stack(
          children: [
            Positioned(
              left: pos.dx,
              top: pos.dy,
              child: GestureDetector(
                key: const ValueKey('bug-button'),
                onTap: _grab,
                onLongPress: _hide,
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
                  label: 'Report a bug',
                  child: AnimatedScale(
                    scale: _pop ? 0.8 : 1,
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutBack,
                    child: Container(
                      width: size,
                      height: size,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF7A6CFF), Color(0xFFB06CFF)],
                        ),
                        border: Border.all(color: Colors.white70, width: 2),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF7A6CFF)
                                .withValues(alpha: 0.45),
                            blurRadius: 14,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: const Text('🐞', style: TextStyle(fontSize: 21)),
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
