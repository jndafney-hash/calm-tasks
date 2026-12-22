/// Weather from Open-Meteo (free, no account, no key). Pure Dart: the
/// models, the request URLs and parsing. Fetching lives in
/// platform/weather_service.dart.
library;

import 'dart:convert';

/// What the sky is doing, from the WMO weather code.
enum Sky { clear, partly, cloudy, fog, drizzle, rain, snow, storm }

Sky skyOf(int code) => switch (code) {
  0 => Sky.clear,
  1 || 2 => Sky.partly,
  3 => Sky.cloudy,
  45 || 48 => Sky.fog,
  >= 51 && <= 57 => Sky.drizzle,
  >= 61 && <= 67 || >= 80 && <= 82 => Sky.rain,
  >= 71 && <= 77 || 85 || 86 => Sky.snow,
  >= 95 => Sky.storm,
  _ => Sky.cloudy,
};

/// "Light rain", "Clear"… for a WMO code.
String skyLabel(int code) => switch (code) {
  0 => 'Clear',
  1 => 'Mostly clear',
  2 => 'Partly cloudy',
  3 => 'Cloudy',
  45 || 48 => 'Foggy',
  51 || 53 || 55 => 'Drizzle',
  56 || 57 => 'Freezing drizzle',
  61 => 'Light rain',
  63 => 'Rain',
  65 => 'Heavy rain',
  66 || 67 => 'Freezing rain',
  71 => 'Light snow',
  73 => 'Snow',
  75 => 'Heavy snow',
  77 => 'Snow grains',
  80 => 'Showers',
  81 => 'Rain showers',
  82 => 'Heavy showers',
  85 || 86 => 'Snow showers',
  95 => 'Thunderstorm',
  96 || 99 => 'Storm with hail',
  _ => 'Cloudy',
};

/// How strong rain or snow is, 0–1 (for the effects).
double skyStrength(int code) => switch (code) {
  51 || 61 || 71 || 80 || 85 => 0.35,
  53 || 63 || 73 || 81 || 56 || 66 => 0.65,
  _ => 1.0,
};

class CurrentWeather {
  const CurrentWeather({
    required this.temp,
    required this.code,
    required this.isDay,
    required this.wind,
    required this.feelsLike,
  });

  final double temp;
  final int code;
  final bool isDay;

  /// mph or km/h, as asked.
  final double wind;
  final double feelsLike;

  Sky get sky => skyOf(code);
}

class DayForecast {
  const DayForecast({
    required this.day,
    required this.code,
    required this.high,
    required this.low,
    required this.rainChance,
    this.sunrise,
    this.sunset,
  });

  /// Midnight, local.
  final DateTime day;
  final int code;
  final double high;
  final double low;

  /// 0–100, or null if unknown.
  final int? rainChance;
  final DateTime? sunrise;
  final DateTime? sunset;

  Sky get sky => skyOf(code);
}

class HourForecast {
  const HourForecast({
    required this.at,
    required this.temp,
    required this.code,
    required this.rainChance,
    required this.isDay,
  });

  final DateTime at;
  final double temp;
  final int code;
  final int? rainChance;
  final bool isDay;
}

class Forecast {
  const Forecast({
    required this.current,
    required this.days,
    required this.hours,
    required this.fahrenheit,
  });

  final CurrentWeather current;
  final List<DayForecast> days;
  final List<HourForecast> hours;
  final bool fahrenheit;

  /// [day]'s forecast, if within range.
  DayForecast? on(DateTime day) {
    for (final d in days) {
      if (d.day.year == day.year &&
          d.day.month == day.month &&
          d.day.day == day.day) {
        return d;
      }
    }
    return null;
  }

  /// The next [n] hours from [now].
  List<HourForecast> nextHours(DateTime now, {int n = 12}) {
    final from = now.subtract(const Duration(minutes: 59));
    return hours.where((h) => h.at.isAfter(from)).take(n).toList();
  }

