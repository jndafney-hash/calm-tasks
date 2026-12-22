import 'dart:convert';

import 'package:calm_tasks/core/ink.dart';
import 'package:calm_tasks/core/notes.dart';
import 'package:calm_tasks/platform/file_vault.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Stroke line(double y, {InkTool tool = InkTool.pen}) => Stroke(
    tool: tool,
    color: 0xFF2F5D9C,
    width: 6,
    points: [for (var x = 100.0; x <= 300; x += 20) InkPoint(x, y, 0.62)],
  );

  test('a page survives saving, rounded small', () {
    final page = InkPage(
      strokes: [
        line(100),
        line(400, tool: InkTool.highlighter),
      ],
      height: 1600,
      paper: Paper.grid,
    );
    final back = InkPage.parse(page.toJsonString());
    expect(back.strokes, hasLength(2));
    expect(back.strokes[1].tool, InkTool.highlighter);
    expect(back.strokes[0].points.first.p, closeTo(0.62, 0.01));
    expect(back.height, 1600);
    expect(back.paper, Paper.grid);
    expect(back.inkBottom, greaterThan(400));
  });

  test('broken files give an empty page', () {
    expect(InkPage.parse('').isEmpty, isTrue);
    expect(InkPage.parse('{oops').isEmpty, isTrue);
    expect(InkPage.parse('[1,2]').isEmpty, isTrue);
    expect(
      InkPage.parse(
        jsonEncode({
          's': [
            {
              'p': [1, 2],
            },
            'x',
          ],
        }),
      ).isEmpty,
      isTrue,
    );
  });

  test('the eraser takes whole strokes it touches', () {
    final page = InkPage(strokes: [line(100), line(300)]);
    expect(identical(page.erase(500, 500, 10), page), isTrue);
    final left = page.erase(200, 104, 10);
    expect(left.strokes, hasLength(1));
    expect(left.strokes.single.points.first.y, 300);
  });

  test('resting points are thinned, ends kept', () {
    final pts = [
      const InkPoint(0, 0),
      const InkPoint(0.2, 0),
      const InkPoint(0.4, 0),
      const InkPoint(5, 0),
      const InkPoint(5.1, 0),
    ];
    final thin = thinPoints(pts);
    expect(thin.first.x, 0);
    expect(thin.last.x, 5.1);
    expect(thin, hasLength(3));
  });

  test('notes list their photos, drawings, recordings and PDFs', () {
    const voice = NoteAttachment(
      type: NoteAttachment.audio,
      path: '/f/note_audio/1.m4a',
      ms: 42000,
    );
    const pdf = NoteAttachment(
      type: NoteAttachment.pdf,
      path: '/f/note_pdfs/2_plan.pdf',
      name: 'plan.pdf',
      pages: 3,
    );
    final c = NoteContent.parse(
      jsonEncode([
        {'insert': 'Meeting\n'},
        {
          'insert': {'image': '/f/note_photos/a.jpg'},
        },
        {
          'insert': {'ink': '/f/note_ink/b.json'},
        },
        {
          'insert': {'audio': voice.data},
        },
        {
          'insert': {'pdf': pdf.data},
        },
        {
          'insert': {'audio': 'not json'},
        },
        {'insert': '\n'},
      ]),
    );
    final a = c.attachments;
    expect(a.map((x) => x.type), ['image', 'ink', 'audio', 'pdf']);
    expect(a[2].ms, 42000);
    expect(a[3].name, 'plan.pdf');
    expect(a[3].pages, 3);
    expect(c.files, {
      '/f/note_photos/a.jpg',
      '/f/note_ink/b.json',
      '/f/note_audio/1.m4a',
      '/f/note_pdfs/2_plan.pdf',
    });
    expect(c.plainText.trim(), 'Meeting');
    expect(
      NoteAttachment.pdfPageInk(pdf.path, 2),
      '/f/note_pdfs/2_plan.pdf.p2.ink.json',
    );
  });

  test('clock', () {
    expect(formatClock(const Duration(seconds: 42)), '0:42');
    expect(formatClock(const Duration(minutes: 12, seconds: 5)), '12:05');
    expect(
      formatClock(const Duration(hours: 1, minutes: 2, seconds: 3)),
      '1:02:03',
    );
  });

  test('tidying keeps PDF page handwriting with its PDF', () {
    const pdf = '/f/note_pdfs/2_plan.pdf';
    expect(FileVault.keepsNoteFile(pdf, {pdf}), isTrue);
    expect(FileVault.keepsNoteFile('$pdf.p3.ink.json', {pdf}), isTrue);
    expect(
      FileVault.keepsNoteFile('$pdf.p3.ink.json', {'/f/other.pdf'}),
      isFalse,
    );
    expect(FileVault.keepsNoteFile('/f/note_ink/x.json', {pdf}), isFalse);
  });
}
