import 'dart:convert';

enum Carrier { ups, usps, fedex, amazon, dhl, other }

String carrierLabel(Carrier c) => switch (c) {
  Carrier.ups => 'UPS',
  Carrier.usps => 'USPS',
  Carrier.fedex => 'FedEx',
  Carrier.amazon => 'Amazon',
  Carrier.dhl => 'DHL',
  Carrier.other => 'Carrier',
};

String cleanTrackingNumber(String s) =>
    s.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();

/// A best guess from the number's shape (the tracking service knows for
/// sure).
Carrier guessCarrier(String raw) {
  final n = cleanTrackingNumber(raw);
  if (RegExp(r'^1Z[0-9A-Z]{16}$').hasMatch(n)) return Carrier.ups;
  if (RegExp(r'^TBA\d{9,15}$').hasMatch(n)) return Carrier.amazon;
  if (RegExp(r'^(9[2-5]\d{20}|9[2-5]\d{24}|[A-Z]{2}\d{9}US)$').hasMatch(n)) {
    return Carrier.usps;
  }
  if (RegExp(r'^(JJD\d{8,20}|JD\d{18}|\d{10})$').hasMatch(n)) {
    return Carrier.dhl;
  }
  if (RegExp(r'^(\d{12}|\d{15}|\d{20}|96\d{20})$').hasMatch(n)) {
    return Carrier.fedex;
  }
  return Carrier.other;
}

/// Whether [raw] looks enough like a tracking number to accept.
bool looksLikeTracking(String raw) =>
    RegExp(r'^[A-Z0-9]{8,40}$').hasMatch(cleanTrackingNumber(raw));

Uri carrierPage(Carrier c, String number) {
  final n = Uri.encodeComponent(number);
  return Uri.parse(switch (c) {
    Carrier.ups => 'https://www.ups.com/track?tracknum=$n',
    Carrier.usps => 'https://tools.usps.com/go/TrackConfirmAction?tLabels=$n',
    Carrier.fedex => 'https://www.fedex.com/fedextrack/?trknbr=$n',
    Carrier.amazon => 'https://track.amazon.com/tracking/$n',
    Carrier.dhl =>
      'https://www.dhl.com/us-en/home/tracking/tracking-express.html?tracking-id=$n',
    Carrier.other => 'https://www.ship24.com/tracking?p=$n',
  });
}

/// Ship24's milestones, in order.
enum ParcelStage {
  unknown,
  infoReceived,
  inTransit,
  outForDelivery,
  pickup,
  failedAttempt,
  exception,
  delivered,
}

ParcelStage stageOf(String? milestone) => switch (milestone) {
  'info_received' || 'pending' => ParcelStage.infoReceived,
  'in_transit' => ParcelStage.inTransit,
  'out_for_delivery' => ParcelStage.outForDelivery,
  'available_for_pickup' => ParcelStage.pickup,
  'failed_attempt' => ParcelStage.failedAttempt,
  'exception' => ParcelStage.exception,
  'delivered' => ParcelStage.delivered,
  _ => ParcelStage.unknown,
};

String stageLabel(ParcelStage s) => switch (s) {
  ParcelStage.unknown => 'Waiting for news',
  ParcelStage.infoReceived => 'Label created',
  ParcelStage.inTransit => 'On the way',
  ParcelStage.outForDelivery => 'Out for delivery',
  ParcelStage.pickup => 'Ready for pickup',
  ParcelStage.failedAttempt => 'Delivery attempted',
  ParcelStage.exception => 'Needs attention',
  ParcelStage.delivered => 'Delivered',
};

/// How far along, for the progress dots (0–4).
int stageStep(ParcelStage s) => switch (s) {
  ParcelStage.unknown => 0,
  ParcelStage.infoReceived => 1,
  ParcelStage.inTransit ||
  ParcelStage.exception ||
  ParcelStage.failedAttempt => 2,
  ParcelStage.outForDelivery || ParcelStage.pickup => 3,
  ParcelStage.delivered => 4,
};

class ParcelEvent {
  const ParcelEvent(this.at, this.text, this.where, {this.mine = false});
  final DateTime? at;
  final String text;
  final String? where;

  /// An update you wrote (or a status you set), not the carrier's.
  final bool mine;

  Map<String, Object?> toJson() => {
    if (at != null) 'at': at!.toIso8601String(),
    't': text,
    'w': ?where,
    if (mine) 'm': true,
  };

