import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/plants.dart';
import 'task_store.dart';

/// The user's plants (pref `plants`) and the built-in care guide.
/// Waterings from the home screen widget arrive in pref `plants_watered`
/// and are folded in on load. One per store.
class PlantStore extends ChangeNotifier {
  PlantStore(this._store, {Future<String> Function()? loadGuide}) {
    _store.addListener(_reload);
    _reload();
    (loadGuide ?? () => rootBundle.loadString('assets/plants/guide.json'))()
        .then((raw) {
          guide = parseGuide(raw);
          notifyListeners();
        })
        .catchError((Object _) {});
  }

  static final _forStore = Expando<PlantStore>();
  static PlantStore of(TaskStore store) =>
      _forStore[store] ??= PlantStore(store);

  final TaskStore _store;
  String? _raw;
  String? _rawWidget;
  List<Plant> plants = const [];
  List<PlantGuide> guide = const [];

  DateTime get now => _store.now;

  PlantGuide? guideFor(Plant p) =>
      guide.where((g) => g.key == p.guideKey).firstOrNull;

  Plant? plant(String id) => plants.where((p) => p.id == id).firstOrNull;

  int get thirsty => plants.where((p) => p.thirsty(now)).length;

  void _reload() {
    final raw = _store.pref('plants');
    final w = _store.pref('plants_watered');
    if (raw == _raw && w == _rawWidget) return;
    _raw = raw;
    _rawWidget = w;
    plants = parsePlants(raw);
    final merged = mergeWidgetWaterings(plants, w);
    if (merged != null) {
      plants = merged;
      // Save outside the listener call.
      Future.microtask(() => _save(merged));
    }
    notifyListeners();
  }

  Future<void> _save(List<Plant> next) async {
    plants = next;
    _raw = encodePlants(next);
    notifyListeners();
    await _store.setPref('plants', _raw!);
    await _store.refreshWidgets();
  }

  static String _id() =>
      '${DateTime.now().microsecondsSinceEpoch}${Random().nextInt(999)}';

  Future<Plant> add({
    required String name,
    PlantGuide? guide,
    String? photo,
    int? waterDays,
    String place = '',
    bool wateredToday = false,
  }) async {
    var p = Plant(
      id: _id(),
      name: name.trim().isEmpty ? (guide?.name ?? 'My plant') : name.trim(),
      guideKey: guide?.key,
      photo: photo,
      waterDays: waterDays ?? guide?.waterDays ?? 7,
      place: place.trim(),
      added: now,
    );
    if (wateredToday) p = p.wateredAt(now);
    await _save([...plants, p]);
    return p;
  }

  Future<void> update(Plant p) => _save([
    for (final x in plants)
      if (x.id == p.id) p else x,
  ]);

  Future<void> water(String id) async {
    final p = plant(id);
    if (p != null) await update(p.wateredAt(now));
  }

  /// Takes back the newest watering (an accidental tap).
  Future<void> unwater(String id) async {
    final p = plant(id);
    if (p == null || p.watered.isEmpty) return;
    await update(p.copyWith(watered: p.watered.sublist(1)));
  }

  Future<void> remove(String id) async {
    final p = plant(id);
    await _save([
      for (final x in plants)
        if (x.id != id) x,
    ]);
    final photo = p?.photo;
    if (photo != null) {
      try {
        await File(photo).delete();
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _store.removeListener(_reload);
    super.dispose();
  }
}
