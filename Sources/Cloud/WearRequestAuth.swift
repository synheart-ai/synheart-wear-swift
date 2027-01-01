import Foundation

/// Builds the authentication headers of one request to the wear service, for
/// example a device proof. Its headers are sent instead of the app id and key.
///
/// - `method`: HTTP method, upper case
/// - `url`: absolute request URL, query included
/// - `body`: exactly the bytes sent, or nil for a request without a body
public typealias WearRequestSigner = @Sendable (
    _ method: String,
    _ url: URL,
    _ body: Data?
) async throws -> [String: String]

/// How requests to the wear service identify the app.
internal struct WearRequestAuth {
    var appId: String
    var apiKey: String?
    var signRequest: WearRequestSigner?

    /// The signer's headers, or the app id and key without one.
    func headers(for request: URLRequest) async throws -> [String: String] {
        if let signRequest, let url = request.url {
            return try await signRequest(request.httpMethod ?? "GET", url, request.httpBody)
        }
        var headers: [String: String] = [:]
        if !appId.isEmpty { headers["x-app-id"] = appId }
        if let apiKey, !apiKey.isEmpty { headers["x-app-key"] = apiKey }
        return headers
    }
}
