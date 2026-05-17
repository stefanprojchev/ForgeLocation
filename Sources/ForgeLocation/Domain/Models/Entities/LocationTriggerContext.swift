import ForgeObservers
import Foundation

/// Runtime context provided to location trigger handlers.
///
/// Same concept as `BackgroundTaskContext` but without cancellation —
/// location callbacks are brief and don't need expiration handling.
public struct LocationTriggerContext: Sendable {
    /// Current network connectivity status.
    public let connectivity: ConnectivityStatus

    /// Whether protected data is accessible.
    public let protectedDataAvailable: Bool

    public init(connectivity: ConnectivityStatus, protectedDataAvailable: Bool) {
        self.connectivity = connectivity
        self.protectedDataAvailable = protectedDataAvailable
    }
}
