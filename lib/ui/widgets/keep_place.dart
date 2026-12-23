import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/task_store.dart';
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
  /// Lists already put back (each only once, when it first appears).
  final _seen = Expando<bool>();

  @override
  Widget build(BuildContext context) => NotificationListener<Notification>(
    onNotification: (n) {
      if (n is ScrollMetricsNotification &&
          n.depth == 0 &&
          n.metrics.axis == Axis.vertical) {
        final pos = Scrollable.maybeOf(n.context)?.position;
        if (pos == null || _seen[pos] == true) return false;
        _seen[pos] = true;
        final id = KeepPlace.idOf(n.context);
        final saved = id == null
            ? null
            : double.tryParse(StoreScope.read(context).pref('place.$id') ?? '');
        if (saved != null && saved > 0 && pos.pixels == 0) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!pos.hasContentDimensions || pos.pixels != 0) return;
            pos.jumpTo(saved.clamp(pos.minScrollExtent, pos.maxScrollExtent));
          });
        }
      } else if (n is ScrollEndNotification &&
          n.depth == 0 &&
          n.metrics.axis == Axis.vertical) {
        final at = n.context;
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
/// `draft.<id>`), so you can pick up where you left off. A restored draft
/// comes back selected, ready to delete, copy or cut; [restored] says so
/// (focus the field then). Call [sent] once it's submitted, [dispose]
/// with the page.
class Draft {
  Draft(this._store, this.id, this.controller) {
    final saved = _store.pref('draft.$id') ?? '';
    if (saved.isNotEmpty && controller.text.isEmpty) {
      controller.value = TextEditingValue(
        text: saved,
        selection: TextSelection(baseOffset: 0, extentOffset: saved.length),
      );
      restored = true;
    }
    _savedText = saved;
    controller.addListener(_changed);
  }

  /// Finds the store from [context].
  factory Draft.of(
    BuildContext context,
    String id,
    TextEditingController controller,
  ) => Draft(StoreScope.read(context), id, controller);

  final TaskStore _store;
  final String id;
  final TextEditingController controller;
  bool restored = false;
  Timer? _wait;
  String _savedText = '';

  void _changed() {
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
  /// the page closed within the pause.
  void dispose() {
    controller.removeListener(_changed);
    if (_wait?.isActive ?? false) {
      _wait!.cancel();
      _save();
    }
  }
}
