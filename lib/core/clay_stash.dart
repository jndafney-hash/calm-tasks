/// The Clay Stash shelf (build 361): colors grouped like a paint rack,
/// packet barcodes you've scanned, and reading a block's true color from
/// a photo on white paper. Pure Dart.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'clay.dart';

/// Color groups in rack order (the shelf's color rail).
const hueGroups = [
  'reds',
  'oranges',
  'yellows',
  'greens',
  'blues',
  'purples',
  'pinks',
  'browns',
  'w+k',
];

(double h, double s, double l) _hsl(int argb) {
  final r = ((argb >> 16) & 0xFF) / 255;
  final g = ((argb >> 8) & 0xFF) / 255;
  final b = (argb & 0xFF) / 255;
  final mx = math.max(r, math.max(g, b)), mn = math.min(r, math.min(g, b));
  final l = (mx + mn) / 2;
  if (mx == mn) return (0, 0, l);
  final d = mx - mn;
  final s = l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn);
  double h;
  if (mx == r) {
    h = (g - b) / d + (g < b ? 6 : 0);
  } else if (mx == g) {
    h = (b - r) / d + 2;
  } else {
    h = (r - g) / d + 4;
  }
  return (h * 60, s, l);
}

/// Which rack group a color sits in.
String hueGroup(int argb) {
  final (h, s, l) = _hsl(argb);
  if (s < 0.16 || l > 0.93 || l < 0.13) return 'w+k';
  if (h >= 12 && h < 50 && l < 0.42) return 'browns';
  if (h >= 290 && h < 345) return 'pinks';
  if ((h < 12 || h >= 345) && l > 0.68) return 'pinks';
  if (h < 12 || h >= 345) return 'reds';
  if (h < 42) return 'oranges';
  if (h < 68) return 'yellows';
  if (h < 165) return 'greens';
  if (h < 255) return 'blues';
  return 'purples';
}

double _light(int argb) => _hsl(argb).$3;

enum ShelfSort { color, az, have, low, want }

/// Colors on your shelf (have, low or wanted), for a brand/line or all.
List<ClayStock> shelfStock(ClayData d, {String? brand, String? line}) => [
  for (final s in d.library)
    if ((brand == null || s.brand == brand) &&
        (line == null || s.line == line) &&
        (s.count > 0 || s.low || s.wish))
      s,
];

/// [list] filtered and ordered for the shelf.
List<ClayStock> sortShelf(List<ClayStock> list, ShelfSort sort) {
  final out = [
    for (final s in list)
      if (switch (sort) {
        ShelfSort.have => s.count > 0,
        ShelfSort.low => s.status == ColorStatus.low,
        ShelfSort.want => s.wish,
        _ => true,
      })
        s,
  ];
  if (sort == ShelfSort.az) {
    out.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  } else {
    out.sort((a, b) {
      final g = hueGroups
          .indexOf(hueGroup(a.color))
          .compareTo(hueGroups.indexOf(hueGroup(b.color)));
      return g != 0 ? g : _light(b.color).compareTo(_light(a.color));
    });
  }
  return out;
}

/// The rest of a line's chart: colors not on your shelf yet.
List<ClayStock> chartGhosts(ClayData d, String brand, String line) => [
  for (final s in lineColors(d, brand, line))
    if (s.count <= 0 && !s.low && !s.wish) s,
];

/// Low and wanted counts, for the shelf's shopping line.
({int low, int wanted}) shelfNeeds(List<ClayStock> shelf) => (
  low: shelf.where((s) => s.status == ColorStatus.low).length,
  wanted: shelf.where((s) => s.wish && s.count <= 0).length,
);

/// Brands you have blocks of (most blocks first), for the brand tabs.
List<(String, int)> shelfBrands(ClayData d) {
  final n = <String, int>{};
  for (final s in d.library) {
    if (s.count > 0 || s.low || s.wish) {
      n[s.brand] = (n[s.brand] ?? 0) + math.max(0, s.count);
    }
  }
  final out = [for (final e in n.entries) (e.key, e.value)]
    ..sort((a, b) => b.$2.compareTo(a.$2));
  return out;
}

// ── Barcodes ───────────────────────────────────────────────────────────

/// A packet's barcode as digits (UPC/EAN, 8–14), else null.
String? cleanCode(String raw) {
  final d = raw.replaceAll(RegExp(r'[\s-]'), '');
  return RegExp(r'^\d{8,14}$').hasMatch(d) ? d : null;
}

