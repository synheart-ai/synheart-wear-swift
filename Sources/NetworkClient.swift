import Foundation

/// Network client for making HTTP requests to the Wear Service
///
/// Handles all HTTP communication including GET, POST, and DELETE requests,
/// JSON encoding/decoding, error handling, and timeout management.
internal class NetworkClient {
    private let baseURL: URL
    private let session: URLSession
    private let timeout: TimeInterval
    private let auth: WearRequestAuth?
    
    /// Initialize the network client
    ///
    /// - Parameters:
    ///   - baseURL: Base URL for the Wear Service API
    ///   - timeout: Request timeout in seconds (default: 30)
    ///   - auth: How requests identify the app
    init(baseURL: URL, timeout: TimeInterval = 30.0, auth: WearRequestAuth? = nil) {
        self.baseURL = Self.normalized(baseURL)
        self.auth = auth
        self.timeout = timeout

        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout * 2
        self.session = URLSession(configuration: configuration)
    }

    /// Test seam: inject a custom URLSession (typically built with a
    /// MockURLProtocol-registered configuration) so tests can exercise
    /// the full network → JSON-decode → SDK-error-mapping path
    /// against canned HTTP responses, without hitting the real wire.
    internal init(baseURL: URL, session: URLSession, timeout: TimeInterval = 30.0, auth: WearRequestAuth? = nil) {
        self.baseURL = Self.normalized(baseURL)
        self.auth = auth
        self.timeout = timeout
        self.session = session
    }
    
    /// Perform a GET request
    ///
    /// - Parameters:
    ///   - path: API endpoint path (e.g., "/v1/whoop/oauth/authorize")
    ///   - queryParameters: Optional query parameters
    /// - Returns: Decoded response of type T
    /// - Throws: NetworkError if request fails
    func get<T: Decodable>(
        path: String,
        queryParameters: [String: String]? = nil
    ) async throws -> T {
        let request = makeRequest(method: "GET", path: path, queryParameters: queryParameters)
        return try await performRequest(request: request)
    }
    
    /// Perform a POST request
    ///
    /// - Parameters:
    ///   - path: API endpoint path
    ///   - body: Encodable body to send
    ///   - queryParameters: Optional query parameters
    /// - Returns: Decoded response of type T
    /// - Throws: NetworkError if request fails
    func post<T: Decodable, B: Encodable>(
        path: String,
        body: B,
        queryParameters: [String: String]? = nil
    ) async throws -> T {
        var request = makeRequest(method: "POST", path: path, queryParameters: queryParameters)

        // Encode body
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        request.httpBody = try encoder.encode(body)
        
        return try await performRequest(request: request)
    }
    
    /// Perform a DELETE request
    ///
    /// - Parameters:
    ///   - path: API endpoint path
    ///   - queryParameters: Optional query parameters
    /// - Returns: Decoded response of type T
    /// - Throws: NetworkError if request fails
    func delete<T: Decodable>(
        path: String,
        queryParameters: [String: String]? = nil
    ) async throws -> T {
        let request = makeRequest(method: "DELETE", path: path, queryParameters: queryParameters)
        return try await performRequest(request: request)
    }

    /// Perform a request and return the reply whatever its status, for callers
    /// that read the status themselves.
    func send(
        method: String,
        path: String,
        queryParameters: [String: String]? = nil
    ) async throws -> (statusCode: Int, body: Data) {
        let request = makeRequest(method: method, path: path, queryParameters: queryParameters)
        let (data, response) = try await load(request)
        return (response.statusCode, data)
    }

    // MARK: - Private Methods

    /// The routes carry the version, so a base URL that ends in it is accepted too.
    private static func normalized(_ url: URL) -> URL {
        url.lastPathComponent == "v1" ? url.deletingLastPathComponent() : url
    }

