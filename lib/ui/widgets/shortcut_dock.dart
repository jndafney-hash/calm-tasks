import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../data/task_store.dart';
import '../../platform/links.dart';
import '../app_shortcuts.dart';
import '../store_scope.dart';

/// One dock shortcut: an app on the phone or a website.
class DockItem {
  const DockItem.app(this.target, this.label) : web = false;
  const DockItem.web(this.target, this.label) : web = true;
  final bool web;

  /// App package, or the site's URL.
  final String target;
  final String label;

  DockItem renamed(String l) =>
      web ? DockItem.web(target, l) : DockItem.app(target, l);

  Map<String, Object?> toJson() => {
    'k': web ? 'web' : 'app',
    't': target,
    'l': label,
  };

  static DockItem? fromJson(Object? j) {
    if (j is! Map || j['t'] is! String) return null;
    final t = j['t'] as String;
    final l = j['l'] is String ? j['l'] as String : t;
    return j['k'] == 'web' ? DockItem.web(t, l) : DockItem.app(t, l);
  }
}

/// The dock's pref (build 261). Projects' older app shortcuts
/// (`proj.apps.<id>`) come along the first time it's read.
String dockKey(int listId) => 'proj.dock.$listId';

List<DockItem> dockOf(TaskStore store, int listId) {
  final raw = store.prefJson(dockKey(listId));
  if (raw is List) {
    return [for (final x in raw) ?DockItem.fromJson(x)];
  }
  return [
    for (final a in PrefAppShortcuts.read(store, 'proj.apps.$listId'))
      DockItem.app(a.pkg, a.label),
  ];
}

Future<void> saveDock(TaskStore store, int listId, List<DockItem> items) =>
    store.setPref(
      dockKey(listId),
      jsonEncode([for (final i in items) i.toJson()]),
    );

/// "reddit.com/r/espresso" → a proper https link; null if it isn't one.
Uri? siteUri(String text) {
  var t = text.trim();
  if (t.isEmpty || t.contains(' ')) return null;
  if (!t.contains('://')) t = 'https://$t';
  final u = Uri.tryParse(t);
  if (u == null || !(u.scheme == 'https' || u.scheme == 'http')) return null;
  if (!u.host.contains('.')) return null;
  return u;
}

/// A short name for a site: "r/espresso", "youtube", "home-barista".
String siteName(Uri u) {
  final host = u.host.replaceFirst(RegExp(r'^(www|m)\.'), '');
  final segs = u.pathSegments.where((s) => s.isNotEmpty).toList();
  if (host == 'reddit.com' && segs.length >= 2 && segs[0] == 'r') {
    return 'r/${segs[1]}';
  }
  return host.split('.').first;
}

/// Brand-ish colors for well-known sites, else one made from the name.
Color siteColor(String target, String label) {
  final h = (Uri.tryParse(target)?.host ?? '').toLowerCase();
  const known = {
    'youtube': 0xFFFF0000,
    'reddit': 0xFFFF4500,
    'amazon': 0xFFE47911,
    'github': 0xFF24292F,
    'google': 0xFF4285F4,
    'etsy': 0xFFF1641E,
    'pinterest': 0xFFE60023,
    'steam': 0xFF1B2838,
    'twitch': 0xFF9146FF,
    'printables': 0xFFFA6831,
    'thingiverse': 0xFF248BFB,
    'walmart': 0xFF0071CE,
  };
  for (final e in known.entries) {
    if (h.contains(e.key)) return Color(e.value);
  }
  var x = 0;
  for (final c in label.codeUnits) {
    x = (x * 31 + c) & 0xffffff;
  }
  const palette = [
    0xFF2E7D5B,
    0xFF3A6EA5,
    0xFFB5523B,
    0xFF7A4FB5,
    0xFFC08A1E,
    0xFF2B8C99,
    0xFFB03A6A,
    0xFF5B6B2E,
  ];
  return Color(palette[x % palette.length]);
}

/// The shortcut's icon: the app's own, or the site's letter in its color,
/// with a tiny 📱 / 🌐 badge.
class DockIcon extends StatelessWidget {
  const DockIcon(this.item, {super.key, this.size = 52, this.badge = true});
  final DockItem item;
  final double size;
  final bool badge;

