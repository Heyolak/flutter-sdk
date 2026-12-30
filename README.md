# Heyolak for Flutter

Device sign-in, entitlements, offerings, push and analytics for apps that use
[Heyolak](https://docs.heyolak.app).

iOS 15+ and Android 7+. Uses Swift Package Manager on iOS. Add the **App Attest** capability to
the Runner target.

```yaml
dependencies:
  heyolak_flutter:
    git: https://github.com/heyolak/flutter-sdk.git
```

```dart
import 'package:heyolak_flutter/heyolak_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Heyolak.configure();
  runApp(const MyApp());
}

await Heyolak.identify(user.id);   // give the store the same id
await Heyolak.signOut();

final isPro = (await Heyolak.entitlements()).isActive('pro');
final ids = (await Heyolak.offerings()).productIds;

Heyolak.analytics.screen('Home');
Heyolak.analytics.tap('play', screen: 'Home');
Heyolak.analytics.event('login_failed');
Heyolak.analytics.step('create_profile', index: 2, funnel: 'onboarding');

await Heyolak.registerPush(token);              // APNs (hex) on iOS, FCM on Android
final token = await Heyolak.accessToken();      // for your own backend
```

Calls throw a `HeyolakException` with a stable `code`; counting never throws.

## Before the first call works

In the Panel, the app needs an active **iOS** platform with App Attest, or **Android** platform with Play
Integrity, on. For debug builds, turn on **Allow
development**. An iOS simulator can never sign in: calls fail with `unsupported_device`.

## Working on it

The rules are in [ios-sdk](https://github.com/heyolak/ios-sdk) and
[android-sdk](https://github.com/heyolak/android-sdk); this package passes calls on to them
([the bridge](https://github.com/heyolak/ios-sdk/blob/main/BRIDGE.md)). Their source is copied
in by `scripts/sync-native.sh`, which holds the versions.

```sh
flutter test
```

The version is in `pubspec.yaml` and `android/build.gradle.kts`.

## License

[MIT](LICENSE)
