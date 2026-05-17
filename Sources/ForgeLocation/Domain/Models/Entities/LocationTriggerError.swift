import Foundation

/// Errors from location monitoring.
public enum LocationTriggerError: Error, Sendable {
    /// Region monitoring failed for the given region identifier.
    case regionMonitoringFailed(regionIdentifier: String?, underlying: String)

    /// Location updates failed.
    case locationUpdateFailed(underlying: String)

    /// The user denied or restricted location permission.
    case permissionDenied

    /// The device doesn't support the requested monitoring type.
    case notSupported(String)
}
