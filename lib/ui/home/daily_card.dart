import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/daily_lines.dart';
import '../../data/daily_picks.dart';
import '../../data/saved_lines.dart';
import '../notes/jokes_quotes.dart' show JokesQuotesScreen;
import '../../platform/links.dart';
import '../store_scope.dart';
import '../widgets/bubble_card.dart';

const _jokeColor = Color(0xFFF2A33A);
const _quoteColor = Color(0xFF7E8CE0);

/// Today's dad joke, and with a swipe, today's quote. With [greeting]
/// it lives behind Today's "Good morning": swipe the greeting left for
/// the joke, again for the quote (no card of its own, less scrolling).
/// Tap the joke for the punchline, tap the punchline to hide it again.
/// Share sends the joke, the quote, or both. Thumbs up / down teach it what you like: a thumbs down
/// swaps it straight away and never shows it again. Hold for your
/// favorites.
class DailyCard extends StatefulWidget {
  const DailyCard({super.key, this.greeting});

  /// Shown first, big, as Today's heading.
  final String? greeting;

  /// Off in widget tests (it moves Today's other cards down); its own
  /// tests turn it on.
  static bool enabled = !Platform.environment.containsKey('FLUTTER_TEST');

  @override
  State<DailyCard> createState() => _DailyCardState();
}

/// What was last sent to the share sheet (tests read it).
@visibleForTesting
String? lastShared;

class _DailyCardState extends State<DailyCard> {
  var _side = 0; // index into _pages
  var _revealed = false;
  var _dir = 1; // which way the last swipe went
  double _drag = 0;

  /// 'g' greeting, 'j' joke, 'q' quote.
  List<String> get _pages =>
      widget.greeting == null ? const ['j', 'q'] : const ['g', 'j', 'q'];
  String get _kind => _pages[_side];
  bool get _isJoke => _kind == 'j';

  void _go(int side) {
    side = side.clamp(0, _pages.length - 1);
    if (side == _side) return;
    setState(() {
      _dir = side > _side ? 1 : -1;
      _side = side;
    });
  }

