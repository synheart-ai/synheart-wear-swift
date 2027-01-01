import Foundation
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Connecting, disconnecting and listing, which are the same for WHOOP and Garmin.
internal struct VendorCloud {
    let vendor: String
    let api: WearServiceAPI
    let appId: String
    let redirectUri: String

    /// The page to open in a browser. The service finishes the sign-in and
    /// returns to the redirect URI.
    func authorizationURL(userId: String?) async throws -> URL {
        try await convertingErrors {
            let response = try await api.startConnect(
                vendor: vendor,
                request: ConnectRequest(
                    appId: appId,
                    userId: userId.flatMap { $0.isEmpty ? nil : $0 },
                    redirectUri: redirectUri.isEmpty ? nil : redirectUri
                )
            )
            return try vendorAuthorizationURL(response.authorizationUrl)
        }
    }

    func disconnect(
        userId: String,
        scope: VendorDisconnectScope,
        deviceId: String?
    ) async throws -> VendorDisconnectOutcome {
        try await convertingErrors {
            var query = ["user_id": userId, "app_id": appId, "scope": scope.rawValue]
            if let deviceId, !deviceId.isEmpty { query["device_id"] = deviceId }
            let (status, data) = try await api.networkClient.send(
                method: "DELETE",
                path: "/v1/\(vendor)/oauth/disconnect",
                queryParameters: query
            )
            let body = String(decoding: data, as: UTF8.self)
            guard let outcome = VendorDisconnectOutcome(statusCode: status, body: body) else {
                throw VendorDisconnectError(vendor: vendor, statusCode: status, body: body)
            }
            return outcome
        }
    }

    func connections(userId: String) async throws -> [VendorConnection] {
        try await convertingErrors {
            let (status, data) = try await api.networkClient.send(
                method: "GET",
                path: "/v1/connections",
                queryParameters: ["app_id": appId, "user_id": userId]
            )
            return try parseVendorConnections(statusCode: status, body: data)
        }
    }

    func devices(userId: String) async throws -> VendorConnectionDevices? {
        try await convertingErrors {
            let (status, data) = try await api.networkClient.send(
                method: "GET",
                path: "/v1/connections/\(vendor)/devices",
                queryParameters: ["app_id": appId, "user_id": userId]
            )
            return try parseVendorConnectionDevices(statusCode: status, body: data)
        }
    }

    private func convertingErrors<T>(_ body: () async throws -> T) async throws -> T {
        do {
            return try await body()
        } catch let error as NetworkError {
            throw convertNetworkError(error)
        }
    }

    /// The user id in the redirect that ends a sign-in, or nil when the
    /// redirect says nothing about one. Throws when the sign-in failed.
    func connectedUserId(from url: URL) throws -> String? {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }

        let succeeded = value("status") == "success" || value("success") == "true"
        if succeeded, let userId = value("user_id"), !userId.isEmpty { return userId }
        if value("status") == "error" || value("success") == "false" || value("error") != nil {
            throw SynheartWearError.apiError("\(vendor) sign-in failed: \(value("error") ?? "unknown error")")
        }
        return nil
    }

    /// Opens the sign-in page in the browser.
    static func open(_ url: URL) async throws {
        #if os(iOS)
        await MainActor.run { UIApplication.shared.open(url) }
        #elseif canImport(AppKit)
        NSWorkspace.shared.open(url)
        #else
        throw SynheartWearError.apiError("Cannot open URL on this platform")
        #endif
    }
}
