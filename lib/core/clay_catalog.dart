/// The Clay Library's built-in color catalog (build 326): brand › line ›
/// colors, with names and close colors for the clay-ball swatches. No
/// brand offers a color list to look up, so this ships with the app and
/// grows with builds; you can add any color it's missing. Pure Dart.
library;

enum ClayFinish { solid, pearl, metallic, glitter, translucent, stone }

String finishLabel(ClayFinish f) => switch (f) {
  ClayFinish.solid => 'Solid',
  ClayFinish.pearl => 'Pearl',
  ClayFinish.metallic => 'Metallic',
  ClayFinish.glitter => 'Glitter',
  ClayFinish.translucent => 'Translucent',
  ClayFinish.stone => 'Stone',
};

class CatalogColor {
  const CatalogColor(this.name, this.color, [this.finish = ClayFinish.solid]);
  final String name;
  final int color;
  final ClayFinish finish;
}

const _p = ClayFinish.pearl,
    _m = ClayFinish.metallic,
    _g = ClayFinish.glitter,
    _t = ClayFinish.translucent,
    _s = ClayFinish.stone;

/// Brand → line → colors. Brands in the order they're offered.
const clayCatalog = <String, Map<String, List<CatalogColor>>>{
  'Sculpey': {
    'Premo': [
      CatalogColor('White', 0xFFFFFFFF),
      CatalogColor('Black', 0xFF1B1B1B),
      CatalogColor('Translucent', 0xFFF3E6C8, _t),
      CatalogColor('Ecru', 0xFFE8DCC0),
      CatalogColor('Beige', 0xFFD9C3A0),
      CatalogColor('Zinc Yellow Hue', 0xFFF6E04A),
      CatalogColor('Cadmium Yellow Hue', 0xFFF2C200),
      CatalogColor('Cadmium Orange Hue', 0xFFF08A1C),
      CatalogColor('Cadmium Red Hue', 0xFFD8262C),
      CatalogColor('Alizarin Crimson Hue', 0xFF8E1830),
      CatalogColor('Pomegranate', 0xFF9B1F2E),
      CatalogColor('Blush', 0xFFF2B5B8),
      CatalogColor('Fuchsia', 0xFFD6327E),
      CatalogColor('Purple', 0xFF5B2D86),
      CatalogColor('Ultramarine Blue Hue', 0xFF283C9A),
      CatalogColor('Cobalt Blue Hue', 0xFF1F56A8),
      CatalogColor('Denim', 0xFF4C6A92),
      CatalogColor('Turquoise', 0xFF1AA6A6),
      CatalogColor('Sea Glass', 0xFF9FD0C2),
      CatalogColor('Green', 0xFF2F9A4A),
      CatalogColor('Wasabi', 0xFFB5CF3A),
      CatalogColor('Spanish Olive', 0xFF6F6A2A),
      CatalogColor('Raw Sienna', 0xFFB0682E),
      CatalogColor('Burnt Umber', 0xFF5C3A25),
      CatalogColor('Gray Granite', 0xFF8A8A88, _s),
      CatalogColor('Pearl', 0xFFF4EFE6, _p),
      CatalogColor('Peacock Pearl', 0xFF1F6F78, _p),
      CatalogColor('Gold', 0xFFC9A23A, _m),
      CatalogColor('Silver', 0xFFB8BCC2, _m),
      CatalogColor('Copper', 0xFFC46A3C, _m),
      CatalogColor('Frost White Glitter', 0xFFF4F6F8, _g),
    ],
    'Soufflé': [
      CatalogColor('Igloo', 0xFFF7F5EF),
      CatalogColor('Latte', 0xFFC9A887),
      CatalogColor('Cinnamon', 0xFF9A5A36),
      CatalogColor('Mushroom', 0xFF9C8F82),
      CatalogColor('Canary', 0xFFF5DA55),
      CatalogColor('Poppy', 0xFFE8502F),
      CatalogColor('Cherry Pie', 0xFFA8202E),
      CatalogColor('Raspberry', 0xFFC2366C),
      CatalogColor('Lemongrass', 0xFFC9D46A),
      CatalogColor('Sage', 0xFF9CAF88),
      CatalogColor('Jade', 0xFF4E9C82),
      CatalogColor("Robin's Egg", 0xFFA8D8E0),
    ],
    'Sculpey III': [
      CatalogColor('White', 0xFFFFFFFF),
      CatalogColor('Black', 0xFF1E1E1E),
      CatalogColor('Lemonade', 0xFFF7E36A),
      CatalogColor('Sweet Potato', 0xFFE5873C),
      CatalogColor('Red Hot Red', 0xFFD9232D),
      CatalogColor('Hot Pink', 0xFFEE4C9A),
      CatalogColor('Purple', 0xFF6A3A9A),
      CatalogColor('Turquoise', 0xFF2BB3B8),
      CatalogColor('Emerald', 0xFF1E8E5A),
      CatalogColor('Hazelnut', 0xFF8C6239),
    ],
    'Original': [CatalogColor('White', 0xFFF6F3EC)],
  },
  'Fimo': {
    'Fimo Soft': [
      CatalogColor('White', 0xFFFFFFFF),
      CatalogColor('Black', 0xFF1B1B1B),
      CatalogColor('Caramel', 0xFFC4833E),
      CatalogColor('Sunflower', 0xFFF5C518),
      CatalogColor('Tangerine', 0xFFF07A22),
      CatalogColor('Indian Red', 0xFFB8342C),
      CatalogColor('Cherry Red', 0xFFC8102E),
      CatalogColor('Raspberry', 0xFFB0285E),
      CatalogColor('Lavender', 0xFFB7A3D6),
      CatalogColor('Purple', 0xFF5E2E8C),
      CatalogColor('Windsor Blue', 0xFF1E3F8A),
      CatalogColor('Peppermint', 0xFF8ED1C0),
      CatalogColor('Apple Green', 0xFF8DC63F),
      CatalogColor('Emerald', 0xFF0F7E5A),
      CatalogColor('Chocolate', 0xFF4E2F22),
    ],
    'Fimo Effect': [
      CatalogColor('Pearl White', 0xFFECE6D6, _p),
      CatalogColor('Translucent White', 0xFFF2F0EA, _t),
      CatalogColor('Metallic Gold', 0xFFC9A23A, _m),
      CatalogColor('Metallic Silver', 0xFFB8BCC2, _m),
      CatalogColor('Glitter Gold', 0xFFD8B44A, _g),
      CatalogColor('Glitter Silver', 0xFFC8CDD2, _g),
      CatalogColor('Granite', 0xFF9A8F86, _s),
      CatalogColor('Jade', 0xFF6FA88A, _s),
      CatalogColor('Rose Quartz', 0xFFE8B8C0, _s),
    ],
    'Fimo Professional': [
      CatalogColor('White', 0xFFFFFFFF),
      CatalogColor('Black', 0xFF1B1B1B),
      CatalogColor('True Yellow', 0xFFF7D417),
      CatalogColor('True Red', 0xFFD0202E),
      CatalogColor('True Magenta', 0xFFC2187A),
      CatalogColor('True Blue', 0xFF1F4BA5),
      CatalogColor('True Green', 0xFF1E9A50),
    ],
  },
  'Cernit': {
    'Number One': [
      CatalogColor('White', 0xFFFFFFFF),
      CatalogColor('Black', 0xFF1B1B1B),
      CatalogColor('Translucent', 0xFFF2EBDD, _t),
    ],
  },
  'Kato Polyclay': {
    'Kato Polyclay': [
      CatalogColor('White', 0xFFFFFFFF),
      CatalogColor('Black', 0xFF1B1B1B),
      CatalogColor('Translucent', 0xFFF1E9D8, _t),
    ],
  },
};

/// Build 330: a typical US store price for one block of a line, and its
/// size in ounces. Only an estimate (list prices seen in 2026; sales and
/// stores differ), always shown with "~" and "estimate". Live prices come
/// from Compare prices.
const clayPriceGuide = <String, (double, double)>{
  'Premo': (3.49, 2),
  'Soufflé': (3.49, 1.7),
  'Sculpey III': (2.29, 2),
  'Original': (13.99, 24),
  'Fimo Soft': (2.79, 2),
  'Fimo Effect': (2.99, 2),
  'Fimo Professional': (3.29, 3),
  'Number One': (3.29, 2),
  'Kato Polyclay': (3.99, 2),
};

/// The estimate for [line], or null.
({double price, double oz})? clayEstimate(String line) {
  final g = clayPriceGuide[line];
  return g == null ? null : (price: g.$1, oz: g.$2);
}

/// "~$3.49 a 2 oz block · estimate".
String clayEstimateText(String line) {
  final e = clayEstimate(line);
  if (e == null) return '';
  final oz = e.oz == e.oz.roundToDouble()
      ? '${e.oz.round()}'
      : e.oz.toStringAsFixed(1);
  return '~\$${e.price.toStringAsFixed(2)} a $oz oz block · estimate';
}
