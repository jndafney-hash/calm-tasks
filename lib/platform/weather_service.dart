import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/weather.dart';
import '../data/task_store.dart';

/// Where the weather comes from and the latest forecast. One per store
/// ([WeatherService.of]). Fetched when the app opens or comes back, at
/// most once an hour; nothing runs in the background.
///
/// Prefs: `weather_on`, `weather_units` (f/c), `weather_auto` (use the
/// phone's location when allowed), `weather_place` (typed city, JSON),
/// `weather_cache` (last answer).
class WeatherService extends ChangeNotifier {
  WeatherService(this._store, {Future<String> Function(Uri)? get})
    : _get = get ?? _httpGet {
    _loadCache();
  }

  static final _forStore = Expando<WeatherService>();
  static WeatherService of(TaskStore store) =>
      _forStore[store] ??= WeatherService(store);

  static const _channel = MethodChannel('calm_tasks/location');
  static const _maxAge = Duration(hours: 1);

  final TaskStore _store;
  final Future<String> Function(Uri) _get;

  Forecast? forecast;

  /// Where [forecast] is for ("Portland" or "Your location").
  String placeLabel = '';
  DateTime? fetchedAt;
  bool loading = false;
  String? error;

  bool get enabled => _store.pref('weather_on') == '1';
  bool get fahrenheit => (_store.pref('weather_units') ?? 'f') == 'f';
  bool get useLocation => _store.pref('weather_auto') == '1';
  Place? get place {
    final raw = _store.pref('weather_place');
    if (raw == null || raw.isEmpty) return null;
    try {
      return Place.fromJson(jsonDecode(raw));
    } on FormatException {
      return null;
    }
  }

  /// Roughly where you are, for nearer address suggestions: the phone's
  /// coarse location if you've allowed it, else the city you picked for
  /// the weather; null if neither. Rounded to about 10 km, asked at most
  /// once every 15 minutes.
  Future<(double, double)?> roughLocation() async {
    final at = _roughAt;
    if (at != null && DateTime.now().difference(at) < _roughAge) return _rough;
    double? lat, lon;
    if (await locationState() == 'on') {
      final m = await _invoke<Map<Object?, Object?>>('where');
      if (m != null && m['lat'] is num && m['lon'] is num) {
        lat = (m['lat'] as num).toDouble();
        lon = (m['lon'] as num).toDouble();
      }
    }
    final p = place;
    if (lat == null && p != null) {
      lat = p.lat;
      lon = p.lon;
    }
    double r(double v) => (v * 10).roundToDouble() / 10;
    _rough = lat == null || lon == null ? null : (r(lat), r(lon));
    _roughAt = DateTime.now();
    return _rough;
  }

  (double, double)? _rough;
  DateTime? _roughAt;
  static const _roughAge = Duration(minutes: 15);

  /// Shown only when on and known.
  Forecast? get shown => enabled ? forecast : null;

  void _loadCache() {
    final raw = _store.pref('weather_cache');
    if (raw == null || raw.isEmpty) return;
    try {
      final j = jsonDecode(raw) as Map;
      final f = j['f'] == true;
      forecast = Forecast.parse(j['body'] as String, fahrenheit: f);
      fetchedAt = DateTime.fromMillisecondsSinceEpoch(j['at'] as int);
      placeLabel = j['place'] as String? ?? '';
    } catch (_) {
      forecast = null;
    }
  }

  Future<void> setEnabled(bool on) async {
    await _store.setPref('weather_on', on ? '1' : '');
    notifyListeners();
    if (on) await refresh(force: true);
  }

  Future<void> setFahrenheit(bool f) async {
    await _store.setPref('weather_units', f ? 'f' : 'c');
    await refresh(force: true);
  }

  Future<void> setPlace(Place p) async {
    await _store.setPref('weather_place', jsonEncode(p.toJson()));
    await refresh(force: true);
  }

