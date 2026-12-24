import 'dart:io';

import 'package:calm_tasks/core/device_photo.dart';
import 'package:calm_tasks/core/gaming.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/device_photo_fetch.dart';
import 'package:calm_tasks/ui/projects/device_hero.dart';
import 'package:calm_tasks/ui/projects/gaming_device_page.dart';
import 'package:calm_tasks/ui/projects/gaming_widgets.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

const _summary = {
  'type': 'standard',
  'title': 'Legion Go',
  'description': 'Handheld gaming computer by Lenovo',
  'originalimage': {
    'source': 'https://upload.wikimedia.org/wikipedia/commons/a/ab/Lenovo_Legion_Go.jpg',
  },
  'content_urls': {
    'desktop': {'page': 'https://en.wikipedia.org/wiki/Legion_Go'},
  },
};

const _commons = {
  'query': {
    'pages': {
      '1': {
        'imageinfo': [
          {
            'thumburl': 'https://upload.wikimedia.org/wikipedia/commons/thumb/a/ab/Lenovo_Legion_Go.jpg/900px-Lenovo_Legion_Go.jpg',
            'descriptionurl':
                'https://commons.wikimedia.org/wiki/File:Lenovo_Legion_Go.jpg',
            'extmetadata': {
              'Artist': {'value': '<a href="x">Jane Doe</a>'},
              'LicenseShortName': {'value': 'CC BY-SA 4.0'},
            },
          },
        ],
      },
    },
  },
};

void main() {
  test('only Commons pictures of devices are taken', () {
    final hit = photoFromSummary(_summary)!;
    expect(hit.file, 'Lenovo_Legion_Go.jpg');
    // A fair-use picture kept on Wikipedia itself is skipped.
    expect(
      photoFromSummary({
        ..._summary,
        'originalimage': {
          'source':
              'https://upload.wikimedia.org/wikipedia/en/1/12/Press_shot.png',
        },
      }),
      isNull,
    );
    // Not a device (a film with the same name).
    expect(photoFromSummary({..._summary, 'description': '2019 film'}), isNull);
    expect(photoFromSummary({..._summary, 'type': 'disambiguation'}), isNull);
    expect(
      commonsFileOf(
        'https://upload.wikimedia.org/wikipedia/commons/thumb/a/ab/Steam_Deck_%28front%29.png/800px-x.png',
      ),
      'Steam_Deck_(front).png',
    );
  });

  test('credit reads the author and license; non-free is refused', () {
    final c = creditFromCommons(_commons)!;
    expect(c.credit, 'Jane Doe · CC BY-SA 4.0');
    expect(c.image, contains('900px'));
    final nc = {
      'query': {
        'pages': {
          '1': {
            'imageinfo': [
              {
                'extmetadata': {
                  'LicenseShortName': {'value': 'CC BY-NC 2.0'},
                },
              },
            ],
          },
        },
      },
    };
    expect(creditFromCommons(nc), isNull);
    expect(wikiTitlesFor('Legion Go', maker: 'Lenovo'), [
      'Legion Go',
      'Lenovo Legion Go',
    ]);
    expect(wikiTitlesFor('Steam Deck OLED'), contains('Steam Deck'));
  });

  testWidgets('opening a device finds, cuts out and saves its photo', (
    tester,
  ) async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 24, 9),
    );
    await tester.runAsync(() => store.load(seed: false));
    final l = await tester.runAsync(
      () => store.addList('Gaming', kind: ListKind.project),
    );
    await tester.runAsync(
      () => saveGaming(
        store,
        l!.id,
        const GamingData(
          devices: [
            Device(
              id: 'go',
              name: 'Legion Go',
              maker: 'Lenovo',
              storageGb: 1000,
              freeGb: 412,
            ),
          ],
        ),
      ),
    );
    final dir = Directory.systemTemp.createTempSync('devphoto');
    addTearDown(() => dir.deleteSync(recursive: true));
    final asked = <String>[];
    DevicePhotos.photoDir = () async => dir.path;
    DevicePhotos.getJson = (u) async {
      asked.add(u.host);
      return u.host == 'commons.wikimedia.org' ? _commons : _summary;
    };
    DevicePhotos.getBytes = (u) async => [1, 2, 3];
    DevicePhotos.cutOut = (p) async => [9, 9, 9];
    DeviceHero.tried.clear();
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: DevicePage(listId: l!.id, deviceId: 'go'),
        ),
      ),
    );
    await tester.pump();
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
      if (gamingOf(store, l.id).device('go')!.photo.isNotEmpty) break;
    }
    final d = gamingOf(store, l.id).device('go')!;
    expect(d.photo, endsWith('.png'));
    expect(File(d.photo).readAsBytesSync(), [9, 9, 9]);
    expect(d.photoCredit, 'Jane Doe · CC BY-SA 4.0');
    expect(asked, ['en.wikipedia.org', 'commons.wikimedia.org']);
    await tester.pump(const Duration(seconds: 2));
    expect(find.byKey(const ValueKey('device-hero')), findsOneWidget);
    expect(find.text('412 / 1000 GB free'), findsOneWidget);
    expect(find.byKey(const ValueKey('device-photo-credit')), findsOneWidget);
    // Chips still switch uses.
    await tester.tap(find.byKey(const ValueKey('device-use-emu')));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
    expect(gamingOf(store, l.id).device('go')!.emulation, isFalse);
    // Drawing comes back on request.
    await tester.tap(find.byKey(const ValueKey('device-picture')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.ensureVisible(find.byKey(const ValueKey('photo-drawing')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('photo-drawing')));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(gamingOf(store, l.id).device('go')!.photo, '');
    expect(find.byType(DeviceIcon), findsWidgets);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 31));
  });
}
