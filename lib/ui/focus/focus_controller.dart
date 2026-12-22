import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';

import '../../core/focus.dart';
import '../../data/task_store.dart';

/// Runs the focus timer: one for the whole app. The run is saved in prefs
/// (`focus_run`), so closing the app doesn't lose it; on the way back,
/// time that passed is caught up (a finished focus is still counted).
class FocusController extends ChangeNotifier {
  FocusController(this._store) {
    _run = FocusRun.parse(_store.pref('focus_run'));
    final plan = _store.pref('focus_plan')?.split('/');
    if (plan != null && plan.length == 2) {
      final f = int.tryParse(plan[0]), r = int.tryParse(plan[1]);
      if (f != null && r != null) this.plan = FocusPlan(f, r);
    }
    catchUp();
  }

  static final _forStore = Expando<FocusController>();

  /// The one timer for [store] (made on first use, never thrown away).
  static FocusController of(TaskStore store) =>
      _forStore[store] ??= FocusController(store);

  static const _channel = MethodChannel('calm_tasks/focus');

  final TaskStore _store;
  FocusRun? _run;

  /// The plan the next Start uses (remembered).
  var plan = FocusPlan.presets.first;

  /// After a break ends: the next round waits for Start. Also set when a
  /// run finished while the app was closed.
  String? message;

  /// The task chosen for the next Start (the running one's otherwise).
  int? nextTaskId;

  FocusRun? get run => _run;
  bool get active => _run != null;
  DateTime get _now => _store.now;

  Duration get left => _run?.left(_now) ?? Duration(minutes: plan.focus);
  double get progress => _run?.progress(_now) ?? 0;

  Future<void> _save() async {
    await _store.setPref('focus_run', _run?.toJson() ?? '');
    notifyListeners();
  }

  /// Called every second by whatever shows the timer (FocusTicker).
  void tick() {
    if (_run == null || _run!.paused) return;
    if (_run!.over(_now)) {
      catchUp();
    } else {
      notifyListeners();
    }
  }

  /// Moves past phases that ended (while away, or just now).
  Future<void> catchUp() async {
    final r = _run;
    if (r == null || r.paused || !r.over(_now)) return;
    final endedAt = r.end!;
    if (r.phase == FocusPhase.focus) {
      await _store.addFocus(
        startedAt: r.phaseStart,
        minutes: r.plan.focus,
        taskId: r.taskId,
      );
      final rest = r.next(endedAt);
      if (rest.over(_now)) {
        // The break ended too while away.
        _run = null;
        message = 'Round ${r.round} done · ${r.plan.focus} min focused';
        unawaited(_stopNative());
      } else {
        _run = rest;
        message = null;
        HapticFeedback.heavyImpact();
        unawaited(_showNative());
      }
    } else {
      _run = null;
      message = 'Break’s over · ready for round ${r.round + 1}?';
      nextTaskId = r.taskId;
      HapticFeedback.heavyImpact();
      unawaited(_stopNative());
    }
    await _save();
  }

  /// Picks the task for the next Start.
  void chooseTask(int? taskId) {
    nextTaskId = taskId;
    message = null;
    notifyListeners();
  }

  Future<void> start({int? taskId}) async {
    final id = taskId ?? nextTaskId;
    _run = FocusRun.start(plan, _now, taskId: id);
    nextTaskId = id;
    message = null;
    await _store.setPref('focus_plan', '${plan.focus}/${plan.rest}');
    await _save();
    unawaited(_showNative());
  }

  Future<void> pause() async {
    final r = _run;
    if (r == null) return;
    _run = r.pause(_now);
    await _save();
    unawaited(_showNative());
  }

  Future<void> resume() async {
    final r = _run;
    if (r == null) return;
    _run = r.resume(_now);
    await _save();
    unawaited(_showNative());
  }

  /// Ends the run; focus time so far in this round still counts.
  Future<void> stop() async {
    final r = _run;
    if (r == null) return;
    final minutes = r.focused(_now).inMinutes;
    if (r.phase == FocusPhase.focus) {
      await _store.addFocus(
        startedAt: r.phaseStart,
        minutes: minutes,
        taskId: r.taskId,
      );
    }
    _run = null;
    message = minutes > 0 && r.phase == FocusPhase.focus
        ? '$minutes min focused'
        : null;
    nextTaskId = r.taskId;
    await _save();
    unawaited(_stopNative());
  }

  /// Ends the break early.
  Future<void> skipBreak() async {
    final r = _run;
    if (r == null || r.phase != FocusPhase.rest) return;
    _run = r.next(_now);
    await _save();
    unawaited(_showNative());
  }

  String _title(FocusRun r) {
    final task = r.taskId == null ? null : _store.index.task(r.taskId!);
    return r.phase == FocusPhase.focus
        ? 'Focus${task == null ? '' : ': ${task.title}'}'
        : 'Break · round ${r.round} done';
  }

  Future<void> _showNative() async {
    final r = _run;
    if (r == null) return;
    try {
      await _channel.invokeMethod<void>('show', {
        'title': _title(r),
        'endAt': r.end?.millisecondsSinceEpoch,
        'pausedText': 'Paused · ${formatTimer(r.left(_now))} left',
        'doneTitle': r.phase == FocusPhase.focus
            ? 'Focus done · time for a ${r.plan.rest} min break'
            : 'Break’s over',
        'doneText': r.phase == FocusPhase.focus
            ? '${r.plan.focus} min focused. Nice work.'
            : 'Ready for round ${r.round + 1}?',
      });
    } on MissingPluginException {
      // Tests / not Android.
    }
  }

  Future<void> _stopNative() async {
    try {
      await _channel.invokeMethod<void>('stop');
    } on MissingPluginException {
      // Tests / not Android.
    }
  }
}

/// Keeps [controller] ticking while this is on screen.
class FocusTicker extends StatefulWidget {
  const FocusTicker({super.key, required this.controller, required this.child});

  final FocusController controller;
  final Widget child;

  @override
  State<FocusTicker> createState() => _FocusTickerState();
}

class _FocusTickerState extends State<FocusTicker> {
  Timer? _timer;

  void _sync() {
    final want = widget.controller.active && !widget.controller.run!.paused;
    if (want && _timer == null) {
      _timer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => widget.controller.tick(),
      );
    } else if (!want && _timer != null) {
      _timer!.cancel();
      _timer = null;
    }
  }

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_sync);
    _sync();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_sync);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
