import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:calm_tasks/ui/projects/logo_crop.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// A 600 × 300 picture: red left half, blue right half.
Future<Uint8List> _picture() async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  c.drawRect(const Rect.fromLTWH(0, 0, 300, 300), Paint()..color = Colors.red);
  c.drawRect(
    const Rect.fromLTWH(300, 0, 300, 300),
    Paint()..color = Colors.blue,
  );
  final img = await rec.endRecording().toImage(600, 300);
  final d = await img.toByteData(format: ui.ImageByteFormat.png);
  return d!.buffer.asUint8List();
}

void main() {
  testWidgets('crop: drag the picture in the square, Use gives a square logo', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final bytes = (await tester.runAsync(_picture))!;
    Uint8List? out;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                out = await LogoCropScreen.crop(context, bytes),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    for (
      var i = 0;
      i < 10 && find.byKey(const ValueKey('crop-view')).evaluate().isEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('Fit your picture'), findsOneWidget);
    // Starts centered; drag right to show the red half.
    await tester.drag(
      find.byKey(const ValueKey('crop-view')),
      const Offset(400, 0),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('crop-use')));
    for (var i = 0; i < 10 && out == null; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    expect(out, isNotNull);
    final size = await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(out!);
      final f = await codec.getNextFrame();
      final px = await f.image.toByteData();
      // The middle pixel is red now (the left half is in the square).
      final i = (256 * 512 + 256) * 4;
      return (
        f.image.width,
        f.image.height,
        px!.getUint8(i),
        px.getUint8(i + 2),
        px.getUint8(3), // top-left corner's alpha
      );
    });
    expect((size!.$1, size.$2), (512, 512));
    expect(size.$3, greaterThan(200));
    expect(size.$4, lessThan(100));
    // Round: the corners are clear.
    expect(size.$5, 0);
  });
}
