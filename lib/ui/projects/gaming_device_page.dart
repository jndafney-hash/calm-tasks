import 'package:material_ui/material_ui.dart';

import '../../core/gaming.dart';
import '../../data/companion_sync.dart';
import '../store_scope.dart';
import '../widgets/scanner.dart';
import 'gaming_widgets.dart';

/// One device's page (build 259): picture, vibe, what it's for, specs
/// (filled from the catalog or Calm Companion), storage, software with
/// update badges, games on it, accessories and notes.
class DevicePage extends StatefulWidget {
  const DevicePage({super.key, required this.listId, required this.deviceId});
  final int listId;
  final String deviceId;

  @override
  State<DevicePage> createState() => _DevicePageState();
}

class _DevicePageState extends State<DevicePage> {
  bool _checking = false;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final data = gamingOf(store, widget.listId);
    final d = data.device(widget.deviceId);
    if (d == null) {
      return const Scaffold(body: Center(child: Text('Device removed')));
    }
    Future<void> save(Device n) =>
        saveGaming(store, widget.listId, data.withDevice(n));
    final scheme = Theme.of(context).colorScheme;
    final games = [
      for (final g in data.games)
        if (g.installedOn.contains(d.id)) g,
    ];
    final tint = Color(d.vibeColor != 0 ? d.vibeColor : 0xFF6C5CE7);
    return Scaffold(
      key: ValueKey('device-page-${d.id}'),
      appBar: AppBar(
        title: Text(d.name),
        actions: [
          PopupMenuButton<String>(
            key: const ValueKey('device-menu'),
            onSelected: (v) async {
              if (v == 'rename') {
                final t = await askGaming(context, 'Rename', initial: d.name);
                if (t != null && t.isNotEmpty) await save(d.copyWith(name: t));
              } else if (v == 'lookup') {
                final spec = lookupDevice(d.name);
                if (spec == null) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          "Couldn't find its specs: tap a spec to type it",
                        ),
                      ),
                    );
                  }
                  return;
                }
                final s = spec.toDevice(d.id);
                await save(
                  d.copyWith(
                    shape: s.shape,
                    maker: s.maker,
                    year: s.year,
                    os: s.os,
                    chip: s.chip,
                    graphics: s.graphics,
                    ramGb: s.ramGb,
                    screen: s.screen,
                    battery: s.battery,
                    storageGb: s.storageGb,
                    power: s.power,
                  ),
                );
              } else if (v == 'shape') {
                final i = await chooseGaming(context, 'Its shape', const [
                  'Handheld',
                  'Wide handheld',
                  'PC',
                  'Console',
                  'Phone',
                  'Upright handheld',
                ]);
                if (i != null) {
                  await save(d.copyWith(shape: DeviceShape.values[i]));
                }
              } else if (v == 'remove') {
                await saveGaming(
                  store,
                  widget.listId,
                  data.withoutDevice(d.id),
                );
                if (context.mounted) Navigator.pop(context);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'rename', child: Text('Rename')),
              PopupMenuItem(value: 'lookup', child: Text('Look up specs')),
              PopupMenuItem(value: 'shape', child: Text('Change picture')),
              PopupMenuItem(value: 'remove', child: Text('Remove device')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 32),
        children: [
          // Picture + vibe.
          Container(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  tint.withValues(alpha: 0.16),
                  tint.withValues(alpha: 0.04),
                ],
              ),
            ),
            child: Column(
              children: [
                DeviceIcon(d, size: 110),
                const SizedBox(height: 4),
                Text(
                  [
                    if (d.maker.isNotEmpty) d.maker,
                    if (d.year != 0) '${d.year}',
                    if (d.os.isNotEmpty) d.os,
                  ].join(' · '),
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 6),
                InkWell(
                  key: const ValueKey('device-vibe'),
                  borderRadius: BorderRadius.circular(99),
                  onTap: () => _pickVibe(context, d, save),
                  child: d.vibe.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(4),
                          child: Text(
                            '+ Add a vibe',
                            style: TextStyle(
                              color: gamingPurple,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        )
                      : VibePill(d),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: [
                    FilterChip(
                      key: const ValueKey('device-use-emu'),
                      label: const Text('🕹️ Emulation'),
                      selected: d.emulation,
                      onSelected: (on) => save(
                        d.copyWith(
                          uses: on
                              ? {...d.uses, useEmulation}
                              : ({...d.uses}..remove(useEmulation)),
                        ),
                      ),
                    ),
                    FilterChip(
                      key: const ValueKey('device-use-modern'),
                      label: const Text('🎮 Modern'),
                      selected: d.modern,
                      onSelected: (on) => save(
                        d.copyWith(
                          uses: on
                              ? {...d.uses, useModern}
                              : ({...d.uses}..remove(useModern)),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          _companion(context, d, save),
          GamingCard(
            id: 'specs',
            title: 'Specs',
            trailing: d.power > 0
                ? Text(
                    'Power ${d.power}  ',
                    style: TextStyle(fontSize: 12, color: scheme.outline),
                  )
                : null,
            child: Column(
              children: [
                _spec(
                  context,
                  'Chip',
                  d.chip,
                  (v) => d.copyWith(chip: v),
                  save,
                ),
                _spec(
                  context,
                  'Graphics',
                  d.graphics,
                  (v) => d.copyWith(graphics: v),
                  save,
                ),
                _spec(
                  context,
                  'Memory',
                  d.ramGb == 0 ? '' : '${d.ramGb} GB',
                  (v) => d.copyWith(
                    ramGb: int.tryParse(v.replaceAll(RegExp(r'\D'), '')) ?? 0,
                  ),
                  save,
                ),
                _spec(
                  context,
                  'Screen',
                  d.screen,
                  (v) => d.copyWith(screen: v),
                  save,
                ),
                _spec(
                  context,
                  'Battery',
                  [
                    d.battery,
                    if (d.batteryHealth >= 0) '${d.batteryHealth}% health',
                  ].where((s) => s.isNotEmpty).join(' · '),
                  (v) => d.copyWith(battery: v),
                  save,
                ),
                _spec(context, 'System', d.os, (v) => d.copyWith(os: v), save),
                if (sweetSpot(d).isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Sweet spot: ${sweetSpot(d).join(', ')}',
                      style: const TextStyle(
                        color: gamingPurple,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (d.storageGb > 0)
            GamingCard(
              id: 'storage',
              title: 'Storage',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      minHeight: 10,
                      value: d.freeGb < 0
                          ? 0
                          : 1 - d.freeGb / d.storageGb.clamp(1, 1 << 20),
                      color: gamingPurple,
                      backgroundColor: scheme.surfaceContainerHighest,
                    ),
                  ),
                  const SizedBox(height: 4),
                  InkWell(
                    onTap: () async {
                      final s = await askGaming(
                        context,
                        'Free space (GB)',
                        initial: d.freeGb < 0 ? '' : '${d.freeGb}',
                        keyboard: TextInputType.number,
                      );
                      final v = int.tryParse(s ?? '');
                      if (v != null) await save(d.copyWith(freeGb: v));
                    },
                    child: Text(
                      d.freeGb < 0
                          ? '${_gb(d.storageGb)} · tap to add free space'
                          : '${_gb(d.freeGb)} free of ${_gb(d.storageGb)}',
                      style: TextStyle(fontSize: 12.5, color: scheme.outline),
                    ),
                  ),
                ],
              ),
            ),
          GamingCard(
            id: 'software',
            title: 'Software',
            trailing: gamingAdd('software', 'App', () async {
              final n = await askGaming(
                context,
                'App or emulator',
                hint: 'RetroArch, EmuDeck, Decky…',
              );
              if (n == null || n.isEmpty || !context.mounted) return;
              final v = await askGaming(context, 'Version (optional)');
              await save(
                d.copyWith(
                  software: [
                    ...d.software,
                    SoftwareItem(n, version: v ?? ''),
                  ],
                ),
              );
            }),
            child: d.software.isEmpty
                ? Text(
                    'Emulators, launchers and tools on it.',
                    style: TextStyle(color: scheme.outline),
                  )
                : Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final (i, s) in d.software.indexed)
                        InputChip(
                          key: ValueKey('sw-$i'),
                          label: Text(
                            s.version.isEmpty
                                ? s.name
                                : '${s.name} ${s.version}',
                          ),
                          avatar: s.update
                              ? const Icon(
                                  Icons.arrow_circle_up_rounded,
                                  color: Color(0xFFF0A04B),
                                  size: 18,
                                )
                              : null,
                          onPressed: () async {
                            final c = await chooseGaming(context, s.name, [
                              s.update ? 'Updated it' : 'Has an update',
                              'Remove',
                            ]);
                            if (c == null) return;
                            final list = [...d.software];
                            if (c == 0) {
                              list[i] = SoftwareItem(
                                s.name,
                                version: s.version,
                                update: !s.update,
                              );
                            } else {
                              list.removeAt(i);
                            }
                            await save(
                              d.copyWith(
                                software: list,
                                state: list.any((x) => x.update)
                                    ? DeviceState.update
                                    : DeviceState.ok,
                              ),
                            );
                          },
                        ),
                    ],
                  ),
          ),
          GamingCard(
            id: 'device-games',
            title: 'Games on it',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (games.isEmpty && d.reportedGames.isEmpty && d.romCount == 0)
                  Text(
                    'Mark games as downloaded here from their game pages.',
                    style: TextStyle(color: scheme.outline),
                  ),
                for (final g in games)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        TierBadge(tierFor(g, d), size: 22),
                        const SizedBox(width: 8),
                        Expanded(child: Text(g.title)),
                        Text(
                          g.system,
                          style: TextStyle(fontSize: 12, color: scheme.outline),
                        ),
                      ],
                    ),
                  ),
                if (d.reportedGames.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Steam says installed: '
                      '${d.reportedGames.take(12).join(', ')}'
                      '${d.reportedGames.length > 12 ? ' +${d.reportedGames.length - 12} more' : ''}',
                      style: TextStyle(fontSize: 12.5, color: scheme.outline),
                    ),
                  ),
                if (d.romCount > 0)
                  Text(
                    '${d.romCount} ROMs',
                    style: TextStyle(fontSize: 12.5, color: scheme.outline),
                  ),
              ],
            ),
          ),
          GamingCard(
            id: 'status',
            title: 'Update status',
            child: Wrap(
              spacing: 6,
              children: [
                for (final s in DeviceState.values)
                  ChoiceChip(
                    key: ValueKey('state-${s.name}'),
                    avatar: CircleAvatar(
                      radius: 5,
                      backgroundColor: stateColor(s),
                    ),
                    label: Text(stateLabel(s)),
                    selected: d.state == s,
                    onSelected: (_) => save(d.copyWith(state: s)),
                  ),
              ],
            ),
          ),
          GamingCard(
            id: 'accessories',
            title: 'Accessories',
            trailing: gamingAdd('accessory', 'Add', () async {
              final a = await askGaming(
                context,
                'Accessory',
                hint: 'Dock, case, grip, 1 TB microSD…',
              );
              if (a != null && a.isNotEmpty) {
                await save(d.copyWith(accessories: [...d.accessories, a]));
              }
            }),
            child: d.accessories.isEmpty
                ? Text(
                    'Docks, cases, cards, chargers.',
                    style: TextStyle(color: scheme.outline),
                  )
                : Wrap(
                    spacing: 6,
                    children: [
                      for (final (i, a) in d.accessories.indexed)
                        InputChip(
                          label: Text(a),
                          onDeleted: () => save(
                            d.copyWith(
                              accessories: [...d.accessories]..removeAt(i),
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
          GamingCard(
            id: 'notes',
            title: 'Notes',
            child: InkWell(
              key: const ValueKey('device-notes'),
              onTap: () async {
                final n = await askGaming(
                  context,
                  'Notes',
                  initial: d.notes,
                  hint: 'Warranty, performance profiles, fixes…',
                  multiline: true,
                );
                if (n != null) await save(d.copyWith(notes: n));
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  d.notes.isEmpty
                      ? 'Warranty, performance profiles, fixes…'
                      : d.notes,
                  style: TextStyle(
                    color: d.notes.isEmpty ? scheme.outline : null,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _companion(
    BuildContext context,
    Device d,
    Future<void> Function(Device) save,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final link = d.companion;
    final seen = link?.lastSeen;
    return GamingCard(
      id: 'companion',
      title: '📡 Calm Companion',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            link == null
                ? 'Install Calm Companion on this device, open it, and scan '
                      'its QR code to fill in specs, storage, apps and games '
                      'by itself.'
                : seen == null
                ? 'Paired · not checked yet'
                : 'Paired · checked ${_ago(seen)}',
            style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              if (link == null)
                FilledButton.tonalIcon(
                  key: const ValueKey('companion-scan'),
                  icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                  label: const Text('Scan its QR code'),
                  onPressed: () async {
                    final code = await scanBarcode(
                      context,
                      title: 'Scan Calm Companion',
                      hint: 'The QR code on the device\'s Calm Companion',
                    );
                    if (code == null || !context.mounted) return;
                    await _pair(context, d, code, save);
                  },
                )
              else ...[
                FilledButton.tonalIcon(
                  key: const ValueKey('companion-check'),
                  icon: _checking
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sync_rounded, size: 18),
                  label: const Text('Check now'),
                  onPressed: _checking ? null : () => _check(context, d, save),
                ),
                TextButton(
                  key: const ValueKey('companion-unpair'),
                  onPressed: () => save(d.copyWith(clearCompanion: true)),
                  child: const Text('Unpair'),
                ),
              ],
              if (link == null)
                TextButton(
                  key: const ValueKey('companion-paste'),
                  onPressed: () async {
                    final code = await askGaming(
                      context,
                      'Pairing link',
                      hint: 'calmcompanion://pair?…',
                    );
                    if (code == null || code.isEmpty || !context.mounted) {
                      return;
                    }
                    await _pair(context, d, code, save);
                  },
                  child: const Text('Paste link'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _pair(
    BuildContext context,
    Device d,
    String code,
    Future<void> Function(Device) save,
  ) async {
    final parsed = CompanionLink.parse(code);
    if (parsed == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("That isn't a Calm Companion code")),
      );
      return;
    }
    final paired = d.copyWith(companion: parsed.$1);
    await save(paired);
    if (context.mounted) await _check(context, paired, save);
  }

  Future<void> _check(
    BuildContext context,
    Device d,
    Future<void> Function(Device) save,
  ) async {
    final link = d.companion;
    if (link == null) return;
    setState(() => _checking = true);
    final got = await reachCompanion(link);
    if (!mounted) return;
    setState(() => _checking = false);
    if (got == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              "Couldn't reach it. Is Calm Companion open, on the same Wi-Fi "
              "or your hotspot? On a hotspot, tap Trust this network in "
              "Calm Companion first.",
            ),
          ),
        );
      }
      return;
    }
    final store = StoreScope.read(this.context);
    final data = gamingOf(store, widget.listId);
    final (used, r) = got;
    var cur = data.device(d.id) ?? d;
    if (used.host != link.host) cur = cur.copyWith(companion: used);
    await saveGaming(
      store,
      widget.listId,
      await applyReport(store, widget.listId, data, cur, r, DateTime.now()),
    );
  }

  Future<void> _pickVibe(
    BuildContext context,
    Device d,
    Future<void> Function(Device) save,
  ) async {
    final i = await chooseGaming(context, 'Its vibe', [
      for (final (e, v, _) in vibePresets) '$e $v',
      '✏️ Write my own',
      if (d.vibe.isNotEmpty) 'No vibe',
    ]);
    if (i == null || !context.mounted) return;
    if (i < vibePresets.length) {
      final (e, v, c) = vibePresets[i];
      await save(d.copyWith(vibe: v, vibeEmoji: e, vibeColor: c));
    } else if (i == vibePresets.length) {
      final v = await askGaming(
        context,
        'Its vibe',
        initial: d.vibe,
        hint: 'My couch companion',
      );
      if (v == null || v.isEmpty || !context.mounted) return;
      final e = await askGaming(context, 'An emoji for it', hint: '🌙');
      await save(
        d.copyWith(
          vibe: v,
          vibeEmoji: e ?? '',
          vibeColor: d.vibeColor == 0 ? 0xFF6C5CE7 : null,
        ),
      );
    } else {
      await save(d.copyWith(vibe: '', vibeEmoji: '', vibeColor: 0));
    }
  }

  Widget _spec(
    BuildContext context,
    String label,
    String value,
    Device Function(String) apply,
    Future<void> Function(Device) save,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      key: ValueKey('spec-$label'),
      onTap: () async {
        final v = await askGaming(context, label, initial: value);
        if (v != null) await save(apply(v));
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            SizedBox(
              width: 76,
              child: Text(
                label,
                style: TextStyle(fontSize: 12.5, color: scheme.outline),
              ),
            ),
            Expanded(
              child: Text(
                value.isEmpty ? '–' : value,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _gb(int gb) =>
    gb >= 1000 ? '${(gb / 1024).toStringAsFixed(1)} TB' : '$gb GB';

String _ago(DateTime t) {
  final m = DateTime.now().difference(t).inMinutes;
  if (m < 1) return 'just now';
  if (m < 60) return '$m min ago';
  if (m < 60 * 24) return '${m ~/ 60} h ago';
  return '${m ~/ (60 * 24)} days ago';
}