  @override
  Widget build(BuildContext context) {
    final Widget face;
    if (item.web) {
      final letter = item.label.startsWith('r/')
          ? 'r/'
          : item.label.isEmpty
          ? '?'
          : item.label.characters.first.toUpperCase();
      face = Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: siteColor(item.target, item.label),
          borderRadius: BorderRadius.circular(size * 0.28),
        ),
        child: Text(
          letter,
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w900,
            fontSize: size * (letter.length > 1 ? 0.36 : 0.44),
          ),
        ),
      );
    } else {
      face = PhoneAppIcon(item.target, size: size);
    }
    if (!badge) return face;
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        face,
        Positioned(
          right: -3,
          bottom: -3,
          child: Container(
            width: size * 0.36,
            height: size * 0.36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLowest,
              shape: BoxShape.circle,
            ),
            child: Text(
              item.web ? '🌐' : '📱',
              style: TextStyle(fontSize: size * 0.2),
            ),
          ),
        ),
      ],
    );
  }
}

Future<void> openDockItem(BuildContext context, DockItem i) async {
  if (!i.web) return openPhoneApp(context, i.target, i.label);
  final messenger = ScaffoldMessenger.of(context);
  final u = siteUri(i.target);
  if (u == null || !await Links.open(u)) {
    messenger.showSnackBar(SnackBar(content: Text("Couldn't open ${i.label}")));
  }
}

/// Adds a shortcut: an app on this phone or a website. [suggest] are
/// links already saved in the project.
Future<DockItem?> addDockItem(
  BuildContext context, {
  List<String> suggest = const [],
}) async {
  final kind = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (s) {
      Widget opt(String k, String emoji, String title, String sub) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: Material(
          color: Theme.of(s).colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(18),
          child: ListTile(
            key: ValueKey('dock-add-$k'),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            leading: Text(emoji, style: const TextStyle(fontSize: 26)),
            title: Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(sub),
            onTap: () => Navigator.pop(s, k),
          ),
        ),
      );
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text(
                'Add a shortcut',
                style: Theme.of(s).textTheme.titleLarge,
              ),
            ),
            opt(
              'app',
              '📱',
              'App on this phone',
              'Search your apps, with their icons',
            ),
            opt(
              'web',
              '🌐',
              'Website',
              'Opens in your browser, with your sign-ins',
            ),
          ],
        ),
      );
    },
  );
  if (kind == null || !context.mounted) return null;
  if (kind == 'app') {
    final a = await pickPhoneApp(context);
    return a == null ? null : DockItem.app(a.pkg, a.label);
  }
  return showDialog<DockItem>(
    context: context,
    builder: (_) => _WebDialog(suggest: suggest),
  );
}

class _WebDialog extends StatefulWidget {
  const _WebDialog({required this.suggest});
  final List<String> suggest;

  @override
  State<_WebDialog> createState() => _WebDialogState();
}

class _WebDialogState extends State<_WebDialog> {
  final _url = TextEditingController();
  final _name = TextEditingController();
  bool _bad = false;

  @override
  void dispose() {
    _url.dispose();
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final u = siteUri(_url.text);
    if (u == null) {
      setState(() => _bad = true);
      return;
    }
    final name = _name.text.trim().isEmpty ? siteName(u) : _name.text.trim();
    Navigator.pop(context, DockItem.web(u.toString(), name));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Website'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          key: const ValueKey('dock-url'),
          controller: _url,
          autofocus: true,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(
            hintText: 'reddit.com/r/espresso',
            errorText: _bad ? "That doesn't look like a website" : null,
          ),
          onChanged: (v) => setState(() {
            _bad = false;
          }),
        ),
        TextField(
          key: const ValueKey('dock-name'),
          controller: _name,
          decoration: InputDecoration(
            hintText: switch (siteUri(_url.text)) {
              final u? => 'Name: ${siteName(u)}',
              null => 'Name (optional)',
            },
          ),
          onSubmitted: (_) => _save(),
        ),
        if (widget.suggest.isNotEmpty) ...[
          const SizedBox(height: 10),
          const Text(
            "From this project's links:",
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
          ),
          Wrap(
            spacing: 6,
            children: [
              for (final s in widget.suggest.take(6))
                ActionChip(
                  avatar: const Text('🌐'),
                  label: Text(siteUri(s)?.host.replaceFirst('www.', '') ?? s),
                  onPressed: () => setState(() => _url.text = s),
                ),
            ],
          ),
        ],
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const ValueKey('dock-save'),
        onPressed: _save,
        child: const Text('Add'),
      ),
    ],
  );
}

/// The shortcut dock at the top of a project (build 261): apps and
/// websites in one row that scrolls sideways. Tap opens; hold to move,
/// rename or remove.
class ShortcutDock extends StatelessWidget {
  const ShortcutDock({
    super.key,
    required this.store,
    required this.listId,
    this.suggest = const [],
    this.onCard = false,
  });
  final TaskStore store;
  final int listId;
  final List<String> suggest;

  /// Build 290: on a Today card (a see-through row on the card's color).
  final bool onCard;

