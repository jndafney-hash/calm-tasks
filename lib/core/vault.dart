import 'dart:math';

/// Build 332: what the Vault keeps. All of it lives only inside the
/// encrypted blob (data/vault_store.dart); nothing here is ever logged,
/// drafted or put in Recently typed.
enum VaultKind { login, apiKey, card, loyalty, note }

String vaultKindLabel(VaultKind k) => switch (k) {
  VaultKind.login => 'Login',
  VaultKind.apiKey => 'API key',
  VaultKind.card => 'Credit / debit card',
  VaultKind.loyalty => 'Loyalty card',
  VaultKind.note => 'Secure note',
};

/// One field: what it's called, its value, and whether it's hidden
/// (shown as •••• until you tap the eye) .
class VaultField {
  const VaultField(this.label, this.value, {this.secret = false});
  final String label;
  final String value;
  final bool secret;

  Map<String, Object?> toJson() => {
    'l': label,
    'v': value,
    if (secret) 's': true,
  };

  static VaultField? fromJson(Object? j) => j is Map && j['l'] is String
      ? VaultField(
          j['l'] as String,
          j['v'] is String ? j['v'] as String : '',
          secret: j['s'] == true,
        )
      : null;
}

/// The fields each kind starts with (label, secret).
List<(String, bool)> vaultTemplate(VaultKind k) => switch (k) {
  VaultKind.login => [
    ('Username or email', false),
    ('Password', true),
    ('Website', false),
  ],
  VaultKind.apiKey => [('Service', false), ('Key', true), ('Key name', false)],
  VaultKind.card => [
    ('Name on card', false),
    ('Card number', true),
    ('Expires (MM/YY)', false),
    ('Security code', true),
    ('PIN', true),
  ],
  VaultKind.loyalty => [('Store', false), ('Member number', false)],
  VaultKind.note => const [],
};

class VaultItem {
  const VaultItem({
    required this.id,
    required this.kind,
    required this.title,
    this.fields = const [],
    this.notes = '',
    this.favorite = false,
    required this.changed,
  });

  final String id;
  final VaultKind kind;
  final String title;
  final List<VaultField> fields;
  final String notes;
  final bool favorite;
  final DateTime changed;

  String field(String label) =>
      fields.where((f) => f.label == label).firstOrNull?.value ?? '';

  /// The line under the title in the list (never a secret).
  String get subtitle {
    final open = [
      for (final f in fields)
        if (!f.secret && f.value.trim().isNotEmpty) f.value.trim(),
    ];
    if (kind == VaultKind.card) {
      final n = field('Card number').replaceAll(RegExp(r'\D'), '');
      final brand = cardBrand(n);
      if (n.length >= 4) {
        return '${brand.isEmpty ? 'Card' : brand} •••• ${n.substring(n.length - 4)}';
      }
    }
    return open.isEmpty ? vaultKindLabel(kind) : open.first;
  }

  bool matches(String q) {
    final s = q.trim().toLowerCase();
    if (s.isEmpty) return true;
    return title.toLowerCase().contains(s) ||
        fields.any((f) => !f.secret && f.value.toLowerCase().contains(s));
  }

  VaultItem copyWith({
    String? title,
    List<VaultField>? fields,
    String? notes,
    bool? favorite,
    DateTime? changed,
  }) => VaultItem(
    id: id,
    kind: kind,
    title: title ?? this.title,
    fields: fields ?? this.fields,
    notes: notes ?? this.notes,
    favorite: favorite ?? this.favorite,
    changed: changed ?? this.changed,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'k': kind.name,
    't': title,
    'f': [for (final f in fields) f.toJson()],
    if (notes.isNotEmpty) 'n': notes,
    if (favorite) 'fav': true,
    'c': changed.millisecondsSinceEpoch,
  };

  static VaultItem? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['t'] is! String) return null;
    return VaultItem(
      id: j['id'] as String,
      kind: VaultKind.values.firstWhere(
        (k) => k.name == j['k'],
        orElse: () => VaultKind.note,
      ),
      title: j['t'] as String,
      fields: [
        for (final f in (j['f'] as List?) ?? const []) ?VaultField.fromJson(f),
      ],
      notes: j['n'] is String ? j['n'] as String : '',
      favorite: j['fav'] == true,
      changed: DateTime.fromMillisecondsSinceEpoch(
        (j['c'] as num?)?.toInt() ?? 0,
      ),
    );
  }
}

/// Visa / Mastercard / Amex / Discover from the number's start.
String cardBrand(String digits) {
  if (digits.startsWith('4')) return 'Visa';
  if (RegExp(r'^(5[1-5]|2[2-7])').hasMatch(digits)) return 'Mastercard';
  if (RegExp(r'^3[47]').hasMatch(digits)) return 'Amex';
  if (RegExp(r'^(6011|65|64[4-9])').hasMatch(digits)) return 'Discover';
  return '';
}

/// The Luhn check every card number passes (catches a mistyped digit).
bool luhnOk(String digits) {
  final d = digits.replaceAll(RegExp(r'\D'), '');
  if (d.length < 12) return false;
  var sum = 0;
  for (var i = 0; i < d.length; i++) {
    var n = int.parse(d[d.length - 1 - i]);
    if (i.isOdd) {
      n *= 2;
      if (n > 9) n -= 9;
    }
    sum += n;
  }
  return sum % 10 == 0;
}

/// A random password from the phone's secure random source. Always has
/// each kind of character it was asked for.
String generatePassword({
  int length = 20,
  bool upper = true,
  bool lower = true,
  bool digits = true,
  bool symbols = true,
  Random? random,
}) {
  final r = random ?? Random.secure();
  const u = 'ABCDEFGHJKLMNPQRSTUVWXYZ', l = 'abcdefghijkmnopqrstuvwxyz';
  const d = '23456789', s = '!@#\$%^&*-_=+?';
  final sets = [if (upper) u, if (lower) l, if (digits) d, if (symbols) s];
  if (sets.isEmpty) sets.add(l);
  final all = sets.join();
  final n = max(length, sets.length);
  final out = [
    for (final set in sets) set[r.nextInt(set.length)],
    for (var i = sets.length; i < n; i++) all[r.nextInt(all.length)],
  ];
  // Shuffle so the guaranteed ones aren't always first.
  for (var i = out.length - 1; i > 0; i--) {
    final j = r.nextInt(i + 1);
    final t = out[i];
    out[i] = out[j];
    out[j] = t;
  }
  return out.join();
}

/// A rough strength: 0 weak … 4 very strong, from length and variety
/// (and a few well-known bad passwords).
int passwordStrength(String p) {
  if (p.isEmpty) return 0;
  const bad = {'password', '123456', 'qwerty', 'letmein', '12345678', 'abc123'};
  if (bad.contains(p.toLowerCase())) return 0;
  var kinds = 0;
  for (final re in [
    RegExp('[a-z]'),
    RegExp('[A-Z]'),
    RegExp(r'\d'),
    RegExp(r'[^A-Za-z0-9]'),
  ]) {
    if (re.hasMatch(p)) kinds++;
  }
  final bits = p.length * log(const [1, 26, 52, 62, 94][kinds]) / ln2;
  if (bits < 36) return 0;
  if (bits < 50) return 1;
  if (bits < 64) return 2;
  if (bits < 90) return 3;
  return 4;
}

const strengthLabels = ['Weak', 'Fair', 'Good', 'Strong', 'Very strong'];
