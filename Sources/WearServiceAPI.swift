import Foundation

/// API models and endpoints for the Wear Service
///
/// Defines all request/response models and endpoint paths for communicating
/// with the Wear Service backend.
internal struct WearServiceAPI {
    let networkClient: NetworkClient

    /// Project to read vendor data from
    let projectId: String?

    /// Initialize with base URL
    init(baseURL: URL, auth: WearRequestAuth, projectId: String? = nil) {
        self.networkClient = NetworkClient(baseURL: baseURL, auth: auth)
        self.projectId = projectId
    }

    /// Test seam: build with a pre-configured NetworkClient. Used by
    /// integration tests that inject a MockURLProtocol-backed URLSession.
    internal init(networkClient: NetworkClient, projectId: String? = nil) {
        self.networkClient = networkClient
        self.projectId = projectId
    }

    /// The query every data read starts from
    private func dataQuery(appId: String) -> [String: String] {
        var query = ["app_id": appId]
        if let projectId, !projectId.isEmpty { query["project_id"] = projectId }
        return query
    }
    
    // MARK: - Connecting

    /// Start connecting a vendor account.
    ///
    /// Returns the page to open in a browser. The service handles the vendor's
    /// callback and then returns to the redirect URI.
    func startConnect(vendor: String, request: ConnectRequest) async throws -> AuthorizationURLResponse {
        try await networkClient.post(path: "/v1/auth/connect/\(vendor)", body: request)
    }

    // MARK: - Data Endpoints
    
    /// Fetch recovery data
    ///
    /// - Parameters:
    ///   - userId: User ID
    ///   - appId: Application ID
    ///   - start: Start date (optional)
    ///   - end: End date (optional)
    ///   - limit: Maximum number of records (optional, default: 100)
    ///   - cursor: Pagination cursor (optional)
    /// - Returns: Recovery data response
    func fetchRecovery(
        userId: String,
        appId: String,
        start: Date? = nil,
        end: Date? = nil,
        limit: Int? = nil,
        cursor: String? = nil
    ) async throws -> DataResponse {
        var queryParams = dataQuery(appId: appId)
        
        if let start = start {
            let formatter = ISO8601DateFormatter()
            queryParams["start"] = formatter.string(from: start)
        }
        
        if let end = end {
            let formatter = ISO8601DateFormatter()
            queryParams["end"] = formatter.string(from: end)
        }
        
        if let limit = limit {
            queryParams["limit"] = String(limit)
        }
        
        if let cursor = cursor {
            queryParams["cursor"] = cursor
        }
        
        return try await networkClient.get(
            path: "/v1/whoop/data/\(userId)/recovery",
            queryParameters: queryParams
        )
    }
    
    /// Fetch sleep data
    ///
    /// - Parameters:
    ///   - userId: User ID
    ///   - appId: Application ID
    ///   - start: Start date (optional)
    ///   - end: End date (optional)
    ///   - limit: Maximum number of records (optional, default: 100)
    ///   - cursor: Pagination cursor (optional)
    /// - Returns: Sleep data response
    func fetchSleep(
        userId: String,
        appId: String,
        start: Date? = nil,
        end: Date? = nil,
        limit: Int? = nil,
        cursor: String? = nil
    ) async throws -> DataResponse {
        var queryParams = dataQuery(appId: appId)
        
        if let start = start {
            let formatter = ISO8601DateFormatter()
            queryParams["start"] = formatter.string(from: start)
        }
        
        if let end = end {
            let formatter = ISO8601DateFormatter()
            queryParams["end"] = formatter.string(from: end)
        }
        
        if let limit = limit {
            queryParams["limit"] = String(limit)
        }
        
        if let cursor = cursor {
            queryParams["cursor"] = cursor
        }
        
        return try await networkClient.get(
            path: "/v1/whoop/data/\(userId)/sleep",
            queryParameters: queryParams
        )
    }
    
    /// Fetch workout data
    ///
    /// - Parameters:
    ///   - userId: User ID
    ///   - appId: Application ID
    ///   - start: Start date (optional)
    ///   - end: End date (optional)
    ///   - limit: Maximum number of records (optional, default: 100)
    ///   - cursor: Pagination cursor (optional)
    /// - Returns: Workout data response
    func fetchWorkouts(
        userId: String,
        appId: String,
        start: Date? = nil,
        end: Date? = nil,
        limit: Int? = nil,
        cursor: String? = nil
    ) async throws -> DataResponse {
        var queryParams = dataQuery(appId: appId)
        
        if let start = start {
            let formatter = ISO8601DateFormatter()
            queryParams["start"] = formatter.string(from: start)
        }
        
        if let end = end {
            let formatter = ISO8601DateFormatter()
            queryParams["end"] = formatter.string(from: end)
        }
        
        if let limit = limit {
            queryParams["limit"] = String(limit)
        }
        
        if let cursor = cursor {
            queryParams["cursor"] = cursor
        }
        
        return try await networkClient.get(
            path: "/v1/whoop/data/\(userId)/workouts",
            queryParameters: queryParams
        )
    }
    
