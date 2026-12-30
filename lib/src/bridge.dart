import 'dart:convert';

import 'package:flutter/services.dart';

/// What went wrong. [code] is the same in every Heyolak SDK: `unsupported_device`,
/// `not_configured`, `attestation`, `network`, `server`, `invalid_response`,
/// `invalid_argument` or `cancelled`.
class HeyolakException implements Exception {
  /// Creates an exception.
  const HeyolakException(this.code, this.message);

  /// A stable name for the error.
  final String code;

  /// What happened, for the developer.
  final String message;

  @override
  String toString() => 'HeyolakException($code): $message';
}

const _channel = MethodChannel('app.heyolak/sdk');

/// Calls the native SDK: JSON in, JSON out. See `BRIDGE.md` in ios-sdk.
Future<Map<String, dynamic>?> call(String method, [Map<String, Object?> arguments = const {}]) async {
  try {
    final json = await _channel.invokeMethod<String>(method, jsonEncode(arguments));
    return json == null ? null : jsonDecode(json) as Map<String, dynamic>;
  } on PlatformException catch (e) {
    throw HeyolakException(e.code, e.message ?? '');
  }
}
