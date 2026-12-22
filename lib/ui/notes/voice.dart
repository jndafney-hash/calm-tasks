import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:record/record.dart';

import '../../core/notes.dart';
import '../../platform/file_vault.dart';

/// Records a voice note into the notes' audio folder. Returns it as an
/// attachment, or null if cancelled or the microphone isn't allowed.
Future<NoteAttachment?> recordVoice(BuildContext context) async {
  final rec = AudioRecorder();
  final messenger = ScaffoldMessenger.of(context);
  if (!await rec.hasPermission()) {
    await rec.dispose();
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          'Calm Tasks needs the microphone for voice notes. '
          'Allow it in the phone\'s settings.',
        ),
      ),
    );
    return null;
  }
  final path = await FileVault().newNoteFile('note_audio', '.m4a');
  if (!context.mounted) {
    await rec.dispose();
    return null;
  }
  final result = await showModalBottomSheet<NoteAttachment>(
    context: context,
    isDismissible: false,
    enableDrag: false,
    builder: (_) => _RecorderSheet(rec: rec, path: path),
  );
  await rec.dispose();
  if (result == null) {
    try {
      final f = File(path);
      if (f.existsSync()) f.deleteSync();
    } catch (_) {}
  }
  return result;
}

class _RecorderSheet extends StatefulWidget {
  const _RecorderSheet({required this.rec, required this.path});

  final AudioRecorder rec;
  final String path;

  @override
  State<_RecorderSheet> createState() => _RecorderSheetState();
}

