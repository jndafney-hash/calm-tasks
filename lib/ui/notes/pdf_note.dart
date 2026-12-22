import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../core/notes.dart';
import '../../platform/file_vault.dart';
import '../ink/drawing_screen.dart';
import '../ink/ink_painter.dart';

/// Lets the user pick a PDF, keeps a copy and counts its pages. Null if
/// cancelled.
Future<NoteAttachment?> pickPdf(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final f = await FileVault().pickNotePdf();
  if (f == null) return null;
  var pages = 0;
  try {
    final doc = await PdfDocument.openFile(f.path);
    pages = doc.pages.length;
    await doc.dispose();
  } catch (e) {
    debugPrint('pdf open failed: $e');
    messenger.showSnackBar(
      const SnackBar(content: Text('That PDF couldn\'t be opened')),
    );
    await FileVault().deleteAll([f.path]);
    return null;
  }
  return NoteAttachment(
    type: NoteAttachment.pdf,
    path: f.path,
    name: f.name,
    pages: pages,
  );
}

/// A PDF inside a note: its first page, name and page count. Tap to read
/// it and write on its pages.
class PdfCard extends StatelessWidget {
  const PdfCard({super.key, required this.pdf, this.onRemove});

  final NoteAttachment pdf;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final exists = File(pdf.path).existsSync();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Material(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: exists
              ? () => Navigator.of(context).push(PdfScreen.route(pdf))
              : null,
          child: Row(
            children: [
              SizedBox(
                width: 96,
                height: 128,
                child: exists
                    ? PdfDocumentViewBuilder.file(
                        pdf.path,
                        builder: (context, doc) => doc == null
                            ? const SizedBox()
                            : Stack(
                                fit: StackFit.expand,
                                children: [
                                  PdfPageView(
                                    document: doc,
                                    pageNumber: 1,
                                    maximumDpi: 72,
                                    backgroundColor: Colors.white,
                                  ),
                                  _PageInk(pdf: pdf, page: 1),
                                ],
                              ),
                      )
                    : Icon(
                        Icons.broken_image_outlined,
                        color: scheme.onSurfaceVariant,
                      ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.picture_as_pdf_rounded,
                            size: 18,
                            color: scheme.error,
                          ),
                          const SizedBox(width: 6),
                          Text('PDF', style: text.labelMedium),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        pdf.name.isEmpty ? 'Document' : pdf.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        exists
                            ? pdf.pages == 1
                                  ? '1 page · tap to read and write on it'
                                  : '${pdf.pages} pages · tap to read and write on them'
                            : 'File missing',
                        style: text.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (onRemove != null)
                PopupMenuButton<String>(
                  tooltip: 'PDF options',
                  onSelected: (v) {
                    if (v == 'open') FileVault().open(pdf.path);
                    if (v == 'remove') onRemove!();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'open',
                      child: Text('Open in another app'),
                    ),
                    PopupMenuItem(
                      value: 'remove',
                      child: Text('Remove from note'),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The handwriting on one page of a PDF, over it.
class _PageInk extends StatelessWidget {
  const _PageInk({required this.pdf, required this.page});

  final NoteAttachment pdf;
  final int page;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ValueListenableBuilder(
      valueListenable: inkEdits,
      builder: (_, _, _) {
        final ink = InkPreview.read(NoteAttachment.pdfPageInk(pdf.path, page));
        if (ink.isEmpty) return const SizedBox();
        return CustomPaint(
          size: Size.infinite,
          painter: InkPainter(page: ink, paper: false),
        );
      },
    ),
  );
}

/// Reads a PDF: scroll and zoom; the pen button writes on the page you're
/// on (saved per page, next to the PDF, shown over it).
class PdfScreen extends StatefulWidget {
  const PdfScreen({super.key, required this.pdf});

  final NoteAttachment pdf;

  static Route<void> route(NoteAttachment pdf) =>
      MaterialPageRoute(builder: (_) => PdfScreen(pdf: pdf));

  @override
  State<PdfScreen> createState() => _PdfScreenState();
}

class _PdfScreenState extends State<PdfScreen> {
  final _viewer = PdfViewerController();
  var _page = 1;
  var _busy = false;

  Future<void> _write() async {
    if (!_viewer.isReady || _busy) return;
    setState(() => _busy = true);
    final n = _viewer.pageNumber ?? _page;
    final page = _viewer.document.pages[n - 1];
    const w = 1400;
    final h = (w * page.height / page.width).round();
    try {
      final img = await page.render(
        fullWidth: w.toDouble(),
        fullHeight: h.toDouble(),
        width: w,
        height: h,
        backgroundColor: 0xFFFFFFFF,
      );
      if (img == null || !mounted) return;
      final ui = await img.createImage();
      img.dispose();
      if (!mounted) {
        ui.dispose();
        return;
      }
      await Navigator.of(context).push(
        DrawingScreen.route(
          NoteAttachment.pdfPageInk(widget.pdf.path, n),
          background: ui,
          title: 'Page $n',
        ),
      );
      ui.dispose();
    } catch (e) {
      debugPrint('pdf page render failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('This page couldn\'t be opened for writing'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = widget.pdf.pages;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.pdf.name.isEmpty ? 'PDF' : widget.pdf.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (pages > 0)
              Text(
                'Page $_page of $pages',
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Open in another app',
            onPressed: () => FileVault().open(widget.pdf.path),
            icon: const Icon(Icons.open_in_new_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : _write,
        icon: _busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              )
            : const Icon(Icons.draw_rounded),
        label: Text('Write on page $_page'),
      ),
      body: PdfViewer.file(
        widget.pdf.path,
        controller: _viewer,
        params: PdfViewerParams(
          backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
          onPageChanged: (n) {
            if (n != null && n != _page) setState(() => _page = n);
          },
          pageOverlaysBuilder: (context, rect, page) => [
            Positioned.fill(
              child: _PageInk(pdf: widget.pdf, page: page.pageNumber),
            ),
          ],
        ),
      ),
    );
  }
}
