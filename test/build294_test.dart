import 'package:calm_tasks/core/device_photo.dart';
import 'package:calm_tasks/core/gaming.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _page(
  int i,
  String file,
  String license, {
  String mime = 'image/jpeg',
}) => {
  'title': 'File:$file',
  'index': i,
  'imageinfo': [
    {
      'thumburl':
          'https://upload.wikimedia.org/wikipedia/commons/thumb/a/ab/$file/900px-$file',
      'descriptionurl': 'https://commons.wikimedia.org/wiki/File:$file',
      'mime': mime,
      'extmetadata': {
        'LicenseShortName': {'value': license},
        'Artist': {'value': '<a>Someone</a>'},
      },
    },
  ],
};

void main() {
  test('Commons search: free photos only, best name match first', () {
    final json = {
      'query': {
        'pages': {
          '1': _page(1, 'Handheld_on_desk.jpg', 'CC BY-SA 4.0'),
          '2': _page(2, 'Lenovo_Legion_Go_front.jpg', 'CC BY 4.0'),
          '3': _page(3, 'Legion_Go_logo.png', 'CC0', mime: 'image/png'),
          '4': _page(4, 'Legion_Go_NC.jpg', 'CC BY-NC 4.0'),
          '5': _page(5, 'Legion_Go_fair.jpg', 'Fair use'),
        },
      },
    };
    final hits = hitsFromCommonsSearch(json, 'Lenovo Legion Go');
    expect(hits.map((h) => h.file), [
      'Lenovo_Legion_Go_front.jpg',
      'Handheld_on_desk.jpg',
    ]);
    expect(hits.first.credit, contains('CC BY 4.0'));
    expect(commonsSearchUri('Legion Go').host, 'commons.wikimedia.org');
  });

  test('store photo search goes to Google Images on retailers', () {
    final u = retailImageSearch('Legion Go', maker: 'Lenovo');
    expect(u.host, 'www.google.com');
    expect(u.queryParameters['tbm'], 'isch');
    expect(u.queryParameters['q'], startsWith('Lenovo Legion Go'));
    expect(u.queryParameters['q'], contains('site:bestbuy.com'));
  });

  test('picture size is kept and clamped', () {
    const d = Device(id: 'd', name: 'Steam Deck');
    final big = d.copyWith(photoScale: 1.5);
    expect(Device.fromJson(big.toJson())!.photoScale, 1.5);
    expect(Device.fromJson(d.toJson())!.photoScale, 1.0);
    expect(Device.fromJson({...d.toJson(), 'pz': 9})!.photoScale, 1.8);
  });
}
