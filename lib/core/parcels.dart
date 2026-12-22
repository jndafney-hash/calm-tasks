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
  const ParcelEvent(this.at, this.text, this.where);
  final DateTime? at;
  final String text;
  final String? where;

  Map<String, Object?> toJson() => {
    if (at != null) 'at': at!.toIso8601String(),
    't': text,
    'w': ?where,
  };

  static ParcelEvent? fromJson(Object? j) {
    if (j is! Map || j['t'] is! String) return null;
    return ParcelEvent(
      DateTime.tryParse(j['at'] as String? ?? ''),
      j['t'] as String,
      j['w'] as String?,
    );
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
  });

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
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'n': number,
    'l': label,
    'c': carrier.name,
    'a': added.toIso8601String(),
    's': stage.name,
    'e': [for (final e in events.take(30)) e.toJson()],
    if (eta != null) 'eta': eta!.toIso8601String(),
    if (checkedAt != null) 'ck': checkedAt!.toIso8601String(),
    'tr': ?trackerId,
    'err': ?error,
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
