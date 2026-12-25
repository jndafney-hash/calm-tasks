import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/saved_lines.dart';
import '../../platform/links.dart';
import '../store_scope.dart';
import '../widgets/keep_place.dart' show Draft;

const jokeColor = Color(0xFFF08A24);
const quoteColor = Color(0xFF7A5CE0);

/// Build 332: the pinned Jokes & Quotes spot at the top of Notes, with a
/// peek at the newest two. With a search, only if something matches.
class JokesQuotesTile extends StatelessWidget {
  const JokesQuotesTile({super.key, this.query = ''});
  final String query;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final saved = SavedLines(store);
    final all = query.trim().isEmpty ? saved.all : saved.find(query);
    if (query.trim().isNotEmpty && all.isEmpty) return const SizedBox.shrink();
    final jokes = all.where((x) => x.isJoke).length;
    final quotes = all.length - jokes;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Material(
        key: const ValueKey('jokes-quotes-tile'),
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        color: scheme.surfaceContainerLowest,
        child: InkWell(
          onTap: () => Navigator.of(context).push(JokesQuotesScreen.route()),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: jokeColor.withValues(alpha: 0.35)),
              gradient: LinearGradient(
                colors: [
                  jokeColor.withValues(alpha: 0.10),
                  quoteColor.withValues(alpha: 0.08),
                ],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text('😄❝', style: TextStyle(fontSize: 18)),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Jokes & Quotes',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      '$jokes ${jokes == 1 ? 'joke' : 'jokes'} · '
                      '$quotes ${quotes == 1 ? 'quote' : 'quotes'}',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded),
                  ],
                ),
                if (all.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Tap 🔖 Save on Today\'s joke or quote, or add your own.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                for (final x in all.take(2))
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      x.isJoke ? x.text : '“${x.text}”',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: x.isJoke ? jokeColor : quoteColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class JokesQuotesScreen extends StatefulWidget {
  const JokesQuotesScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const JokesQuotesScreen());

  @override
  State<JokesQuotesScreen> createState() => _JokesQuotesScreenState();
}

class _JokesQuotesScreenState extends State<JokesQuotesScreen> {
  String? _kind;
  final _open = <String>{};

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final saved = SavedLines(store);
    final all = saved.all;
    final shown = [
      for (final x in all)
        if (_kind == null || x.kind == _kind) x,
    ];
    final scheme = Theme.of(context).colorScheme;
    Widget chip(String label, String? k) => Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        key: ValueKey('jq-filter-${k ?? 'all'}'),
        showCheckmark: false,
        shape: const StadiumBorder(),
        selected: _kind == k,
        label: Text(label),
        onSelected: (_) => setState(() => _kind = k),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Jokes & Quotes')),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('jq-add'),
        onPressed: () => editSavedLine(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add a joke or quote'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        children: [
          Row(
            children: [
              chip('All ${all.length}', null),
              chip('Jokes ${all.where((x) => x.isJoke).length}', 'j'),
              chip('Quotes ${all.where((x) => !x.isJoke).length}', 'q'),
            ],
          ),
          const SizedBox(height: 8),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 40),
              child: Text(
                'Nothing saved yet. Tap 🔖 Save on Today\'s joke or quote, '
                'or add your own.',
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ),
          for (final x in shown) _card(context, saved, x),
          const SizedBox(height: 6),
          Text(
            'Hold one to share, copy, edit or delete.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _card(BuildContext context, SavedLines saved, SavedLine x) {
    final scheme = Theme.of(context).colorScheme;
    final color = x.isJoke ? jokeColor : quoteColor;
    final open = _open.contains(x.id);
    final day = '${_months[x.at.month - 1]} ${x.at.day}';
    return Card(
      key: ValueKey('jq-${x.id}'),
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: color.withValues(alpha: 0.35)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: x.isJoke && x.more.isNotEmpty
            ? () => setState(() => open ? _open.remove(x.id) : _open.add(x.id))
            : null,
        onLongPress: () => _menu(context, saved, x),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                x.isJoke ? x.text : '“${x.text}”',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  fontStyle: x.isJoke ? null : FontStyle.italic,
                ),
              ),
              if (x.isJoke && x.more.isNotEmpty)
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: Text(
                    open ? x.more : 'Tap for the punchline',
                    key: ValueKey(open),
                    style: TextStyle(
                      fontSize: open ? 15 : 12.5,
                      fontWeight: open ? FontWeight.w800 : FontWeight.w500,
                      color: open ? color : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              if (!x.isJoke && (x.more.isNotEmpty || x.source.isNotEmpty))
                Text(
                  '— ${[x.more, x.source].where((s) => s.isNotEmpty).join(', ')}',
                  style: TextStyle(color: color, fontWeight: FontWeight.w700),
                ),
              const SizedBox(height: 6),
              Text(
                [
                  x.mine
                      ? 'Added by you'
                      : '${x.isJoke ? 'Joke' : 'Quote'} of the day · $day',
                  for (final t in x.tags) '#$t',
                ].join('  '),
                style: TextStyle(
                  fontSize: 11.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _menu(
    BuildContext context,
    SavedLines saved,
    SavedLine x,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final what = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (s) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (k, icon, label) in [
              ('share', Icons.ios_share_rounded, 'Share'),
              ('copy', Icons.copy_rounded, 'Copy'),
              ('edit', Icons.edit_rounded, 'Edit'),
              ('delete', Icons.delete_outline_rounded, 'Delete'),
            ])
              ListTile(
                key: ValueKey('jq-menu-$k'),
                leading: Icon(icon),
                title: Text(label),
                onTap: () => Navigator.pop(s, k),
              ),
          ],
        ),
      ),
    );
    if (!context.mounted) return;
    switch (what) {
      case 'share':
        await Links.share(x.plain);
      case 'copy':
        await Clipboard.setData(ClipboardData(text: x.plain));
        messenger.showSnackBar(const SnackBar(content: Text('Copied')));
      case 'edit':
        await editSavedLine(context, existing: x);
      case 'delete':
        await saved.remove(x.id);
        messenger.showSnackBar(
          SnackBar(
            content: Text('${x.isJoke ? 'Joke' : 'Quote'} deleted'),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () => saved.putBack(x),
            ),
          ),
        );
    }
  }
}

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// Add (or edit) a joke or a quote of your own.
Future<void> editSavedLine(BuildContext context, {SavedLine? existing}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _LineEditor(existing: existing),
    );

