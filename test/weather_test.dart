import 'dart:convert';

import 'package:calm_tasks/core/weather.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/weather_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// An Open-Meteo-shaped answer.
String fakeForecast({int code = 61, double temp = 54.4, bool day = true}) =>
    jsonEncode({
      'current': {
        'temperature_2m': temp,
        'apparent_temperature': temp - 3,
        'weather_code': code,
        'is_day': day ? 1 : 0,
        'wind_speed_10m': 9.2,
      },
      'hourly': {
        'time': [
          for (var h = 0; h < 24; h++)
            '2026-12-22T${h.toString().padLeft(2, '0')}:00',
        ],
        'temperature_2m': [for (var h = 0; h < 24; h++) 40 + h * 0.5],
        'weather_code': [for (var h = 0; h < 24; h++) h < 12 ? 61 : 3],
        'precipitation_probability': [for (var h = 0; h < 24; h++) 60 - h],
        'is_day': [for (var h = 0; h < 24; h++) h >= 7 && h < 17 ? 1 : 0],
      },
      'daily': {
        'time': [for (var d = 22; d <= 31; d++) '2026-12-$d'],
        'weather_code': [61, 3, 0, 2, 71, 95, 45, 0, 1, 80],
        'temperature_2m_max': [56, 52, 49, 50, 35, 58, 47, 51, 53, 55],
        'temperature_2m_min': [44, 41, 36, 38, 28, 45, 39, 37, 40, 42],
        'precipitation_probability_max': [80, 20, 0, 5, 70, 90, 10, 0, 0, 60],
        'sunrise': [for (var d = 22; d <= 31; d++) '2026-12-${d}T07:51'],
        'sunset': [for (var d = 22; d <= 31; d++) '2026-12-${d}T16:31'],
      },
    });

void main() {
  test('weather codes and parsing', () {
    expect(skyOf(0), Sky.clear);
    expect(skyOf(2), Sky.partly);
    expect(skyOf(48), Sky.fog);
    expect(skyOf(55), Sky.drizzle);
    expect(skyOf(81), Sky.rain);
    expect(skyOf(86), Sky.snow);
    expect(skyOf(99), Sky.storm);
    expect(skyLabel(61), 'Light rain');

    final f = Forecast.parse(fakeForecast(), fahrenheit: true)!;
    expect(f.current.sky, Sky.rain);
    expect(formatTemp(f.current.temp), '54°');
    expect(f.days, hasLength(10));
    expect(f.on(DateTime(2026, 12, 26))!.sky, Sky.snow);
    expect(f.on(DateTime(2027, 1, 9)), isNull);
    expect(f.nextHours(DateTime(2026, 12, 22, 9, 30), n: 3).first.at.hour, 9);
    expect(Forecast.parse('nope', fahrenheit: true), isNull);
    expect(Forecast.parse('{"current": {}}', fahrenheit: true), isNull);
  });

  test('only a rough location leaves the phone', () {
    final u = forecastUri(45.523064, -122.676483, fahrenheit: true);
    expect(u.host, 'api.open-meteo.com');
    expect(u.scheme, 'https');
    expect(u.queryParameters['latitude'], '45.52');
    expect(u.queryParameters['longitude'], '-122.68');
    expect(u.queryParameters['temperature_unit'], 'fahrenheit');
    expect(
      forecastUri(1, 2, fahrenheit: false).queryParameters,
      isNot(contains('temperature_unit')),
    );
  });

  test('city search results', () {
    final places = parsePlaces(
      jsonEncode({
        'results': [
          {
            'name': 'Portland',
            'admin1': 'Oregon',
            'country': 'United States',
            'latitude': 45.52,
            'longitude': -122.68,
          },
          {'name': 'Broken'},
        ],
      }),
    );
    expect(places.single.label, 'Portland, Oregon, United States');
    expect(parsePlaces('garbage'), isEmpty);
  });

  test(
    'service: off by default, city, hourly cache, keeps last on failure',
    () async {
      final store = TaskStore(MemoryTaskRepository());
      await store.load(seed: false);
      final asked = <Uri>[];
      var fail = false;
      final w = WeatherService(
        store,
        get: (u) async {
          asked.add(u);
          if (fail) throw Exception('offline');
          return fakeForecast();
        },
      );
      await w.refresh();
      expect(asked, isEmpty, reason: 'off until turned on');

      await store.setPref('weather_on', '1');
      await w.refresh();
      expect(asked, isEmpty);
      expect(w.error, contains('Choose a city'));

      await w.setPlace(
        const Place(name: 'Portland', lat: 45.523, lon: -122.676),
      );
      expect(asked, hasLength(1));
      expect(w.shown!.current.code, 61);
      expect(w.placeLabel, 'Portland');

      await w.refresh();
      expect(asked, hasLength(1), reason: 'fresh for an hour');

      fail = true;
      await w.refresh(force: true);
      expect(w.shown, isNotNull, reason: 'the last forecast stays');
      expect(w.error, isNull);

      // A new copy (app restart) starts from the saved answer, no network.
      final again = WeatherService(store, get: (u) async => throw Exception());
      expect(again.shown!.current.code, 61);

      await w.setEnabled(false);
      expect(w.shown, isNull);
    },
  );
}
