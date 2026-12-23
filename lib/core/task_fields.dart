/// Extra details on a task: phone numbers, emails, websites, addresses and
/// custom label/value pairs. Pure Dart.
library;

/// Stored as its index: only append.
/// Stored by index: add new kinds at the end. [app]: value = the app's
/// package, label = its name.
enum FieldKind { phone, email, website, address, custom, app }

extension FieldKindText on FieldKind {
  String get label => switch (this) {
    FieldKind.phone => 'Phone',
    FieldKind.email => 'Email',
    FieldKind.website => 'Website',
    FieldKind.address => 'Address',
    FieldKind.custom => 'Custom',
    FieldKind.app => 'App',
  };
}

class TaskField {
  const TaskField({
    required this.id,
    required this.taskId,
    required this.kind,
    required this.value,
    this.label = '',
    this.sortOrder = 0,
  });

  final int id;
  final int taskId;
  final FieldKind kind;

  /// Optional name ("Plumber", "Docs"); for custom fields, the field name.
  final String label;
  final String value;
  final int sortOrder;

  TaskField copyWith({
    int? id,
    int? taskId,
    FieldKind? kind,
    String? label,
    String? value,
    int? sortOrder,
  }) => TaskField(
    id: id ?? this.id,
    taskId: taskId ?? this.taskId,
    kind: kind ?? this.kind,
    label: label ?? this.label,
    value: value ?? this.value,
    sortOrder: sortOrder ?? this.sortOrder,
  );

  Map<String, Object?> toRow() => {
    if (id != 0) 'id': id,
    'task_id': taskId,
    'kind': kind.index,
    'label': label,
    'value': value,
    'sort_order': sortOrder,
  };

  static TaskField fromRow(Map<String, Object?> r) => TaskField(
    id: r['id']! as int,
    taskId: r['task_id']! as int,
    kind: FieldKind.values[(r['kind'] as int?) ?? FieldKind.custom.index],
    label: (r['label'] as String?) ?? '',
    value: (r['value'] as String?) ?? '',
    sortOrder: (r['sort_order'] as int?) ?? 0,
  );

  /// What to show: a website's address without "https://www." and "/".
  String get display => switch (kind) {
    FieldKind.website => websiteDisplay(value),
    _ => value,
  };

  /// The link a tap opens, or null if there's nothing to open.
  Uri? get uri => fieldUri(kind, value);
}

String websiteDisplay(String v) {
  var s = v.trim().replaceFirst(RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://'), '');
  if (s.startsWith('www.')) s = s.substring(4);
  if (s.endsWith('/')) s = s.substring(0, s.length - 1);
  return s;
}

/// tel:, mailto:, https:, geo: links for a value.
Uri? fieldUri(FieldKind kind, String value) {
  final v = value.trim();
  if (v.isEmpty) return null;
  switch (kind) {
    case FieldKind.phone:
      final digits = v.replaceAll(RegExp(r'[^0-9+*#]'), '');
      return digits.isEmpty ? null : Uri(scheme: 'tel', path: digits);
    case FieldKind.email:
      return v.contains('@') ? Uri(scheme: 'mailto', path: v) : null;
    case FieldKind.website:
      final withScheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').hasMatch(v)
          ? v
          : 'https://$v';
      final u = Uri.tryParse(withScheme);
      return u == null || u.host.isEmpty ? null : u;
    case FieldKind.address:
      return Uri.parse('geo:0,0?q=${Uri.encodeQueryComponent(v)}');
    case FieldKind.custom:
    case FieldKind.app:
      return null;
  }
}

/// A rough check before saving.
String? validateField(FieldKind kind, String value) {
  final v = value.trim();
  if (v.isEmpty) {
    return 'Enter a '
        '${kind == FieldKind.custom ? 'value' : kind.label.toLowerCase()}';
  }
  switch (kind) {
    case FieldKind.phone:
      return RegExp(r'[0-9]').allMatches(v).length < 3
          ? 'That doesn’t look like a phone number'
          : null;
    case FieldKind.email:
      return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v)
          ? null
          : 'That doesn’t look like an email address';
    case FieldKind.website:
      return fieldUri(kind, v) == null || !v.contains('.')
          ? 'That doesn’t look like a website'
          : null;
    case FieldKind.address:
    case FieldKind.custom:
    case FieldKind.app:
      return null;
  }
}
