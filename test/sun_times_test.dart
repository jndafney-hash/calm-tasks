import 'package:calm_tasks/core/weather.dart';
import 'package:calm_tasks/ui/weather/weather_widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('sunrise and sunset times', (tester) async {
    final d = DayForecast(
      day: DateTime(2026, 12, 23),
      code: 0,
      high: 60,
      low: 40,
      rainChance: 0,
      sunrise: DateTime(2026, 12, 23, 7, 24),
      sunset: DateTime(2026, 12, 23, 17, 41),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SunTimes(day: d, labels: true)),
      ),
    );
    expect(find.text('Sunrise 7:24 AM'), findsOneWidget);
    expect(find.text('Sunset 5:41 PM'), findsOneWidget);
    expect(daylight(d.sunrise!, d.sunset!), '10h 17m of daylight');
  });
}