    /// Fetch cycle data
    ///
    /// - Parameters:
    ///   - userId: User ID
    ///   - appId: Application ID
    ///   - start: Start date (optional)
    ///   - end: End date (optional)
    ///   - limit: Maximum number of records (optional, default: 100)
    ///   - cursor: Pagination cursor (optional)
    /// - Returns: Cycle data response
    func fetchCycles(
        userId: String,
        appId: String,
        start: Date? = nil,
        end: Date? = nil,
        limit: Int? = nil,
        cursor: String? = nil
    ) async throws -> DataResponse {
        var queryParams = dataQuery(appId: appId)

        if let start = start {
            let formatter = ISO8601DateFormatter()
            queryParams["start"] = formatter.string(from: start)
        }

        if let end = end {
            let formatter = ISO8601DateFormatter()
            queryParams["end"] = formatter.string(from: end)
        }

        if let limit = limit {
            queryParams["limit"] = String(limit)
        }

        if let cursor = cursor {
            queryParams["cursor"] = cursor
        }

        return try await networkClient.get(
            path: "/v1/whoop/data/\(userId)/cycles",
            queryParameters: queryParams
        )
    }

    // MARK: - Garmin Data Endpoints

    /// Fetch Garmin data by summary type
    ///
    /// - Parameters:
    ///   - userId: User ID
    ///   - summaryType: Garmin summary type (e.g., "dailies", "sleeps", "hrv")
    ///   - appId: Application ID
    ///   - start: Start date (optional)
    ///   - end: End date (optional)
    /// - Returns: Data response with Garmin records
    func fetchGarminData(
        userId: String,
        summaryType: String,
        appId: String,
        start: Date? = nil,
        end: Date? = nil
    ) async throws -> DataResponse {
        var queryParams = dataQuery(appId: appId)

        if let start = start {
            let formatter = ISO8601DateFormatter()
            queryParams["start"] = formatter.string(from: start)
        }

        if let end = end {
            let formatter = ISO8601DateFormatter()
            queryParams["end"] = formatter.string(from: end)
        }

        return try await networkClient.get(
            path: "/v1/garmin/data/\(userId)/\(summaryType)",
            queryParameters: queryParams
        )
    }

    /// Request Garmin historical data backfill
    ///
    /// Garmin uses webhook-based data delivery, so historical data
    /// must be requested via the backfill API. Data is delivered
    /// asynchronously via webhooks.
    ///
    /// - Parameters:
    ///   - userId: User ID
    ///   - summaryType: Garmin summary type to backfill
    ///   - appId: Application ID
    ///   - start: Start of date range (max 90 days from end)
    ///   - end: End of date range
    /// - Returns: Backfill response
    func requestGarminBackfill(
        userId: String,
        summaryType: String,
        appId: String,
        start: Date,
        end: Date
    ) async throws -> GarminBackfillResponse {
        let formatter = ISO8601DateFormatter()
        let body = GarminBackfillRequest(
            appId: appId,
            start: formatter.string(from: start),
            end: formatter.string(from: end)
        )

        return try await networkClient.post(
            path: "/v1/garmin/backfill/\(userId)/\(summaryType)",
            body: body
        )
    }

    // MARK: - Generic Vendor (Fitbit / Oura) OAuth + Data
    //
    // Fitbit and Oura both follow Flutter's URL shape:
    //   POST /v1/oauth/{vendor}/initiate
    //   GET  /v1/{vendor}/data?user_id=...&data_type=...
    //   POST /v1/{vendor}/disconnect

    func initiateVendorOAuth(
        vendor: String,
        userId: String,
        appId: String,
        redirectUri: String,
        projectId: String? = nil
    ) async throws -> VendorOAuthInitiateResponse {
        let body = VendorOAuthInitiateRequest(
            userId: userId,
            redirectUri: redirectUri,
            appId: appId,
            projectId: projectId
        )
        return try await networkClient.post(
            path: "/v1/oauth/\(vendor)/initiate",
            body: body
        )
    }

    func fetchVendorData(
        vendor: String,
        userId: String,
        dataType: String,
        appId: String,
        start: Date? = nil,
        end: Date? = nil,
        limit: Int? = nil,
        projectId: String? = nil
    ) async throws -> VendorDataResponse {
        var queryParams: [String: String] = [
            "user_id": userId,
            "data_type": dataType,
            "app_id": appId
        ]
        if let limit = limit { queryParams["limit"] = String(limit) }
        if let start = start {
            queryParams["start"] = ISO8601DateFormatter().string(from: start)
        }
        if let end = end {
            queryParams["end"] = ISO8601DateFormatter().string(from: end)
        }
        if let projectId = projectId, !projectId.isEmpty {
            queryParams["project_id"] = projectId
        }
        return try await networkClient.get(
            path: "/v1/\(vendor)/data",
            queryParameters: queryParams
        )
    }

