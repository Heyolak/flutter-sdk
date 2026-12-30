import Flutter
import Heyolak

/// Passes each call on to the native SDK; see `BRIDGE.md` in ios-sdk.
public final class HeyolakPlugin: NSObject, FlutterPlugin {
    public static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(name: "app.heyolak/sdk", binaryMessenger: registrar.messenger())
        registrar.addMethodCallDelegate(HeyolakPlugin(), channel: channel)
    }

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        // Flutter wants its answer on the main thread.
        nonisolated(unsafe) let result = result
        HeyolakBridge.call(call.method, arguments: call.arguments as? String) { json, code, message in
            DispatchQueue.main.async {
                result(code.map { FlutterError(code: $0, message: message, details: nil) } ?? json)
            }
        }
    }
}
