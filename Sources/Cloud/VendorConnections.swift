import Foundation

/// State of a vendor connection on the wear service.
public enum VendorConnectionStatus: String, Sendable {
    /// The connection is working.
    case active

    /// Disconnected. The service may still be retrying the revocation at the
    /// vendor; do not offer a second disconnect.
    case revoked

    /// Another user of the same app took over this vendor account. Offer to
    /// reconnect.
    case transferred

    /// A status this SDK version does not know.
    case unknown
}

/// One vendor connection of a user.
public struct VendorConnection: Equatable, Sendable {
    /// Vendor name, for example `whoop` or `garmin`.
    public let vendor: String
    public let status: VendorConnectionStatus
    /// Empty when the connection was made without a project.
    public let projectId: String
    /// OAuth scopes granted at the vendor.
    public let scopes: [String]
    public let connectedAt: Date?
    public let updatedAt: Date?
}

/// A device bound to a vendor connection.
public struct VendorBoundDevice: Equatable, Sendable {
    public let deviceId: String
    /// For example `android` or `ios`; nil when not known.
    public let platform: String?
    /// When this device completed the vendor authorization.
    public let boundAt: Date?
    /// True for the device making the request; always false for a caller that
    /// authenticates with an API key.
    public let current: Bool
}

/// A vendor connection and the devices bound to it.
public struct VendorConnectionDevices: Equatable, Sendable {
    public let vendor: String
    public let status: VendorConnectionStatus
    /// Empty when the connection was made without a project.
    public let projectId: String
    /// The account id at the vendor; nil when not known.
    public let vendorUserId: String?
    public let connectedAt: Date?
    /// Empty for a connection made before devices were bound.
    public let devices: [VendorBoundDevice]

    /// The device making the request, when it is bound.
    public var currentDevice: VendorBoundDevice? { devices.first { $0.current } }
}

/// The wear service did not answer a connections request with a usable reply.
public struct VendorConnectionsError: LocalizedError, Sendable {
    /// HTTP status of the reply.
    public let statusCode: Int
    /// Reply body, for logs and not for display.
    public let body: String

    public var errorDescription: String? {
        "The wear service did not return the connections (HTTP \(statusCode))"
    }
}

internal func parseVendorConnections(statusCode: Int, body: Data) throws -> [VendorConnection] {
    let json = try jsonObject(statusCode: statusCode, body: body)
    return objects(json["connections"]).map {
        VendorConnection(
            vendor: string($0["vendor"]) ?? "",
            status: status($0["status"]),
            projectId: string($0["project_id"]) ?? "",
            scopes: ($0["scopes"] as? [Any] ?? []).compactMap(string),
            connectedAt: date($0["connected_at"]),
            updatedAt: date($0["updated_at"])
        )
    }
}

/// Nil when there is no connection or this device is not bound to it; the
/// service answers both the same way.
internal func parseVendorConnectionDevices(statusCode: Int, body: Data) throws -> VendorConnectionDevices? {
    if statusCode == 404, isConnectionNotFound(String(decoding: body, as: UTF8.self)) { return nil }
    let json = try jsonObject(statusCode: statusCode, body: body)
    return VendorConnectionDevices(
        vendor: string(json["vendor"]) ?? "",
        status: status(json["status"]),
        projectId: string(json["project_id"]) ?? "",
        vendorUserId: nonEmpty(json["vendor_user_id"]),
        connectedAt: date(json["connected_at"]),
        devices: objects(json["devices"]).map {
            VendorBoundDevice(
                deviceId: string($0["device_id"]) ?? "",
                platform: nonEmpty($0["platform"]),
                boundAt: date($0["bound_at"]),
                current: $0["current"] as? Bool ?? false
            )
        }
    )
}

private func jsonObject(statusCode: Int, body: Data) throws -> [String: Any] {
    guard statusCode == 200,
          let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any]
    else {
        throw VendorConnectionsError(statusCode: statusCode, body: String(decoding: body, as: UTF8.self))
    }
    return json
}

private func objects(_ value: Any?) -> [[String: Any]] {
    (value as? [Any] ?? []).compactMap { $0 as? [String: Any] }
}

private func string(_ value: Any?) -> String? {
    switch value {
    case let text as String: return text
    case let number as NSNumber: return number.stringValue
    default: return nil
    }
}

private func nonEmpty(_ value: Any?) -> String? {
    string(value).flatMap { $0.isEmpty ? nil : $0 }
}

private func status(_ value: Any?) -> VendorConnectionStatus {
    (value as? String).flatMap(VendorConnectionStatus.init) ?? .unknown
}

private func date(_ value: Any?) -> Date? {
    guard let text = value as? String else { return nil }
    let formatter = ISO8601DateFormatter()
    if let date = formatter.date(from: text) { return date }
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter.date(from: text)
}
