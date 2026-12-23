import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/places.dart';
import '../../core/saved_places.dart';
import '../../data/task_store.dart';
import '../../platform/place_search.dart';
import '../../platform/weather_service.dart';
import '../store_scope.dart';
import '../widgets/bouncy.dart';

/// Icons a saved place can have (keys are stored).
const placeIcons = <String, IconData>{
  'home': Icons.home_rounded,
  'work': Icons.work_rounded,
  'place': Icons.place_rounded,
  'school': Icons.school_rounded,
  'gym': Icons.fitness_center_rounded,
  'doctor': Icons.local_hospital_rounded,
  'dentist': Icons.medical_services_rounded,
  'pharmacy': Icons.local_pharmacy_rounded,
  'family': Icons.family_restroom_rounded,
  'heart': Icons.favorite_rounded,
  'friends': Icons.groups_rounded,
  'store': Icons.storefront_rounded,
  'cart': Icons.shopping_cart_rounded,
  'food': Icons.restaurant_rounded,
  'coffee': Icons.local_cafe_rounded,
  'park': Icons.park_rounded,
  'pets': Icons.pets_rounded,
  'car': Icons.directions_car_rounded,
  'church': Icons.church_rounded,
  'music': Icons.music_note_rounded,
  'game': Icons.sports_esports_rounded,
  'star': Icons.star_rounded,
};

/// Colors for saved places.
const placeColors = <int>[
  0xFF4A7FC1,
  0xFF8A6CC8,
  0xFFE07B5F,
  0xFF2E8B6E,
  0xFFD9667A,
  0xFFC98A2E,
  0xFF2F8FBF,
  0xFF5B3E9E,
  0xFF6B7A8F,
  0xFFB5683F,
];

IconData placeIcon(String key) => placeIcons[key] ?? Icons.place_rounded;

List<SavedPlace> savedPlaces(TaskStore store) =>
    parsePlaces(store.pref('saved_places'));

Future<void> _save(TaskStore store, List<SavedPlace> l) =>
    store.setPref('saved_places', encodePlaces(l));

Future<void> savePlace(TaskStore store, SavedPlace p) async {
  final l = savedPlaces(store);
  final i = l.indexWhere((x) => x.id == p.id);
  if (i < 0) {
    l.add(p);
  } else {
    l[i] = p;
  }
  await _save(store, l);
}

Future<void> deletePlace(TaskStore store, String id) async {
  final l = savedPlaces(store)..removeWhere((p) => p.id == id && !p.builtIn);
  await _save(store, l);
}

/// Pills for the appointment sheet: tap one to fill Where. A place with
/// no address yet ("Set Home") opens the editor first.
class PlacePills extends StatelessWidget {
  const PlacePills({super.key, required this.current, required this.onPick});

  final String current;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final places = savedPlaces(store);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final p in places)
          _PlacePill(
            place: p,
            selected: p.hasAddress && current.trim() == p.address.trim(),
            onTap: () async {
              var q = p;
              if (!q.hasAddress) {
                final e = await editPlace(context, p);
                if (e == null || !e.hasAddress) return;
                q = e;
              }
              onPick(q.address);
            },
          ),
        ActionChip(
          avatar: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Save a place'),
          shape: const StadiumBorder(),
          onPressed: () => editPlace(context, null),
        ),
      ],
    );
  }
}

class _PlacePill extends StatelessWidget {
  const _PlacePill({
    required this.place,
    required this.selected,
    required this.onTap,
  });

  final SavedPlace place;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = Color(place.color);
    final scheme = Theme.of(context).colorScheme;
    return Bouncy(
      child: FilterChip(
        selected: selected,
        showCheckmark: false,
        avatar: Icon(
          placeIcon(place.icon),
          size: 18,
          color: selected ? Colors.white : c,
        ),
        label: Text(place.hasAddress ? place.name : 'Set ${place.name}'),
        labelStyle: TextStyle(
          color: selected ? Colors.white : scheme.onSurface,
          fontWeight: FontWeight.w600,
        ),
        selectedColor: c,
        backgroundColor: Color.alphaBlend(
          c.withValues(alpha: 0.1),
          scheme.surface,
        ),
        side: BorderSide(color: c.withValues(alpha: 0.4)),
        shape: StadiumBorder(side: BorderSide(color: c.withValues(alpha: 0.4))),
        onSelected: (_) => onTap(),
      ),
    );
  }
}