  Future<void> _rate(DailyPicks picks, DailyLine line, int value) async {
    final was = picks.ratings[line.id] ?? 0;
    final next = was == value ? 0 : value;
    final messenger = ScaffoldMessenger.of(context);
    await picks.rate(line.id, next);
    if (next < 0) {
      setState(() => _revealed = false);
      await picks.another(_kind);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            _isJoke
                ? 'Got it: fewer jokes like that one'
                : 'Got it: fewer quotes like that one',
          ),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => picks.rate(line.id, 0),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.greeting;
    final text = Theme.of(context).textTheme;
    if (!DailyCard.enabled) {
      return g == null
          ? const SizedBox.shrink()
          : Text(g, style: text.displaySmall);
    }
    final store = StoreScope.of(context);
    final picks = DailyPicks(store);
    final scheme = Theme.of(context).colorScheme;
    Widget swipe(Widget child) => GestureDetector(
      key: const ValueKey('daily-card'),
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (_) => _drag = 0,
      onHorizontalDragUpdate: (d) => _drag += d.delta.dx,
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (_drag < -40 || v < -250) _go(_side + 1);
        if (_drag > 40 || v > 250) _go(_side - 1);
      },
      onLongPress: () => _favorites(context, picks),
      child: child,
    );
    if (_kind == 'g') {
      // The greeting, with a quiet hint that there's more behind it.
      return swipe(
        TweenAnimationBuilder<double>(
          key: const ValueKey('daily-greeting'),
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutBack,
          builder: (_, t, child) => Opacity(
            opacity: t.clamp(0, 1),
            child: Transform.translate(
              offset: Offset(-24 * (1 - t) * -_dir, 0),
              child: child,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(g!, style: text.displaySmall),
              Row(
                children: [
                  for (final i in [0, 1, 2]) _dot(i, _jokeColor),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      'Swipe for today’s joke and quote',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }
    final line = picks.today(_kind);
    final rating = picks.ratings[line.id] ?? 0;
    final color = _isJoke ? _jokeColor : _quoteColor;
    return Padding(
      padding: g == null
          ? const EdgeInsets.fromLTRB(16, 12, 16, 0)
          : const EdgeInsets.only(top: 4, bottom: 2),
      child: swipe(
        BubbleCard(
          tint: color,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 6, 6),
            child: AnimatedSize(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 280),
                transitionBuilder: (child, a) {
                  final incoming = child.key == ValueKey('$_kind-${line.id}');
                  return FadeTransition(
                    opacity: a,
                    child: SlideTransition(
                      position:
                          Tween(
                            begin: Offset((incoming ? 0.12 : -0.12) * _dir, 0),
                            end: Offset.zero,
                          ).animate(
                            CurvedAnimation(
                              parent: a,
                              curve: Curves.easeOutBack,
                            ),
                          ),
                      child: child,
                    ),
                  );
                },
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.topLeft,
                  children: [...previous, ?current],
                ),
                child: Column(
                  key: ValueKey('$_kind-${line.id}'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          _isJoke
                              ? Icons.sentiment_very_satisfied_rounded
                              : Icons.format_quote_rounded,
                          color: color,
                          size: 20,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _isJoke
                                ? 'DAD JOKE OF THE DAY'
                                : 'QUOTE OF THE DAY',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              letterSpacing: 0.8,
                              fontWeight: FontWeight.w800,
                              color: color,
                            ),
                          ),
                        ),
                        // Which side: tap a dot to switch too.
                        for (final i in [
                          for (var k = 0; k < _pages.length; k++) k,
                        ])
                          _dot(i, color),
                        SaveLineButton(kind: _kind, line: line, color: color),
                        IconButton(
                          key: const ValueKey('daily-share'),
                          tooltip: 'Share',
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            Icons.ios_share_rounded,
                            size: 19,
                            color: color,
                          ),
                          onPressed: () => _share(context, picks),
                        ),
                        IconButton(
                          key: const ValueKey('daily-another'),
                          tooltip: _isJoke ? 'Another joke' : 'Another quote',
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            Icons.shuffle_rounded,
                            size: 19,
                            color: color,
                          ),
                          onPressed: () {
                            setState(() => _revealed = false);
                            picks.another(_kind);
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: _isJoke
                          ? _joke(context, line, color)
                          : _quote(context, line),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _kind == 'j'
                                ? (g == null
                                      ? 'Swipe for a quote'
                                      : 'Swipe: quote ›  ‹ greeting')
                                : 'Swipe back for the joke',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: scheme.onSurfaceVariant.withValues(
                                alpha: 0.8,
                              ),
                            ),
                          ),
                        ),
                        _Thumb(
                          key: const ValueKey('daily-up'),
                          up: true,
                          on: rating > 0,
                          color: color,
                          onTap: () => _rate(picks, line, 1),
                        ),
                        _Thumb(
                          key: const ValueKey('daily-down'),
                          up: false,
                          on: rating < 0,
                          color: color,
                          onTap: () => _rate(picks, line, -1),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _joke(BuildContext context, DailyLine line, Color color) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          line.text,
          style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        if (!_revealed)
          ActionChip(
            key: const ValueKey('daily-reveal'),
            avatar: Icon(Icons.touch_app_rounded, size: 18, color: color),
            label: const Text('Tap for the punchline'),
            side: BorderSide(color: color.withValues(alpha: 0.4)),
            onPressed: () => setState(() => _revealed = true),
          )
        else
          // Pops in once.
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 520),
            curve: Curves.elasticOut,
            builder: (context, t, child) => Transform.scale(
              scale: 0.7 + 0.3 * t,
              alignment: Alignment.centerLeft,
              child: Opacity(opacity: t.clamp(0.0, 1.0), child: child),
            ),
            child: GestureDetector(
              onTap: () => setState(() => _revealed = false),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      line.more,
                      key: const ValueKey('daily-punchline'),
                      style: text.titleMedium?.copyWith(
                        color: color,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('daily-hide'),
                    tooltip: 'Hide the punchline',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.visibility_off_outlined,
                      size: 18,
                      color: color.withValues(alpha: 0.8),
                    ),
                    onPressed: () => setState(() => _revealed = false),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _quote(BuildContext context, DailyLine line) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '“${line.text}”',
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontStyle: FontStyle.italic, height: 1.3),
        ),
        if (line.more.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '— ${line.more}',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ),
      ],
    );
  }

  Widget _dot(int i, Color color) => GestureDetector(
    key: ValueKey('daily-dot-$i'),
    onTap: () => _go(i),
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 8),
      width: i == _side ? 16 : 7,
      height: 7,
      decoration: BoxDecoration(
        color: i == _side ? color : color.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(4),
      ),
    ),
  );

  Future<void> _share(BuildContext context, DailyPicks picks) async {
    final joke = picks.today('j'), quote = picks.today('q');
    final j = '${joke.text}\n${joke.more}';
    final q = '“${quote.text}”${quote.more.isEmpty ? '' : ' — ${quote.more}'}';
    final pick = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (k, icon, label) in [
              ('j', Icons.sentiment_very_satisfied_rounded, 'The joke'),
              ('q', Icons.format_quote_rounded, 'The quote'),
              ('b', Icons.auto_awesome_rounded, 'Both'),
            ])
              ListTile(
                key: ValueKey('daily-share-$k'),
                leading: Icon(icon, color: k == 'q' ? _quoteColor : _jokeColor),
                title: Text(label),
                onTap: () => Navigator.pop(c, k),
              ),
          ],
        ),
      ),
    );
    if (pick == null) return;
    lastShared = switch (pick) {
      'j' => j,
      'q' => q,
      _ => 'Dad joke of the day:\n$j\n\nQuote of the day:\n$q',
    };
    await Links.share(lastShared!);
  }

  Future<void> _favorites(BuildContext context, DailyPicks picks) =>
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (c) => _Favorites(picks: picks),
      );
}

