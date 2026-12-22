import 'dart:convert';

import 'package:calm_tasks/core/theme_palette.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Ocean is the design, unchanged', () {
    expect(ThemePreset.ocean.palette(dark: false).primary, 0xFF2F5F8F);
    expect(ThemePreset.ocean.palette(dark: true).ground, 0xFF0E1824);
  });

  test('HSL round trip is within one step', () {
    for (final c in [0xFF2F5F8F, 0xFF5FB3B3, 0xFFEEF3F8, 0xFF12263F]) {
      final back = Hsl.of(c).argb;
      for (final shift in [16, 8, 0]) {
        expect(
          ((back >> shift) & 0xFF) - ((c >> shift) & 0xFF),
          inInclusiveRange(-1, 1),
        );
      }
    }
  });

  test('themes turn the hue and keep lightness', () {
    final sage = presetById('sage').palette(dark: false);
    final h = Hsl.of(sage.primary);
    expect(h.h, closeTo(140, 2));
    expect(h.l, closeTo(Hsl.of(0xFF2F5F8F).l, 0.01));
    expect(sage.card, 0xFFFFFFFF);
  });

  test('a custom colour becomes a theme', () {
    final p = ThemePreset.fromColor(0xFFC98FB5);
    expect(p.hue, closeTo(Hsl.of(0xFFC98FB5).h, 0.01));
    expect(presetById('nope').id, 'ocean');
  });

  test('true black', () {
    final p = ThemePreset.ocean.palette(dark: true, black: true);
    expect(p.ground, 0xFF000000);
    expect(Hsl.of(p.card).l, lessThan(Hsl.of(0xFF172536).l));
  });

  test('settings round trip, widget style for Kotlin', () {
    const s = AppSettings(
      theme: 'custom',
      customColor: 0xFF8C7FC9,
      mode: LightDark.dark,
      black: true,
      widgetTheme: 'rose',
      widgetMode: LightDark.light,
      widgetOpacity: 60,
      tagColors: {'gym': 0xFF7DB38A},
    );
    final back = AppSettings.fromMap(s.toMap());
    expect(back.theme, 'custom');
    expect(back.customColor, 0xFF8C7FC9);
    expect(back.mode, LightDark.dark);
    expect(back.black, isTrue);
    expect(back.widgetTheme, 'rose');
    expect(back.widgetMode, LightDark.light);
    expect(back.widgetOpacity, 60);
    expect(back.tagColors, {'gym': 0xFF7DB38A});

    final json = jsonDecode(s.widgetStyleJson()) as Map<String, dynamic>;
    expect(json['mode'], 'light');
    expect(json['alpha'], 153);
    final light = json['light'] as Map<String, dynamic>;
    expect(light.keys, containsAll(['ground', 'row', 'ink', 'accent', 'done']));
    // Signed, as Android's Color ints are.
    expect(light['row'], -1);

    expect(AppSettings.fromMap(const {}).theme, 'ocean');
    expect(AppSettings.fromMap(const {}).widgetOpacity, 100);
  });
}