    func disconnectVendor(
        vendor: String,
        userId: String,
        appId: String
    ) async throws -> DisconnectResponse {
        let body = VendorDisconnectRequest(userId: userId, appId: appId)
        return try await networkClient.post(
            path: "/v1/\(vendor)/disconnect",
            body: body
        )
    }

    /// Get Garmin webhook URLs
    ///
    /// Returns webhook endpoint URLs that should be configured
    /// in the Garmin Developer Portal.
    ///
    /// - Parameter appId: Application ID
    /// - Returns: Webhook URLs response
    func getGarminWebhookUrls(
        appId: String
    ) async throws -> GarminWebhookUrlsResponse {
        let queryParams: [String: String] = [
            "app_id": appId
        ]

        return try await networkClient.get(
            path: "/v1/garmin/webhooks",
            queryParameters: queryParams
        )
    }
}

// MARK: - Request Models

/// Starts connecting a vendor account
internal struct ConnectRequest: Encodable {
    let appId: String
    let userId: String?
    let redirectUri: String?

    enum CodingKeys: String, CodingKey {
        case appId = "app_id"
        case userId = "user_id"
        case redirectUri = "redirect_uri"
    }
}

// MARK: - Response Models

/// Authorization URL response
internal struct AuthorizationURLResponse: Codable {
    let authorizationUrl: String
    
    enum CodingKeys: String, CodingKey {
        case authorizationUrl = "authorization_url"
    }
}

/// Disconnect response
internal struct DisconnectResponse: Codable {
    let status: String
}

/// Generic data response from Wear Service
internal struct DataResponse: Decodable {
    let records: [DataRecord]

    private enum CodingKeys: String, CodingKey {
        case records, data, items
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let key = [CodingKeys.records, .data, .items].first { container.contains($0) } ?? .records
        records = try container.decode([DataRecord].self, forKey: key)
    }
}

/// Individual data record (structure depends on data type)
internal struct DataRecord: Codable {
    // Generic structure - records are flexible dictionaries
    // The record itself is the data object (not nested under a "data" key)
    let fields: [String: AnyCodable]
    
    init(from decoder: Decoder) throws {
        // Strategy 1: Try to decode as a direct dictionary (most common case)
        // Records in the API response are JSON objects, so we decode them as dictionaries
        let container = try decoder.singleValueContainer()
        fields = try container.decode([String: AnyCodable].self)
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(fields)
    }
}

// MARK: - Garmin Request/Response Models

/// Garmin backfill request
internal struct GarminBackfillRequest: Codable {
    let appId: String
    let start: String
    let end: String

    enum CodingKeys: String, CodingKey {
        case appId = "app_id"
        case start = "start_time"
        case end = "end_time"
    }
}

/// Garmin backfill response
internal struct GarminBackfillResponse: Codable {
    let status: String
}

/// Garmin webhook URLs response
internal struct GarminWebhookUrlsResponse: Codable {
    let endpoints: [String: String]
}

// MARK: - Vendor (Fitbit / Oura) Models

internal struct VendorOAuthInitiateRequest: Codable {
    let userId: String
    let redirectUri: String
    let appId: String
    let projectId: String?

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case redirectUri = "redirect_uri"
        case appId = "app_id"
        case projectId = "project_id"
    }
}

/// The vendor sign-in page returned by the backend, as a URL the SDK may open.
///
/// The page carries the user's sign-in, so only an absolute `https` URL is
/// accepted; anything else (plain `http`, a custom scheme, a relative path) is
/// treated as a bad response rather than opened. Parsed through
/// `URLComponents` so the scheme is checked before a `URL` exists.
internal func vendorAuthorizationURL(_ string: String) throws -> URL {
    guard let components = URLComponents(string: string),
          components.scheme?.lowercased() == "https",
          let host = components.host, !host.isEmpty,
          let url = components.url
    else {
        throw SynheartWearError.invalidResponse
    }
    return url
}

internal struct VendorOAuthInitiateResponse: Codable {
    let authUrl: String
    let state: String

    enum CodingKeys: String, CodingKey {
        case authUrl = "auth_url"
        case state
    }
}

internal struct VendorDisconnectRequest: Codable {
    let userId: String
    let appId: String

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case appId = "app_id"
    }
}

/// Generic vendor (Fitbit / Oura) data response. Records are flat envelopes.
internal struct VendorDataResponse: Codable {
    let records: [DataRecord]
    let cursor: String?

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        records = (try? container.decode([DataRecord].self, forKey: .records)) ?? []
        cursor = try container.decodeIfPresent(String.self, forKey: .cursor)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(records, forKey: .records)
        try container.encodeIfPresent(cursor, forKey: .cursor)
    }

    enum CodingKeys: String, CodingKey {
        case records, cursor
    }
}

