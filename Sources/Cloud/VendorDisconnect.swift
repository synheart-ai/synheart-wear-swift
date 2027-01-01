import Foundation

/// What a disconnect removes.
public enum VendorDisconnectScope: String, Sendable {
    /// The whole vendor connection: tokens are revoked at the vendor and every
    /// device bound to it is unbound.
    case all

    /// Only this device's binding. The connection and its other devices stay.
    case device
}

/// What the wear service reported for a disconnect it accepted.
public enum VendorDisconnectOutcome: Sendable {
    /// The connection was removed.
    case disconnected

    /// Only this device was unbound; the vendor connection itself stays.
    case deviceUnbound

    /// The connection is off, and the service is still retrying the revocation
    /// at the vendor. Treat it as disconnected.
    case revocationPending

    /// There was no connection to remove: it was already disconnected, belongs
    /// to another project, or this device is not bound to it. Treat it as
    /// disconnected.
    case alreadyDisconnected

    /// Nil when the service did not accept the disconnect. A 404 means already
    /// disconnected only when the service says so; a 404 of the gateway (a
    /// route that does not exist) says nothing about the connection.
    internal init?(statusCode: Int, body: String) {
        switch statusCode {
        case 200: self = body.contains("device_unbound") ? .deviceUnbound : .disconnected
        case 204: self = .disconnected
        case 202: self = .revocationPending
        case 404 where isConnectionNotFound(body): self = .alreadyDisconnected
        default: return nil
        }
    }
}

/// The wear service did not accept a disconnect, so the vendor connection may
/// still exist. Keep showing it as connected and let the user retry.
public struct VendorDisconnectError: LocalizedError, Sendable {
    /// Vendor name, for example `whoop`.
    public let vendor: String
    /// HTTP status of the reply.
    public let statusCode: Int
    /// Reply body, for logs and not for display.
    public let body: String

    public var errorDescription: String? {
        "The wear service refused to disconnect \(vendor) (HTTP \(statusCode))"
    }
}

internal func isConnectionNotFound(_ body: String) -> Bool {
    body.lowercased().contains("connection not found")
}
