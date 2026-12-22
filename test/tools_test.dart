import 'dart:io';

import 'package:calm_tasks/core/parcels.dart';
import 'package:calm_tasks/core/shopping.dart';
import 'package:calm_tasks/data/shopping_list.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/parcel_tracker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Walmart links and cart', () {
    expect(
      walmartIdFrom(
        'https://www.walmart.com/ip/Great-Value-Milk-1-Gal/10450114?athbdg=L1600',
      ),
      '10450114',
    );
    expect(
      walmartIdFrom('Check this out https://walmart.com/ip/556677889'),
      '556677889',
    );
    expect(walmartIdFrom('123456'), '123456');
    expect(walmartIdFrom('https://example.com/ip/123456'), isNull);
    final u = walmartCartUri(const [
      ShopItem(id: 'a', name: 'Milk', walmartId: '10450114', qty: 2),
      ShopItem(id: 'b', name: 'Bread'),
    ]);
    expect(
      Uri.decodeFull(u.toString()),
      'https://affil.walmart.com/cart/addToCart?items=10450114|2',
    );
  });

  test('shopping list: add, quantities, links remembered', () async {
    final store = TaskStore(MemoryTaskRepository());
    await store.load();
    final l = ShoppingList(store);
    await l.add('2 milk');
    expect(l.items.single.qty, 2);
    await l.add('Milk');
    expect(l.items.single.qty, 3);
    await l.link(l.items.single.id, '10450114');
    await l.toggle(l.items.single.id);
    await l.clearDone();
    expect(l.items, isEmpty);
    await l.add('milk');
    expect(l.items.single.walmartId, '10450114');
    expect(l.toSend.length, 1);
    // Survives a reload.
    expect(ShoppingList(store).items.single.name, 'milk');
  });

  test('carriers from tracking numbers', () {
    expect(guessCarrier('1Z 999 AA1 01 2345 6784'), Carrier.ups);
    expect(guessCarrier('9400 1000 0000 0000 0000 00'), Carrier.usps);
    expect(guessCarrier('TBA123456789012'), Carrier.amazon);
    expect(guessCarrier('123456789012'), Carrier.fedex);
    expect(guessCarrier('1234567890'), Carrier.dhl);
    expect(looksLikeTracking('hello'), isFalse);
  });

  test('Ship24 answer is read; refresh limits; bad key stops', () async {
    var now = DateTime(2026, 12, 22, 9);
    final store = TaskStore(MemoryTaskRepository(), clock: () => now);
    await store.load();
    var calls = 0;
    var status = 200;
    final t = ParcelTracker(
      store,
      http: (method, uri, {headers = const {}, body}) async {
        calls++;
        expect(headers['Authorization'], 'Bearer k');
        if (status != 200) throw HttpException('$status');
        return {
          'data': {
            'trackings': [
              {
                'tracker': {'trackerId': 't1'},
                'shipment': {
                  'statusMilestone': 'out_for_delivery',
                  'delivery': {'estimatedDeliveryDate': '2026-12-22T18:00:00Z'},
                },
                'events': [
                  {
                    'status': 'Arrived at facility',
                    'occurrenceDatetime': '2026-12-21T08:00:00',
                    'location': 'Dallas, TX',
                    'courierCode': 'us-ups',
                  },
                  {
                    'status': 'Out for delivery',
                    'occurrenceDatetime': '2026-12-22T07:10:00',
                    'location': 'Austin, TX',
                    'courierCode': 'us-ups',
                  },
                ],
              },
            ],
          },
        };
      },
    );
    await t.add('1Z999AA10123456784', 'Headphones');
    expect(calls, 0); // no key yet
    await t.setKey('k');
    await Future<void>.delayed(Duration.zero);
    await t.refresh();
    final p = t.parcels.single;
    expect(p.stage, ParcelStage.outForDelivery);
    expect(p.events.first.text, 'Out for delivery');
    expect(p.carrier, Carrier.ups);
    expect(p.eta, isNotNull);
    final before = calls;
    await t.refresh();
    expect(calls, before); // checked less than 3 h ago
    now = now.add(const Duration(hours: 4));
    status = 401;
    await t.refresh();
    expect(t.error, contains('key'));
  });

  test('UPS and FedEx directly: sign in once, read answers', () async {
    final now = DateTime(2026, 12, 22, 9);
    final store = TaskStore(MemoryTaskRepository(), clock: () => now);
    await store.load();
    final seen = <String>[];
    final t = ParcelTracker(
      store,
      http: (method, uri, {headers = const {}, body}) async {
        seen.add('$method ${uri.host}${uri.path}');
        if (uri.path.endsWith('/oauth/token')) {
          if (uri.host.contains('ups')) {
            expect(headers['Authorization'], startsWith('Basic '));
            expect(body, 'grant_type=client_credentials');
          } else {
            expect(body, contains('client_id=fid'));
          }
          return {'access_token': 'tok', 'expires_in': '3599'};
        }
        expect(headers['Authorization'], 'Bearer tok');
        if (uri.host.contains('ups')) {
          return {
            'trackResponse': {
              'shipment': [
                {
                  'package': [
                    {
                      'currentStatus': {
                        'description': 'Out For Delivery Today',
                      },
                      'deliveryDate': [
                        {'type': 'SDD', 'date': '20261222'},
                      ],
                      'activity': [
                        {
                          'location': {
                            'address': {
                              'city': 'AUSTIN',
                              'stateProvince': 'TX',
                            },
                          },
                          'status': {
                            'type': 'I',
                            'description': 'Out For Delivery Today',
                          },
                          'date': '20261222',
                          'time': '071000',
                        },
                      ],
                    },
                  ],
                },
              ],
            },
          };
        }
        return {
          'output': {
            'completeTrackResults': [
              {
                'trackResults': [
                  {
                    'latestStatusDetail': {'code': 'DL'},
                    'scanEvents': [
                      {
                        'date': '2026-12-21T15:02:00-06:00',
                        'eventDescription': 'Delivered',
                        'scanLocation': {
                          'city': 'DALLAS',
                          'stateOrProvinceCode': 'TX',
                        },
                      },
                    ],
                  },
                ],
              },
            ],
          },
        };
      },
    );
    await t.add('1Z999AA10123456784', 'Headphones');
    await t.add('123456789012', 'Shoes');
    await t.add('9400100000000000000000', 'Letter');
    expect(t.serviceFor(t.parcels.first), isNull);
    await t.setKeys(Tracking.ups, 'uid', 'usecret');
    await t.setKeys(Tracking.fedex, 'fid', 'fsecret');
    await Future<void>.delayed(Duration.zero);
    await t.refresh(force: true);
    final ups = t.parcels.firstWhere((p) => p.carrier == Carrier.ups);
    final fedex = t.parcels.firstWhere((p) => p.carrier == Carrier.fedex);
    final usps = t.parcels.firstWhere((p) => p.carrier == Carrier.usps);
    expect(ups.stage, ParcelStage.outForDelivery);
    expect(ups.events.first.where, 'Austin, TX');
    expect(ups.eta, DateTime(2026, 12, 22));
    expect(fedex.stage, ParcelStage.delivered);
    expect(fedex.events.single.text, 'Delivered');
    expect(usps.stage, ParcelStage.unknown);
    expect(t.serviceFor(usps), isNull);
    // One sign-in per carrier, reused.
    expect(seen.where((s) => s.endsWith('/oauth/token')).length, 2);

    await t.setStage(usps.id, ParcelStage.outForDelivery);
    expect(
      t.parcels.firstWhere((p) => p.id == usps.id).stage,
      ParcelStage.outForDelivery,
    );
  });
}
