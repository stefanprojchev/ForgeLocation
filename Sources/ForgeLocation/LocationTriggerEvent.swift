import CoreLocation

/// A unified event emitted by any location trigger.
///
/// Wraps the different types of location events (region, significant change, visit)
/// into a single type that handlers receive.
public enum LocationTriggerEvent: Sendable {

    // MARK: - Cases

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

/// A snapshot of the device's location at a point in time.
public struct LocationSnapshot: Sendable {

    // MARK: - Properties

    public let latitude: Double
    public let longitude: Double
    public let altitude: Double
    public let horizontalAccuracy: Double
    public let verticalAccuracy: Double
    public let timestamp: Date

    // MARK: - Internal

    init(from location: CLLocation) {
        self.latitude = location.coordinate.latitude
        self.longitude = location.coordinate.longitude
        self.altitude = location.altitude
        self.horizontalAccuracy = location.horizontalAccuracy
        self.verticalAccuracy = location.verticalAccuracy
        self.timestamp = location.timestamp
    }
}

/// A latitude/longitude pair.
public struct Coordinate: Sendable {

    // MARK: - Properties

    public let latitude: Double
    public let longitude: Double

    // MARK: - Initialization

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    // MARK: - Internal

    var clCoordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

/// Data from a visit event.
public struct VisitEvent: Sendable {

    // MARK: - Properties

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

    // MARK: - Initialization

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

    // MARK: - Internal

    init(from visit: CLVisit) {
        self.coordinate = Coordinate(
            latitude: visit.coordinate.latitude,
            longitude: visit.coordinate.longitude
        )
        self.horizontalAccuracy = visit.horizontalAccuracy
        self.arrivalDate = visit.arrivalDate == .distantPast ? nil : visit.arrivalDate
        self.departureDate = visit.departureDate == .distantFuture ? nil : visit.departureDate
    }
}

/// Errors from location monitoring.
public enum LocationTriggerError: Error, Sendable {

    // MARK: - Cases

    /// Region monitoring failed for the given region identifier.
    case regionMonitoringFailed(regionIdentifier: String?, underlying: String)

    /// Location updates failed.
    case locationUpdateFailed(underlying: String)

    /// The user denied or restricted location permission.
    case permissionDenied

    /// The device doesn't support the requested monitoring type.
    case notSupported(String)
}
