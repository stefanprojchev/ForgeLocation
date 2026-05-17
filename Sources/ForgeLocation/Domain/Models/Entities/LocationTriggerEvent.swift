import Foundation

/// A unified event emitted by any location trigger.
///
/// Wraps the different types of location events (region, significant change, visit)
/// into a single type that handlers receive.
public enum LocationTriggerEvent: Sendable {
    /// The user entered a monitored region.
    case regionEntered(RegionEvent)

    /// The user exited a monitored region.
    case regionExited(RegionEvent)

    /// The device moved ~500m or more from the last reported location.
    case significantLocationChange(LocationSnapshot)

    /// The user arrived at or departed from a place.
    case visit(VisitEvent)

    /// A location monitoring error occurred.
    case error(LocationTriggerError)
}