  static ParcelEvent? fromJson(Object? j) {
    if (j is! Map || j['t'] is! String) return null;
    return ParcelEvent(
      DateTime.tryParse(j['at'] as String? ?? ''),
      j['t'] as String,
      j['w'] as String?,
      mine: j['m'] == true,
    );
  }
}

/// Newest first, nulls last.
List<ParcelEvent> sortEvents(Iterable<ParcelEvent> e) =>
    e.toList()
      ..sort((a, b) => (b.at ?? DateTime(0)).compareTo(a.at ?? DateTime(0)));

/// Stores people often order from (the picker also offers your own).
const commonShops = [
  'Amazon',
  'Target',
  'Walmart',
  'eBay',
  'Etsy',
  'Best Buy',
  'Temu',
  'Shein',
];

/// How far along it is, 0–1, for the progress bar: the stage's place,
/// and while it travels, how much of the wait to the arrival day is done.
double parcelProgress(Parcel p, DateTime now) {
  switch (p.stage) {
    case ParcelStage.delivered:
      return 1;
    case ParcelStage.outForDelivery:
    case ParcelStage.pickup:
      return 0.86;
    case ParcelStage.unknown:
      return 0.04;
    case ParcelStage.infoReceived:
      return 0.14;
    case ParcelStage.inTransit:
    case ParcelStage.exception:
    case ParcelStage.failedAttempt:
      final eta = p.eta;
      if (p.stage == ParcelStage.failedAttempt) return 0.8;
      if (eta == null) return 0.45;
      final start = p.events.lastOrNull?.at ?? p.added;
      final total = eta.difference(start).inMinutes;
      if (total <= 0) return 0.7;
      final f = now.difference(start).inMinutes / total;
      return 0.24 + 0.54 * f.clamp(0.0, 1.0);
  }
}

class Parcel {
  const Parcel({
    required this.id,
    required this.number,
    required this.label,
    required this.carrier,
    required this.added,
    this.stage = ParcelStage.unknown,
    this.events = const [],
    this.eta,
    this.checkedAt,
    this.trackerId,
    this.error,
    this.shop = '',
    this.forWho = '',
    this.notes = '',
    this.photos = const [],
    this.manualAt,
  });

  /// Where it was bought ("Target").
  final String shop;

  /// Who it's for ("Me", "Mom"), maybe picked from contacts.
  final String forWho;

  /// The story: anything you want to remember about it.
  final String notes;

  /// Pictures of the item (the app's own copies).
  final List<String> photos;

  /// When you last set the status yourself: it stays until the carrier
  /// posts something newer.
  final DateTime? manualAt;

  /// Has more than a tracking number (kept after delivery).
  bool get hasStory =>
      notes.trim().isNotEmpty ||
      photos.isNotEmpty ||
      events.any((e) => e.mine && !e.text.startsWith('Marked '));

  final String id;
  final String number;

  /// "New headphones"
  final String label;
  final Carrier carrier;
  final DateTime added;
  final ParcelStage stage;

  /// Newest first.
  final List<ParcelEvent> events;
  final DateTime? eta;
  final DateTime? checkedAt;
  final String? trackerId;
  final String? error;

  bool get delivered => stage == ParcelStage.delivered;
  String get title =>
      label.isEmpty ? '${carrierLabel(carrier)} package' : label;

  Parcel copyWith({
    String? label,
    Carrier? carrier,
    ParcelStage? stage,
    List<ParcelEvent>? events,
    DateTime? eta,
    DateTime? checkedAt,
    String? trackerId,
    String? error,
    bool clearError = false,
    String? shop,
    String? forWho,
    String? notes,
    List<String>? photos,
    DateTime? manualAt,
  }) => Parcel(
    id: id,
    number: number,
    label: label ?? this.label,
    carrier: carrier ?? this.carrier,
    added: added,
    stage: stage ?? this.stage,
    events: events ?? this.events,
    eta: eta ?? this.eta,
    checkedAt: checkedAt ?? this.checkedAt,
    trackerId: trackerId ?? this.trackerId,
    error: clearError ? null : error ?? this.error,
    shop: shop ?? this.shop,
    forWho: forWho ?? this.forWho,
    notes: notes ?? this.notes,
    photos: photos ?? this.photos,
    manualAt: manualAt ?? this.manualAt,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'n': number,
    'l': label,
    'c': carrier.name,
    'a': added.toIso8601String(),
    's': stage.name,
    'e': [
      for (final e in [
        ...events.where((e) => e.mine),
        ...events.where((e) => !e.mine).take(30),
      ])
        e.toJson(),
    ],
    if (eta != null) 'eta': eta!.toIso8601String(),
    if (checkedAt != null) 'ck': checkedAt!.toIso8601String(),
    'tr': ?trackerId,
    'err': ?error,
    if (shop.isNotEmpty) 'sh': shop,
    if (forWho.isNotEmpty) 'fw': forWho,
    if (notes.isNotEmpty) 'no': notes,
    if (photos.isNotEmpty) 'ph': photos,
    if (manualAt != null) 'ma': manualAt!.toIso8601String(),
  };

