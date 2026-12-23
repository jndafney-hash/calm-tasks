/// A project's page is a stack of blocks the user picks and orders:
/// task lists, shopping lists, notes, files. Saved per project in pref
/// `blocks.<projectId>`. Task and shopping blocks are backed by a project
/// section (their items are tasks); the project's own loose tasks are the
/// tasks block with no section.
library;

import 'dart:convert';

enum BlockKind {
  tasks,
  shopping,
  notes,
  files,
  research,
  ideas,
  questions,
  milestones,
  decisions,
  people,
  facts,
  budget,
  log;

  /// Kept as a list of `ProjectItem`s (data/project_extras.dart).
  bool get isItems => switch (this) {
    research ||
    ideas ||
    questions ||
    milestones ||
    decisions ||
    people ||
    facts => true,
    _ => false,
  };

  /// Its items get ticked off: only the open ones count.
  bool get checkable => switch (this) {
    research || ideas || questions || milestones => true,
    _ => false,
  };
}

String blockKindLabel(BlockKind k) => switch (k) {
  BlockKind.tasks => 'Task list',
  BlockKind.shopping => 'Shopping list',
  BlockKind.notes => 'Notes',
  BlockKind.files => 'Files',
  BlockKind.research => 'Research',
  BlockKind.ideas => 'Ideas',
  BlockKind.questions => 'Questions',
  BlockKind.milestones => 'Milestones',
  BlockKind.decisions => 'Decisions',
  BlockKind.people => 'People',
  BlockKind.facts => 'Key info',
  BlockKind.budget => 'Budget',
  BlockKind.log => 'Progress log',
};

/// "3 notes", "1 person", "2 things to research" (project cards). Budget
/// is an amount, so it has none.
String blockCountLabel(BlockKind k, int n) {
  String s(String one, [String? many]) =>
      '$n ${n == 1 ? one : many ?? '${one}s'}';
  return switch (k) {
    BlockKind.tasks => s('task'),
    BlockKind.shopping => '$n to buy',
    BlockKind.notes => s('note'),
    BlockKind.files => s('file'),
    BlockKind.research => s('thing to research', 'things to research'),
    BlockKind.ideas => s('idea'),
    BlockKind.questions => s('question'),
    BlockKind.milestones => s('milestone'),
    BlockKind.decisions => s('decision'),
    BlockKind.people => s('person', 'people'),
    BlockKind.facts => s('key fact'),
    BlockKind.budget => s('cost'),
    BlockKind.log => s('update'),
  };
}

class ProjectBlock {
  const ProjectBlock(this.kind, {this.sectionId, this.collapsed = false});

  final BlockKind kind;

  /// The section behind a tasks / shopping block; null = loose tasks.
  final int? sectionId;
  final bool collapsed;

  /// Stable within one project.
  String get key => '${kind.name}:${sectionId ?? ''}';

  bool get backedBySection =>
      (kind == BlockKind.tasks || kind == BlockKind.shopping) &&
      sectionId != null;

  ProjectBlock copyWith({bool? collapsed}) => ProjectBlock(
    kind,
    sectionId: sectionId,
    collapsed: collapsed ?? this.collapsed,
  );

  Map<String, Object?> toJson() => {
    'k': kind.name,
    's': ?sectionId,
    if (collapsed) 'c': true,
  };

  static ProjectBlock? fromJson(Object? j) {
    if (j is! Map) return null;
    final k = BlockKind.values.where((v) => v.name == j['k']).firstOrNull;
    if (k == null) return null;
    final s = j['s'];
    return ProjectBlock(
      k,
      sectionId: s is int ? s : null,
      collapsed: j['c'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ProjectBlock &&
      other.kind == kind &&
      other.sectionId == sectionId &&
      other.collapsed == collapsed;

  @override
  int get hashCode => Object.hash(kind, sectionId, collapsed);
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
    if (seen.add('${b.backedBySection ? 's' : b.kind.name}:${b.sectionId}')) {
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
