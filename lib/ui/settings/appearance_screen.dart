import 'package:material_ui/material_ui.dart';

import 'test_run_link.dart';

import '../../core/theme_palette.dart';
import '../store_scope.dart';
import '../widgets/color_picker.dart';

/// Settings → Appearance: color theme, light / dark, true black, and the
/// home screen widgets' colors and see-through level.
class AppearanceScreen extends StatelessWidget {
  const AppearanceScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const AppearanceScreen());

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final s = store.settings;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    void save(AppSettings n) => store.updateSettings(n);

    Widget heading(String t, {String? hint}) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.toUpperCase(), style: text.titleSmall),
          if (hint != null) ...[
            const SizedBox(height: 4),
            Text(
              hint,
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(title: Text('Appearance', style: text.titleLarge)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          heading('Color theme'),
          ThemeGrid(
            selected: s.theme,
            custom: s.customColor,
            onPreset: (id) => save(s.copyWith(theme: id)),
            onCustom: (c) => save(s.copyWith(theme: 'custom', customColor: c)),
          ),
          heading('Light or dark'),
          _ModeSwitch(
            value: s.mode,
            onChanged: (m) => save(s.copyWith(mode: m)),
          ),
          const SizedBox(height: 8),
          Card(
            child: SwitchListTile(
              title: const Text('True black when dark'),
              subtitle: const Text('Saves battery on OLED screens'),
              value: s.black,
              onChanged: (v) => save(s.copyWith(black: v)),
            ),
          ),
          heading(
            'Home screen widgets',
            hint: 'Today, Calendar, Water and Habits widgets all use these.',
          ),
          WidgetPreview(settings: s),
          const SizedBox(height: 16),
          Text('Colors', style: text.labelLarge),
          const SizedBox(height: 8),
          _WidgetThemeRow(settings: s, onChanged: save),
          const SizedBox(height: 16),
          Text('Background', style: text.labelLarge),
          const SizedBox(height: 8),
          _ModeSwitch(
            value: s.widgetMode,
            onChanged: (m) => save(s.copyWith(widgetMode: m)),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Text('See-through', style: text.labelLarge),
              const Spacer(),
              Text(
                s.widgetOpacity >= 100
                    ? 'Solid'
                    : s.widgetOpacity <= 0
                    ? 'Clear'
                    : '${100 - s.widgetOpacity}%',
                style: text.labelLarge?.copyWith(color: scheme.primary),
              ),
            ],
          ),
          _OpacitySlider(
            value: s.widgetOpacity,
            onChanged: (v) => save(s.copyWith(widgetOpacity: v)),
          ),
          TestRunLink(page: 'Settings · Appearance'),
        ],
      ),
    );
  }
}

/// System / Light / Dark.
class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.value, required this.onChanged});

  final LightDark value;
  final ValueChanged<LightDark> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<LightDark>(
        segments: const [
          ButtonSegment(
            value: LightDark.system,
            icon: Icon(Icons.brightness_auto_outlined),
            label: Text('Phone'),
          ),
          ButtonSegment(
            value: LightDark.light,
            icon: Icon(Icons.light_mode_outlined),
            label: Text('Light'),
          ),
          ButtonSegment(
            value: LightDark.dark,
            icon: Icon(Icons.dark_mode_outlined),
            label: Text('Dark'),
          ),
        ],
        selected: {value},
        showSelectedIcon: false,
        onSelectionChanged: (v) => onChanged(v.first),
      ),
    );
  }
}

/// Theme tiles: each shows its background, cards and main colors.
class ThemeGrid extends StatelessWidget {
  const ThemeGrid({
    super.key,
    required this.selected,
    required this.custom,
    required this.onPreset,
    required this.onCustom,
  });