class _LineEditor extends StatefulWidget {
  const _LineEditor({this.existing});
  final SavedLine? existing;

  @override
  State<_LineEditor> createState() => _LineEditorState();
}

class _LineEditorState extends State<_LineEditor> {
  late String _kind = widget.existing?.kind ?? 'j';
  late final _text = TextEditingController(text: widget.existing?.text);
  late final _more = TextEditingController(text: widget.existing?.more);
  late final _source = TextEditingController(text: widget.existing?.source);
  late final _tags = TextEditingController(
    text: widget.existing?.tags.map((t) => '#$t').join(' '),
  );
  late final List<Draft> _drafts = [
    if (widget.existing == null)
      for (final (k, c) in [
        ('lines.text', _text),
        ('lines.more', _more),
        ('lines.source', _source),
      ])
        Draft.of(context, k, c),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _drafts;
  }

  @override
  void dispose() {
    for (final d in _drafts) {
      d.dispose();
    }
    _text.dispose();
    _more.dispose();
    _source.dispose();
    _tags.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    final store = StoreScope.read(context);
    final saved = SavedLines(store);
    final tags = [
      for (final w in _tags.text.split(RegExp(r'[\s,]+')))
        if (w.replaceFirst('#', '').trim().isNotEmpty)
          w.replaceFirst('#', '').trim().toLowerCase(),
    ];
    final e = widget.existing;
    if (e != null) {
      await saved.put(
        e.copyWith(
          kind: _kind,
          text: t,
          more: _more.text.trim(),
          source: _kind == 'q' ? _source.text.trim() : '',
          tags: tags,
        ),
      );
    } else {
      await saved.add(
        SavedLine(
          id: 'm${store.now.microsecondsSinceEpoch}',
          kind: _kind,
          text: t,
          more: _more.text.trim(),
          source: _kind == 'q' ? _source.text.trim() : '',
          tags: tags,
          at: store.now,
          mine: true,
        ),
      );
    }
    for (final d in _drafts) {
      d.sent();
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final joke = _kind == 'j';
    return Padding(
      padding: EdgeInsets.fromLTRB(
        18,
        0,
        18,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.existing == null ? 'Add' : 'Edit',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'j', label: Text('😄 Joke')),
              ButtonSegment(value: 'q', label: Text('❝ Quote')),
            ],
            selected: {_kind},
            onSelectionChanged: (v) => setState(() => _kind = v.first),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const ValueKey('jq-text'),
            controller: _text,
            minLines: 1,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: joke ? 'Setup (e.g. Why did the…)' : 'The quote',
            ),
          ),
          TextField(
            key: const ValueKey('jq-more'),
            controller: _more,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: joke ? 'Punchline (optional)' : 'Who said it',
            ),
          ),
          if (!joke)
            TextField(
              key: const ValueKey('jq-source'),
              controller: _source,
              decoration: const InputDecoration(
                labelText: 'Source (book, film… optional)',
              ),
            ),
          TextField(
            key: const ValueKey('jq-tags'),
            controller: _tags,
            decoration: const InputDecoration(labelText: '#tags'),
          ),
          const SizedBox(height: 12),
          FilledButton(
            key: const ValueKey('jq-save'),
            onPressed: _save,
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}