  static Parcel? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['n'] is! String) return null;
    T byName<T extends Enum>(List<T> v, Object? n, T d) =>
        v.where((e) => e.name == n).firstOrNull ?? d;
    return Parcel(
      id: j['id'] as String,
      number: j['n'] as String,
      label: j['l'] as String? ?? '',
      carrier: byName(Carrier.values, j['c'], Carrier.other),
      added: DateTime.tryParse(j['a'] as String? ?? '') ?? DateTime(2026),
      stage: byName(ParcelStage.values, j['s'], ParcelStage.unknown),
      events: [
        for (final e in (j['e'] as List? ?? const [])) ?ParcelEvent.fromJson(e),
      ],
      eta: DateTime.tryParse(j['eta'] as String? ?? ''),
      checkedAt: DateTime.tryParse(j['ck'] as String? ?? ''),
      trackerId: j['tr'] as String?,
      error: j['err'] as String?,
      shop: j['sh'] as String? ?? '',
      forWho: j['fw'] as String? ?? '',
      notes: j['no'] as String? ?? '',
      photos: [
        for (final x in (j['ph'] as List? ?? const []))
          if (x is String) x,
      ],
      manualAt: DateTime.tryParse(j['ma'] as String? ?? ''),
    );
  }
}

List<Parcel> parseParcels(String? raw) {
  if (raw == null || raw.isEmpty) return [];
  try {
    final j = jsonDecode(raw);
    return j is List ? [for (final e in j) ?Parcel.fromJson(e)] : [];
  } on FormatException {
    return [];
  }
}

String encodeParcels(List<Parcel> p) =>
    jsonEncode([for (final x in p) x.toJson()]);

/// Reads Ship24's "track" answer into [p]. Unknown shapes leave it as is.
Parcel applyShip24(Parcel p, Map<String, Object?> json, DateTime now) {
  final data = json['data'];
  final list = data is Map ? data['trackings'] : null;
  final t = list is List && list.isNotEmpty ? list.first : null;
  if (t is! Map) return p.copyWith(checkedAt: now, clearError: true);
  final shipment = t['shipment'] is Map ? t['shipment'] as Map : const {};
  final tracker = t['tracker'] is Map ? t['tracker'] as Map : const {};
  final raw = t['events'] is List ? t['events'] as List : const [];
  final events = <ParcelEvent>[
    for (final e in raw)
      if (e is Map && e['status'] is String)
        ParcelEvent(
          DateTime.tryParse(
            (e['occurrenceDatetime'] ?? e['datetime'] ?? '') as String,
          ),
          (e['status'] as String).trim(),
          e['location'] is String && (e['location'] as String).isNotEmpty
              ? e['location'] as String
              : null,
        ),
  ]..sort((a, b) => (b.at ?? DateTime(0)).compareTo(a.at ?? DateTime(0)));
  var stage = stageOf(shipment['statusMilestone'] as String?);
  if (stage == ParcelStage.unknown && raw.isNotEmpty && raw.first is Map) {
    stage = stageOf((raw.first as Map)['statusMilestone'] as String?);
  }
  final delivery = shipment['delivery'];
  final eta = delivery is Map
      ? DateTime.tryParse(
          (delivery['estimatedDeliveryDate'] ?? '') as String? ?? '',
        )
      : null;
  var carrier = p.carrier;
  final code = raw.isNotEmpty && raw.first is Map
      ? '${(raw.first as Map)['courierCode'] ?? ''}'.toLowerCase()
      : '';
  for (final (key, c) in const [
    ('ups', Carrier.ups),
    ('usps', Carrier.usps),
    ('fedex', Carrier.fedex),
    ('amazon', Carrier.amazon),
    ('dhl', Carrier.dhl),
  ]) {
    if (code.contains(key)) carrier = c;
  }
  return p.copyWith(
    stage: stage == ParcelStage.unknown ? p.stage : stage,
    events: events.isEmpty ? p.events : events.take(30).toList(),
    eta: eta,
    carrier: carrier,
    checkedAt: now,
    trackerId: tracker['trackerId'] as String?,
    clearError: true,
  );
}