    private func makeRequest(
        method: String,
        path: String,
        queryParameters: [String: String]?
    ) -> URLRequest {
        var url = baseURL.appendingPathComponent(path)
        if let queryParameters, !queryParameters.isEmpty,
           var components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            components.queryItems = queryParameters
                .sorted { $0.key < $1.key }
                .map { URLQueryItem(name: $0.key, value: $0.value) }
            // URLComponents leaves "+" as it is, which a server reads as a space.
            components.percentEncodedQuery = components.percentEncodedQuery?
                .replacingOccurrences(of: "+", with: "%2B")
            url = components.url ?? url
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    /// Authenticates and sends a request.
    private func load(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            var request = request
            for (name, value) in try await auth?.headers(for: request) ?? [:] {
                request.setValue(value, forHTTPHeaderField: name)
            }
            let (data, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw NetworkError.invalidResponse
            }
            return (data, httpResponse)
        } catch let error as NetworkError {
            throw error
        } catch let urlError as URLError {
            // Handle URL errors (network issues, timeouts, etc.)
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost:
                throw NetworkError.noConnection
            case .timedOut:
                throw NetworkError.timeout
            case .cannotFindHost, .cannotConnectToHost:
                throw NetworkError.hostUnreachable
            default:
                throw NetworkError.urlError(urlError)
            }
        } catch {
            throw NetworkError.unknown(error)
        }
    }

    /// Perform the actual HTTP request
    private func performRequest<T: Decodable>(request: URLRequest) async throws -> T {
        do {
            let (data, httpResponse) = try await load(request)

            // Handle HTTP status codes
            switch httpResponse.statusCode {
            case 200...299:
                // Success - decode response
                let decoder = JSONDecoder()
                decoder.dateDecodingStrategy = .iso8601
                
                // Handle empty response body
                if data.isEmpty {
                    // Try to decode as empty dictionary or use default
                    if T.self == EmptyResponse.self {
                        return EmptyResponse() as! T
                    }
                    throw NetworkError.invalidResponse
                }
                
                do {
                    return try decoder.decode(T.self, from: data)
                } catch let decodingError as DecodingError {
                    // Surface a structured error without dumping the response
                    // body — the body may include biometric values, vendor
                    // user IDs, or OAuth state.
                    var errorContext = "Decoding error: \(decodingError.localizedDescription)"
                    switch decodingError {
                    case .keyNotFound(let key, let context):
                        errorContext += " — missing key: \(key.stringValue) at path: \(context.codingPath.map { $0.stringValue }.joined(separator: "."))"
                    case .typeMismatch(let type, let context):
                        errorContext += " — type mismatch: expected \(type) at path: \(context.codingPath.map { $0.stringValue }.joined(separator: "."))"
                    case .valueNotFound(let type, let context):
                        errorContext += " — value not found: expected \(type) at path: \(context.codingPath.map { $0.stringValue }.joined(separator: "."))"
                    case .dataCorrupted(let context):
                        errorContext += " — data corrupted at path: \(context.codingPath.map { $0.stringValue }.joined(separator: ".")) - \(context.debugDescription)"
                    @unknown default:
                        break
                    }
                    throw NetworkError.decodingError(decodingError)
                } catch {
                    throw NetworkError.decodingError(error)
                }
                
            case 401:
                throw NetworkError.unauthorized
                
            case 404:
                throw NetworkError.notFound
                
            case 400...499:
                // Client error - try to decode error message
                let errorMessage = try? decodeErrorMessage(from: data)
                throw NetworkError.clientError(httpResponse.statusCode, errorMessage)
                
            case 500...599:
                // Server error
                let errorMessage = try? decodeErrorMessage(from: data)
                throw NetworkError.serverError(httpResponse.statusCode, errorMessage)
                
            default:
                throw NetworkError.unexpectedStatusCode(httpResponse.statusCode)
            }
            
        } catch let error as NetworkError {
            throw error
        } catch {
            throw NetworkError.unknown(error)
        }
    }
    
    /// Decode error message from response body
    private func decodeErrorMessage(from data: Data) throws -> String? {
        struct ErrorResponse: Decodable {
            let error: String?
            let message: String?
        }
        
        let decoder = JSONDecoder()
        if let errorResponse = try? decoder.decode(ErrorResponse.self, from: data) {
            return errorResponse.error ?? errorResponse.message
        }
        
        // Try to get any string from response
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let message = json["message"] as? String ?? json["error"] as? String {
            return message
        }
        
        return nil
    }
}

// MARK: - Supporting Types

/// Empty response type for endpoints that return no body
internal struct EmptyResponse: Codable {
    init() {}
}

/// Network-related errors
internal enum NetworkError: LocalizedError {
    case noConnection
    case timeout
    case hostUnreachable
    case invalidResponse
    case decodingError(Error)
    case unauthorized
    case notFound
    case clientError(Int, String?)
    case serverError(Int, String?)
    case unexpectedStatusCode(Int)
    case urlError(URLError)
    case unknown(Error)
    
    var errorDescription: String? {
        switch self {
        case .noConnection:
            return "No internet connection available"
        case .timeout:
            return "Request timed out"
        case .hostUnreachable:
            return "Cannot reach server"
        case .invalidResponse:
            return "Invalid response from server"
        case .decodingError(let error):
            var description = "Failed to decode response: \(error.localizedDescription)"
            if let decodingError = error as? DecodingError {
                switch decodingError {
                case .keyNotFound(let key, let context):
                    description += ". Missing key '\(key.stringValue)' at path: \(context.codingPath.map { $0.stringValue }.joined(separator: "."))"
                case .typeMismatch(let type, let context):
                    description += ". Type mismatch: expected \(type) at path: \(context.codingPath.map { $0.stringValue }.joined(separator: "."))"
                case .valueNotFound(let type, let context):
                    description += ". Value not found: expected \(type) at path: \(context.codingPath.map { $0.stringValue }.joined(separator: "."))"
                case .dataCorrupted(let context):
                    description += ". Data corrupted: \(context.debugDescription)"
                @unknown default:
                    break
                }
            }
            return description
        case .unauthorized:
            return "Authentication failed. Please reconnect your account."
        case .notFound:
            return "Resource not found"
        case .clientError(let code, let message):
            return message ?? "Client error: \(code)"
        case .serverError(let code, let message):
            return message ?? "Server error: \(code)"
        case .unexpectedStatusCode(let code):
            return "Unexpected status code: \(code)"
        case .urlError(let error):
            return "Network error: \(error.localizedDescription)"
        case .unknown(let error):
            return "Unknown error: \(error.localizedDescription)"
        }
    }
}

