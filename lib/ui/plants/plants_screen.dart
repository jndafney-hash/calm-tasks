import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../trash/trash_screen.dart';
import '../../core/trash.dart';

import '../../core/plants.dart';
import '../../data/plants.dart';
import '../../platform/file_vault.dart';
import '../store_scope.dart';
import '../tags/tag_text.dart';
import '../tags/tags_section.dart';
import '../widgets/bouncy.dart';
import '../widgets/bubble_card.dart';
import '../widgets/keep_place.dart';
import '../settings/test_run_link.dart';

const plantGreen = Color(0xFF3E9B5F);
const waterBlue = Color(0xFF3D8BD9);

/// Your plants: a photo card each with how soon it needs water and a
/// Watered button; tap a card for care info.
class PlantsScreen extends StatelessWidget {
  const PlantsScreen({super.key, this.vault});
  final FileVault? vault;

  static Route<void> route({FileVault? vault}) =>
      MaterialPageRoute(builder: (_) => PlantsScreen(vault: vault));

  @override
  Widget build(BuildContext context) {
    final plants = PlantStore.of(StoreScope.of(context));
    return ListenableBuilder(
      listenable: plants,
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final now = plants.now;
        final list = byThirst(plants.plants, now);
        return Scaffold(
          appBar: AppBar(
            title: const Text('Plants'),
            actions: const [TrashButton(section: TrashSection.plants)],
          ),
          floatingActionButton: FloatingActionButton.extended(
            backgroundColor: plantGreen,
            foregroundColor: Colors.white,
            shape: const StadiumBorder(),
            onPressed: () =>
                Navigator.of(context).push(AddPlantScreen.route(vault: vault)),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add a plant'),
          ),
          body: list.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const BubbleIcon(
                          icon: Icons.local_florist_outlined,
                          color: plantGreen,
                          size: 84,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'No plants yet',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Add your plants with a photo. Pick the kind from '
                          'the guide for care tips and a watering schedule.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                )
              : CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      sliver: SliverGrid.builder(
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 240,
                              mainAxisSpacing: 12,
                              crossAxisSpacing: 12,
                              childAspectRatio: 0.68,
                            ),
                        itemCount: list.length,
                        itemBuilder: (context, i) => _PlantCard(
                          plant: list[i],
                          store: plants,
                          vault: vault,
                        ),
                      ),
                    ),
                    TestRunLink.sliver('Plants'),
                    const SliverToBoxAdapter(child: SizedBox(height: 72)),
                  ],
                ),
        );
      },
    );
  }
}

/// The plant's photo, or a leaf on green when it has none.
class PlantPhoto extends StatelessWidget {
  const PlantPhoto({super.key, required this.plant, this.radius = 18});
  final Plant plant;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final p = plant.photo;
    final fallback = Container(
      color: plantGreen.withValues(alpha: 0.14),
      alignment: Alignment.center,
      child: const Icon(Icons.eco_rounded, color: plantGreen, size: 48),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: p == null
          ? fallback
          : Image.file(
              File(p),
              fit: BoxFit.cover,
              cacheWidth: 700,
              errorBuilder: (_, _, _) => fallback,
            ),
    );
  }
}

class _PlantCard extends StatelessWidget {
  const _PlantCard({required this.plant, required this.store, this.vault});
  final Plant plant;
  final PlantStore store;
  final FileVault? vault;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final now = store.now;
    final thirsty = plant.thirsty(now);
    return Bouncy(
      child: BubbleCard(
        tint: thirsty ? waterBlue : plantGreen,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () =>
              Navigator.of(context)
                  .push(PlantDetailScreen.route(plant.id, vault: vault)),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Hero(
                    tag: 'plant-${plant.id}',
                    child: PlantPhoto(plant: plant),
                  ),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: TagText(
                    plant.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 2, 4, 6),
                  child: _WaterBar(plant: plant, now: now),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        waterLabel(plant, now),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: thirsty ? waterBlue : scheme.onSurfaceVariant,
                          fontWeight: thirsty ? FontWeight.w700 : null,
                        ),
                      ),
                    ),
                    WaterButton(plant: plant, store: store, compact: true),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WaterBar extends StatelessWidget {
  const _WaterBar({required this.plant, required this.now});
  final Plant plant;
  final DateTime now;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: plant.level(now)),
    duration: const Duration(milliseconds: 700),
    curve: Curves.easeOutBack,
    builder: (_, v, _) => ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: LinearProgressIndicator(
        value: v.clamp(0.0, 1.0),
        minHeight: 6,
        color: waterBlue,
        backgroundColor: waterBlue.withValues(alpha: 0.14),
      ),
    ),
  );
}

