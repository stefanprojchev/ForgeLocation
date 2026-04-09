import ForgeObservers
import Foundation

/// A handler that responds to location trigger events.
///
/// Register handlers with `LocationTriggerRegistry` to react to geofence enter/exit,
/// significant location changes, and visit events. Multiple handlers can be registered
/// and each receives all events matching its `interests`.
///
/// ## Implementing a handler
///
/// ```swift
/// final class GeofenceNotificationHandler: LocationTriggerHandler {
///     let id = "geofence.notification"
///     let interests: Set<LocationTriggerInterest> = [.regionEnter, .regionExit]
///
///     @ObservationIgnored
///     @Dependency private var notificationService: NotificationServiceProtocol
///
///     func handle(_ event: LocationTriggerEvent, context: LocationTriggerContext) async {
///         switch event {
///         case .regionEntered(let region):
///             await notificationService.send(
///                 title: "Welcome!",
///                 body: "You arrived at \(region.regionIdentifier)"
///             )
///         case .regionExited(let region):
///             await notificationService.send(
///                 title: "Goodbye!",
///                 body: "You left \(region.regionIdentifier)"
///             )
///         default:
///             break
///         }
///     }
/// }
/// ```
///
/// ## Multiple handlers for the same event
///
/// Different handlers can react to the same event independently:
/// - A notification handler shows an alert
/// - An analytics handler logs the event
/// - A sync handler triggers a data fetch
///
/// They run concurrently for maximum efficiency within the background time budget.
public protocol LocationTriggerHandler: Sendable {
    /// Unique identifier for this handler. Used for logging and deduplication.
    var id: String { get }

    /// Which events this handler is interested in.
    /// The registry only calls `handle` for matching events.
    var interests: Set<LocationTriggerInterest> { get }

    /// Called when a matching location event occurs.
    ///
    /// - Parameters:
    ///   - event: The location event that triggered this handler.
    ///   - context: Runtime context with connectivity and protected data status.
    func handle(_ event: LocationTriggerEvent, context: LocationTriggerContext) async
}

/// The types of location events a handler can subscribe to.
public enum LocationTriggerInterest: Hashable, Sendable {

    // MARK: - Cases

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
