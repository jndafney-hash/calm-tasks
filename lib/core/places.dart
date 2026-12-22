import 'dart:convert';

/// One address suggestion from the place search.
class PlaceHit {
  const PlaceHit(this.title, this.detail);

  /// "Dr. Smith Dental" or "12 Main Street".
  final String title;

  /// "Portland, Oregon 97201".
  final String detail;

  /// What goes into the Where field.
  String get full => detail.isEmpty ? title : '$title, $detail';
}

/// Photon (photon.komoot.io, OpenStreetMap) answer → suggestions.
/// Bad or empty answers give an empty list; duplicates are dropped.
List<PlaceHit> parsePhoton(String body) {
  try {
    final j = jsonDecode(body);
    final out = <PlaceHit>[];
    for (final f in (j['features'] as List? ?? const [])) {
      final p = (f as Map)['properties'] as Map? ?? const {};
      String s(String k) => (p[k] ?? '').toString().trim();
      final street = [
        s('housenumber'),
        s('street'),
      ].where((x) => x.isNotEmpty).join(' ');
      final name = s('name');
      final title = name.isNotEmpty ? name : street;
      if (title.isEmpty) continue;
      final region = [
        s('state'),
        s('postcode'),
      ].where((x) => x.isNotEmpty).join(' ');
      final detail = [
        if (name.isNotEmpty && street.isNotEmpty) street,
        s('city'),
        region,
      ].where((x) => x.isNotEmpty && x != title).join(', ');
      final hit = PlaceHit(title, detail);
      if (out.every((h) => h.full != hit.full)) out.add(hit);
    }
    return out;
  } on Object {
    return const [];
  }
}

/// Google Maps directions to [address] (opens the Maps app on Android).
Uri directionsUri(String address) => Uri.https('www.google.com', '/maps/dir/', {
  'api': '1',
  'destination': address.trim(),
});

/// Google Maps search for [address].
Uri mapsSearchUri(String address) => Uri.https(
  'www.google.com',
  '/maps/search/',
  {'api': '1', 'query': address.trim()},
);