/// Settings › Saved places.
class SavedPlacesCard extends StatelessWidget {
  const SavedPlacesCard({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final places = savedPlaces(store);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: Icon(Icons.bookmark_added_outlined, color: scheme.primary),
            title: const Text('Saved places'),
            subtitle: const Text(
              'Pills for an appointment’s Where: Home, Work and your own',
            ),
          ),
          for (final p in places)
            ListTile(
              contentPadding: const EdgeInsets.only(left: 24, right: 8),
              leading: CircleAvatar(
                backgroundColor: Color(p.color).withValues(alpha: 0.16),
                child: Icon(placeIcon(p.icon), color: Color(p.color)),
              ),
              title: Text(p.name),
              subtitle: Text(
                p.hasAddress ? p.address : 'No address yet',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => editPlace(context, p),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => editPlace(context, null),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add a place'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// New ([place] null) or edit a saved place. Returns what was saved.
Future<SavedPlace?> editPlace(BuildContext context, SavedPlace? place) =>
    showModalBottomSheet<SavedPlace>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _PlaceEditor(place: place),
    );

class _PlaceEditor extends StatefulWidget {
  const _PlaceEditor({this.place});
  final SavedPlace? place;

  @override
  State<_PlaceEditor> createState() => _PlaceEditorState();
}

class _PlaceEditorState extends State<_PlaceEditor> {
  late final _name = TextEditingController(text: widget.place?.name ?? '');
  late final _address = TextEditingController(
    text: widget.place?.address ?? '',
  );
  late String _icon = widget.place?.icon ?? 'place';
  late int _color = widget.place?.color ?? placeColors[2];
  List<PlaceHit> _hits = const [];
  Timer? _wait;

  @override
  void dispose() {
    _wait?.cancel();
    _name.dispose();
    _address.dispose();
    super.dispose();
  }

  void _onAddress(String text) {
    _wait?.cancel();
    if (text.trim().length < 4) {
      setState(() => _hits = const []);
      return;
    }
    final store = StoreScope.read(context);
    _wait = Timer(const Duration(milliseconds: 500), () async {
      final hits = await placeSearch.find(text, near: await placeNear(store));
      if (!mounted || _address.text != text) return;
      setState(() => _hits = hits);
    });
  }

  Future<void> _done() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    final store = StoreScope.read(context);
    final nav = Navigator.of(context);
    final p =
        (widget.place ??
                SavedPlace(
                  id: 'p${store.now.millisecondsSinceEpoch}',
                  name: name,
                ))
            .copyWith(
              name: name,
              address: _address.text.trim(),
              icon: _icon,
              color: _color,
            );
    await savePlace(store, p);
    nav.pop(p);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final c = Color(_color);
    final p = widget.place;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: c,
                  child: Icon(placeIcon(_icon), color: Colors.white),
                ),
                const SizedBox(width: 12),
                Text(
                  p == null ? 'New place' : 'Edit ${p.name}',
                  style: text.titleLarge,
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Name',
                hintText: 'Mom’s, Gym, Dr. Lee…',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _address,
              keyboardType: TextInputType.streetAddress,
              onChanged: _onAddress,
              decoration: const InputDecoration(
                labelText: 'Address',
                hintText: 'Search a place or address',
                prefixIcon: Icon(Icons.place_outlined),
                border: OutlineInputBorder(),
              ),
            ),
            for (final h in _hits)
              ListTile(
                dense: true,
                leading: const Icon(Icons.location_on_outlined),
                title: Text(h.title),
                subtitle: h.detail.isEmpty ? null : Text(h.detail),
                onTap: () => setState(() {
                  _address.text = h.full;
                  _hits = const [];
                  FocusManager.instance.primaryFocus?.unfocus();
                }),
              ),
            const SizedBox(height: 16),
            Text('Icon', style: text.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final e in placeIcons.entries)
                  Bouncy(
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => setState(() => _icon = e.key),
                      child: CircleAvatar(
                        radius: 21,
                        backgroundColor: _icon == e.key
                            ? c
                            : scheme.surfaceContainerHigh,
                        child: Icon(
                          e.value,
                          size: 20,
                          color: _icon == e.key
                              ? Colors.white
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Color', style: text.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final col in placeColors)
                  GestureDetector(
                    onTap: () => setState(() => _color = col),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: Color(col),
                        shape: BoxShape.circle,
                        border: Border.all(
                          width: 3,
                          color: _color == col
                              ? scheme.onSurface
                              : Colors.transparent,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _done,
              style: FilledButton.styleFrom(
                backgroundColor: c,
                minimumSize: const Size.fromHeight(48),
                shape: const StadiumBorder(),
              ),
              child: const Text('Save place'),
            ),
            if (p != null && !p.builtIn)
              TextButton(
                onPressed: () async {
                  final store = StoreScope.read(context);
                  final nav = Navigator.of(context);
                  await deletePlace(store, p.id);
                  nav.pop();
                },
                child: Text(
                  'Delete place',
                  style: TextStyle(color: scheme.error),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// An address box for anywhere a place can be typed: search suggestions
/// as you type (only the typed text is sent) and your saved places as
/// pills underneath. [onCommit] runs when an address is picked (pill or
/// suggestion), submitted, or the box loses focus.
class AddressInput extends StatefulWidget {
  const AddressInput({
    super.key,
    required this.controller,
    this.label = 'Where',
    this.hint = 'Search a place or address',
    this.autofocus = false,
    this.onChanged,
    this.onCommit,
    this.outlined = true,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final bool autofocus;
  final VoidCallback? onChanged;
  final ValueChanged<String>? onCommit;
  final bool outlined;

  @override
  State<AddressInput> createState() => _AddressInputState();
}

class _AddressInputState extends State<AddressInput> {
  final _focus = FocusNode();
  List<PlaceHit> _hits = const [];
  bool _looking = false;
  Timer? _wait;
  String _picked = '';

  /// Where suggestions are centered (null: anywhere).
  (double, double)? _near;
  bool _warmed = false;

  /// First tap in the field: ask for location once, and look it up now
  /// so the first search is already near you.
  Future<void> _warm() async {
    if (_warmed) return;
    _warmed = true;
    final store = StoreScope.read(context);
    await placeLocationAsk(store);
    final n = await placeNear(store);
    if (mounted) setState(() => _near = n);
  }

  @override
  void initState() {
    super.initState();
    _picked = widget.controller.text.trim();
    _focus.addListener(() {
      if (_focus.hasFocus) unawaited(_warm());
      if (!_focus.hasFocus) {
        widget.onCommit?.call(widget.controller.text.trim());
      }
    });
  }

  @override
  void dispose() {
    _wait?.cancel();
    _focus.dispose();
    super.dispose();
  }

  void _typed(String text) {
    widget.onChanged?.call();
    _wait?.cancel();
    if (text.trim() == _picked || text.trim().length < 4) {
      setState(() => _hits = const []);
      return;
    }
    final store = StoreScope.read(context);
    _wait = Timer(const Duration(milliseconds: 500), () async {
      if (!mounted) return;
      setState(() => _looking = true);
      final near = await placeNear(store);
      final hits = await placeSearch.find(text, near: near);
      if (!mounted || widget.controller.text != text) return;
      setState(() {
        _looking = false;
        _hits = hits;
        _near = near;
      });
    });
  }

  void _pick(String address) {
    _wait?.cancel();
    setState(() {
      _picked = address.trim();
      widget.controller.value = TextEditingValue(
        text: address,
        selection: TextSelection.collapsed(offset: address.length),
      );
      _hits = const [];
      _looking = false;
    });
    widget.onChanged?.call();
    widget.onCommit?.call(address.trim());
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: widget.controller,
        focusNode: _focus,
        autofocus: widget.autofocus,
        keyboardType: TextInputType.streetAddress,
        textCapitalization: TextCapitalization.words,
        onChanged: _typed,
        onSubmitted: (v) => widget.onCommit?.call(v.trim()),
        decoration: InputDecoration(
          labelText: widget.label,
          hintText: widget.hint,
          prefixIcon: const Icon(Icons.place_outlined),
          suffixIcon: _looking
              ? const Padding(
                  padding: EdgeInsets.all(14),
                  child: SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : null,
          border: widget.outlined ? const OutlineInputBorder() : null,
        ),
      ),
      if (_hits.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
          child: Text(
            _near != null
                ? 'Nearby first'
                : 'Tip: allow location (Settings › Apps › Calm Tasks) '
                      'for places near you',
            key: const ValueKey('near-hint'),
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      for (final h in _hits)
        ListTile(
          dense: true,
          contentPadding: const EdgeInsets.only(left: 8),
          leading: const Icon(Icons.location_on_outlined),
          title: Text(h.title),
          subtitle: h.detail.isEmpty ? null : Text(h.detail),
          onTap: () {
            _pick(h.full);
            FocusManager.instance.primaryFocus?.unfocus();
          },
        ),
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: PlacePills(current: widget.controller.text, onPick: _pick),
      ),
    ],
  );
}
