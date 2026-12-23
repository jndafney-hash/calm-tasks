/// A project's page is a stack of blocks the user picks and orders:
/// task lists, shopping lists, notes, files. Saved per project in pref
/// `blocks.<projectId>`. Task and shopping blocks are backed by a project
/// section (their items are tasks); the project's own loose tasks are the
/// tasks block with no section.
library;

import 'dart:convert';

import 'supplies.dart';

enum BlockKind {
  tasks,
  shopping,
  notes,
  files,
  research,
  budget,
  log,
  ideas,
  contacts,
  specs,

  /// Materials, Tools, Furniture or Equipment: things to buy, with prices
  /// (one block per [SupplyRole]).
  supplies,
}

/// The simple text lists (stored by ProjectExtras.entries).
bool isEntryKind(BlockKind k) =>
    k == BlockKind.ideas || k == BlockKind.contacts || k == BlockKind.specs;

String blockKindLabel(BlockKind k) => switch (k) {
  BlockKind.tasks => 'Task list',
  BlockKind.shopping => 'Shopping list',
  BlockKind.notes => 'Notes',
  BlockKind.files => 'Files',
  BlockKind.research => 'Research',
  BlockKind.budget => 'Budget',
  BlockKind.log => 'Progress log',
  BlockKind.ideas => 'Ideas',
  BlockKind.contacts => 'Contacts',
  BlockKind.specs => 'Specs & measurements',
  BlockKind.supplies => 'Materials, tools, furniture, equipment',
};

class ProjectBlock {
  const ProjectBlock(
    this.kind, {
    this.sectionId,
    this.collapsed = false,
    this.role,
    this.label = '',
  });

  /// Supplies blocks: which field, and what you call it ("Clay").
  final SupplyRole? role;
  final String label;

  final BlockKind kind;

  /// The section behind a tasks / shopping block; null = loose tasks.
  final int? sectionId;
  final bool collapsed;

  /// Stable within one project.
  String get key => kind == BlockKind.supplies
      ? 'supplies:${role?.name ?? ''}'
      : '${kind.name}:${sectionId ?? ''}';

  bool get backedBySection =>
      (kind == BlockKind.tasks || kind == BlockKind.shopping) &&
      sectionId != null;

  ProjectBlock copyWith({bool? collapsed, String? label}) => ProjectBlock(
    kind,
    sectionId: sectionId,
    collapsed: collapsed ?? this.collapsed,
    role: role,
    label: label ?? this.label,
  );

  Map<String, Object?> toJson() => {
    'k': kind.name,
    's': ?sectionId,
    if (collapsed) 'c': true,
    if (role != null) 'r': role!.name,
    if (label.isNotEmpty) 'l': label,
  };

  static ProjectBlock? fromJson(Object? j) {
    if (j is! Map) return null;
    final k = BlockKind.values.where((v) => v.name == j['k']).firstOrNull;
    if (k == null) return null;
    final s = j['s'];
    final role = SupplyRole.values.where((v) => v.name == j['r']).firstOrNull;
    if (k == BlockKind.supplies && role == null) return null;
    return ProjectBlock(
      k,
      sectionId: s is int ? s : null,
      collapsed: j['c'] == true,
      role: role,
      label: j['l'] is String ? j['l'] as String : '',
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ProjectBlock &&
      other.kind == kind &&
      other.sectionId == sectionId &&
      other.collapsed == collapsed &&
      other.role == role &&
      other.label == label;

  @override
  int get hashCode => Object.hash(kind, sectionId, collapsed, role, label);
}

/// null when nothing was saved yet.
List<ProjectBlock>? parseBlocks(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  try {
    final j = jsonDecode(raw);
    return j is List ? [for (final b in j) ?ProjectBlock.fromJson(b)] : null;
  } on FormatException {
    return null;
  }
}

String encodeBlocks(List<ProjectBlock> b) =>
    jsonEncode([for (final x in b) x.toJson()]);

/// The blocks to show: the saved ones whose section still exists, then a
/// tasks block for any section not shown yet (made elsewhere), and the
/// loose tasks block when loose tasks exist. Nothing saved: loose tasks,
/// each section, notes, files (the old Tasks / Notes / Files layout).
List<ProjectBlock> resolveBlocks(
  List<ProjectBlock>? saved, {
  required List<int> sectionIds,
  required bool hasLooseTasks,
}) {
  if (saved == null) {
    return [
      const ProjectBlock(BlockKind.tasks),
      for (final s in sectionIds) ProjectBlock(BlockKind.tasks, sectionId: s),
      const ProjectBlock(BlockKind.notes),
      const ProjectBlock(BlockKind.files),
    ];
  }
  final out = <ProjectBlock>[];
  final seen = <String>{};
  for (final b in saved) {
    if (b.backedBySection && !sectionIds.contains(b.sectionId)) continue;
    if (seen.add(
      b.kind == BlockKind.supplies
          ? b.key
          : '${b.backedBySection ? 's' : b.kind.name}:${b.sectionId}',
    )) {
      out.add(b);
    }
  }
  final shownSections = {
    for (final b in out)
      if (b.backedBySection) b.sectionId,
  };
  for (final s in sectionIds) {
    if (!shownSections.contains(s)) {
      out.add(ProjectBlock(BlockKind.tasks, sectionId: s));
    }
  }
  if (hasLooseTasks &&
      !out.any((b) => b.kind == BlockKind.tasks && b.sectionId == null)) {
    out.insert(0, const ProjectBlock(BlockKind.tasks));
  }
  return out;
}
