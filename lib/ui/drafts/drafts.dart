import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../settings/test_run_link.dart';

import '../../core/dates.dart';
import '../../data/bug_drafts.dart';
import '../../data/drafts.dart';
import '../../data/typing_net.dart';
import '../../data/task_store.dart';
import '../appointments/appointments.dart';
import '../bugs/bug_page.dart' show BugReportPage;
import '../habits/edit_habit_screen.dart';
import '../settings/test_run_screen.dart';
import '../store_scope.dart';
import '../task/task_detail_screen.dart';
import '../widgets/quick_add_sheet.dart';

/// Draft ids that open filled in, without asking (Continue in the Drafts
/// box). Each is used once.
final draftsToFill = <String>{};

/// A shown "Pick up where you left off?" pop-up.
class DraftOffer {
  DraftOffer._(this._entry);
  OverlayEntry? _entry;

  bool get open => _entry != null;

  /// Takes it away (the editor closed, or an answer was given).
  void close() {
    _entry?.remove();
    _entry = null;
  }
}

/// Shows the small pop-up at the top of the screen, over sheets too.
/// [onYes] fills the text back in; [onNo] (×) keeps it in the Drafts box
/// and starts fresh.
DraftOffer? offerDraft(
  BuildContext context, {
  required String preview,
  required VoidCallback onYes,
  required VoidCallback onNo,
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return null;
  late final DraftOffer offer;
  final entry = OverlayEntry(
    builder: (_) => _OfferCard(
      preview: preview,
      onYes: () {
        offer.close();
        onYes();
      },
      onNo: () {
        offer.close();
        onNo();
      },
    ),
  );
  offer = DraftOffer._(entry);
  overlay.insert(entry);
  return offer;
}

class _OfferCard extends StatelessWidget {
  const _OfferCard({
    required this.preview,
    required this.onYes,
    required this.onNo,
  });
  final String preview;
  final VoidCallback onYes;
  final VoidCallback onNo;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final top = MediaQuery.paddingOf(context).top;
    return Positioned(
      top: top + 10,
      left: 14,
      right: 14,
      child: TweenAnimationBuilder<double>(
        // One bouncy drop-in, then still.
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutBack,
        builder: (context, t, child) => Transform.translate(
          offset: Offset(0, -24 * (1 - t)),
          child: Opacity(opacity: t.clamp(0, 1), child: child),
        ),
        child: Material(
          key: const ValueKey('draft-offer'),
          elevation: 8,
          color: scheme.surfaceContainerHigh,
          shadowColor: Colors.black45,
          borderRadius: BorderRadius.circular(22),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
            child: Row(
              children: [
                Icon(Icons.edit_note_rounded, color: scheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Pick up where you left off?',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        preview,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton(
                  key: const ValueKey('draft-yes'),
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    shape: const StadiumBorder(),
                  ),
                  onPressed: onYes,
                  child: const Text('Yes'),
                ),
                IconButton(
                  key: const ValueKey('draft-no'),
                  tooltip: 'Start fresh (keep it in Drafts)',
                  onPressed: onNo,
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ Drafts box

(Color, IconData) draftStyle(String source) => switch (source) {
  'quick' => (const Color(0xFF4A7FC1), Icons.check_circle_outline_rounded),
  'subtask' => (const Color(0xFF4A7FC1), Icons.subdirectory_arrow_right),
  'appt' => (const Color(0xFFE07B5F), Icons.event_rounded),
  'habit' => (const Color(0xFF2F8FBF), Icons.repeat_rounded),
  'plant' => (const Color(0xFF3F9A5B), Icons.local_florist_outlined),
  'list' => (const Color(0xFF4A7FC1), Icons.format_list_bulleted_rounded),
  'shopping' => (const Color(0xFF0071DC), Icons.shopping_cart_outlined),
  'parcel' => (const Color(0xFF8A6BBE), Icons.local_shipping_outlined),
  'testrun' => (const Color(0xFFCC8A2E), Icons.fact_check_outlined),
  _ => (const Color(0xFF7A7A7A), Icons.edit_note_rounded),
};

/// The Drafts icon for a top bar (like the Trash can's).
class DraftsButton extends StatelessWidget {
  const DraftsButton({super.key, this.tonal = false});
  final bool tonal;

  @override
  Widget build(BuildContext context) {
    void open() => Navigator.of(context).push(DraftsScreen.route());
    const icon = Icon(Icons.edit_note_rounded);
    if (!tonal) {
      return IconButton(
        key: const ValueKey('drafts-button'),
        tooltip: 'Drafts',
        icon: icon,
        onPressed: open,
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return IconButton.filledTonal(
      key: const ValueKey('drafts-button'),
      tooltip: 'Drafts',
      style: IconButton.styleFrom(
        backgroundColor: scheme.surfaceContainerLowest,
        foregroundColor: scheme.primary,
        minimumSize: const Size(48, 48),
      ),
      onPressed: open,
      icon: icon,
    );
  }
}

/// Every draft you set aside, grouped by where it was typed, with
/// filters and search. Continue opens it again, filled in.
class DraftsScreen extends StatefulWidget {
  const DraftsScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const DraftsScreen());

  @override
  State<DraftsScreen> createState() => _DraftsScreenState();
}

class _DraftsScreenState extends State<DraftsScreen> {
  String? _source;
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final box = DraftBox(store);
    final scheme = Theme.of(context).colorScheme;
    final all = box.all;
    final bugs = [
      for (final d in BugDrafts(store).all)
        if (_q.isEmpty || d.title.toLowerCase().contains(_q.toLowerCase())) d,
    ];
    final sources = {for (final d in all) d.source}.toList();
    final shown = [
      for (final d in all)
        if ((_source == null || d.source == _source) &&
            (_q.isEmpty || d.text.toLowerCase().contains(_q.toLowerCase())))
          d,
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Drafts')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          Text(
            'Bug reports you saved for later, and words you set aside with ×.',
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          TextField(
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded),
              hintText: 'Search drafts',
              filled: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(30),
                borderSide: BorderSide.none,
              ),
            ),
            onChanged: (v) => setState(() => _q = v.trim()),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    showCheckmark: false,
                    shape: const StadiumBorder(),
                    selected: _source == null,
                    label: Text('All · ${all.length}'),
                    onSelected: (_) => setState(() => _source = null),
                  ),
                ),
                for (final s in sources)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      key: ValueKey('drafts-filter-$s'),
                      showCheckmark: false,
                      shape: const StadiumBorder(),
                      avatar: Icon(
                        draftStyle(s).$2,
                        size: 16,
                        color: draftStyle(s).$1,
                      ),
                      selected: _source == s,
                      label: Text(
                        '${draftSourceName(s)} · '
                        '${all.where((d) => d.source == s).length}',
                      ),
                      onSelected: (_) =>
                          setState(() => _source = _source == s ? null : s),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          for (final d in bugs) _BugDraftCard(d: d, store: store),
          if (shown.isEmpty && bugs.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 40),
              child: Column(
                children: [
                  Icon(
                    Icons.edit_note_rounded,
                    size: 48,
                    color: scheme.outlineVariant,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    all.isEmpty ? 'No drafts' : 'Nothing matches',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          for (final d in shown) _DraftCard(d: d, box: box, store: store),
          _RecentlyTyped(store: store, q: _q),
          TestRunLink(page: 'Drafts'),
        ],
      ),
    );
  }
}

/// Build 378: a bug report saved for later. Tap to finish it.
class _BugDraftCard extends StatelessWidget {
  const _BugDraftCard({required this.d, required this.store});
  final BugDraft d;
  final TaskStore store;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const color = Color(0xFF2F6BFF);
    final bits = [
      d.change ? 'Change' : 'Bug',
      if (d.section.isNotEmpty) d.section,
      if (d.marks.isNotEmpty)
        '${d.marks.length} mark${d.marks.length == 1 ? '' : 's'}',
      relativeDay(d.at, store.now),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: color.withValues(alpha: 0.08),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: color.withValues(alpha: 0.35)),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          key: ValueKey('bug-draft-${d.id}'),
          leading: const Icon(Icons.bug_report_outlined, color: color),
          title: Text(
            d.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            bits.join(' · '),
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
          onTap: () => Navigator.of(context).push(BugReportPage.resume(d)),
          trailing: IconButton(
            key: ValueKey('bug-draft-delete-${d.id}'),
            tooltip: 'Delete',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              await BugDrafts(store).remove(d.id, quiet: false);
              messenger
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(
                    persist: false,
                    duration: const Duration(seconds: 10),
                    content: const Text('Draft deleted'),
                    action: SnackBarAction(
                      label: 'Undo',
                      onPressed: () =>
                          BugDrafts(store).save(d, quiet: false),
                    ),
                  ),
                );
            },
          ),
        ),
      ),
    );
  }
}

