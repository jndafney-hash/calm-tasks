import 'package:material_ui/material_ui.dart';

import '../../core/gaming.dart';
import '../../data/companion_sync.dart';
import '../../data/library_store.dart';
import '../store_scope.dart';
import '../widgets/scanner.dart';
import 'app_picker.dart';
import 'device_hero.dart';
import 'device_here.dart';
import 'device_sections.dart';
import 'gaming_look.dart';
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
    // Build 308: one look for every device (no Retro/Modern).
    final look = GamingLook.forEra(store, const SizedBox(), retro: false);
    final games = [
      for (final g in data.games)
        if (g.installedOn.contains(d.id)) g,
    ];
    final here = deviceLibrary(
      LibraryStore.owned(store, widget.listId),
      d,
      games,
    ).length;
    // Build 290: full screen. The bar is see-through over the page's own
    // color and shows no name (the hero already does).
    return Scaffold(
      key: ValueKey('device-page-${d.id}'),
      extendBodyBehindAppBar: true,
      backgroundColor: look.bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        foregroundColor: Colors.white,
        title: const SizedBox.shrink(),
        actions: [
          IconButton(
            key: const ValueKey('device-reorder-open'),
            tooltip: 'Reorder sections',
            icon: const Icon(Icons.swap_vert_rounded),
            onPressed: () => reorderDeviceSections(context, d, save),
          ),
          PopupMenuButton<String>(
            key: const ValueKey('device-menu'),
            onSelected: (v) async {
              if (v == 'nickname') {
                await editNickname(context, d, save);
              } else if (v == 'rename') {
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
              PopupMenuItem(value: 'nickname', child: Text('Nickname')),
              PopupMenuItem(value: 'rename', child: Text('Rename')),
              PopupMenuItem(value: 'lookup', child: Text('Look up specs')),
              PopupMenuItem(value: 'shape', child: Text('Change drawing')),
              PopupMenuItem(value: 'remove', child: Text('Remove device')),
            ],
          ),
        ],
      ),
      body: GamingLook(
        retro: look.retro,
        hud: look.hud,
        pattern: look.pattern,
        child: Theme(
          data: look.theme(Theme.of(context)),
          child: Builder(
            builder: (context) {
              final scheme = Theme.of(context).colorScheme;
              Widget section(String id) => switch (id) {
                'companion' => _companion(context, d, save),
                'health' => GamingCard(
                  id: 'health',
                  title: 'Health',
                  child: DeviceHealthView(device: d),
                ),
                'storage' => GamingCard(
                  id: 'storage',
                  title: '💾 Storage & games',
                  // Build 312: who measured it, and when.
                  trailing: d.companion == null || d.drives.isEmpty
                      ? null
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CcLogo(
                              key: const ValueKey('storage-cc-logo'),
                              size: 16,
                              on: deviceConnected(d),
                              message: 'Sent by Calm Companion',
                            ),
                            const SizedBox(width: 5),
                            Text(
                              ccAgo(d.companion!.lastSeen, DateTime.now()),
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.outline,
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                        ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      d.drives.isNotEmpty
                          ? DeviceStorage(device: d)
                          : _manualStorage(context, d, save),
                      const SizedBox(height: 16),
                      DeviceShelfHere(
                        listId: widget.listId,
                        device: d,
                        marked: games,
                      ),
                    ],
                  ),
                ),
                'emulators' => _apps(context, d, save, AppKind.emulator),
                'tools' => _apps(context, d, save, AppKind.tool),
                'platforms' => _apps(context, d, save, AppKind.platform),
                'specs' => GamingCard(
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
                        field: 'chip',
                        device: d,
                        d.chip,
                        (v) => d.copyWith(chip: v),
                        save,
                      ),
                      _spec(
                        context,
                        'Graphics',
                        field: 'graphics',
                        device: d,
                        d.graphics,
                        (v) => d.copyWith(graphics: v),
                        save,
                      ),
                      _spec(
                        context,
                        'Memory',
                        field: 'ram',
                        device: d,
                        d.ramGb == 0 ? '' : '${d.ramGb} GB',
                        (v) => d.copyWith(
                          ramGb:
                              int.tryParse(v.replaceAll(RegExp(r'\D'), '')) ??
                              0,
                        ),
                        save,
                      ),
                      _spec(
                        context,
                        'Screen',
                        field: 'screen',
                        device: d,
                        d.screen,
                        (v) => d.copyWith(screen: v),
                        save,
                      ),
                      _spec(
                        context,
                        'Battery',
                        field: 'battery',
                        device: d,
                        [
                          d.battery,
                          if (d.batteryHealth >= 0)
                            '${d.batteryHealth}% health',
                        ].where((s) => s.isNotEmpty).join(' · '),
                        (v) => d.copyWith(battery: v),
                        save,
                      ),
                      _spec(
                        context,
                        'System',
                        field: 'os',
                        device: d,
                        d.os,
                        (v) => d.copyWith(os: v),
                        save,
                      ),
                      if (d.measured.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Row(
                            children: [
                              const CcBadge(),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'measured on the device. Anything you type stays and wins.',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: scheme.outline,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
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
                'accessories' => GamingCard(
                  id: 'accessories',
                  title: 'Accessories',
                  trailing: gamingAdd('accessory', 'Add', () async {
                    final a = await askGaming(
                      context,
                      'Accessory',
                      hint: 'Dock, case, grip, 1 TB microSD…',
                    );
                    if (a != null && a.isNotEmpty) {
                      await save(
                        d.copyWith(accessories: [...d.accessories, a]),
                      );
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
                                    accessories: [...d.accessories]
                                      ..removeAt(i),
                                  ),
                                ),
                              ),
                          ],
                        ),
                ),
                _ => GamingCard(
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
              };
              return GamingBackdrop(
                part: BackdropPart.screen,
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    14,
                    MediaQuery.paddingOf(context).top + kToolbarHeight - 8,
                    14,
                    32,
                  ),
                  children: [
                    DeviceHero(
                      device: d,
                      games: here,
                      save: save,
                      onVibe: () => _pickVibe(context, d, save),
                      listId: widget.listId,
                      onPair: () => _scanToPair(context, d, save),
                      onCheck: _checking
                          ? null
                          : () => _check(context, d, save),
                    ),
                    const SizedBox(height: 10),
                    for (final id in deviceSectionOrder(d))
                      KeyedSubtree(
                        key: ValueKey('section-$id'),
                        child: section(id),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _manualStorage(
    BuildContext context,
    Device d,
    Future<void> Function(Device) save,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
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
        d.storageGb <= 0
            ? 'Pair Calm Companion to see each drive, or tap to type free space.'
            : d.freeGb < 0
            ? '${_gb(d.storageGb)} · tap to add free space'
            : '${_gb(d.freeGb)} free of ${_gb(d.storageGb)}',
        style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
      ),
    );
  }

  Widget _apps(
    BuildContext context,
    Device d,
    Future<void> Function(Device) save,
    AppKind kind,
  ) {
    final (id, title, hint) = switch (kind) {
      AppKind.emulator => ('emulators', '🕹️ Emulators', 'RetroArch, PCSX2…'),
      AppKind.tool => ('tools', '🧰 Gaming tools', 'RTSS, Steam ROM Manager…'),
      AppKind.platform => ('platforms', '🎮 Gaming platforms', 'Steam, GOG…'),
    };
    return GamingCard(
      id: id,
      title: title,
      trailing: gamingAdd(id, 'App', () async {
        // Build 330: paired with cc 15+ → pick from what's on the device.
        final picked = d.companion == null
            ? null
            : await showModalBottomSheet<SoftwareItem>(
                context: context,
                isScrollControlled: true,
                showDragHandle: true,
                builder: (_) => AppPicker(device: d, hint: hint),
              );
        if (!context.mounted) return;
        SoftwareItem? item = picked;
        if (d.companion == null || picked?.name == '') {
          final n = await askGaming(context, 'App name', hint: hint);
          if (n == null || n.isEmpty) return;
          item = SoftwareItem(n);
        }
        if (item == null || !context.mounted) return;
        if (d.software.any(
          (x) => x.name.toLowerCase() == item!.name.toLowerCase(),
        )) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('${item.name} is already on the list')),
          );
          return;
        }
        await save(d.copyWith(software: [...d.software, item]));
      }),
      child: AppIconSection(device: d, kind: kind, save: save),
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
          // Build 308: say which parts of cc's check didn't come back.
          if (link != null && d.problems.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Couldn’t read this time: ${d.problems.join(' · ')}',
                key: const ValueKey('companion-problems'),
                style: const TextStyle(fontSize: 12, color: Color(0xFFFF8A80)),
              ),
            ),
          if (link != null && d.setup != null) _AllSet(setup: d.setup!),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              if (link == null)
                FilledButton.tonalIcon(
                  key: const ValueKey('companion-scan'),
                  icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                  label: const Text('Scan its QR code'),
                  onPressed: () => _scanToPair(context, d, save),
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

  Future<void> _scanToPair(
    BuildContext context,
    Device d,
    Future<void> Function(Device) save,
  ) async {
    final code = await scanBarcode(
      context,
      title: 'Scan Calm Companion',
      hint: 'The QR code on the device\'s Calm Companion',
    );
    if (code == null || !context.mounted) return;
    await _pair(context, d, code, save);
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
    Future<void> Function(Device) save, {
    required String field,
    required Device device,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final fromCc = device.measured.contains(field) && value.isNotEmpty;
    return InkWell(
      key: ValueKey('spec-$label'),
      onTap: () async {
        final v = await askGaming(context, label, initial: value);
        if (v == null || v == value) return;
        // Build 308: what you type wins over cc from now on.
        final n = apply(v);
        await save(
          n.copyWith(
            typed: {...n.typed, field},
            measured: {...n.measured}..remove(field),
          ),
        );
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
            if (fromCc) CcBadge(key: ValueKey('spec-cc-$field')),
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

/// Build 330: is Calm Companion set up right on this device? One line
/// per check (green ✓ / amber !), the fix under each one that isn't.
class _AllSet extends StatelessWidget {
  const _AllSet({required this.setup});
  final CompanionSetup setup;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final checks = [
      for (final c in setup.checks())
        if (c.$2 != null) c,
    ];
    final good = checks.where((c) => c.$2 == true).length;
    final all = good == checks.length;
    const ok = Color(0xFF2EAD6B);
    const warn = Color(0xFFE59A1A);
    return Container(
      key: const ValueKey('companion-all-set'),
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: (all ? ok : warn).withValues(alpha: 0.45)),
        color: (all ? ok : warn).withValues(alpha: 0.07),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            all ? 'All set ✓' : 'Almost set · $good of ${checks.length}',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: all ? ok : warn,
            ),
          ),
          const SizedBox(height: 4),
          for (final (label, good, fix) in checks)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    good == true
                        ? Icons.check_circle_rounded
                        : Icons.error_rounded,
                    size: 17,
                    color: good == true ? ok : warn,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: const TextStyle(fontSize: 13)),
                        if (good != true)
                          Text(
                            fix,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
