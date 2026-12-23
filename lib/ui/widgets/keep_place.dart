import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/task_store.dart';
import '../../data/drafts.dart';
import '../drafts/drafts.dart';
import '../store_scope.dart';

/// A screen that shows one of many things (a project, a list) names its
/// place, so each one remembers its own scroll position.
mixin PlaceId on Widget {
  String get placeId;
}

/// Names the place of the list inside [child] (e.g. one view of a page).
class Place extends StatelessWidget with PlaceId {
  const Place({super.key, required this.id, required this.child});
  final String id;
  final Widget child;

  @override
  String get placeId => id;

  @override
  Widget build(BuildContext context) => child;
}

/// Remembers how far down each page's main (outermost, vertical) list you
/// scrolled and puts you back there when you return, even after a restart
/// (pref `place.<id>`, saved quietly when a scroll ends). Sits once above
/// every page (MaterialApp builder). A page is named by the nearest
/// [PlaceId] above its list, else the nearest widget called "...Screen".
class KeepPlace extends StatefulWidget {
  const KeepPlace({super.key, required this.child});
  final Widget child;

  /// The place [context] is in, or null for lists outside a screen.
  static String? idOf(BuildContext context) {
    String? id;
    context.visitAncestorElements((e) {
      final w = e.widget;
      if (w is PlaceId) {
        id = w.placeId;
        return false;
      }
      final name = w.runtimeType.toString();
      if (name.endsWith('Screen')) {
        id = name;
        return false;
      }
      return true;
    });
    return id;
  }

  @override
  State<KeepPlace> createState() => _KeepPlaceState();
}

class _KeepPlaceState extends State<KeepPlace> {
  /// Lists already seen (each is put back once, when it first appears).
  final _seen = Expando<bool>();

  /// Lists still waiting to go back to their spot: the page can be
  /// shorter than the spot at first (Today fills in as cards load), so
  /// it waits for it to grow, up to [_patience]. Where it is when the
  /// wait starts, so a scroll of your own cancels it.
  final _pending = Expando<(double, DateTime)>();
  static const _patience = Duration(seconds: 3);

  void _tryRestore(ScrollPosition pos) {
    final p = _pending[pos];
    if (p == null || !pos.hasContentDimensions) return;
    final (saved, since) = p;
    if (pos.isScrollingNotifier.value) {
      _pending[pos] = null; // you're scrolling: leave it to you
      return;
    }
    final late = DateTime.now().difference(since) > _patience;
    if (pos.maxScrollExtent >= saved || late) {
      _pending[pos] = null;
      pos.jumpTo(saved.clamp(pos.minScrollExtent, pos.maxScrollExtent));
    } else if (pos.maxScrollExtent > pos.pixels) {
      // Partway now; the rest when the page has grown.
      pos.jumpTo(pos.maxScrollExtent);
    }
  }

  @override
  Widget build(BuildContext context) => NotificationListener<Notification>(
    onNotification: (n) {
      if (n is ScrollMetricsNotification &&
          n.depth == 0 &&
          n.metrics.axis == Axis.vertical) {
        final pos = Scrollable.maybeOf(n.context)?.position;
        if (pos == null) return false;
        if (_seen[pos] == true) {
          // Grew or shrank: maybe now there's room for the saved spot.
          if (_pending[pos] != null) {
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => _tryRestore(pos),
            );
          }
          return false;
        }
        _seen[pos] = true;
        final id = KeepPlace.idOf(n.context);
        final saved = id == null
            ? null
            : double.tryParse(StoreScope.read(context).pref('place.$id') ?? '');
        if (saved != null && saved > 0 && pos.pixels == 0) {
          _pending[pos] = (saved, DateTime.now());
          WidgetsBinding.instance.addPostFrameCallback((_) => _tryRestore(pos));
        }
      } else if (n is ScrollStartNotification &&
          n.depth == 0 &&
          n.dragDetails != null) {
        // Your own touch: stop putting it back.
        final pos = n.context == null
            ? null
            : Scrollable.maybeOf(n.context!)?.position;
        if (pos != null) _pending[pos] = null;
      } else if (n is ScrollEndNotification &&
          n.depth == 0 &&
          n.metrics.axis == Axis.vertical) {
        final at = n.context;
        final pos = at == null ? null : Scrollable.maybeOf(at)?.position;
        // Not while it's still being put back (that's not your spot yet).
        if (pos != null && _pending[pos] != null) return false;
        final id = at == null ? null : KeepPlace.idOf(at);
        if (id != null) {
          unawaited(
            StoreScope.read(context)
                .setQuietPref('place.$id', n.metrics.pixels.toStringAsFixed(0)),
          );
        }
      }
      return false;
    },
    child: widget.child,
  );
}

