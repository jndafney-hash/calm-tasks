/// Finding a free-licensed photo of a device by its name (build 280).
///
/// Looks the name up on Wikipedia and takes the article's picture only if it
/// lives on Wikimedia Commons (free licenses). Pictures kept on Wikipedia
/// itself are usually press photos under "fair use" and are skipped. The
/// credit (author and license) is shown under the photo.
library;

/// A photo found for a device.
class DevicePhotoHit {
  const DevicePhotoHit({
    required this.file,
    required this.imageUrl,
    this.credit = '',
    this.pageUrl = '',
  });

  /// Commons file name, without "File:".
  final String file;
  final String imageUrl;
  final String credit;
  final String pageUrl;

  DevicePhotoHit withCredit(String c, {String? image, String? page}) =>
      DevicePhotoHit(
        file: file,
        imageUrl: image ?? imageUrl,
        credit: c,
        pageUrl: page ?? pageUrl,
      );
}

/// Article titles to try for [name], best first.
List<String> wikiTitlesFor(String name, {String maker = ''}) {
  final n = name.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (n.isEmpty) return const [];
  final out = <String>[n];
  final m = maker.trim();
  if (m.isNotEmpty && !n.toLowerCase().startsWith(m.toLowerCase())) {
    out.add('$m $n');
  }
  // "Legion Go 8" / "Steam Deck OLED 1TB": drop trailing model bits.
  final short = n
      .replaceAll(RegExp(r'\b\d+\s?(GB|TB)\b', caseSensitive: false), '')
      .replaceAll(RegExp(r'\b(OLED|LCD|Pro|Max|Lite)\b$'), '')
      .trim();
  if (short.isNotEmpty && !out.contains(short)) out.add(short);
  return out;
}

const _deviceWords = [
  'console',
  'handheld',
  'computer',
  'pc',
  'laptop',
  'smartphone',
  'phone',
  'tablet',
  'device',
  'gaming',
  'controller',
];

/// Whether a Wikipedia short description reads like a device.
bool looksLikeDevice(String description) {
  final d = description.toLowerCase();
  return _deviceWords.any(
    (w) => RegExp('\\b${RegExp.escape(w)}\\b').hasMatch(d),
  );
}

/// The Commons file name in an upload.wikimedia.org URL, or null if the
/// file isn't on Commons.
String? commonsFileOf(String url) {
  final m = RegExp(
    r'upload\.wikimedia\.org/wikipedia/commons/(?:thumb/)?[0-9a-f]/[0-9a-f]{2}/([^/?#]+)',
  ).firstMatch(url);
  if (m == null) return null;
  return Uri.decodeComponent(m.group(1)!);
}

/// Reads a Wikipedia REST `page/summary` answer. Null if it has no Commons
/// picture or isn't about a device.
DevicePhotoHit? photoFromSummary(Object? json, {bool checkDevice = true}) {
  if (json is! Map) return null;
  if (json['type'] == 'disambiguation') return null;
  final desc = '${json['description'] ?? ''}';
  if (checkDevice && !looksLikeDevice(desc)) return null;
  final img = json['originalimage'] ?? json['thumbnail'];
  if (img is! Map) return null;
  final src = '${img['source'] ?? ''}';
  final file = commonsFileOf(src);
  if (file == null) return null;
  final urls = json['content_urls'];
  final page = urls is Map && urls['desktop'] is Map
      ? '${urls['desktop']['page'] ?? ''}'
      : '';
  return DevicePhotoHit(file: file, imageUrl: src, pageUrl: page);
}

/// Titles from a Wikipedia `list=search` answer.
List<String> titlesFromSearch(Object? json) {
  if (json is! Map) return const [];
  final q = json['query'];
  if (q is! Map || q['search'] is! List) return const [];
  return [
    for (final r in q['search'] as List)
      if (r is Map && r['title'] is String) r['title'] as String,
  ];
}