  Future<void> _menu(BuildContext context, List<DockItem> items, int i) async {
    final it = items[i];
    final pick = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (s) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(it.label, style: Theme.of(s).textTheme.titleMedium),
            if (i > 0)
              ListTile(
                key: const ValueKey('dock-left'),
                leading: const Icon(Icons.arrow_back_rounded),
                title: const Text('Move left'),
                onTap: () => Navigator.pop(s, 'left'),
              ),
            if (i < items.length - 1)
              ListTile(
                key: const ValueKey('dock-right'),
                leading: const Icon(Icons.arrow_forward_rounded),
                title: const Text('Move right'),
                onTap: () => Navigator.pop(s, 'right'),
              ),
            ListTile(
              key: const ValueKey('dock-rename'),
              leading: const Icon(Icons.edit_rounded),
              title: const Text('Rename'),
              onTap: () => Navigator.pop(s, 'rename'),
            ),
            ListTile(
              key: const ValueKey('dock-remove'),
              leading: const Icon(Icons.delete_outline_rounded),
              title: const Text('Remove'),
              onTap: () => Navigator.pop(s, 'remove'),
            ),
          ],
        ),
      ),
    );
    if (pick == null || !context.mounted) return;
    final next = [...items];
    switch (pick) {
      case 'left':
        next.insert(i - 1, next.removeAt(i));
      case 'right':
        next.insert(i + 1, next.removeAt(i));
      case 'remove':
        next.removeAt(i);
      case 'rename':
        final c = TextEditingController(text: it.label);
        final name = await showDialog<String>(
          context: context,
          builder: (d) => AlertDialog(
            title: const Text('Rename'),
            content: TextField(
              key: const ValueKey('dock-rename-field'),
              controller: c,
              autofocus: true,
              onSubmitted: (v) => Navigator.pop(d, v),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(d),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(d, c.text),
                child: const Text('Save'),
              ),
            ],
          ),
        );
        if (name == null || name.trim().isEmpty) return;
        next[i] = it.renamed(name.trim());
    }
    await saveDock(store, listId, next);
  }

  @override
  Widget build(BuildContext context) {
    // Rebuild when the store changes (a shortcut added or moved).
    context.dependOnInheritedWidgetOfExactType<StoreScope>();
    final items = dockOf(store, listId);
    final scheme = Theme.of(context).colorScheme;
    Widget tile({
      required Key key,
      required Widget icon,
      required String label,
      VoidCallback? onTap,
      VoidCallback? onLongPress,
    }) => InkWell(
      key: key,
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      onLongPress: onLongPress,
      child: SizedBox(
        width: 70,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              icon,
              const SizedBox(height: 5),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Container(
      key: ValueKey(onCard ? 'card-dock-$listId' : 'dock-$listId'),
      decoration: BoxDecoration(
        color: onCard
            ? Colors.white.withValues(alpha: 0.08)
            : scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(20),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: SizedBox(
        height: 86,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            for (final (i, it) in items.indexed)
              tile(
                key: ValueKey('dock-item-$i'),
                icon: DockIcon(it),
                label: it.label,
                onTap: () => openDockItem(context, it),
                onLongPress: () => _menu(context, items, i),
              ),
            tile(
              key: ValueKey('${onCard ? 'card-' : ''}dock-add-$listId'),
              icon: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(
                    color: onCard
                        ? DefaultTextStyle.of(context).style.color!
                              .withValues(alpha: 0.4)
                        : scheme.outlineVariant,
                    width: 1.5,
                  ),
                ),
                child: Icon(
                  Icons.add_rounded,
                  color: onCard
                      ? DefaultTextStyle.of(context).style.color
                      : scheme.outline,
                ),
              ),
              label: items.isEmpty ? 'Add app or site' : 'Add',
              onTap: () async {
                final it = await addDockItem(context, suggest: suggest);
                if (it == null) return;
                if (items.any((x) => x.target == it.target)) return;
                await saveDock(store, listId, [...items, it]);
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// The dock on a Today card (build 261): small icons in a row at the
/// bottom. Nothing when the project has no shortcuts.
class MiniDock extends StatelessWidget {
  const MiniDock({super.key, required this.store, required this.listId});
  final TaskStore store;
  final int listId;

  @override
  Widget build(BuildContext context) {
    final items = dockOf(store, listId);
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      key: ValueKey('mini-dock-$listId'),
      padding: const EdgeInsets.only(top: 10),
      child: SizedBox(
        height: 36,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            for (final (i, it) in items.indexed)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Tooltip(
                  message: it.label,
                  child: InkWell(
                    key: ValueKey('mini-dock-$listId-$i'),
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => openDockItem(context, it),
                    child: DockIcon(it, size: 34, badge: false),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
