import 'dart:io';

import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/price_search.dart';
import 'package:flutter_test/flutter_test.dart';

final _serp = {
  'shopping_results': [
    {'title': 'White clay 2 lb', 'source': 'Michaels', 'extracted_price': 9.99},
  ],
};
final _serper = {
  'shopping': [
    {
      'title': 'Air dry clay',
      'source': 'Amazon.com',
      'price': r'$1,012.50',
      'link': 'https://x.test/a',
      'imageUrl': 'https://x.test/a.jpg',
      'rating': 4.6,
    },
  ],
};

void main() {
  test('searches are remembered across restarts for 7 days', () async {
    var now = DateTime(2026, 12, 24, 9);
    final store = TaskStore(MemoryTaskRepository(), clock: () => now);
    await store.load();
    var calls = 0;
    PriceSearch make() => PriceSearch(
      store,
      get: (u) async {
        if (u.path == '/search.json') calls++;
        return _serp;
      },
    );
    await make().setKey('abc');
    expect(await make().search('White  Clay'), hasLength(1));
    // A new PriceSearch (as after a restart) still has it.
    expect(await make().search('white clay '), hasLength(1));
    expect(calls, 1);
    expect(make().usedThisMonth(PriceService.serpApi), 1);
    now = now.add(const Duration(days: 8));
    await make().search('white clay');
    expect(calls, 2);
  });

  test('backup service takes over when the month runs out', () async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 24, 9),
    );
    await store.load();
    var serpCalls = 0;
    final sent = <(Uri, Map<String, String>, Map<String, Object?>)>[];
    final ps = PriceSearch(
      store,
      get: (u) async {
        serpCalls++;
        return {'error': 'Your account has run out of searches.'};
      },
      post: (u, h, b) async {
        sent.add((u, h, b));
        return _serper;
      },
    );
    await ps.setKeyOf(PriceService.serpApi, 'abc');
    // No backup yet: says it's used up.
    expect(
      () => ps.search('clay'),
      throwsA(isA<HttpException>().having((e) => e.message, 'm', '429')),
    );
    await Future<void>.delayed(Duration.zero);
    expect(ps.isOut(PriceService.serpApi), isTrue);
    await ps.setKeyOf(PriceService.serper, 'xyz');
    final r = await ps.search('clay');
    expect(r.single.title, 'Air dry clay');
    expect(r.single.price, 1012.5);
    expect(r.single.image, 'https://x.test/a.jpg');
    expect(ps.lastFrom, PriceService.serper);
    expect(sent.single.$1.host, 'google.serper.dev');
    expect(sent.single.$2['X-API-KEY'], 'xyz');
    expect(sent.single.$3['q'], 'clay');
    // SerpApi isn't asked again this month.
    await ps.search('glaze');
    expect(serpCalls, 1);
    expect(ps.usedThisMonth(PriceService.serper), 2);
  });
}
