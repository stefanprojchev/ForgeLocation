import CoreLocation
import Foundation

extension VisitEvent {
    init(from visit: CLVisit) {
        self.init(
            coordinate: Coordinate(
                latitude: visit.coordinate.latitude,
                longitude: visit.coordinate.longitude
            ),
            horizontalAccuracy: visit.horizontalAccuracy,
            arrivalDate: visit.arrivalDate == .distantPast ? nil : visit.arrivalDate,
            departureDate: visit.departureDate == .distantFuture ? nil : visit.departureDate
        )
    }
}
