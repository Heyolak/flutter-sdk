import Foundation

struct Request: Sendable {
    enum Method: String, Sendable { case get = "GET", post = "POST", delete = "DELETE" }

    var method: Method
    var path: String
    var query: [String: String] = [:]
    var body: Data?

    static func get(_ path: String, query: [String: String] = [:]) -> Request {
        Request(method: .get, path: path, query: query)
    }

    static func post(_ path: String, _ body: some Encodable) throws -> Request {
        Request(method: .post, path: path, body: try JSONEncoder().encode(body))
    }

    static func post(_ path: String) -> Request { Request(method: .post, path: path) }
    static func delete(_ path: String) -> Request { Request(method: .delete, path: path) }
}

protocol Transport: Sendable {
    func send(_ request: Request, token: String?) async throws -> Data
}

extension Transport {
    func send<Response: Decodable>(_ request: Request, as type: Response.Type) async throws -> Response {
        try JSON.decode(type, from: try await send(request, token: nil))
    }
}

struct HTTPClient: Transport {
    static let sdkVersion = "0.1.0"

    let baseURL: URL
    let session: URLSession

    init(baseURL: URL, configuration: URLSessionConfiguration = .ephemeral) {
        self.baseURL = baseURL
        configuration.timeoutIntervalForRequest = 20
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: configuration)
    }

    func send(_ request: Request, token: String?) async throws -> Data {
        let data: Data, response: URLResponse
        do {
            (data, response) = try await session.data(for: urlRequest(request, token: token))
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch let error as URLError {
            throw HeyolakError.network(error.localizedDescription)
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        Log.info("\(request.method.rawValue) \(request.path) → \(status)")
        guard (200..<300).contains(status) else { throw Self.failure(status, data) }
        return data
    }

    private func urlRequest(_ request: Request, token: String?) throws -> URLRequest {
        var parts = URLComponents(url: baseURL.appendingPathComponent(request.path), resolvingAgainstBaseURL: false)
        if !request.query.isEmpty {
            parts?.queryItems = request.query.sorted { $0.key < $1.key }.map(URLQueryItem.init)
        }
        guard let url = parts?.url else { throw HeyolakError.invalidArgument("The base URL is not valid.") }
        var out = URLRequest(url: url)
        out.httpMethod = request.method.rawValue
        out.setValue("heyolak-apple/\(Self.sdkVersion)", forHTTPHeaderField: "User-Agent")
        if let token { out.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let body = request.body {
            out.httpBody = body
            out.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return out
    }

    /// Errors come as `{message}` or as a problem with `detail`; some carry a `code`.
    static func failure(_ status: Int, _ data: Data) -> HeyolakError {
        struct Body: Decodable { var code: String?; var detail: String?; var message: String?; var title: String? }
        let body = try? JSONDecoder().decode(Body.self, from: data)
        let message = body?.detail ?? body?.message ?? body?.title ?? HTTPURLResponse.localizedString(forStatusCode: status)
        return .server(status: status, code: body?.code, message: message)
    }
}