class _DraftCard extends StatelessWidget {
  const _DraftCard({required this.d, required this.box, required this.store});
  final SavedDraft d;
  final DraftBox box;
  final TaskStore store;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (color, icon) = draftStyle(d.source);
    final canOpen = _opener(d.source) != null;
    return Padding(
      key: ValueKey('draft-${d.id}'),
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: color),
                const SizedBox(width: 6),
                Text(
                  draftSourceName(d.source),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
                const Spacer(),
                Text(
                  '${relativeDay(d.at, store.now)} · '
                  '${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(d.at))}',
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                d.text,
                maxLines: 6,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: 'Copy',
                  icon: const Icon(Icons.copy_rounded, size: 20),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: d.text));
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(persist: false, content: Text('Copied')),
                    );
                  },
                ),
                IconButton(
                  tooltip: 'Delete',
                  icon: const Icon(Icons.delete_outline_rounded, size: 20),
                  onPressed: () async {
                    await box.remove(d.id);
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(
                          persist: false,
                          content: const Text('Draft deleted'),
                          action: SnackBarAction(
                            label: 'Undo',
                            onPressed: () => box.putBack(d),
                          ),
                        ),
                      );
                  },
                ),
                if (canOpen)
                  FilledButton.tonalIcon(
                    key: ValueKey('draft-continue-${d.id}'),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () => continueDraft(context, store, d),
                    icon: const Icon(Icons.edit_rounded, size: 18),
                    label: const Text('Continue'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

typedef _Opener = Future<void> Function(BuildContext context);

_Opener? _opener(String source) => switch (source) {
  'quick' => (c) => showQuickAdd(c),
  'task' => (c) => newTask(c, someday: true),
  'appt' => (c) => showAppointmentSheet(c),
  'habit' => (c) => Navigator.of(c).push(EditHabitScreen.route()),
  'testrun' => (c) => Navigator.of(c).push(IdeaEditor.route()),
  _ => null,
};

/// Puts [d]'s words back where they were typed and opens that editor,
/// filled in. The draft leaves the box.
Future<void> continueDraft(
  BuildContext context,
  TaskStore store,
  SavedDraft d,
) async {
  final open = _opener(d.source);
  if (open == null) return;
  for (final e in d.parts.entries) {
    if (e.key.startsWith('newidea_') || e.key.startsWith('case_')) {
      await store.setQuietPref('testrun_draft_${e.key}', e.value);
    } else {
      await store.setQuietPref('draft.${e.key}', e.value);
    }
    draftsToFill.add(e.key);
  }
  await DraftBox(store).remove(d.id);
  if (!context.mounted) return;
  await open(context);
}

/// Build 330: the safety net. Everything you typed lately (20+
/// characters, 7 days), from any box, even ones you sent. Copy puts it
/// on the clipboard to paste back.
class _RecentlyTyped extends StatelessWidget {
  const _RecentlyTyped({required this.store, required this.q});
  final TaskStore store;
  final String q;

  @override
  Widget build(BuildContext context) {
    final net = TypingNet(store);
    final scheme = Theme.of(context).colorScheme;
    final items = [
      for (final t in net.all)
        if (q.isEmpty || t.text.toLowerCase().contains(q.toLowerCase())) t,
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('drafts-recent'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 18),
        Row(
          children: [
            const Text(
              'RECENTLY TYPED',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.7,
              ),
            ),
            const Spacer(),
            TextButton(
              key: const ValueKey('drafts-recent-clear'),
              onPressed: net.clear,
              child: const Text('Clear all'),
            ),
          ],
        ),
        Text(
          'A safety net: anything you typed lately, from any box. Copy it '
          'to paste it back. Kept ${TypingNet.keepDays} days.',
          style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        for (final t in items)
          Card(
            key: ValueKey('drafts-recent-${t.id}'),
            margin: const EdgeInsets.only(bottom: 8),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 4, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.text, maxLines: 6, overflow: TextOverflow.ellipsis),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          [
                            if (t.page.isNotEmpty) t.page,
                            relativeDay(t.at, store.now),
                          ].join(' · '),
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        key: ValueKey('drafts-recent-copy-${t.id}'),
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: t.text));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Copied: paste it where you need it',
                                ),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        label: const Text('Copy'),
                      ),
                      IconButton(
                        tooltip: 'Delete',
                        onPressed: () => net.remove(t.id),
                        icon: const Icon(Icons.close_rounded, size: 20),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
