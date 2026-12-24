import 'dart:ui' as ui;

import 'package:calm_tasks/core/weather.dart';
import 'package:calm_tasks/ui/weather/screen_weather.dart';
import 'package:calm_tasks/ui/weather/weather_effects.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

CurrentWeather _w(int code, {bool day = true, double wind = 3}) =>
    CurrentWeather(temp: 50, code: code, isDay: day, wind: wind, feelsLike: 50);

void _paint(CustomPainter p) {
  final rec = ui.PictureRecorder();
  p.paint(Canvas(rec), const Size(400, 600));
  rec.endRecording().dispose();
}

void main() {
  test('page effect follows the weather', () {
    expect(ScreenWeather.fxFor(_w(63), windy: false), ScreenFx.rain);
    expect(ScreenWeather.fxFor(_w(95), windy: true), ScreenFx.rain);
    expect(ScreenWeather.fxFor(_w(73), windy: true), ScreenFx.snow);
    expect(ScreenWeather.fxFor(_w(2), windy: true), ScreenFx.wind);
    expect(ScreenWeather.fxFor(_w(0), windy: false), isNull);
  });

  test('every sky and effect paints at any moment', () {
    for (final code in [0, 2, 3, 45, 51, 63, 73, 95]) {
      for (final day in [true, false]) {
        for (final t in [0.0, 0.3, 5.4, 61.0]) {
          _paint(
            SkyPainter(
              weather: _w(code, day: day),
              t: t,
              dark: !day,
              ink: Colors.blue,
            ),
          );
        }
      }
    }
    for (final fx in ScreenFx.values) {
      for (final t in [0.0, 3.0, 40.0, 119.0]) {
        _paint(ScreenWeatherPainter(fx: fx, t: t, strength: 0.6, dark: false));
      }
    }
  });

  testWidgets('page effect stays out of the way in tests and of taps', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Stack(
          children: [
            Center(
              child: TextButton(
                onPressed: () => taps++,
                child: const Text('Tap'),
              ),
            ),
            Positioned.fill(
              child: ScreenWeather(weather: _w(63), windy: false),
            ),
          ],
        ),
      ),
    );
    await tester.tap(find.text('Tap'));
    expect(taps, 1);
    expect(find.byType(ScreenWeatherPainter), findsNothing);
  });

  testWidgets('header sky rests while the page covers it', (tester) async {
    WeatherBackdrop.loop = true;
    addTearDown(() => WeatherBackdrop.loop = false);
    final covered = ValueNotifier<double>(0);
    addTearDown(covered.dispose);
    final key = GlobalKey<WeatherBackdropState>();
    await tester.pumpWidget(
      MaterialApp(
        home: WeatherBackdrop(
          key: key,
          weather: _w(0),
          covered: covered,
          playFor: const Duration(seconds: 2),
        ),
      ),
    );
    AnimationController clock() =>
        tester
                .widget<AnimatedBuilder>(
                  find
                      .descendant(
                        of: find.byType(WeatherBackdrop),
                        matching: find.byType(AnimatedBuilder),
                      )
                      .first,
                )
                .listenable
            as AnimationController;
    // Keeps going past one round.
    await tester.pump(const Duration(seconds: 3));
    expect(clock().isAnimating, isTrue);
    covered.value = 1;
    await tester.pump();
    expect(clock().isAnimating, isFalse);
    covered.value = 0;
    await tester.pump();
    expect(clock().isAnimating, isTrue);
    await tester.pumpWidget(const SizedBox());
  });
}
