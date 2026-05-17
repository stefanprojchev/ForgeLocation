import Foundation

/// Data from a region enter/exit event.
public struct RegionEvent: Sendable {
    /// The identifier you assigned when creating the region.
    public let regionIdentifier: String

    /// The center coordinate of the monitored region.
    public let center: Coordinate

    /// The radius of the monitored region in meters.
    public let radius: Double

    /// The user's location at the time of the event, if available.
    public let location: LocationSnapshot?
}
