import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../data/task_store.dart';
import '../platform/apps.dart';

/// An app's own icon (from the phone), rounded; a plain apps icon until
/// it loads or if the app is gone.
class PhoneAppIcon extends StatelessWidget {
  const PhoneAppIcon(this.pkg, {super.key, this.size = 40});
  final String pkg;
  final double size;

  @override
  Widget build(BuildContext context) {
    final plain = ColoredBox(
      color: Theme.of(context).colorScheme.primaryContainer,
      child: Icon(
        Icons.apps_rounded,
        size: size * 0.55,
        color: Theme.of(context).colorScheme.primary,
      ),
    );
    return FutureBuilder<Uint8List?>(
      future: PhoneApps.icon(pkg),
      builder: (context, snap) => ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.28),
        child: SizedBox(
          width: size,
          height: size,
          child: snap.data == null || snap.data!.isEmpty
              ? plain
              : Image.memory(
                  snap.data!,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => plain,
                ),
        ),
      ),
    );
  }
}

/// Pick an app on the phone: searchable, A–Z, with icons.
Future<PhoneApp?> pickPhoneApp(BuildContext context) async {
  final apps = PhoneApps.list();
  var q = '';
  return showModalBottomSheet<PhoneApp>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => SizedBox(
      height: MediaQuery.sizeOf(c).height * 0.85,
      child: StatefulBuilder(
        builder: (c, set) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                key: const ValueKey('app-search'),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search_rounded),
                  hintText: 'Find an app',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(28)),
                  ),
                ),
                onChanged: (v) => set(() => q = v.trim().toLowerCase()),
              ),
            ),
            Expanded(
              child: FutureBuilder<List<PhoneApp>>(
                future: apps,
                builder: (c, snap) {
                  if (!snap.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final l = [
                    for (final a in snap.data!)
                      if (q.isEmpty || a.label.toLowerCase().contains(q)) a,
                  ];
                  if (snap.data!.isEmpty) {
                    return const Center(
                      child: Text('Couldn’t see the apps on this phone.'),
                    );
                  }
                  return ListView.builder(
                    itemCount: l.length,
                    itemBuilder: (c, i) => ListTile(
                      key: ValueKey('app-${l[i].pkg}'),
                      leading: PhoneAppIcon(l[i].pkg),
                      title: Text(l[i].label),
                      onTap: () => Navigator.pop(c, l[i]),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Opens [app]; says so if it's gone from the phone.
Future<void> openPhoneApp(
  BuildContext context,
  String pkg,
  String label,
) async {
  final messenger = ScaffoldMessenger.of(context);
  if (!await PhoneApps.open(pkg)) {
    messenger.showSnackBar(
      SnackBar(content: Text('$label isn’t on this phone any more.')),
    );
  }
}

/// A pill button that opens an app: its icon and "Open" + its name.
class AppShortcutButton extends StatelessWidget {
  const AppShortcutButton({
    super.key,
    required this.pkg,
    required this.label,
    this.onLongPress,
  });
  final String pkg;
  final String label;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.primaryContainer,
      shape: const StadiumBorder(),
      child: InkWell(
        key: ValueKey('open-app-$pkg'),
        customBorder: const StadiumBorder(),
        onTap: () => openPhoneApp(context, pkg, label),
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              PhoneAppIcon(pkg, size: 26),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Open $label',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// App shortcuts kept in a pref (projects, which have no task details):
/// a row of Open buttons plus "+ App". Long press one to remove it.
class PrefAppShortcuts extends StatelessWidget {
  const PrefAppShortcuts({
    super.key,
    required this.store,
    required this.prefKey,
  });
  final TaskStore store;
  final String prefKey;

  static List<PhoneApp> read(TaskStore store, String key) {
    try {
      final j = jsonDecode(store.pref(key) ?? '[]');
      return [
        if (j is List)
          for (final e in j)
            if (e is Map && e['pkg'] is String)
              (pkg: e['pkg'] as String, label: '${e['label'] ?? e['pkg']}'),
      ];
    } catch (_) {
      return const [];
    }
  }

  static Future<void> write(TaskStore store, String key, List<PhoneApp> l) =>
      store.setPref(
        key,
        jsonEncode([
          for (final a in l) {'pkg': a.pkg, 'label': a.label},
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final apps = read(store, prefKey);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final a in apps)
          AppShortcutButton(
            pkg: a.pkg,
            label: a.label,
            onLongPress: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (d) => AlertDialog(
                  title: Text('Remove ${a.label}?'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(d, false),
                      child: const Text('Keep'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(d, true),
                      child: const Text('Remove'),
                    ),
                  ],
                ),
              );
              if (ok == true) {
                await write(store, prefKey, [
                  for (final x in apps)
                    if (x.pkg != a.pkg) x,
                ]);
              }
            },
          ),
        ActionChip(
          key: ValueKey('add-app-$prefKey'),
          shape: const StadiumBorder(),
          avatar: const Icon(Icons.add_rounded, size: 18),
          label: Text(apps.isEmpty ? 'Add an app shortcut' : 'App'),
          onPressed: () async {
            final a = await pickPhoneApp(context);
            if (a != null && !apps.any((x) => x.pkg == a.pkg)) {
              await write(store, prefKey, [...apps, a]);
            }
          },
        ),
      ],
    );
  }
}