/// A known [code] adds one block; null when the code is new.
(ClayData, ClayStock)? scanPacket(ClayData d, String code) {
  final key = d.barcodes[code];
  if (key == null) return null;
  final s = clayColor(d, key);
  if (s == null) return null;
  final up = s.copyWith(count: math.max(0, s.count) + 1);
  return (putStock(d, up), up);
}

/// Remembers [code] as [key] and adds one block of it.
(ClayData, ClayStock)? rememberPacket(ClayData d, String code, String key) {
  final withCode = d.copyWith(barcodes: {...d.barcodes, code: key});
  return scanPacket(withCode, code);
}

// ── 📷 Match my block ─────────────────────────────────────────────────

class BlockMatch {
  const BlockMatch(this.color, {this.speckled = false});
  final int color;

  /// Lots of light/dark flecks: granite, stone or speckled clay.
  final bool speckled;
}

int _lum(int r, int g, int b) => (r * 299 + g * 587 + b * 114) ~/ 1000;

/// Reads the color of a block photographed on white paper. [rgba] is
/// [w]×[h] pixels, 4 bytes each. The paper around the edge sets the
/// white balance; the middle is the block. Null if there's no white
/// paper or no block in the middle.
BlockMatch? matchBlock(Uint8List rgba, int w, int h) {
  if (w < 8 || h < 8 || rgba.length < w * h * 4) return null;
  final step = math.max(1, math.sqrt(w * h / 40000).floor());
  // Paper: the brighter half of the outer band.
  final band = math.max(1, (math.min(w, h) * 0.1).round());
  final edge = <(int, int, int)>[];
  for (var y = 0; y < h; y += step) {
    for (var x = 0; x < w; x += step) {
      if (x >= band && x < w - band && y >= band && y < h - band) continue;
      final i = (y * w + x) * 4;
      edge.add((rgba[i], rgba[i + 1], rgba[i + 2]));
    }
  }
  if (edge.isEmpty) return null;
  edge.sort((a, b) => _lum(b.$1, b.$2, b.$3).compareTo(_lum(a.$1, a.$2, a.$3)));
  final top = edge.sublist(0, math.max(1, edge.length ~/ 2));
  double pr = 0, pg = 0, pb = 0;
  for (final (r, g, b) in top) {
    pr += r;
    pg += g;
    pb += b;
  }
  pr /= top.length;
  pg /= top.length;
  pb /= top.length;
  if (_lum(pr.round(), pg.round(), pb.round()) < 110) return null;
  // Paper isn't white enough when one channel is far off the others.
  final pMax = math.max(pr, math.max(pg, pb)),
      pMin = math.min(pr, math.min(pg, pb));
  if (pMin < pMax * 0.6) return null;
  double gain(double c) => (245 / math.max(c, 1)).clamp(0.7, 2.4);
  final gr = gain(pr), gg = gain(pg), gb = gain(pb);
  // Block: the middle 30 %.
  final rs = <int>[], gs = <int>[], bs = <int>[], ls = <int>[];
  final x0 = (w * 0.35).round(), x1 = (w * 0.65).round();
  final y0 = (h * 0.35).round(), y1 = (h * 0.65).round();
  for (var y = y0; y < y1; y += step) {
    for (var x = x0; x < x1; x += step) {
      final i = (y * w + x) * 4;
      final r = (rgba[i] * gr).round().clamp(0, 255);
      final g = (rgba[i + 1] * gg).round().clamp(0, 255);
      final b = (rgba[i + 2] * gb).round().clamp(0, 255);
      rs.add(r);
      gs.add(g);
      bs.add(b);
      ls.add(_lum(r, g, b));
    }
  }
  if (rs.isEmpty) return null;
  int median(List<int> v) => (v.toList()..sort())[v.length ~/ 2];
  final r = median(rs), g = median(gs), b = median(bs), l = median(ls);
  // Nothing but paper in the middle.
  if (l > 236 &&
      (math.max(r, math.max(g, b)) - math.min(r, math.min(g, b))) < 14) {
    return null;
  }
  final flecks = ls.where((x) => (x - l).abs() > 34).length;
  return BlockMatch(
    0xFF000000 | (r << 16) | (g << 8) | b,
    speckled: flecks / ls.length > 0.07,
  );
}
