import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../data/task_store.dart';
import 'store_scope.dart';

/// Build 306: voice typing. Tap a mic, talk, and the words land in the
/// text box as you speak. Android's own speech recognizer does the work
/// (on the phone when it can); nothing is recorded or kept by us.
abstract class VoiceEngine {
  /// Starts listening; false if speech can't be used here.
  Future<bool> start({
    required void Function(String words, bool done) onWords,
    required void Function() onEnd,
    void Function(double level)? onLevel,
    bool onDevice = true,
  });
  Future<void> stop();
}

class _SpeechEngine implements VoiceEngine {
  final _s = SpeechToText();
  void Function()? _end;

  @override
  Future<bool> start({
    required void Function(String words, bool done) onWords,
    required void Function() onEnd,
    void Function(double level)? onLevel,
    bool onDevice = true,
  }) async {
    if (!Platform.isAndroid && !Platform.isIOS) return false;
    _end = onEnd;
    try {
      final ok = await _s.initialize(
        onStatus: (st) {
          if (st == 'done' || st == 'notListening') _end?.call();
        },
        onError: (_) => _end?.call(),
      );
      if (!ok) return false;
      Future<void> go(bool local) => _s.listen(
        onResult: (r) => onWords(r.recognizedWords, r.finalResult),
        onSoundLevelChange: onLevel,
        listenOptions: SpeechListenOptions(
          partialResults: true,
          onDevice: local,
          listenMode: ListenMode.dictation,
          autoPunctuation: true,
          pauseFor: const Duration(seconds: 4),
          listenFor: const Duration(minutes: 2),
        ),
      );
      try {
        await go(onDevice);
      } catch (_) {
        // No on-device model for this language: the phone's normal one.
        if (!onDevice) rethrow;
        await go(false);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _s.stop();
    } catch (_) {}
  }
}

/// The one engine (tests swap in a fake).
VoiceEngine voiceEngine = _SpeechEngine();

/// Settings › Voice typing (pref `voice.on`, default on) and "On this
/// phone only" (pref `voice.local`, default on).
bool voiceOn(TaskStore store) => store.pref('voice.on') != 'off';
bool voiceLocal(TaskStore store) => store.pref('voice.local') != 'off';

/// Puts spoken [words] after [base] (the text before you started), with a
/// space or a new sentence as needed.
String joinSpoken(String base, String words) {
  final w = words.trim();
  if (w.isEmpty) return base;
  if (base.trim().isEmpty) return '${w[0].toUpperCase()}${w.substring(1)}';
  final b = base.trimRight();
  final ends = RegExp(r'[.!?]$').hasMatch(b);
  final first = ends ? '${w[0].toUpperCase()}${w.substring(1)}' : w;
  return '$b $first';
}

/// A mic for [controller]: tap to talk, tap again to stop. While it
/// listens it pulses with your voice. [big] is the round gradient one
/// (bug reports); otherwise a small one for a text box's end.
class MicButton extends StatefulWidget {
  const MicButton({
    super.key,
    required this.controller,
    this.big = false,
    this.onListening,
    this.onChanged,
  });
  final TextEditingController controller;
  final bool big;

  /// Told when listening starts and stops (e.g. to show live words).
  final ValueChanged<bool>? onListening;

  /// After each change it makes to the text.
  final ValueChanged<String>? onChanged;

  @override
  State<MicButton> createState() => _MicButtonState();
}

class _MicButtonState extends State<MicButton>
    with SingleTickerProviderStateMixin {
  var _on = false;
  var _level = 0.0;
  String _base = '';
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void dispose() {
    if (_on) unawaited(voiceEngine.stop());
    _pulse.dispose();
    super.dispose();
  }

  void _set(bool on) {
    if (!mounted || on == _on) return;
    setState(() => _on = on);
    widget.onListening?.call(on);
    if (on && !Platform.environment.containsKey('FLUTTER_TEST')) {
      _pulse.repeat(reverse: true);
    } else {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  Future<void> _tap() async {
    if (_on) {
      await voiceEngine.stop();
      _set(false);
      return;
    }
    final store = StoreScope.read(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    _base = widget.controller.text;
    _set(true);
    final ok = await voiceEngine.start(
      onDevice: voiceLocal(store),
      onWords: (w, done) {
        if (!mounted) return;
        final t = joinSpoken(_base, w);
        widget.controller.value = TextEditingValue(
          text: t,
          selection: TextSelection.collapsed(offset: t.length),
        );
        widget.onChanged?.call(t);
        if (done) {
          _base = t;
          _set(false);
        }
      },
      onEnd: () => _set(false),
      onLevel: (l) {
        if (mounted) setState(() => _level = ((l + 2) / 12).clamp(0, 1));
      },
    );
    if (!ok) {
      _set(false);
      messenger?.showSnackBar(
        const SnackBar(
          content: Text(
            'Voice typing needs the microphone and Android’s speech '
            'recognition (Speech Services by Google).',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final size = widget.big ? 52.0 : 36.0;
    const warm = [Color(0xFFFF6F91), Color(0xFFFF9A5A)];
    return Semantics(
      button: true,
      label: _on ? 'Stop voice typing' : 'Voice typing',
      child: GestureDetector(
        key: const ValueKey('mic'),
        onTap: _tap,
        child: AnimatedBuilder(
          animation: _pulse,
          builder: (context, child) {
            final p = _on ? 0.5 + 0.5 * _pulse.value : 0.0;
            return Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: widget.big || _on
                    ? const LinearGradient(colors: warm)
                    : null,
                color: widget.big || _on ? null : scheme.secondaryContainer,
                boxShadow: [
                  if (widget.big)
                    BoxShadow(
                      color: warm.first.withValues(alpha: 0.45),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  if (_on)
                    BoxShadow(
                      color: warm.first.withValues(alpha: 0.25),
                      spreadRadius: 4 + 8 * p + 6 * _level,
                    ),
                ],
              ),
              child: child,
            );
          },
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: Icon(
              _on ? Icons.stop_rounded : Icons.mic_rounded,
              key: ValueKey(_on),
              size: widget.big ? 26 : 20,
              color: widget.big || _on
                  ? Colors.white
                  : scheme.onSecondaryContainer,
            ),
          ),
        ),
      ),
    );
  }
}

/// A small mic for the end of a text box, or nothing when voice typing
/// is off in Settings.
Widget? micSuffix(BuildContext context, TextEditingController controller) {
  if (!voiceOn(StoreScope.of(context))) return null;
  return Padding(
    padding: const EdgeInsets.all(6),
    child: MicButton(controller: controller),
  );
}