/// A thumb that bounces once when you tap it.
class _Thumb extends StatelessWidget {
  const _Thumb({
    super.key,
    required this.up,
    required this.on,
    required this.color,
    required this.onTap,
  });
  final bool up;
  final bool on;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: up ? 'More like this' : 'Fewer like this',
    visualDensity: VisualDensity.compact,
    onPressed: onTap,
    icon: TweenAnimationBuilder<double>(
      key: ValueKey(on),
      tween: Tween(begin: on ? 0.6 : 1, end: 1),
      duration: const Duration(milliseconds: 420),
      curve: Curves.elasticOut,
      builder: (context, s, child) => Transform.scale(scale: s, child: child),
      child: Icon(
        up
            ? (on ? Icons.thumb_up_alt_rounded : Icons.thumb_up_alt_outlined)
            : (on
                  ? Icons.thumb_down_alt_rounded
                  : Icons.thumb_down_alt_outlined),
        size: 20,
        color: on ? color : Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}

/// Your liked jokes and quotes, and what it has learned you like.
class _Favorites extends StatelessWidget {
  const _Favorites({required this.picks});
  final DailyPicks picks;

  @override
  Widget build(BuildContext context) {
    StoreScope.of(context); // rebuilds when you un-like one
    final jokes = picks.liked('j');
    final quotes = picks.liked('q');
    final scheme = Theme.of(context).colorScheme;
    String taste(List<DailyLine> all, Map<String, String> names) {
      final t = tasteOf(all, picks.ratings);
      final likes = [
        for (final (k, n) in t)
          if (n > 0) names[k] ?? k,
      ];
      final not = [
        for (final (k, n) in t)
          if (n < 0) names[k] ?? k,
      ];
      return [
        if (likes.isNotEmpty) 'More: ${likes.join(', ')}',
        if (not.isNotEmpty) 'Less: ${not.join(', ')}',
      ].join(' · ');
    }

    Widget section(
      String title,
      List<DailyLine> lines,
      bool joke,
      String learned,
    ) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 2),
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        if (learned.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Text(
              learned,
              style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
            ),
          ),
        if (lines.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Text(
              'Give one a thumbs up and it lands here.',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ),
        for (final l in lines)
          ListTile(
            key: ValueKey('fav-${l.id}'),
            title: Text(joke ? l.text : '“${l.text}”'),
            subtitle: l.more.isEmpty
                ? null
                : Text(joke ? l.more : '— ${l.more}'),
            trailing: IconButton(
              tooltip: 'Remove',
              icon: const Icon(Icons.thumb_up_alt_rounded),
              onPressed: () => picks.rate(l.id, 0),
            ),
          ),
      ],
    );

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.92,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          section('Jokes you liked', jokes, true, taste(dadJokes, jokeTags)),
          section(
            'Quotes you liked',
            quotes,
            false,
            taste(dailyQuotes, quoteTags),
          ),
        ],
      ),
    );
  }
}

/// Build 332: 🔖 Save puts today's joke or quote in Notes › Jokes &
/// Quotes; the bookmark pops and turns into ✓. Tap again to unsave.
class SaveLineButton extends StatelessWidget {
  const SaveLineButton({
    super.key,
    required this.kind,
    required this.line,
    required this.color,
  });
  final String kind;
  final DailyLine line;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final saved = SavedLines(store);
    final on = saved.isSaved(line);
    return IconButton(
      key: const ValueKey('daily-save'),
      tooltip: on ? 'Saved · tap to unsave' : 'Save to Jokes & Quotes',
      visualDensity: VisualDensity.compact,
      onPressed: () async {
        final messenger = ScaffoldMessenger.maybeOf(context);
        final nav = Navigator.of(context);
        final now = await saved.toggle(kind, line);
        if (!now) return;
        messenger?.hideCurrentSnackBar();
        messenger?.showSnackBar(
          SnackBar(
            content: const Text('Saved to Jokes & Quotes'),
            action: SnackBarAction(
              label: 'Open',
              onPressed: () => nav.push(JokesQuotesScreen.route()),
            ),
          ),
        );
      },
      icon: TweenAnimationBuilder<double>(
        key: ValueKey(on),
        tween: Tween(begin: on ? 0.5 : 1, end: 1),
        duration: const Duration(milliseconds: 450),
        curve: Curves.elasticOut,
        builder: (context, s, child) => Transform.scale(scale: s, child: child),
        child: Icon(
          on ? Icons.bookmark_added_rounded : Icons.bookmark_add_outlined,
          size: 19,
          color: color,
        ),
      ),
    );
  }
}
