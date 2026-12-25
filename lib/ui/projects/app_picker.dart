import 'package:material_ui/material_ui.dart';

import '../../core/gaming.dart';
import '../../platform/companion_client.dart';
import 'device_sections.dart' show appIconBytes;

/// Swappable in tests.
Future<List<Map<String, Object?>>> Function(CompanionLink) fetchDeviceApps =
    fetchCompanionApps;

/// Build 330: "+ App" on a paired device. Asks Calm Companion for every
/// app on it (`/v1/apps`, only when opened), with search and icons.
/// Pops a [SoftwareItem]; an empty name means "type it instead".
class AppPicker extends StatefulWidget {
  const AppPicker({super.key, required this.device, this.hint = ''});
  final Device device;
  final String hint;

  @override
  State<AppPicker> createState() => _AppPickerState();
}

class _AppPickerState extends State<AppPicker> {
  late final Future<List<Map<String, Object?>>> _apps = fetchDeviceApps(
    widget.device.companion!,
  );
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final have = {for (final s in widget.device.software) s.name.toLowerCase()};
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.75,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Add an app from ${widget.device.displayName}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('app-picker-search'),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search_rounded),
                hintText: widget.hint.isEmpty
                    ? 'Search apps'
                    : 'Search · ${widget.hint}',
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(30),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: FutureBuilder(
                future: _apps,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final all = snap.data ?? const [];
                  final shown =
                      [
                        for (final a in all)
                          if (_q.isEmpty ||
                              '${a['name']}'.toLowerCase().contains(_q))
                            a,
                      ]..sort(
                        (a, b) => '${a['name']}'.toLowerCase().compareTo(
                          '${b['name']}'.toLowerCase(),
                        ),
                      );
                  return ListView(
                    children: [
                      if (all.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            'Couldn’t get the app list. Is Calm Companion '
                            'open on ${widget.device.displayName}, and build 15 or '
                            'newer?',
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          ),
                        ),
                      for (final a in shown) _row(context, a, have),
                      ListTile(
                        key: const ValueKey('app-picker-type'),
                        leading: const Icon(Icons.keyboard_rounded),
                        title: const Text('Type a name instead'),
                        onTap: () =>
                            Navigator.pop(context, const SoftwareItem('')),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, Map<String, Object?> a, Set<String> have) {
    final name = '${a['name']}'.trim();
    final icon = a['icon'] is String ? a['icon'] as String : '';
    final bytes = appIconBytes(icon);
    final version = a['version'] is String ? a['version'] as String : '';
    final added = have.contains(name.toLowerCase());
    return ListTile(
      key: ValueKey('app-picker-$name'),
      leading: SizedBox.square(
        dimension: 34,
        child: bytes == null
            ? const Icon(Icons.apps_rounded)
            : ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.memory(bytes, gaplessPlayback: true),
              ),
      ),
      title: Text(name),
      subtitle: version.isEmpty ? null : Text(version),
      trailing: added
          ? const Icon(Icons.check_rounded, color: Color(0xFF2EAD6B))
          : const Icon(Icons.add_rounded),
      enabled: !added,
      onTap: () => Navigator.pop(
        context,
        SoftwareItem(
          name,
          version: version,
          icon: icon.length < 60000 ? icon : '',
          where: a['source'] is String ? a['source'] as String : '',
        ),
      ),
    );
  }
}