  final String selected;
  final int? custom;
  final ValueChanged<String> onPreset;
  final ValueChanged<int> onCustom;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return LayoutBuilder(
      builder: (context, box) {
        const gap = 10.0;
        final w = (box.maxWidth - gap * 3) / 4;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final p in themePresets)
              _ThemeTile(
                width: w,
                name: p.name,
                palette: p.palette(dark: dark),
                selected: selected == p.id,
                onTap: () => onPreset(p.id),
              ),
            _ThemeTile(
              width: w,
              name: 'Custom',
              palette: custom == null
                  ? null
                  : ThemePreset.fromColor(custom!).palette(dark: dark),
              selected: selected == 'custom',
              onTap: () async {
                final c = await pickCustomColor(
                  context,
                  custom ?? Palette.oceanLight.primary,
                );
                if (c != null) onCustom(c);
              },
            ),
          ],
        );
      },
    );
  }
}

class _ThemeTile extends StatelessWidget {
  const _ThemeTile({
    required this.width,
    required this.name,
    required this.palette,
    required this.selected,
    required this.onTap,
  });

  final double width;
  final String name;
  final Palette? palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final p = palette;
    return Semantics(
      button: true,
      selected: selected,
      label: '$name theme',
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          width: width,
          child: Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: width,
                height: width * 1.05,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: selected ? scheme.primary : scheme.outlineVariant,
                    width: selected ? 2.5 : 1,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: p == null
                      ? Container(
                          decoration: const BoxDecoration(
                            gradient: SweepGradient(
                              colors: [
                                Color(0xFF7FA7CF),
                                Color(0xFF8C7FC9),
                                Color(0xFFC98FB5),
                                Color(0xFFD9967A),
                                Color(0xFFCCAA5E),
                                Color(0xFF7DB38A),
                                Color(0xFF5FB3B3),
                                Color(0xFF7FA7CF),
                              ],
                            ),
                          ),
                          child: const Icon(
                            Icons.palette_outlined,
                            color: Colors.white,
                          ),
                        )
                      : _MiniScreen(p),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (selected) ...[
                    Icon(
                      Icons.check_circle_rounded,
                      size: 14,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 3),
                  ],
                  Flexible(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: selected
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A tiny Today screen in [p]'s colors.
class _MiniScreen extends StatelessWidget {
  const _MiniScreen(this.p);

  final Palette p;

  @override
  Widget build(BuildContext context) {
    Widget bar(double w, int c, {double h = 5}) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: Color(c),
        borderRadius: BorderRadius.circular(h),
      ),
    );
    return Container(
      color: Color(p.ground),
      padding: const EdgeInsets.all(7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          bar(28, p.ink, h: 6),
          const SizedBox(height: 6),
          Row(
            children: [
              for (final c in [p.primary, p.secondary, p.primaryContainer])
                Container(
                  margin: const EdgeInsets.only(right: 4),
                  width: 11,
                  height: 11,
                  decoration: BoxDecoration(
                    color: Color(c),
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
          const Spacer(),
          for (var i = 0; i < 2; i++)
            Container(
              margin: const EdgeInsets.only(top: 4),
              height: 13,
              decoration: BoxDecoration(
                color: Color(p.card),
                borderRadius: BorderRadius.circular(5),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Color(p.ring)),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(child: bar(double.infinity, p.line, h: 3)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// "Same as app", each theme, or a custom color, for the widgets.
class _WidgetThemeRow extends StatelessWidget {
  const _WidgetThemeRow({required this.settings, required this.onChanged});

  final AppSettings settings;
  final ValueChanged<AppSettings> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = settings;
    final scheme = Theme.of(context).colorScheme;
    Widget dot(int color, bool on, VoidCallback tap, String label) => Semantics(
      button: true,
      selected: on,
      label: label,
      child: GestureDetector(
        onTap: tap,
        child: Container(
          width: 36,
          height: 36,
          margin: const EdgeInsets.only(right: 8, bottom: 8),
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: on ? scheme.onSurface : Colors.transparent,
              width: 2,
            ),
          ),
          child: Container(
            decoration: BoxDecoration(
              color: Color(color),
              shape: BoxShape.circle,
            ),
            child: on
                ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                : null,
          ),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ChoiceChip(
          label: const Text('Same as the app'),
          selected: s.widgetTheme == 'app',
          labelStyle: TextStyle(
            color: s.widgetTheme == 'app' ? scheme.onPrimary : null,
            fontWeight: FontWeight.w600,
          ),
          onSelected: (_) => onChanged(s.copyWith(widgetTheme: 'app')),
        ),
        const SizedBox(height: 10),
        Wrap(
          children: [
            for (final p in themePresets)
              dot(
                p.palette(dark: false).primary,
                s.widgetTheme == p.id,
                () => onChanged(s.copyWith(widgetTheme: p.id)),
                '${p.name} widgets',
              ),
            dot(
              s.widgetColor ?? 0xFF8C7FC9,
              s.widgetTheme == 'custom',
              () async {
                final c = await pickCustomColor(
                  context,
                  s.widgetColor ?? Palette.oceanLight.primary,
                );
                if (c != null) {
                  onChanged(s.copyWith(widgetTheme: 'custom', widgetColor: c));
                }
              },
              'Custom widget color',
            ),
          ],
        ),
      ],
    );
  }
}

/// Saves when the finger lifts (every move would redraw the widgets).
class _OpacitySlider extends StatefulWidget {
  const _OpacitySlider({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  State<_OpacitySlider> createState() => _OpacitySliderState();
}

class _OpacitySliderState extends State<_OpacitySlider> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    // Left = solid, right = see-through.
    final shown = 100 - (_drag ?? widget.value.toDouble());
    return Slider(
      value: shown,
      max: 100,
      divisions: 20,
      label: '${shown.round()}%',
      onChanged: (v) => setState(() => _drag = 100 - v),
      onChangeEnd: (v) {
        setState(() => _drag = null);
        widget.onChanged((100 - v).round());
      },
    );
  }
}

/// The widgets as they'll look, over a wallpaper-like background.
class WidgetPreview extends StatelessWidget {
  const WidgetPreview({super.key, required this.settings});

  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final phoneDark =
        MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final dark = switch (settings.widgetMode) {
      LightDark.dark => true,
      LightDark.light => false,
      LightDark.system => phoneDark,
    };
    final p = settings.widgetPreset.palette(
      dark: dark,
      black: settings.black && settings.widgetTheme == 'app',
    );
    final alpha = settings.widgetOpacity / 100;
    Color c(int v) => Color(v);
    TextStyle st(int color, double size, [FontWeight w = FontWeight.w500]) =>
        TextStyle(color: c(color), fontSize: size, fontWeight: w);

    Widget row(String title, bool done, {String? time}) => Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: c(p.card).withValues(alpha: alpha),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: done ? c(p.secondary) : null,
              border: done ? null : Border.all(color: c(p.ring), width: 1.6),
            ),
            child: done
                ? const Icon(Icons.check_rounded, size: 11, color: Colors.white)
                : null,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              title,
              style: st(
                done ? p.faint : p.ink,
                12,
              ).copyWith(decoration: done ? TextDecoration.lineThrough : null),
            ),
          ),
          if (time != null)
            Text(time, style: st(p.primary, 11, FontWeight.w700)),
        ],
      ),
    );

    return ExcludeSemantics(
      child: Container(
        height: 190,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF3E6A8A), Color(0xFF9A7FB0), Color(0xFFE0A98A)],
          ),
        ),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 8),
          decoration: BoxDecoration(
            color: c(p.ground).withValues(alpha: alpha),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Today', style: st(p.ink, 15, FontWeight.w800)),
                        Text('2 left · 1 done', style: st(p.muted, 10)),
                      ],
                    ),
                  ),
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: c(p.primary),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.add_rounded,
                      size: 18,
                      color: c(p.onPrimary),
                    ),
                  ),
                ],
              ),
              row('Water the plants', false, time: '6:00 PM'),
              row('Morning run', true),
            ],
          ),
        ),
      ),
    );
  }
}
