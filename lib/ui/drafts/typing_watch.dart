import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../data/task_store.dart';
import '../../data/typing_net.dart';
import '../bugs/bug_report.dart' show bugScreenName;

/// Build 330: follows whichever text box has focus and copies what's
/// typed into [TypingNet] (1 s after typing stops, and when the box loses
/// focus or the app goes to the background). Skips passwords, numbers,
/// phone numbers and read-only boxes. One listener at a time.
class TypingWatch with WidgetsBindingObserver {
  TypingWatch(this._store);
  final TaskStore _store;

  TextEditingController? _c;
  String _session = '';
  String _page = '';
  Timer? _wait;

  void start() {
    FocusManager.instance.addListener(_focus);
    WidgetsBinding.instance.addObserver(this);
  }

  void stop() {
    FocusManager.instance.removeListener(_focus);
    WidgetsBinding.instance.removeObserver(this);
    _detach();
  }

  static bool skip(EditableText w) =>
      w.obscureText ||
      w.readOnly ||
      w.keyboardType.index == TextInputType.number.index ||
      w.keyboardType.index == TextInputType.phone.index ||
      w.keyboardType.index == TextInputType.visiblePassword.index;

  void _focus() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    final state = ctx?.findAncestorStateOfType<EditableTextState>();
    final c =
        state == null ||
            skip(state.widget) ||
            ctx?.findAncestorWidgetOfExactType<NoTypingNet>() != null
        ? null
        : state.widget.controller;
    if (identical(c, _c)) return;
    _detach();
    if (c == null) return;
    _c = c;
    _session = '${_store.now.microsecondsSinceEpoch}';
    _page = bugScreenName.value;
    c.addListener(_changed);
  }

  /// Under `flutter test` no timer (tests end with none pending): kept
  /// when the box loses focus instead.
  static final _testing = Platform.environment.containsKey('FLUTTER_TEST');

  void _changed() {
    if (_testing) return;
    _wait?.cancel();
    _wait = Timer(const Duration(seconds: 1), _keep);
  }

  void _keep() {
    final c = _c;
    if (c == null) return;
    unawaited(TypingNet(_store).keep(_session, c.text, page: _page));
  }

  void _detach() {
    if (_testing || (_wait?.isActive ?? false)) {
      _wait?.cancel();
      _keep();
    }
    try {
      _c?.removeListener(_changed);
    } catch (_) {
      // Already disposed with its page: nothing to remove.
    }
    _c = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      if (_wait?.isActive ?? false) {
        _wait!.cancel();
        _keep();
      }
    }
  }
}

/// Build 332: nothing typed under this (the Vault) is ever kept by the
/// safety net.
class NoTypingNet extends StatelessWidget {
  const NoTypingNet({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}
