import 'dart:async';

import 'package:flutter/foundation.dart';

import 'bridge.dart';

/// Counts what users do. Events are kept on the device and sent in batches when the app
/// leaves the screen.
///
/// Names have 1 to 64 letters, digits, spaces or `_ - . : /`. Use fixed names (`Home`),
/// never text about the user. An event with a bad name is not counted, and the native log
/// says why.
class HeyolakAnalytics {
  /// Use `Heyolak.analytics`.
  const HeyolakAnalytics();

  /// A screen was shown.
  void screen(String name) => _count('screen', {'name': name});

  /// Something on a screen was tapped.
  void tap(String name, {required String screen, int count = 1}) =>
      _count('tap', {'name': name, 'screen': screen, 'count': count});

  /// An event of your own. Send one when something fails, too: it shows why users leave.
  void event(String name, {int count = 1}) => _count('event', {'name': name, 'count': count});

  /// A step of a flow was reached, numbered from 1.
  void step(String step, {required int index, required String funnel}) =>
      _count('step', {'step': step, 'index': index, 'funnel': funnel});

  /// Turns collecting on or off, and remembers it. Off also drops what was not sent yet.
  Future<void> setEnabled(bool enabled) => call('setAnalyticsEnabled', {'enabled': enabled});

  /// Sends what is waiting. The SDK does this when the app leaves the screen.
  Future<void> flush() => call('flush');

  /// Deletes this install's analytics from the server, for a user who asks.
  Future<void> deleteData() => call('deleteAnalytics');

  /// Counting must never break the app: a mistake is only logged.
  void _count(String method, Map<String, Object?> arguments) {
    unawaited(
      call(method, arguments).then((_) {}, onError: (Object e) => debugPrint('Heyolak: $method not counted: $e')),
    );
  }
}