  /// Turns "use my location" on (asks Android first); false if refused.
  Future<bool> setUseLocation(bool on) async {
    if (on && await locationState() != 'on') {
      final s = await _invoke<String>('request');
      if (s != 'on') {
        notifyListeners();
        return false;
      }
    }
    await _store.setPref('weather_auto', on ? '1' : '');
    await refresh(force: true);
    return true;
  }

  /// From the address field, the first time: asks Android once for
  /// approximate location, so suggestions can favor places near you.
  Future<void> askForPlacesOnce() async {
    if (_store.pref('places_loc_asked') == '1') return;
    if (await locationState() != 'ask') return;
    await _store.setQuietPref('places_loc_asked', '1');
    await _invoke<String>('request');
    _roughAt = null; // look again now that it may be allowed
  }

  /// "on", "ask", "off" or "none" (not on this platform).
  Future<String> locationState() async =>
      await _invoke<String>('state') ?? 'none';

  Future<T?> _invoke<T>(String method) async {
    try {
      return await _channel.invokeMethod<T>(method);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Fetches if on and the last answer is over an hour old (or [force]).
  Future<void> refresh({bool force = false}) async {
    if (!enabled || loading) return;
    final now = DateTime.now();
    if (!force &&
        forecast != null &&
        fetchedAt != null &&
        now.difference(fetchedAt!) < _maxAge &&
        forecast!.fahrenheit == fahrenheit) {
      return;
    }
    loading = true;
    error = null;
    notifyListeners();
    try {
      double? lat, lon;
      var label = '';
      if (useLocation) {
        final m = await _invoke<Map<Object?, Object?>>('where');
        if (m != null && m['lat'] is num && m['lon'] is num) {
          lat = (m['lat'] as num).toDouble();
          lon = (m['lon'] as num).toDouble();
          label = 'Your location';
        }
      }
      final p = place;
      if (lat == null && p != null) {
        lat = p.lat;
        lon = p.lon;
        label = p.name;
      }
      if (lat == null || lon == null) {
        error = 'Choose a city in Settings to see the weather.';
        return;
      }
      final f = fahrenheit;
      final body = await _get(forecastUri(lat, lon, fahrenheit: f));
      final parsed = Forecast.parse(body, fahrenheit: f);
      if (parsed == null) throw const FormatException('weather');
      forecast = parsed;
      fetchedAt = now;
      placeLabel = label;
      await _store.setPref(
        'weather_cache',
        jsonEncode({
          'at': now.millisecondsSinceEpoch,
          'f': f,
          'place': label,
          'body': body,
        }),
      );
    } catch (e) {
      // Keep showing the last forecast; say so only if there is none.
      error = forecast == null ? 'Couldn’t get the weather. Online?' : null;
      debugPrint('weather failed: $e');
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// Cities matching [query] (for Settings).
  Future<List<Place>> search(String query) async {
    if (query.trim().length < 2) return const [];
    try {
      return parsePlaces(await _get(placeSearchUri(query)));
    } catch (e) {
      debugPrint('place search failed: $e');
      return const [];
    }
  }
}

Future<String> _httpGet(Uri uri) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final res = await (await client.getUrl(uri))
        .close()
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
    // A forecast is a few KB; refuse anything huge.
    final bytes = <int>[];
    await for (final chunk in res.timeout(const Duration(seconds: 15))) {
      bytes.addAll(chunk);
      if (bytes.length > 2 * 1024 * 1024) throw const HttpException('too big');
    }
    return utf8.decode(bytes);
  } finally {
    client.close();
  }
}

/// Asks once for location from the address field; tests swap it.
Future<void> Function(TaskStore store) placeLocationAsk = (s) =>
    WeatherService.of(s).askForPlacesOnce();

/// Rough location for nearer address suggestions; tests swap it.
Future<(double, double)?> Function(TaskStore store) placeNear = (s) =>
    WeatherService.of(s).roughLocation();