  /// Parses an Open-Meteo forecast answer; null if it isn't one.
  static Forecast? parse(String body, {required bool fahrenheit}) {
    try {
      final j = jsonDecode(body);
      if (j is! Map) return null;
      final c = j['current'] as Map;
      final d = j['daily'] as Map;
      final days = <DayForecast>[];
      final times = (d['time'] as List).cast<String>();
      for (var i = 0; i < times.length; i++) {
        days.add(
          DayForecast(
            day: DateTime.parse(times[i]),
            code: _int(d['weather_code'], i) ?? 3,
            high: _num(d['temperature_2m_max'], i) ?? 0,
            low: _num(d['temperature_2m_min'], i) ?? 0,
            rainChance: _int(d['precipitation_probability_max'], i),
            sunrise: _time(d['sunrise'], i),
            sunset: _time(d['sunset'], i),
          ),
        );
      }
      final hours = <HourForecast>[];
      final h = j['hourly'];
      if (h is Map) {
        final ht = (h['time'] as List).cast<String>();
        for (var i = 0; i < ht.length; i++) {
          hours.add(
            HourForecast(
              at: DateTime.parse(ht[i]),
              temp: _num(h['temperature_2m'], i) ?? 0,
              code: _int(h['weather_code'], i) ?? 3,
              rainChance: _int(h['precipitation_probability'], i),
              isDay: _int(h['is_day'], i) != 0,
            ),
          );
        }
      }
      return Forecast(
        current: CurrentWeather(
          temp: (c['temperature_2m'] as num).toDouble(),
          code: (c['weather_code'] as num).toInt(),
          isDay: (c['is_day'] as num? ?? 1) != 0,
          wind: (c['wind_speed_10m'] as num? ?? 0).toDouble(),
          feelsLike:
              (c['apparent_temperature'] as num? ?? c['temperature_2m'] as num)
                  .toDouble(),
        ),
        days: days,
        hours: hours,
        fahrenheit: fahrenheit,
      );
    } catch (_) {
      return null;
    }
  }
}

double? _num(Object? list, int i) =>
    list is List && i < list.length && list[i] is num
    ? (list[i] as num).toDouble()
    : null;

int? _int(Object? list, int i) => _num(list, i)?.round();

DateTime? _time(Object? list, int i) =>
    list is List && i < list.length && list[i] is String
    ? DateTime.tryParse(list[i] as String)
    : null;

/// Rounds a coordinate to ~1 km before it leaves the phone.
double roughly(double v) => (v * 100).roundToDouble() / 100;

/// The forecast request for a place (coordinates rounded to ~1 km).
Uri forecastUri(
  double lat,
  double lon, {
  required bool fahrenheit,
}) => Uri.https('api.open-meteo.com', '/v1/forecast', {
  'latitude': '${roughly(lat)}',
  'longitude': '${roughly(lon)}',
  'current':
      'temperature_2m,apparent_temperature,weather_code,is_day,wind_speed_10m',
  'hourly': 'temperature_2m,weather_code,precipitation_probability,is_day',
  'daily':
      'weather_code,temperature_2m_max,temperature_2m_min,'
      'precipitation_probability_max,sunrise,sunset',
  'forecast_days': '16',
  'forecast_hours': '24',
  'timezone': 'auto',
  if (fahrenheit) 'temperature_unit': 'fahrenheit',
  if (fahrenheit) 'wind_speed_unit': 'mph',
});

/// A place found by name.
class Place {
  const Place({
    required this.name,
    required this.lat,
    required this.lon,
    this.region = '',
  });

  final String name;

  /// "Oregon, United States".
  final String region;
  final double lat;
  final double lon;

  String get label => region.isEmpty ? name : '$name, $region';

  Map<String, Object> toJson() => {
    'name': name,
    'region': region,
    'lat': lat,
    'lon': lon,
  };

  static Place? fromJson(Object? j) {
    if (j is! Map) return null;
    final lat = j['lat'], lon = j['lon'], name = j['name'];
    if (lat is! num || lon is! num || name is! String) return null;
    return Place(
      name: name,
      region: j['region'] as String? ?? '',
      lat: lat.toDouble(),
      lon: lon.toDouble(),
    );
  }
}

Uri placeSearchUri(String query) => Uri.https(
  'geocoding-api.open-meteo.com',
  '/v1/search',
  {'name': query.trim(), 'count': '6', 'language': 'en', 'format': 'json'},
);

List<Place> parsePlaces(String body) {
  try {
    final j = jsonDecode(body);
    final results = j is Map ? j['results'] : null;
    if (results is! List) return const [];
    return [
      for (final r in results)
        if (r is Map && r['latitude'] is num && r['longitude'] is num)
          Place(
            name: r['name'] as String? ?? '',
            region: [
              r['admin1'],
              r['country'],
            ].whereType<String>().where((s) => s.isNotEmpty).join(', '),
            lat: (r['latitude'] as num).toDouble(),
            lon: (r['longitude'] as num).toDouble(),
          ),
    ];
  } catch (_) {
    return const [];
  }
}

/// "54°".
String formatTemp(double t) => '${t.round()}°';