String _plain(String html) => html
    .replaceAll(RegExp(r'<[^>]*>'), '')
    .replaceAll('&amp;', '&')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Reads a Commons `prop=imageinfo` answer (with extmetadata and a
/// thumbnail width) into a credit plus a smaller image URL. Null if the
/// license isn't a free one we can show.
({String credit, String image, String page})? creditFromCommons(Object? json) {
  if (json is! Map) return null;
  final pages = json['query'] is Map ? json['query']['pages'] : null;
  if (pages is! Map || pages.isEmpty) return null;
  return _creditOfPage(pages.values.first);
}

({String credit, String image, String page})? _creditOfPage(Object? page) {
  if (page is! Map || page['imageinfo'] is! List) return null;
  final infos = page['imageinfo'] as List;
  if (infos.isEmpty || infos.first is! Map) return null;
  final info = infos.first as Map;
  final meta = info['extmetadata'] is Map ? info['extmetadata'] as Map : {};
  String m(String k) =>
      meta[k] is Map ? _plain('${(meta[k] as Map)['value'] ?? ''}') : '';
  final license = m('LicenseShortName');
  final l = license.toLowerCase();
  final free =
      l.startsWith('cc') ||
      l.contains('public domain') ||
      l.startsWith('pd') ||
      l.contains('gfdl');
  if (!free || l.contains('-nc')) return null;
  var artist = m('Artist');
  if (artist.length > 60) artist = '${artist.substring(0, 57)}…';
  final credit = [if (artist.isNotEmpty) artist, license].join(' · ');
  return (
    credit: credit,
    image: '${info['thumburl'] ?? info['url'] ?? ''}',
    page: '${info['descriptionurl'] ?? ''}',
  );
}

/// Build 294: a Commons file search for [name] (photos only), with each
/// file's license and a thumbnail, in one call. Only the name is sent.
Uri commonsSearchUri(String name) =>
    Uri.https('commons.wikimedia.org', '/w/api.php', {
      'action': 'query',
      'generator': 'search',
      'gsrsearch': '$name filetype:bitmap',
      'gsrnamespace': '6',
      'gsrlimit': '16',
      'prop': 'imageinfo',
      'iiprop': 'url|extmetadata|mime',
      'iiurlwidth': '900',
      'format': 'json',
    });

/// The free-licensed photos in a [commonsSearchUri] answer, best match
/// first (files whose name has every word of [name] come first). Logos,
/// icons, screenshots and box art are skipped.
List<DevicePhotoHit> hitsFromCommonsSearch(Object? json, String name) {
  if (json is! Map) return const [];
  final pages = json['query'] is Map ? json['query']['pages'] : null;
  if (pages is! Map) return const [];
  final words = name
      .toLowerCase()
      .split(RegExp(r'[^a-z0-9]+'))
      .where((w) => w.length > 1)
      .toList();
  final out = <(int, int, DevicePhotoHit)>[];
  for (final p in pages.values) {
    if (p is! Map) continue;
    final title = '${p['title'] ?? ''}';
    if (!title.startsWith('File:')) continue;
    final file = title.substring(5);
    final low = file.toLowerCase();
    if (RegExp(r'logo|icon|screenshot|box ?art|cover|\.svg|diagram|map')
        .hasMatch(low)) {
      continue;
    }
    final infos = p['imageinfo'];
    if (infos is! List || infos.isEmpty || infos.first is! Map) continue;
    final mime = '${(infos.first as Map)['mime'] ?? ''}';
    if (!mime.startsWith('image/jpeg') &&
        !mime.startsWith('image/png') &&
        !mime.startsWith('image/webp')) {
      continue;
    }
    final c = _creditOfPage(p);
    if (c == null || c.image.isEmpty) continue;
    final uri = Uri.tryParse(c.image);
    if (uri == null || uri.host != 'upload.wikimedia.org') continue;
    final hits = words.where(low.contains).length;
    final index = p['index'] is num ? (p['index'] as num).toInt() : 99;
    out.add((
      -hits,
      index,
      DevicePhotoHit(
        file: file,
        imageUrl: c.image,
        credit: c.credit,
        pageUrl: c.page,
      ),
    ));
  }
  out.sort(
    (a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2),
  );
  return [for (final x in out) x.$3];
}

/// Build 294: the fallback when no free photo fits. Opens Google Images in
/// the browser (nothing is fetched by the app) looking at big retailers'
/// product photos; you copy one and paste it in.
Uri retailImageSearch(String name, {String maker = ''}) {
  final n = name.trim();
  final m = maker.trim();
  final q = [
    if (m.isNotEmpty && !n.toLowerCase().contains(m.toLowerCase())) m,
    n,
    '(site:bestbuy.com OR site:amazon.com OR site:walmart.com OR site:target.com OR site:gamestop.com)',
  ].join(' ');
  return Uri.https('www.google.com', '/search', {'tbm': 'isch', 'q': q});
}
