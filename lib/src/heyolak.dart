import 'analytics.dart';
import 'bridge.dart';
import 'models.dart';

/// Heyolak in your app.
///
/// ```dart
/// await Heyolak.configure();                      // once, in main()
/// await Heyolak.identify(user.id);                // when your user signs in
/// final isPro = (await Heyolak.entitlements()).isActive('pro');
/// Heyolak.analytics.screen('Home');
/// ```
///
/// The SDK signs the install in by itself, on the first call that needs it. Every call that
/// can fail throws a [HeyolakException].
abstract final class Heyolak {
  /// Counts what users do.
  static const analytics = HeyolakAnalytics();

  /// Starts the SDK. Call it once, after `WidgetsFlutterBinding.ensureInitialized()`; later
  /// calls change nothing.
  ///
  /// [applicationId] is only needed when the bundle id or package name is not the one the
  /// app has in the Panel. With [analyticsEnabled] `false` nothing is collected until
  /// [HeyolakAnalytics.setEnabled]. [cloudProjectNumber] is only for Android apps that are
  /// not installed from Google Play.
  static Future<void> configure({
    String? applicationId,
    String? baseUrl,
    bool analyticsEnabled = true,
    bool tracksOpens = true,
    bool logging = false,
    int? cloudProjectNumber,
  }) => call('configure', {
    'applicationId': ?applicationId,
    'baseUrl': ?baseUrl,
    'analyticsEnabled': analyticsEnabled,
    'tracksOpens': tracksOpens,
    'logging': logging,
    'cloudProjectNumber': ?cloudProjectNumber,
  });

  /// Says who is using this install. Call it when your user signs in, with the same value
  /// you give the store (`appAccountToken`, `obfuscatedAccountId`): that joins a purchase to
  /// the user, on every device. Without a connection it throws, but the user is remembered
  /// and linked by the next call that reaches the server.
  static Future<void> identify(String userId) => call('identify', {'userId': userId});

  /// Call it when your user signs out, or the next person here inherits the subscription.
  static Future<void> signOut() => call('signOut');

  /// What the user owns. Without a connection, the last good answer.
  static Future<Entitlements> entitlements() async => Entitlements.fromJson((await call('entitlements'))!);

  /// The last good answer, without asking: for the first screen, before [entitlements].
  static Future<Entitlements?> cachedEntitlements() async {
    final json = await call('cachedEntitlements');
    return json == null ? null : Entitlements.fromJson(json);
  }

  /// What the app sells here. Without a connection, the last good answer.
  static Future<Offerings> offerings() async => Offerings.fromJson((await call('offerings'))!);

  /// Lets push reach this device. Call it on every launch and each time the token changes,
  /// with the APNs token (hex) on iOS and the FCM token on Android.
  static Future<RegisteredDevice> registerPush(String token, {Map<String, String>? metadata}) async =>
      RegisteredDevice.fromJson((await call('registerPush', {'token': token, 'metadata': ?metadata}))!);

  /// A token that proves to your backend that the call comes from your genuine app. Ask for
  /// it before each call: the SDK keeps it and renews it.
  static Future<String> accessToken() async => (await call('accessToken'))!['token'] as String;
}
