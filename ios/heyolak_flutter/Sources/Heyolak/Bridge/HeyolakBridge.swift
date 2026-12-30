import Foundation

/// One entry point for Flutter, React Native and .NET: a method name and JSON in, JSON out.
/// The methods are the same on every platform: `BRIDGE.md`. Swift apps use `Heyolak`.
@objc(HeyolakBridge)
public final class HeyolakBridge: NSObject {
    /// `completion` gets the result as JSON (`nil` for no result), or an error code and its text.
    @objc(call:arguments:completion:)
    public static func call(
        _ method: String, arguments: String?,
        completion: @escaping @Sendable (_ result: String?, _ errorCode: String?, _ errorMessage: String?) -> Void
    ) {
        do {
            let arguments = try Arguments(arguments)
            // Done before returning, so events keep the order they were called in.
            if let result = try now(method, arguments) { return completion(result.json, nil, nil) }
            let sdk = try sdk()
            Task {
                do {
                    completion(try await later(method, arguments, sdk), nil, nil)
                } catch {
                    fail(error, completion)
                }
            }
        } catch {
            fail(error, completion)
        }
    }

    /// Marks a call that is finished, with or without a result.
    private struct Done { var json: String? }

    private static func now(_ method: String, _ arguments: Arguments) throws -> Done? {
        switch method {
        case "configure":
            Heyolak.configure(try arguments.options())
        case "screen":
            try sdk().analytics.screen(arguments.string("name"))
        case "tap":
            try sdk().analytics.tap(arguments.string("name"), on: arguments.string("screen"), count: arguments.int("count") ?? 1)
        case "event":
            try sdk().analytics.event(arguments.string("name"), count: arguments.int("count") ?? 1)
        case "step":
            try sdk().analytics.step(arguments.string("step"), index: arguments.int("index") ?? 0, in: arguments.string("funnel"))
        case "setAnalyticsEnabled":
            try sdk().analytics.isEnabled = arguments.bool("enabled") ?? true
        case "cachedEntitlements":
            return Done(json: try sdk().cachedEntitlementsJSON)
        default:
            return nil
        }
        return Done()
    }

    private static func later(_ method: String, _ arguments: Arguments, _ sdk: Heyolak) async throws -> String? {
        switch method {
        case "identify": try await sdk.identify(arguments.string("userId"))
        case "signOut": try await sdk.signOut()
        case "entitlements": return try await sdk.customer.entitlements().json()
        case "offerings": return try await sdk.customer.offerings().json()
        case "registerPush":
            let reply = try await sdk.customer.registerPush(arguments.string("token"), metadata: arguments.strings("metadata"))
            return String(decoding: reply, as: UTF8.self)
        case "accessToken":
            return String(decoding: try JSONEncoder().encode(["token": try await sdk.accessToken()]), as: UTF8.self)
        case "flush": await sdk.analytics.flush()
        case "deleteAnalytics": try await sdk.analytics.deleteData()
        default: throw HeyolakError.invalidArgument("There is no method \"\(method)\".")
        }
        return nil
    }

    private static func sdk() throws -> Heyolak {
        guard let sdk = Heyolak.current else { throw HeyolakError.invalidArgument("Call configure first.") }
        return sdk
    }

    private static func fail(_ error: any Error, _ completion: (String?, String?, String?) -> Void) {
        completion(nil, (error as? HeyolakError)?.code ?? "cancelled", error.localizedDescription)
    }
}

private struct Arguments: @unchecked Sendable {
    /// Only strings, numbers, booleans and objects of strings: never changed after parsing.
    private let values: [String: Any]

    init(_ json: String?) throws {
        guard let json, !json.isEmpty else { values = [:]; return }
        guard let values = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any] else {
            throw HeyolakError.invalidArgument("The arguments are not a JSON object.")
        }
        self.values = values
    }

    func string(_ name: String) throws -> String {
        guard let value = values[name] as? String else { throw HeyolakError.invalidArgument("\"\(name)\" is missing.") }
        return value
    }

    func int(_ name: String) -> Int? { values[name] as? Int }
    func bool(_ name: String) -> Bool? { values[name] as? Bool }
    func strings(_ name: String) -> [String: String]? { values[name] as? [String: String] }

    func options() throws -> HeyolakOptions {
        var options = HeyolakOptions()
        options.applicationId = values["applicationId"] as? String
        if let text = values["baseUrl"] as? String {
            guard let url = URL(string: text) else { throw HeyolakError.invalidArgument("\"baseUrl\" is not a URL.") }
            options.baseURL = url
        }
        options.analyticsEnabled = bool("analyticsEnabled") ?? options.analyticsEnabled
        options.tracksOpens = bool("tracksOpens") ?? options.tracksOpens
        options.logging = bool("logging") ?? options.logging
        return options
    }
}

private extension Answer {
    /// The server's own JSON, with `isFromCache` added.
    func json() throws -> String {
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw HeyolakError.invalidResponse("The server's answer is not a JSON object.")
        }
        object["isFromCache"] = isFromCache
        return String(decoding: try JSONSerialization.data(withJSONObject: object, options: .sortedKeys), as: UTF8.self)
    }
}

private extension Heyolak {
    var cachedEntitlementsJSON: String? {
        get throws { try cachedEntitlementsData.map { try Answer(data: $0, isFromCache: true).json() } }
    }
}
