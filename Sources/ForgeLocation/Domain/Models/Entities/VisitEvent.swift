import Foundation

/// Data from a visit event.
public struct VisitEvent: Sendable {
    /// The center coordinate of the visited place.
    public let coordinate: Coordinate

    /// The horizontal accuracy of the coordinate in meters.
    public let horizontalAccuracy: Double

    /// When the user arrived. `nil` for departure-only events.
    public let arrivalDate: Date?

    /// When the user departed. `nil` if the user is still at the location.
    public let departureDate: Date?

    /// Whether this is an arrival or departure.
    public var isArrival: Bool { arrivalDate != nil && departureDate == nil }
    public var isDeparture: Bool { departureDate != nil }

    /// Constructs a visit event from its properties. Useful for analytics replay or test fixtures.
    public init(
        coordinate: Coordinate,
        horizontalAccuracy: Double,
        arrivalDate: Date?,
        departureDate: Date?
    ) {
        self.coordinate = coordinate
        self.horizontalAccuracy = horizontalAccuracy
        self.arrivalDate = arrivalDate
        self.departureDate = departureDate
    }
}