/// "Watered" with a little drop that falls and splashes (plays once, on
/// tap). A snack bar offers Undo.
class WaterButton extends StatefulWidget {
  const WaterButton({
    super.key,
    required this.plant,
    required this.store,
    this.compact = false,
  });
  final Plant plant;
  final PlantStore store;
  final bool compact;

  @override
  State<WaterButton> createState() => _WaterButtonState();
}

class _WaterButtonState extends State<WaterButton>
    with SingleTickerProviderStateMixin {
  late final _drop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 750),
  );

  @override
  void dispose() {
    _drop.dispose();
    super.dispose();
  }

  Future<void> _water() async {
    _drop.forward(from: 0);
    final messenger = ScaffoldMessenger.of(context);
    final id = widget.plant.id;
    await widget.store.water(id);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          persist: false,
          duration: const Duration(seconds: 10),
          content: Text('Watered ${widget.plant.name}'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => widget.store.unwater(id),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final button = widget.compact
        ? IconButton.filledTonal(
            tooltip: 'Watered',
            style: IconButton.styleFrom(
              backgroundColor: waterBlue.withValues(alpha: 0.16),
              foregroundColor: waterBlue,
            ),
            onPressed: _water,
            icon: const Icon(Icons.water_drop_rounded),
          )
        : FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: waterBlue,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 48),
              shape: const StadiumBorder(),
            ),
            onPressed: _water,
            icon: const Icon(Icons.water_drop_rounded),
            label: const Text('Watered'),
          );
    return AnimatedBuilder(
      animation: _drop,
      child: button,
      builder: (context, child) {
        final t = _drop.value;
        // Squash and bounce back as the drop lands.
        final s = _drop.isAnimating
            ? 1 + 0.12 * math.sin(math.pi * ((t - 0.45) / 0.55).clamp(0, 1))
            : 1.0;
        return Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Transform.scale(scale: s, child: child),
            if (_drop.isAnimating && t < 0.6)
              Positioned(
                top: -30 + 34 * Curves.easeIn.transform(t / 0.6),
                child: Opacity(
                  opacity: 1 - (t / 0.6) * 0.3,
                  child: const Icon(
                    Icons.water_drop,
                    color: waterBlue,
                    size: 18,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// One plant: big photo, watering, care guide, tips, your notes.
class PlantDetailScreen extends StatefulWidget with PlaceId {
  @override
  String get placeId => 'plant.$id';

  const PlantDetailScreen({super.key, required this.id, this.vault});
  final String id;
  final FileVault? vault;

  static Route<void> route(String id, {FileVault? vault}) => MaterialPageRoute(
    builder: (_) => PlantDetailScreen(id: id, vault: vault),
  );

  @override
  State<PlantDetailScreen> createState() => _PlantDetailScreenState();
}

class _PlantDetailScreenState extends State<PlantDetailScreen> {
  late final PlantStore _plants = PlantStore.of(StoreScope.read(context));
  late final _notes = TagTextController(
    text: _plants.plant(widget.id)?.notes ?? '',
  );

  @override
  void dispose() {
    _saveNotes();
    _notes.dispose();
    super.dispose();
  }

  void _saveNotes() {
    final p = _plants.plant(widget.id);
    if (p != null && p.notes != _notes.text) {
      _plants.update(p.copyWith(notes: _notes.text));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _plants,
      builder: (context, _) {
        final p = _plants.plant(widget.id);
        if (p == null) return const Scaffold();
        final g = _plants.guideFor(p);
        final scheme = Theme.of(context).colorScheme;
        final now = _plants.now;
        return Scaffold(
          body: CustomScrollView(
            slivers: [
              SliverAppBar(
                pinned: true,
                expandedHeight: 300,
                actions: [
                  PopupMenuButton<String>(
                    tooltip: 'More',
                    onSelected: (v) async {
                      final nav = Navigator.of(context);
                      switch (v) {
                        case 'edit':
                          await nav.push(
                            AddPlantScreen.route(
                              vault: widget.vault,
                              existing: p,
                            ),
                          );
                        case 'delete':
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (c) => AlertDialog(
                              title: Text('Delete ${p.name}?'),
                              content: const Text(
                                'Its photo and watering history go too.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(c, false),
                                  child: const Text('Cancel'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(c, true),
                                  child: const Text('Delete'),
                                ),
                              ],
                            ),
                          );
                          if (ok == true) {
                            nav.pop();
                            await _plants.remove(p.id);
                          }
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('Edit plant')),
                      PopupMenuItem(
                        value: 'delete',
                        child: Text('Delete plant'),
                      ),
                    ],
                  ),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  title: TagText(p.name),
                  background: Hero(
                    tag: 'plant-${p.id}',
                    child: PlantPhoto(plant: p, radius: 0),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                sliver: SliverList.list(
                  children: [
                    if (g != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          [
                            g.name,
                            g.latin,
                            p.place,
                          ].where((s) => s.isNotEmpty).join(' · '),
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ),
                    BubbleCard(
                      tint: waterBlue,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              waterLabel(p, now),
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Every ${p.waterDays} days'
                              '${p.lastWatered == null ? '' : ' · last ${_ago(p.lastWatered!, now)}'}',
                              style: TextStyle(color: scheme.onSurfaceVariant),
                            ),
                            const SizedBox(height: 10),
                            _WaterBar(plant: p, now: now),
                            if (g != null && g.waterTip.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Text(g.waterTip),
                            ],
                            const SizedBox(height: 14),
                            WaterButton(plant: p, store: _plants),
                          ],
                        ),
                      ),
                    ),
                    if (g != null) ...[
                      const SizedBox(height: 16),
                      _Facts(guide: g),
                      if (g.tips.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Text(
                          'Tips',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        for (final t in g.tips)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Padding(
                                  padding: EdgeInsets.only(top: 2, right: 8),
                                  child: Icon(
                                    Icons.eco_outlined,
                                    size: 16,
                                    color: plantGreen,
                                  ),
                                ),
                                Expanded(child: Text(t)),
                              ],
                            ),
                          ),
                      ],
                      if (g.about.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(
                          'About',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(g.about),
                      ],
                    ],
                    const SizedBox(height: 16),
                    TextField(
                      controller: _notes,
                      minLines: 3,
                      maxLines: 10,
                      textCapitalization: TextCapitalization.sentences,
                      onTapOutside: (_) => _saveNotes(),
                      decoration: const InputDecoration(
                        labelText: 'Your notes',
                        hintText: 'Repotted in March, likes the east window…',
                        alignLabelWithHint: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                    TagSuggestions(controller: _notes),
                    TagsSection(
                      controller: _notes,
                      onChanged: () {
                        if (p.notes != _notes.text) {
                          _plants.update(p.copyWith(notes: _notes.text));
                        }
                      },
                      padding: const EdgeInsets.only(top: 14),
                    ),
                    if (p.watered.length > 1) ...[
                      const SizedBox(height: 16),
                      Text(
                        'Watered',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final w in p.watered.take(12))
                            Chip(
                              avatar: const Icon(
                                Icons.water_drop_outlined,
                                size: 16,
                                color: waterBlue,
                              ),
                              label: Text('${w.month}/${w.day}'),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              TestRunLink.sliver('Plants · Plant care'),
            ],
          ),
        );
      },
    );
  }
}

String _ago(DateTime t, DateTime now) {
  final d = DateTime(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime(t.year, t.month, t.day)).inDays;
  return switch (d) {
    <= 0 => 'today',
    1 => 'yesterday',
    _ => '$d days ago',
  };
}

class _Facts extends StatelessWidget {
  const _Facts({required this.guide});
  final PlantGuide guide;

  @override
  Widget build(BuildContext context) {
    final facts = <(IconData, String, String, Color)>[
      (Icons.wb_sunny_outlined, 'Light', guide.light, const Color(0xFFE0A21E)),
      (
        Icons.water_drop_outlined,
        'Water',
        'About every ${guide.waterDays} days',
        waterBlue,
      ),
      (
        Icons.cloud_outlined,
        'Humidity',
        guide.humidity,
        const Color(0xFF6C8FB3),
      ),
      (
        Icons.thermostat_outlined,
        'Temperature',
        guide.temp,
        const Color(0xFFD9704A),
      ),
      (
        guide.petSafe ? Icons.pets_rounded : Icons.warning_amber_rounded,
        'Pets',
        guide.pets,
        guide.petSafe ? plantGreen : const Color(0xFFC74B4B),
      ),
      (
        Icons.signal_cellular_alt_rounded,
        'Care',
        guide.level,
        const Color(0xFF8A6BBE),
      ),
    ];
    return LayoutBuilder(
      builder: (context, c) {
        final w = (c.maxWidth - 10) / 2;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (icon, label, value, color) in facts)
              if (value.isNotEmpty)
                SizedBox(
                  width: w,
                  child: BubbleCard(
                    tint: color,
                    radius: 18,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(icon, size: 18, color: color),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  label,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: color,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(value, style: const TextStyle(fontSize: 13)),
                        ],
                      ),
                    ),
                  ),
                ),
          ],
        );
      },
    );
  }
}

/// Add (or edit) a plant: pick the kind from the guide (or "something
/// else"), give it a name, a photo, and how often to water.
class AddPlantScreen extends StatefulWidget {
  const AddPlantScreen({super.key, this.vault, this.existing});
  final FileVault? vault;
  final Plant? existing;

  static Route<void> route({FileVault? vault, Plant? existing}) =>
      MaterialPageRoute(
        builder: (_) => AddPlantScreen(vault: vault, existing: existing),
      );

  @override
  State<AddPlantScreen> createState() => _AddPlantScreenState();
}

class _AddPlantScreenState extends State<AddPlantScreen> {
  late final PlantStore _plants = PlantStore.of(StoreScope.read(context));
  late final FileVault _vault = widget.vault ?? FileVault();
  late final _name = TagTextController(text: widget.existing?.name ?? '');
  late final _place = TextEditingController(text: widget.existing?.place ?? '');
  final _search = TextEditingController();
  late PlantGuide? _guide = widget.existing == null
      ? null
      : _plants.guideFor(widget.existing!);
  late int _days = widget.existing?.waterDays ?? 7;
  late String? _photo = widget.existing?.photo;
  bool _wateredToday = true;
  bool _picking = false;

  bool get _editing => widget.existing != null;

  late final List<Draft> _drafts = [
    if (widget.existing == null) Draft.of(context, 'plant.name', _name),
    if (widget.existing == null) Draft.of(context, 'plant.place', _place),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _drafts; // brings back unsent text
  }

  @override
  void dispose() {
    for (final d in _drafts) {
      d.dispose();
    }
    _name.dispose();
    _place.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final p = await _vault.pickPlantPhoto();
      if (p != null && mounted) setState(() => _photo = p);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _save() async {
    final nav = Navigator.of(context);
    final e = widget.existing;
    if (e == null) {
      await _plants.add(
        name: _name.text,
        guide: _guide,
        photo: _photo,
        waterDays: _days,
        place: _place.text,
        wateredToday: _wateredToday,
      );
    } else {
      await _plants.update(
        e.copyWith(
          name: _name.text.trim().isEmpty ? e.name : _name.text.trim(),
          guideKey: _guide?.key,
          clearGuide: _guide == null,
          photo: _photo,
          clearPhoto: _photo == null,
          waterDays: _days,
          place: _place.text.trim(),
        ),
      );
      if (e.photo != null && e.photo != _photo) {
        try {
          await File(e.photo!).delete();
        } catch (_) {}
      }
    }
    for (final d in _drafts) {
      d.sent();
    }
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: Listenable.merge([_plants, _search]),
      builder: (context, _) {
        final matches = _plants.guide
            .where((g) => g.matches(_search.text))
            .take(_search.text.isEmpty ? 12 : 30)
            .toList();
        return Scaffold(
          appBar: AppBar(
            title: Text(_editing ? 'Edit plant' : 'Add a plant'),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: FilledButton(
                  onPressed: _guide == null && _name.text.trim().isEmpty
                      ? null
                      : _save,
                  child: const Text('Save'),
                ),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: [
              Center(
                child: GestureDetector(
                  onTap: _pickPhoto,
                  child: SizedBox(
                    width: 160,
                    height: 160,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        PlantPhoto(
                          plant: Plant(id: '', name: '', photo: _photo),
                          radius: 28,
                        ),
                        Positioned(
                          right: 6,
                          bottom: 6,
                          child: CircleAvatar(
                            backgroundColor: plantGreen,
                            child: Icon(
                              _photo == null
                                  ? Icons.add_a_photo_rounded
                                  : Icons.edit_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_photo != null)
                Center(
                  child: TextButton(
                    onPressed: () => setState(() => _photo = null),
                    child: const Text('Remove photo'),
                  ),
                ),
              const SizedBox(height: 12),
              Text('What kind?', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 6),
              if (_guide != null)
                InputChip(
                  avatar: const Icon(Icons.eco_rounded, color: plantGreen),
                  label: Text(
                    '${_guide!.name} · water every ${_guide!.waterDays} days',
                  ),
                  onDeleted: () => setState(() => _guide = null),
                )
              else ...[
                TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search_rounded),
                    hintText: 'Search the guide: pothos, monstera, basil…',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final g in matches)
                      ActionChip(
                        label: Text(g.name),
                        onPressed: () => setState(() {
                          _guide = g;
                          _days = g.waterDays;
                          _search.clear();
                        }),
                      ),
                  ],
                ),
                if (matches.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Not in the guide: just give it a name below and set '
                      'how often to water it.',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  ),
              ],
              const SizedBox(height: 16),
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Name',
                  hintText: _guide == null
                      ? 'Kitchen pothos'
                      : 'Optional, e.g. "${_guide!.name} by the window"',
                  border: const OutlineInputBorder(),
                ),
              ),
              TagSuggestions(controller: _name),
              TagsSection(
                controller: _name,
                padding: const EdgeInsets.only(top: 12),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _place,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Where it lives (optional)',
                  hintText: 'Living room, east window',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Icon(Icons.water_drop_outlined, color: waterBlue),
                  const SizedBox(width: 8),
                  Expanded(child: Text('Water every $_days days')),
                  IconButton.filledTonal(
                    tooltip: 'Less often',
                    onPressed: _days > 1 ? () => setState(() => _days--) : null,
                    icon: const Icon(Icons.remove_rounded),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'More days',
                    onPressed: _days < 60
                        ? () => setState(() => _days++)
                        : null,
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
              if (!_editing)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _wateredToday,
                  onChanged: (v) => setState(() => _wateredToday = v),
                  title: const Text('Watered it today'),
                ),
              TestRunLink(page: 'Plants · Add plant'),
            ],
          ),
        );
      },
    );
  }
}
