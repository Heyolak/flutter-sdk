import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heyolak_flutter/heyolak_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <(String, Object?)>[];
  Object? answer;

  setUp(() {
    calls.clear();
    answer = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('app.heyolak/sdk'),
      (call) async {
        calls.add((call.method, jsonDecode(call.arguments as String)));
        if (answer case final PlatformException e) throw e;
        return answer;
      },
    );
  });

  test('sends what the native bridge expects', () async {
    await Heyolak.configure(logging: true);
    await Heyolak.identify('sam');
    Heyolak.analytics.tap('play', screen: 'Home', count: 3);
    Heyolak.analytics.step('welcome', index: 1, funnel: 'onboarding');
    await Heyolak.analytics.flush();
    expect(calls, hasLength(5));
    expect(calls[0].$2, {'analyticsEnabled': true, 'tracksOpens': true, 'logging': true});
    expect(calls[1].$1, 'identify');
    expect(calls[1].$2, {'userId': 'sam'});
    expect(calls[2].$2, {'name': 'play', 'screen': 'Home', 'count': 3});
    expect(calls[3].$2, {'step': 'welcome', 'index': 1, 'funnel': 'onboarding'});
    expect(calls[4].$1, 'flush');
  });

  test('reads entitlements', () async {
    expect(await Heyolak.cachedEntitlements(), isNull);
    answer = '''
      {"appUserId":"u","externalUserId":null,"isFromCache":true,"entitlements":[{"key":"pro","isActive":true,
      "expiresAt":"2030-09-01T10:00:00.1234567Z","autoRenews":true,"remainingQuantity":null,"source":"Purchase",
      "environment":"Production","productIds":["a"],"platforms":["iOS"]}]}''';
    final owned = await Heyolak.entitlements();
    expect(owned.isActive('pro'), isTrue);
    expect(owned.isActive('team'), isFalse);
    expect(owned.isFromCache, isTrue);
    expect(owned.entitlements.single.expiresAt!.year, 2030);
  });

  test('reads offerings', () async {
    answer = '''
      {"applicationId":"app","platform":"iOS","isFromCache":false,"products":[{"productId":"pro_yearly","displayName":"Pro",
      "description":null,"type":"AutoRenewableSubscription","entitlementKey":"pro","basePrice":40,"baseCurrency":"USD",
      "baseRegion":"US","subscriptionDurationDays":365,"freeTrialDurationDays":null,"subscriptionGroup":null,
      "subscriptionGroupLevel":null,"localizations":[{"locale":"en-US","name":"Pro","description":null,"isDefault":true}]}]}''';
    final offerings = await Heyolak.offerings();
    expect(offerings.productIds, ['pro_yearly']);
    expect(offerings.products.single.basePrice, 40.0);
  });

  test('throws the native error, but never for counting', () async {
    answer = PlatformException(code: 'network', message: 'offline');
    await expectLater(
      Heyolak.entitlements(),
      throwsA(isA<HeyolakException>().having((e) => e.code, 'code', 'network')),
    );
    Heyolak.analytics.screen('Home');
    await pumpEventQueue();
  });
}