/// Keeps what you typed in [controller] but didn't send (pref
/// `draft.<id>`). When the page opens again a small pop-up asks "Pick up
/// where you left off?": Yes puts the words back (and [restored] is
/// true); × keeps them in the Drafts box and starts fresh. Drafts made
/// for one page together share one pop-up. Typing before answering
/// counts as ×. Call [sent] once it's submitted, [dispose] with the page.
class Draft {
  Draft(this._store, this.id, this.controller, [BuildContext? context]) {
    final saved = _store.pref('draft.$id') ?? '';
    if (saved.isNotEmpty && controller.text.isEmpty) {
      if (draftsToFill.remove(id) || context == null) {
        // Continue from the Drafts box: straight back in.
        _fill(saved);
      } else {
        _offered = saved;
        _DraftGroup.join(this, context);
      }
    }
    if (!restored) _savedText = saved;
    controller.addListener(_changed);
  }

  /// Finds the store from [context].
  factory Draft.of(
    BuildContext context,
    String id,
    TextEditingController controller,
  ) => Draft(StoreScope.read(context), id, controller, context);

  final TaskStore _store;
  final String id;
  final TextEditingController controller;
  bool restored = false;
  Timer? _wait;
  String _savedText = '';

  /// Words from last time, waiting for an answer.
  String? _offered;
  _DraftGroup? _group;

  void _fill(String saved) {
    controller.value = TextEditingValue(
      text: saved,
      selection: TextSelection.collapsed(offset: saved.length),
    );
    _savedText = saved;
    restored = true;
  }

  void _changed() {
    if (_offered != null && controller.text.isNotEmpty) {
      // Typing something new: last time's words go to Drafts first.
      _group?.no();
    }
    if (controller.text == _savedText) return;
    _wait?.cancel();
    _wait = Timer(const Duration(milliseconds: 400), _save);
  }

  void _save() {
    _savedText = controller.text;
    unawaited(_store.setQuietPref('draft.$id', _savedText));
  }

  /// The text was submitted: forget the draft.
  void sent() {
    _wait?.cancel();
    _savedText = '';
    unawaited(_store.setQuietPref('draft.$id', ''));
  }

  /// Call before disposing the controller; keeps the last words even if
  /// the page closed within the pause. Unanswered, the pop-up goes and
  /// asks again next time.
  void dispose() {
    controller.removeListener(_changed);
    _group?.leave(this);
    if (_wait?.isActive ?? false) {
      _wait!.cancel();
      _save();
    }
  }
}

/// Drafts that came up together (one page): one pop-up for all.
class _DraftGroup {
  _DraftGroup(this._store);
  final TaskStore _store;
  final members = <Draft>[];
  DraftOffer? _offer;

  /// The page that asked (redrawn after Yes, so its buttons see the text).
  BuildContext? _page;

  static _DraftGroup? _forming;

  static void join(Draft d, BuildContext context) {
    final g = _forming ??= _DraftGroup(d._store);
    g.members.add(d);
    d._group = g;
    if (g.members.length == 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _forming = null;
        g._show(context);
      });
    }
  }

  void _show(BuildContext context) {
    _page = context;
    final waiting = [
      for (final m in members)
        if (m._offered != null) m,
    ];
    if (waiting.isEmpty || !context.mounted) return;
    _offer = offerDraft(
      context,
      preview: waiting.map((m) => m._offered!.trim()).join(' · '),
      onYes: yes,
      onNo: no,
    );
  }

  void yes() {
    _offer?.close();
    for (final m in members) {
      final o = m._offered;
      m._offered = null;
      if (o != null && m.controller.text.isEmpty) m._fill(o);
    }
    final page = _page;
    if (page is Element && page.mounted) page.markNeedsBuild();
  }

  void no() {
    _offer?.close();
    final parts = <String, String>{};
    for (final m in members) {
      final o = m._offered;
      m._offered = null;
      if (o == null) continue;
      parts[m.id] = o;
      if (m.controller.text.isEmpty) {
        m._savedText = '';
        unawaited(m._store.setQuietPref('draft.${m.id}', ''));
      }
    }
    unawaited(DraftBox(_store).add(parts));
  }

  void leave(Draft d) {
    members.remove(d);
    if (members.isEmpty) _offer?.close();
  }
}
