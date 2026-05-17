import Foundation

/// The types of location events a handler can subscribe to.
public enum LocationTriggerInterest: Hashable, Sendable {
    /// Region monitoring — user entered a geofence.
    case regionEnter

    /// Region monitoring — user exited a geofence.
    case regionExit

    /// Significant location change (~500m movement).
    case significantLocationChange

    /// Visit monitoring — user arrived at or departed from a place.
    case visit

    /// Location monitoring errors.
    case error
}
