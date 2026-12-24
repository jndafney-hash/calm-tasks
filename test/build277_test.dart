import 'package:calm_tasks/core/page_theme.dart';
import 'package:calm_tasks/ui/projects/page_theme_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('cyberpunk themes are choosable and light up the accents', () {
    for (final id in ['neon', 'synthwave', 'acid']) {
      final t = pageThemeById(id)!;
      expect(t.motif, PageMotif.code);
      final s = ThemedPage.schemeFor(t);
      expect(s.primary, Color(t.accent!));
      expect(s.secondary, Color(t.accent2!));
      expect(s.brightness, Brightness.dark);
    }
    // Techy keeps its own colors.
    final techy = ThemedPage.schemeFor(pageThemeById('code')!);
    expect(techy.primary, isNot(const Color(0xFFFF2EA6)));
  });
}
