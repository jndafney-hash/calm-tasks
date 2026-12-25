import 'dart:async';

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/vibe.dart';
import '../../data/vibe_sync.dart';
import '../../platform/links.dart';
import '../store_scope.dart';
import '../widgets/copy_text.dart';

/// Claude is waiting on an answer (build 219), with a hand. Build 318:
/// questions are orange and renders to review are blue.
const askColor = Color(0xFFF08A24);
const renderColor = Color(0xFF4A8FE7);

/// Claude asked this project something and is waiting.
bool asksYou(BuildContext context, int listId) =>
    VibeSync.of(StoreScope.of(context)).stateOf(listId)?.kind ==
    VibeKind.question;

/// Straight to the question: the project's Claude chat (copies the
/// question first if there's no chat link to open).
Future<void> answerQuestion(BuildContext context, int listId) async {
  final sync = VibeSync.of(StoreScope.read(context));
  watchForAnswer(sync, listId);
  final session = sync.sessionOf(listId);
  final q = sync.stateOf(listId)?.text ?? '';
  // Build 318: answered = the box and hand go away right away.
  unawaited(sync.markAnswered(listId));
  if (session.isEmpty) {
    await copyText(context, q, what: 'the question');
    await Links.open(Uri.parse('https://claude.ai/code'));
    return;
  }
  final ok = await Links.open(Uri.parse(session));
  if (!ok && context.mounted) {
    await copyText(context, session, what: 'the chat link');
  }
}

final _watching = <int, Timer>{};

/// After you go to answer: check that project every 20 s for 5 min, so
/// the blue hand goes back to its usual color soon after Claude carries
/// on (instead of at the next 15-minute sync).
/// [untilChange] false (a render answer): keep checking the 5 minutes.
void watchForAnswer(VibeSync sync, int listId, {bool untilChange = true}) {
  _watching.remove(listId)?.cancel();
  var left = 15;
  _watching[listId] = Timer.periodic(const Duration(seconds: 20), (t) async {
    left--;
    try {
      await sync.liveCheck(listId);
    } catch (_) {}
    if (left <= 0 ||
        (untilChange && sync.stateOf(listId)?.kind != VibeKind.question)) {
      t.cancel();
      _watching.remove(listId);
    }
  });
}

/// A little hand that waves hello when it shows up (and when tapped),
/// then rests: no endless animation.
class WavingHand extends StatefulWidget {
  const WavingHand({super.key, this.size = 18, this.color = askColor});
  final double size;
  final Color color;

  /// Waves only once in tests, so they settle.
  @override
  State<WavingHand> createState() => WavingHandState();
}

class WavingHandState extends State<WavingHand>
    with SingleTickerProviderStateMixin {
  late final _wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..forward();

  void wave() => _wave.forward(from: 0);

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _wave,
    builder: (context, child) {
      final t = _wave.value;
      // Three wiggles that fade out, pivoting at the wrist.
      final a = math.sin(t * math.pi * 6) * 0.45 * (1 - t);
      return Transform.rotate(
        angle: a,
        alignment: Alignment.bottomCenter,
        child: child,
      );
    },
    child: Icon(
      Icons.back_hand_rounded,
      size: widget.size,
      color: widget.color,
    ),
  );
}

/// The hand in a little blue badge (on a logo, or the status dot).
class HandBadge extends StatelessWidget {
  const HandBadge({super.key, this.size = 24, this.color = askColor});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(
        color: Theme.of(context).colorScheme.surface,
        width: 2.5,
      ),
      boxShadow: [
        BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 6),
      ],
    ),
    alignment: Alignment.center,
    child: WavingHand(size: size * 0.5, color: Colors.white),
  );
}

/// "Claude has a question": the question itself, when it came in, and
/// Answer it (opens that chat) + Copy. [dense]: the Today card's.
class QuestionBox extends StatelessWidget {
  const QuestionBox({super.key, required this.listId, this.dense = false});
  final int listId;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final sync = VibeSync.of(store);
    final st = sync.stateOf(listId);
    if (st?.kind != VibeKind.question) return const SizedBox.shrink();
    final at = sync.snapshotOf(listId)?.note?.updated;
    final ago = at == null ? '' : _ago(store.now.difference(at.toLocal()));
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? const Color(0xFFFFC48A) : const Color(0xFFB25E00);
    return Container(
      key: ValueKey('question-$listId'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 8),
      decoration: BoxDecoration(
        color: askColor.withValues(alpha: dark ? 0.18 : 0.12),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: askColor.withValues(alpha: 0.45), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              WavingHand(size: dense ? 17 : 19, color: ink),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  dense ? 'Claude has a question' : 'Claude asked',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: dense ? 14 : 15,
                    color: ink,
                  ),
                ),
              ),
              if (ago.isNotEmpty)
                Text(
                  ago,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: ink.withValues(alpha: 0.8),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            st!.text,
            key: ValueKey('question-text-$listId'),
            maxLines: dense ? 4 : null,
            overflow: dense ? TextOverflow.ellipsis : null,
            style: const TextStyle(fontSize: 14, height: 1.35),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                key: ValueKey('question-answer-$listId'),
                style: FilledButton.styleFrom(backgroundColor: askColor),
                onPressed: () => answerQuestion(context, listId),
                icon: const Icon(Icons.forum_rounded, size: 18),
                label: Text(dense ? 'Answer it' : 'Answer in Claude'),
              ),
              TextButton(
                key: ValueKey('question-copy-$listId'),
                style: TextButton.styleFrom(foregroundColor: ink),
                onPressed: () =>
                    copyText(context, st.text, what: 'the question'),
                child: Text(dense ? 'Copy' : 'Copy question'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _ago(Duration d) {
    if (d.isNegative || d.inMinutes < 1) return 'just now';
    if (d.inMinutes < 60) return '${d.inMinutes} min ago';
    if (d.inHours < 24) return '${d.inHours} h ago';
    final days = d.inDays;
    return days == 1 ? 'yesterday' : '$days days ago';
  }
}
