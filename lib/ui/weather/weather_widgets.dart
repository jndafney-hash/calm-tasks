import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/weather.dart';
import '../../platform/weather_service.dart';
import '../store_scope.dart';
import '../widgets/bouncy.dart';
import 'weather_effects.dart';

WeatherService weatherOf(BuildContext context) =>
    WeatherService.of(StoreScope.read(context));

/// "☀ 61° Clear" next to Today's date; tap for the forecast.
class WeatherPill extends StatelessWidget {
  const WeatherPill({super.key, required this.service, this.onTap});

  final WeatherService service;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final f = service.shown;
    if (f == null) return const SizedBox.shrink();
    final c = f.current;
    final color = skyColor(c.sky, day: c.isDay);
    final scheme = Theme.of(context).colorScheme;
    return Bouncy(
      child: Material(
        color: Color.alphaBlend(
          color.withValues(alpha: 0.14),
          scheme.surfaceContainerLowest,
        ),
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(skyIcon(c.sky, day: c.isDay), size: 18, color: color),
                const SizedBox(width: 6),
                Text(
                  formatTemp(c.temp),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    skyLabel(c.code),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 13,
                    ),
                  ),
                ),
                if (f.on(DateTime.now()) case final d?
                    when d.sunrise != null && d.sunset != null) ...[
                  const SizedBox(width: 8),
                  SunTimes(day: d, size: 12),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Now, the next hours and the coming days.
Future<void> showForecast(BuildContext context, WeatherService service) {
  final f = service.shown;
  if (f == null) return Future.value();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) {
      final scheme = Theme.of(context).colorScheme;
      final text = Theme.of(context).textTheme;
      final c = f.current;
      final now = DateTime.now();
      final hours = f.nextHours(now);
      final days = f.days.take(10).toList();
      final lo = days
          .map((d) => d.low)
          .fold(double.infinity, (a, b) => a < b ? a : b);
      final hi = days
          .map((d) => d.high)
          .fold(-double.infinity, (a, b) => a > b ? a : b);
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        maxChildSize: 0.95,
        builder: (context, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            Row(
              children: [
                Icon(
                  skyIcon(c.sky, day: c.isDay),
                  size: 52,
                  color: skyColor(c.sky, day: c.isDay),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        formatTemp(c.temp),
                        style: text.displaySmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        '${skyLabel(c.code)} · feels like ${formatTemp(c.feelsLike)}',
                        style: text.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              [
                if (service.placeLabel.isNotEmpty) service.placeLabel,
                'wind ${c.wind.round()} ${f.fahrenheit ? 'mph' : 'km/h'}',
                if (service.fetchedAt != null)
                  'updated ${formatMinutes(service.fetchedAt!.hour * 60 + service.fetchedAt!.minute)}',
              ].join(' · '),
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
            if (f.on(now) case final d?
                when d.sunrise != null && d.sunset != null) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  SunTimes(day: d, size: 15, labels: true),
                  const Spacer(),
                  Text(
                    daylight(d.sunrise!, d.sunset!),
                    style: text.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
            if (hours.isNotEmpty) ...[
              const SizedBox(height: 18),
              SizedBox(
                height: 92,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: hours.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) {
                    final h = hours[i];
                    final sky = skyOf(h.code);
                    return Container(
                      width: 58,
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            i == 0 ? 'Now' : formatHour(h.at),
                            style: text.labelSmall,
                          ),
                          Icon(
                            skyIcon(sky, day: h.isDay),
                            size: 22,
                            color: skyColor(sky, day: h.isDay),
                          ),
                          Text(
                            formatTemp(h.temp),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
            const SizedBox(height: 18),
            for (final d in days)
              _DayRow(day: d, lo: lo, hi: hi, today: dayOf(now)),
          ],
        ),
      );
    },
  );
}

String formatHour(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$h ${t.hour < 12 ? 'AM' : 'PM'}';
}

class _DayRow extends StatelessWidget {
  const _DayRow({
    required this.day,
    required this.lo,
    required this.hi,
    required this.today,
  });

  final DayForecast day;
  final double lo;
  final double hi;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = skyColor(day.sky);
    final span = (hi - lo).abs() < 1 ? 1.0 : hi - lo;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          SizedBox(
            width: 54,
            child: Text(
              dayOf(day.day) == today ? 'Today' : weekdayShort(day.day),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          Icon(skyIcon(day.sky), size: 22, color: color),
          SizedBox(
            width: 44,
            child: Text(
              (day.rainChance ?? 0) >= 20 ? '${day.rainChance}%' : '',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: skyColor(Sky.rain),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          SizedBox(
            width: 34,
            child: Text(
              formatTemp(day.low),
              textAlign: TextAlign.right,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final a = (day.low - lo) / span * box.maxWidth;
                final b = (day.high - lo) / span * box.maxWidth;
                return Stack(
                  children: [
                    Container(
                      height: 6,
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    Positioned(
                      left: a,
                      width: (b - a).clamp(6, box.maxWidth),
                      child: Container(
                        height: 6,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF7FB7D9), Color(0xFFF2B33D)],
                          ),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 34,
            child: Text(
              formatTemp(day.high),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// A tiny forecast icon for calendar days (nothing past the forecast).
class DayWeatherIcon extends StatelessWidget {
  const DayWeatherIcon({super.key, required this.day, this.size = 12});

  final DateTime day;
  final double size;

  @override
  Widget build(BuildContext context) {
    final service = WeatherService.of(StoreScope.of(context));
    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        final d = service.shown?.on(day);
        if (d == null) return SizedBox(width: size, height: size);
        return Tooltip(
          message:
              '${skyLabel(d.code)}, ${formatTemp(d.high)} / ${formatTemp(d.low)}',
          child: Icon(skyIcon(d.sky), size: size, color: skyColor(d.sky)),
        );
      },
    );
  }
}

/// "☀ Clear · 61° / 44° · 20% rain" for a calendar day.
class DayWeatherLine extends StatelessWidget {
  const DayWeatherLine({super.key, required this.day});

  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final service = WeatherService.of(StoreScope.of(context));
    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        final d = service.shown?.on(day);
        if (d == null) return const SizedBox.shrink();
        final scheme = Theme.of(context).colorScheme;
        return Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(
            children: [
              Icon(skyIcon(d.sky), size: 16, color: skyColor(d.sky)),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  [
                    skyLabel(d.code),
                    '${formatTemp(d.high)} / ${formatTemp(d.low)}',
                    if ((d.rainChance ?? 0) >= 20) '${d.rainChance}% rain',
                  ].join(' · '),
                  style: TextStyle(
                    fontSize: 13,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Settings: weather on/off, where, units.
class WeatherCard extends StatefulWidget {
  const WeatherCard({super.key});

  @override
  State<WeatherCard> createState() => _WeatherCardState();
}

class _WeatherCardState extends State<WeatherCard> {
  String _locState = 'ask';

  @override
  void initState() {
    super.initState();
    weatherOf(context).locationState().then((s) {
      if (mounted) setState(() => _locState = s);
    });
  }

  @override
  Widget build(BuildContext context) {
    final w = weatherOf(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: w,
      builder: (context, _) => Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            SwitchListTile(
              secondary: Icon(Icons.wb_sunny_outlined, color: scheme.primary),
              title: const Text('Weather'),
              subtitle: const Text('On Today, and forecasts on the calendar'),
              value: w.enabled,
              onChanged: (v) => w.setEnabled(v),
            ),
            if (w.enabled) ...[
              const Divider(indent: 16, endIndent: 16),
              if (_locState != 'none')
                SwitchListTile(
                  secondary: Icon(
                    Icons.my_location_rounded,
                    color: scheme.primary,
                  ),
                  title: const Text('Use my location'),
                  subtitle: Text(
                    _locState == 'off'
                        ? 'Location is turned off for Calm Tasks in Android '
                              'settings; the city below is used.'
                        : 'Approximate only. Falls back to the city below.',
                  ),
                  value: w.useLocation && _locState == 'on',
                  onChanged: _locState == 'off'
                      ? null
                      : (v) async {
                          await w.setUseLocation(v);
                          final s = await w.locationState();
                          if (mounted) setState(() => _locState = s);
                        },
                ),
              ListTile(
                leading: Icon(
                  Icons.location_city_rounded,
                  color: scheme.primary,
                ),
                title: Text(w.place?.label ?? 'Choose a city'),
                subtitle: const Text('Used when location is off'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _pickCity(context, w),
              ),
              ListTile(
                leading: Icon(Icons.thermostat_rounded, color: scheme.primary),
                title: const Text('Units'),
                trailing: SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: true, label: Text('°F')),
                    ButtonSegment(value: false, label: Text('°C')),
                  ],
                  selected: {w.fahrenheit},
                  onSelectionChanged: (v) => w.setFahrenheit(v.first),
                ),
              ),
              if (w.error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Text(
                    w.error!,
                    style: text.bodySmall?.copyWith(color: scheme.error),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: Text(
                  'Weather comes from Open-Meteo (no account, no ads). Only a '
                  'rough location (about 1 km) is sent, at most once an hour '
                  'while the app is open.',
                  style: text.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _pickCity(BuildContext context, WeatherService w) async {
    final picked = await showModalBottomSheet<Place>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _CitySearch(service: w),
    );
    if (picked != null) await w.setPlace(picked);
  }
}

class _CitySearch extends StatefulWidget {
  const _CitySearch({required this.service});

  final WeatherService service;

  @override
  State<_CitySearch> createState() => _CitySearchState();
}

class _CitySearchState extends State<_CitySearch> {
  Timer? _wait;
  var _results = const <Place>[];
  var _searching = false;

  void _changed(String q) {
    _wait?.cancel();
    _wait = Timer(const Duration(milliseconds: 400), () async {
      setState(() => _searching = true);
      final r = await widget.service.search(q);
      if (mounted) {
        setState(() {
          _results = r;
          _searching = false;
        });
      }
    });
  }

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: TextField(
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'City or town',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searching
                    ? const Padding(
                        padding: EdgeInsets.all(14),
                        child: SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : null,
              ),
              onChanged: _changed,
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final p in _results)
                  ListTile(
                    leading: const Icon(Icons.place_outlined),
                    title: Text(p.name),
                    subtitle: p.region.isEmpty ? null : Text(p.region),
                    onTap: () => Navigator.pop(context, p),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

String _clock(DateTime t, bool use24h) =>
    formatMinutes(t.hour * 60 + t.minute, use24h: use24h);

/// "10h 17m of daylight".
String daylight(DateTime rise, DateTime set) {
  final m = set.difference(rise).inMinutes;
  return '${m ~/ 60}h ${m % 60}m of daylight';
}

/// Sunrise ↑ and sunset ↓ for a day.
class SunTimes extends StatelessWidget {
  const SunTimes({
    super.key,
    required this.day,
    this.size = 13,
    this.labels = false,
  });

  final DayForecast day;
  final double size;

  /// "Sunrise 7:24 AM" rather than just the time.
  final bool labels;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = TextStyle(fontSize: size, color: scheme.onSurfaceVariant);
    final h24 = MediaQuery.of(context).alwaysUse24HourFormat;
    Widget one(IconData icon, Color color, String label, DateTime t) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: size + 4, color: color),
        const SizedBox(width: 3),
        Text(
          labels ? '$label ${_clock(t, h24)}' : _clock(t, h24),
          style: style,
        ),
      ],
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: 'Sunrise',
          child: one(
            Icons.wb_twilight_rounded,
            const Color(0xFFF5A524),
            'Sunrise',
            day.sunrise!,
          ),
        ),
        SizedBox(width: size * 0.7),
        Tooltip(
          message: 'Sunset',
          child: one(
            Icons.nights_stay_outlined,
            const Color(0xFFE0703B),
            'Sunset',
            day.sunset!,
          ),
        ),
      ],
    );
  }
}
