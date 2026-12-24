import 'dart:async';

import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The one drag handle used everywhere things can be put in order
/// (build 217). Only the handle moves a row, and only after holding it a
/// moment, so scrolling or tapping never moves anything by accident.
/// Goes inside a [ReorderableListView] (or [SliverReorderableList]) row.
class DragBar extends StatefulWidget {
  const DragBar({super.key, required this.index, this.color, this.size = 22});
  final int index;
  final Color? color;
  final double size;

  @override
  State<DragBar> createState() => _DragBarState();
}

class _DragBarState extends State<DragBar> {
  Timer? _hold;

  void _stop() {
    _hold?.cancel();
    _hold = null;
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final index = widget.index;
    final size = widget.size;
    final color = widget.color;
    final c = color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    return Semantics(
      label: 'Hold and drag to move',
      child: ReorderableDelayedDragStartListener(
        index: index,
        child: Listener(
          // A tick under your finger when the hold starts the drag.
          onPointerDown: (_) {
            _stop();
            _hold = Timer(kLongPressTimeout, HapticFeedback.selectionClick);
          },
          onPointerUp: (_) => _stop(),
          onPointerCancel: (_) => _stop(),
          // Moving off before the hold is up is a scroll, not a drag.
          onPointerMove: (e) {
            if (e.delta.distance > 2) _stop();
          },
          // No tooltip: its own hold would fight the drag's.
          child: SizedBox(
            child: Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.drag_indicator_rounded, size: size, color: c),
            ),
          ),
        ),
      ),
    );
  }
}
