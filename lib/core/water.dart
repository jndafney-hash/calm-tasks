/// Quick amounts for the water card and widget (pref `water_quick`):
/// extra buttons beside "+ step", e.g. a 16.9 oz bottle. Shown only when
/// the water habit counts a real unit (oz, ml…), not glasses.
library;

const defaultQuickAmounts = [16.9, 32.0, 64.0];
const maxQuickAmounts = 4;

/// `""`/null → the defaults; `"none"` → no buttons; else up to 4 numbers.
List<double> parseQuickAmounts(String? raw) {
  if (raw == null || raw.trim().isEmpty) return defaultQuickAmounts;
  if (raw.trim() == 'none') return const [];
  final out = <double>[];
  for (final p in raw.split(RegExp(r'[,\s]+'))) {
    final v = double.tryParse(p.trim());
    if (v != null && v > 0 && v < 100000 && !out.contains(v)) out.add(v);
    if (out.length == maxQuickAmounts) break;
  }
  return out;
}

String encodeQuickAmounts(List<double> a) => a.isEmpty
    ? 'none'
    : a.map((v) => v == v.roundToDouble() ? '${v.toInt()}' : '$v').join(',');

/// Glasses are counted, not measured: no quick amounts for them.
bool usesQuickAmounts(String unit) =>
    unit.isNotEmpty && !unit.startsWith('glass');