class _RecorderSheetState extends State<_RecorderSheet> {
  final _clock = Stopwatch();
  Timer? _tick;
  StreamSubscription<Amplitude>? _amp;
  final _levels = <double>[];
  var _paused = false;
  var _failed = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      await widget.rec.start(
        const RecordConfig(numChannels: 1, bitRate: 96000),
        path: widget.path,
      );
    } catch (e) {
      debugPrint('record failed: $e');
      if (mounted) setState(() => _failed = true);
      return;
    }
    _clock.start();
    _tick = Timer.periodic(
      const Duration(milliseconds: 200),
      (_) => setState(() {}),
    );
    _amp = widget.rec
        .onAmplitudeChanged(const Duration(milliseconds: 90))
        .listen((a) {
          // dBFS (-60 quiet … 0 loud) to 0–1.
          final v = ((a.current + 55) / 55).clamp(0.04, 1.0);
          setState(() {
            _levels.add(v);
            if (_levels.length > 60) _levels.removeAt(0);
          });
        });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _amp?.cancel();
    super.dispose();
  }

  Future<void> _pause() async {
    if (_paused) {
      await widget.rec.resume();
      _clock.start();
    } else {
      await widget.rec.pause();
      _clock.stop();
    }
    setState(() => _paused = !_paused);
  }

  Future<void> _done() async {
    _clock.stop();
    final nav = Navigator.of(context);
    final path = await widget.rec.stop();
    nav.pop(
      path == null
          ? null
          : NoteAttachment(
              type: NoteAttachment.audio,
              path: widget.path,
              ms: _clock.elapsedMilliseconds,
            ),
    );
  }

  Future<void> _cancel() async {
    final nav = Navigator.of(context);
    await widget.rec.cancel();
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _failed
                  ? 'Couldn\'t start recording'
                  : _paused
                  ? 'Paused'
                  : 'Recording',
              style: text.titleMedium?.copyWith(
                color: _paused || _failed
                    ? scheme.onSurfaceVariant
                    : scheme.error,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              formatClock(_clock.elapsed),
              style: const TextStyle(
                fontFamily: 'Manrope',
                fontSize: 44,
                fontWeight: FontWeight.w800,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 56,
              child: CustomPaint(
                size: const Size(double.infinity, 56),
                painter: _LevelsPainter(_levels, scheme.primary),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton(
                  tooltip: 'Cancel',
                  iconSize: 28,
                  onPressed: _cancel,
                  icon: const Icon(Icons.close_rounded),
                ),
                IconButton.filled(
                  tooltip: 'Done',
                  iconSize: 36,
                  style: IconButton.styleFrom(minimumSize: const Size(72, 72)),
                  onPressed: _failed ? null : _done,
                  icon: const Icon(Icons.check_rounded),
                ),
                IconButton(
                  tooltip: _paused ? 'Resume' : 'Pause',
                  iconSize: 28,
                  onPressed: _failed ? null : _pause,
                  icon: Icon(_paused ? Icons.mic_rounded : Icons.pause_rounded),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LevelsPainter extends CustomPainter {
  _LevelsPainter(this.levels, this.color);

  final List<double> levels;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const n = 60;
    final gap = size.width / n;
    final p = Paint()
      ..color = color
      ..strokeWidth = math.max(2, gap * 0.55)
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < levels.length; i++) {
      final x = size.width - (levels.length - i) * gap + gap / 2;
      final h = levels[i] * size.height;
      canvas.drawLine(
        Offset(x, size.height / 2 - h / 2),
        Offset(x, size.height / 2 + h / 2),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_LevelsPainter o) => true;
}

/// A voice note inside a note: play / pause, a bar to jump around, the
/// time. Only one plays at a time.
class VoicePlayer extends StatefulWidget {
  const VoicePlayer({super.key, required this.clip, this.onRemove});

  final NoteAttachment clip;
  final VoidCallback? onRemove;

  @override
  State<VoicePlayer> createState() => _VoicePlayerState();
}

class _VoicePlayerState extends State<VoicePlayer> {
  static _VoicePlayerState? _playing;

  AudioPlayer? _player;
  var _pos = Duration.zero;
  late var _len = Duration(milliseconds: widget.clip.ms);
  var _on = false;
  final _subs = <StreamSubscription<Object?>>[];

  Future<AudioPlayer?> _ready() async {
    if (_player != null) return _player;
    if (!File(widget.clip.path).existsSync()) return null;
    final p = AudioPlayer();
    try {
      final d = await p.setFilePath(widget.clip.path);
      if (d != null && mounted) setState(() => _len = d);
    } catch (e) {
      debugPrint('voice note load failed: $e');
      await p.dispose();
      return null;
    }
    _subs
      ..add(
        p.positionStream.listen((d) {
          if (mounted) setState(() => _pos = d);
        }),
      )
      ..add(
        p.playerStateStream.listen((s) {
          if (!mounted) return;
          if (s.processingState == ProcessingState.completed) {
            p.pause();
            p.seek(Duration.zero);
          }
          setState(
            () => _on =
                s.playing && s.processingState != ProcessingState.completed,
          );
        }),
      );
    _player = p;
    return p;
  }

  Future<void> _toggle() async {
    final p = await _ready();
    if (p == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('This recording can\'t be played')),
        );
      }
      return;
    }
    if (p.playing) {
      await p.pause();
    } else {
      if (!identical(_playing, this)) await _playing?._player?.pause();
      _playing = this;
      unawaited(p.play());
    }
  }

  @override
  void dispose() {
    if (identical(_playing, this)) _playing = null;
    for (final s in _subs) {
      s.cancel();
    }
    _player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final len = _len.inMilliseconds <= 0 ? const Duration(seconds: 1) : _len;
    final frac = (_pos.inMilliseconds / len.inMilliseconds).clamp(0.0, 1.0);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.fromLTRB(6, 6, 4, 6),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Row(
        children: [
          IconButton.filled(
            tooltip: _on ? 'Pause' : 'Play voice note',
            onPressed: _toggle,
            icon: Icon(_on ? Icons.pause_rounded : Icons.play_arrow_rounded),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: SliderComponentShape.noOverlay,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Slider(
                  value: frac,
                  onChanged: (v) async {
                    final p = await _ready();
                    await p?.seek(len * v);
                  },
                ),
              ),
            ),
          ),
          Text(
            _on || _pos > Duration.zero ? formatClock(_pos) : formatClock(len),
            style: text.labelMedium?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (widget.onRemove != null)
            PopupMenuButton<String>(
              tooltip: 'Voice note options',
              icon: const Icon(Icons.more_vert_rounded, size: 20),
              onSelected: (_) => widget.onRemove!(),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'remove', child: Text('Remove from note')),
              ],
            )
          else
            const SizedBox(width: 12),
        ],
      ),
    );
  }
}