// ------------------------------------------------- carriers' own APIs

/// UPS Track API v1 (`GET /api/track/v1/details/<n>`) into [p].
/// Status types: M = label created, P = picked up, I = in transit,
/// X = exception, D = delivered; "out for delivery" is in the text.
Parcel applyUps(Parcel p, Map<String, Object?> json, DateTime now) {
  Map at(Object? o, String k) =>
      o is Map && o[k] is Map ? o[k] as Map : const {};
  Object? first(Object? o, String k) =>
      o is Map && o[k] is List && (o[k] as List).isNotEmpty
      ? (o[k] as List).first
      : null;
  final shipment = first(at(json, 'trackResponse'), 'shipment');
  final pkg = first(shipment, 'package');
  if (pkg is! Map) {
    final w = first(shipment, 'warnings');
    final msg = w is Map ? w['message'] as String? : null;
    return p.copyWith(
      checkedAt: now,
      error: msg ?? 'UPS doesn’t know this number yet',
    );
  }
  DateTime? when(Object? d, Object? t) {
    if (d is! String || d.length != 8) return null;
    final ts = t is String && t.length >= 4 ? t.padRight(6, '0') : '000000';
    return DateTime.tryParse(
      '${d.substring(0, 4)}-${d.substring(4, 6)}-${d.substring(6, 8)}'
      'T${ts.substring(0, 2)}:${ts.substring(2, 4)}:${ts.substring(4, 6)}',
    );
  }

  final raw = pkg['activity'] is List ? pkg['activity'] as List : const [];
  final events = <ParcelEvent>[
    for (final a in raw)
      if (a is Map && at(a, 'status')['description'] is String)
        ParcelEvent(
          when(a['date'], a['time']),
          (at(a, 'status')['description'] as String).trim(),
          _place([
            at(at(a, 'location'), 'address')['city'],
            at(at(a, 'location'), 'address')['stateProvince'],
          ]),
        ),
  ];
  final current = at(pkg, 'currentStatus');
  final latest = raw.isNotEmpty && raw.first is Map
      ? at(raw.first, 'status')
      : const {};
  final text = '${current['description'] ?? latest['description'] ?? ''}'
      .toLowerCase();
  final type = '${latest['type'] ?? ''}';
  var stage = switch (type) {
    'D' => ParcelStage.delivered,
    'X' => ParcelStage.exception,
    'M' => ParcelStage.infoReceived,
    'I' || 'P' => ParcelStage.inTransit,
    _ => ParcelStage.unknown,
  };
  if (text.contains('out for delivery')) stage = ParcelStage.outForDelivery;
  if (text.contains('delivered')) stage = ParcelStage.delivered;
  if (text.contains('ready for') && text.contains('pickup')) {
    stage = ParcelStage.pickup;
  }
  DateTime? eta;
  for (final d
      in pkg['deliveryDate'] is List ? pkg['deliveryDate'] as List : const []) {
    if (d is Map &&
        (d['type'] == 'SDD' || d['type'] == 'RDD' || d['type'] == 'DEL')) {
      eta = when(d['date'], null) ?? eta;
    }
  }
  return p.copyWith(
    carrier: Carrier.ups,
    stage: stage == ParcelStage.unknown ? p.stage : stage,
    events: events.isEmpty ? p.events : events.take(30).toList(),
    eta: eta,
    checkedAt: now,
    clearError: true,
  );
}

