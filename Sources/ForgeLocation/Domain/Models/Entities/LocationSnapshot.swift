import Foundation

/// A snapshot of the device's location at a point in time.
public struct LocationSnapshot: Sendable {
    public let latitude: Double
    public let longitude: Double
    public let altitude: Double
    public let horizontalAccuracy: Double
    public let verticalAccuracy: Double
    public let timestamp: Date
}