/// FedEx Track API v1 (`POST /track/v1/trackingnumbers`) into [p].
/// latestStatusDetail.code: OC label created, PU picked up, IT/AR/DP in
/// transit, OD out for delivery, DL delivered, DE/SE exception,
/// HL/HP ready for pickup.
Parcel applyFedex(Parcel p, Map<String, Object?> json, DateTime now) {
  Object? first(Object? o, String k) =>
      o is Map && o[k] is List && (o[k] as List).isNotEmpty
      ? (o[k] as List).first
      : null;
  final out = json['output'];
  final r = first(first(out, 'completeTrackResults'), 'trackResults');
  if (r is! Map) {
    return p.copyWith(checkedAt: now, error: 'FedEx had no answer');
  }
  final err = r['error'];
  if (err is Map) {
    return p.copyWith(
      checkedAt: now,
      error: err['message'] as String? ?? 'FedEx doesn’t know this number yet',
    );
  }
  final latest = r['latestStatusDetail'] is Map
      ? r['latestStatusDetail'] as Map
      : const {};
  final stage = switch ('${latest['code'] ?? ''}') {
    'OC' => ParcelStage.infoReceived,
    'PU' ||
    'IT' ||
    'AR' ||
    'DP' ||
    'AF' ||
    'IX' ||
    'CC' => ParcelStage.inTransit,
    'OD' => ParcelStage.outForDelivery,
    'DL' => ParcelStage.delivered,
    'HL' || 'HP' => ParcelStage.pickup,
    'DE' || 'SE' || 'CA' || 'RS' => ParcelStage.exception,
    _ => ParcelStage.unknown,
  };
  final raw = r['scanEvents'] is List ? r['scanEvents'] as List : const [];
  final events = <ParcelEvent>[
    for (final e in raw)
      if (e is Map && e['eventDescription'] is String)
        ParcelEvent(
          DateTime.tryParse('${e['date'] ?? ''}'),
          (e['eventDescription'] as String).trim(),
          e['scanLocation'] is Map
              ? _place([
                  (e['scanLocation'] as Map)['city'],
                  (e['scanLocation'] as Map)['stateOrProvinceCode'],
                ])
              : null,
        ),
  ]..sort((a, b) => (b.at ?? DateTime(0)).compareTo(a.at ?? DateTime(0)));
  DateTime? eta;
  for (final d
      in r['dateAndTimes'] is List ? r['dateAndTimes'] as List : const []) {
    if (d is Map && d['type'] == 'ESTIMATED_DELIVERY') {
      eta = DateTime.tryParse('${d['dateTime'] ?? ''}') ?? eta;
    }
  }
  return p.copyWith(
    carrier: Carrier.fedex,
    stage: stage == ParcelStage.unknown ? p.stage : stage,
    events: events.isEmpty ? p.events : events.take(30).toList(),
    eta: eta,
    checkedAt: now,
    clearError: true,
  );
}

String? _place(List<Object?> parts) {
  final s = [
    for (final x in parts)
      if (x is String && x.trim().isNotEmpty) _title(x.trim()),
  ].join(', ');
  return s.isEmpty ? null : s;
}

/// "LOUISVILLE" → "Louisville"; state codes stay as they are.
String _title(String s) => s.length <= 3
    ? s
    : s
          .toLowerCase()
          .split(' ')
          .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
          .join(' ');

/// How the packages list is ordered (and grouped).
enum ParcelSort {
  newest('Newest'),
  arriving('Arriving'),
  shop('Store'),
  who('Who it’s for');

  const ParcelSort(this.label);
  final String label;
}

/// Packages in [sort] order, grouped under a heading for store and
/// person (null heading: one plain group).
List<(String?, List<Parcel>)> groupParcels(List<Parcel> list, ParcelSort sort) {
  switch (sort) {
    case ParcelSort.newest:
      return [
        if (list.isNotEmpty)
          (null, [...list]..sort((a, b) => b.added.compareTo(a.added))),
      ];
    case ParcelSort.arriving:
      int rank(Parcel p) => -(stageStep(p.stage));
      return [
        if (list.isNotEmpty)
          (
            null,
            [...list]..sort((a, b) {
              final r = rank(a).compareTo(rank(b));
              if (r != 0) return r;
              final ea = a.eta ?? DateTime(9999);
              final eb = b.eta ?? DateTime(9999);
              return ea.compareTo(eb);
            }),
          ),
      ];
    case ParcelSort.shop:
    case ParcelSort.who:
      final none = sort == ParcelSort.shop ? 'No store' : 'Not said';
      final groups = <String, List<Parcel>>{};
      for (final p in [...list]..sort((a, b) => b.added.compareTo(a.added))) {
        final k = (sort == ParcelSort.shop ? p.shop : p.forWho).trim();
        groups.putIfAbsent(k.isEmpty ? none : k, () => []).add(p);
      }
      final keys = groups.keys.toList()
        ..sort((a, b) {
          if (a == none) return 1;
          if (b == none) return -1;
          if (a == 'Me') return -1;
          if (b == 'Me') return 1;
          return a.toLowerCase().compareTo(b.toLowerCase());
        });
      return [
        for (final k in keys)
          (sort == ParcelSort.who && k != none ? 'For $k' : k, groups[k]!),
      ];
  }
}
