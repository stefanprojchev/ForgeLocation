import CoreLocation
import ForgeCore
import ForgeObservers
import OSLog

/// Manages location-based background triggers: geofencing, significant location changes, and visits.
///
/// Acts as the `CLLocationManagerDelegate` and dispatches events to registered handlers.
/// Handles all `CLLocationManager` setup, permission, and delegate boilerplate.
///
/// ## Overview
///
/// ```
/// CLLocationManager
///     │
///     ├─ didEnterRegion ──────┐
///     ├─ didExitRegion ───────┤
///     ├─ didUpdateLocations ──┤  LocationTriggerRegistry
///     ├─ didVisit ────────────┤  (CLLocationManagerDelegate)
///     ├─ didFailWithError ────┘       │
///     │                               ├─ Pre-check connectivity / protected data
///     │                               ├─ Match handlers by interest
///     │                               └─ Dispatch concurrently
///     │
///     └─ Handlers: [GeofenceHandler, AnalyticsHandler, SyncHandler, ...]
/// ```
///
/// ## Setup
///
/// ```swift
/// let registry = LocationTriggerRegistry(
///     connectivity: connectivityObserver,
///     protectedData: protectedDataObserver
/// )
///
/// registry.addHandler(GeofenceNotificationHandler())
/// registry.addHandler(LocationAnalyticsHandler())
/// registry.addHandler(NearbyContentHandler())
///
/// // Start monitoring
/// registry.startSignificantLocationChanges()
/// registry.startVisitMonitoring()
/// registry.addRegion(
///     identifier: "office",
///     center: Coordinate(latitude: 41.9981, longitude: 21.4254),
///     radius: 200
/// )
/// ```
///
/// ## Background delivery
///
/// All three monitoring types deliver events in the background:
/// - **Region monitoring:** wakes the app on enter/exit
/// - **Significant location changes:** wakes the app on ~500m movement, may relaunch after termination
/// - **Visit monitoring:** wakes the app on arrive/depart
///
/// Your `Info.plist` must include `NSLocationAlwaysAndWhenInUseUsageDescription` for
/// background location access.
///
/// ## Thread Safety & `@unchecked Sendable`
///
/// Marked `@unchecked Sendable` because it holds mutable state (`handlers`) and
/// non-`Sendable` types (`CLLocationManager`).
///
/// **Why it is safe:**
/// - `handlers` is only accessed inside `lock.withLock { }`.
/// - `CLLocationManager` is created once and all its methods are called on the main thread
///   (delegate callbacks arrive on the thread/queue specified or main by default).
/// - The registry dispatches handler work into `Task` blocks, decoupling from the delegate callback thread.
///
/// **Why `@unchecked`:** `CLLocationManager` does not conform to `Sendable`.
@MainActor
public final class LocationTriggerRegistry: NSObject, @unchecked Sendable {

    // MARK: - Properties

    private let logger = Logger(subsystem: "core.location", category: "triggers")
    private let handlers = LockedState<[any LocationTriggerHandler]>([])
    private let locationManager: CLLocationManager
    private let connectivity: ConnectivityObserving
    private let protectedData: ProtectedDataObserving

    // MARK: - Initialization

    /// Creates a location trigger registry.
    ///
    /// - Parameters:
    ///   - connectivity: Observer for network status.
    ///   - protectedData: Observer for protected data availability.
    public init(
        connectivity: ConnectivityObserving,
        protectedData: ProtectedDataObserving
    ) {
        self.connectivity = connectivity
        self.protectedData = protectedData
        self.locationManager = CLLocationManager()
        super.init()
        locationManager.delegate = self

        // Only enable background updates if the app has the location background mode capability.
        if Bundle.main.backgroundModes.contains("location") {
            locationManager.allowsBackgroundLocationUpdates = true
        }
    }

    // MARK: - Implementation

    /// Registers a handler to receive location trigger events.
    public func addHandler(_ handler: any LocationTriggerHandler) {
        handlers.withLock {
            guard !$0.contains(where: { $0.id == handler.id }) else {
                logger.warning("Duplicate handler ID '\(handler.id)' — skipping")
                return
            }
            $0.append(handler)
            logger.debug("Added handler: \(handler.id) (interests: \(String(describing: handler.interests)))")
        }
    }

    /// Removes a handler by ID.
    public func removeHandler(_ id: String) {
        handlers.withLock {
            $0.removeAll { $0.id == id }
            logger.debug("Removed handler: \(id)")
        }
    }

    /// Starts monitoring a circular region.
    ///
    /// - Parameters:
    ///   - identifier: A unique ID for this region. Used in `RegionEvent.regionIdentifier`.
    ///   - center: The center coordinate of the region.
    ///   - radius: The radius in meters. Clamped to `CLLocationManager.maximumRegionMonitoringDistance`.
    ///   - notifyOnEntry: Whether to trigger on entry. Defaults to `true`.
    ///   - notifyOnExit: Whether to trigger on exit. Defaults to `true`.
    public func addRegion(
        identifier: String,
        center: Coordinate,
        radius: Double,
        notifyOnEntry: Bool = true,
        notifyOnExit: Bool = true
    ) {
        guard CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) else {
            logger.error("Region monitoring not available on this device")
            dispatch(.error(.notSupported("Region monitoring not available")))
            return
        }

        let clampedRadius = min(radius, locationManager.maximumRegionMonitoringDistance)
        let region = CLCircularRegion(
            center: center.clCoordinate,
            radius: clampedRadius,
            identifier: identifier
        )
        region.notifyOnEntry = notifyOnEntry
        region.notifyOnExit = notifyOnExit

        locationManager.startMonitoring(for: region)
        logger.info("Started region monitoring: \(identifier) (radius: \(clampedRadius)m)")
    }

    /// Stops monitoring a region by identifier.
    public func removeRegion(identifier: String) {
        if let region = locationManager.monitoredRegions.first(where: { $0.identifier == identifier }) {
            locationManager.stopMonitoring(for: region)
            logger.info("Stopped region monitoring: \(identifier)")
        }
    }

    /// Stops monitoring all regions.
    public func removeAllRegions() {
        for region in locationManager.monitoredRegions {
            locationManager.stopMonitoring(for: region)
        }
        logger.info("Stopped all region monitoring")
    }

    /// Returns the identifiers of all currently monitored regions.
    public var monitoredRegionIdentifiers: Set<String> {
        Set(locationManager.monitoredRegions.map(\.identifier))
    }

    /// Starts monitoring for significant location changes (~500m movement).
    ///
    /// This monitoring persists across app termination — the system relaunches
    /// your app if it was terminated. Extremely low battery impact.
    public func startSignificantLocationChanges() {
        guard CLLocationManager.significantLocationChangeMonitoringAvailable() else {
            logger.error("Significant location change monitoring not available")
            dispatch(.error(.notSupported("Significant location change monitoring not available")))
            return
        }
        locationManager.startMonitoringSignificantLocationChanges()
        logger.info("Started significant location change monitoring")
    }

    /// Stops monitoring for significant location changes.
    public func stopSignificantLocationChanges() {
        locationManager.stopMonitoringSignificantLocationChanges()
        logger.info("Stopped significant location change monitoring")
    }

    /// Starts monitoring for visits (user arrives at or departs from a place).
    ///
    /// The system determines "places" based on the user's movement patterns.
    /// Very low battery impact — even less than significant location changes.
    public func startVisitMonitoring() {
        locationManager.startMonitoringVisits()
        logger.info("Started visit monitoring")
    }

    /// Stops monitoring for visits.
    public func stopVisitMonitoring() {
        locationManager.stopMonitoringVisits()
        logger.info("Stopped visit monitoring")
    }

    /// The current location authorization status.
    public var authorizationStatus: CLAuthorizationStatus {
        locationManager.authorizationStatus
    }

    /// Requests "When In Use" location permission.
    public func requestWhenInUseAuthorization() {
        locationManager.requestWhenInUseAuthorization()
    }

    /// Requests "Always" location permission (required for background triggers).
    ///
    /// > Note: Apple recommends requesting "When In Use" first, then upgrading
    /// > to "Always" when the user triggers a feature that needs it.
    public func requestAlwaysAuthorization() {
        locationManager.requestAlwaysAuthorization()
    }

    /// Stops all monitoring (regions, significant changes, visits).
    public func stopAll() {
        removeAllRegions()
        stopSignificantLocationChanges()
        stopVisitMonitoring()
        logger.info("Stopped all location monitoring")
    }

    // MARK: - Internal (Test Helpers)

    /// IDs of all currently-registered handlers. Used by tests to verify registration state.
    internal var registeredHandlerIDs: [String] {
        handlers.withLock { $0.map(\.id) }
    }

    /// Dispatches an event directly to matching handlers. Test-only entry point — production code
    /// reaches this path through `CLLocationManagerDelegate` callbacks.
    internal func dispatchForTesting(_ event: LocationTriggerEvent) {
        dispatch(event)
    }

    // MARK: - Private

    private func dispatch(_ event: LocationTriggerEvent) {
        let matchingHandlers = handlers.withLock {
            $0.filter { handler in
                switch event {
                case .regionEntered: handler.interests.contains(.regionEnter)
                case .regionExited: handler.interests.contains(.regionExit)
                case .significantLocationChange: handler.interests.contains(.significantLocationChange)
                case .visit: handler.interests.contains(.visit)
                case .error: handler.interests.contains(.error)
                }
            }
        }

        guard !matchingHandlers.isEmpty else {
            logger.debug("No handlers for event: \(String(describing: event))")
            return
        }

        let context = LocationTriggerContext(
            connectivity: connectivity.status,
            protectedDataAvailable: protectedData.state == .available
        )

        logger.info("Dispatching to \(matchingHandlers.count) handler(s)")

        // Dispatch all matching handlers concurrently
        for handler in matchingHandlers {
            Task {
                await handler.handle(event, context: context)
                self.logger.debug("Handler completed: \(handler.id)")
            }
        }
    }
}

// MARK: - Bundle Background Modes

private extension Bundle {
    var backgroundModes: [String] {
        (infoDictionary?["UIBackgroundModes"] as? [String]) ?? []
    }
}

// MARK: - CLLocationManagerDelegate

extension LocationTriggerRegistry: CLLocationManagerDelegate {

    // CLLocationManager delivers delegate callbacks on the main thread.
    // These are marked `nonisolated` to satisfy the protocol, then use
    // `MainActor.assumeIsolated` to safely access the @MainActor class.
    // CoreLocation types are not Sendable, so we rebind them as nonisolated(unsafe).

    nonisolated public func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
        nonisolated(unsafe) let region = region
        nonisolated(unsafe) let manager = manager
        MainActor.assumeIsolated {
            guard let circular = region as? CLCircularRegion else { return }
            logger.info("Region entered: \(circular.identifier)")

            let event = RegionEvent(
                regionIdentifier: circular.identifier,
                center: Coordinate(latitude: circular.center.latitude, longitude: circular.center.longitude),
                radius: circular.radius,
                location: manager.location.map { LocationSnapshot(from: $0) }
            )
            dispatch(.regionEntered(event))
        }
    }

    nonisolated public func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {
        nonisolated(unsafe) let region = region
        nonisolated(unsafe) let manager = manager
        MainActor.assumeIsolated {
            guard let circular = region as? CLCircularRegion else { return }
            logger.info("Region exited: \(circular.identifier)")

            let event = RegionEvent(
                regionIdentifier: circular.identifier,
                center: Coordinate(latitude: circular.center.latitude, longitude: circular.center.longitude),
                radius: circular.radius,
                location: manager.location.map { LocationSnapshot(from: $0) }
            )
            dispatch(.regionExited(event))
        }
    }

    nonisolated public func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        nonisolated(unsafe) let locations = locations
        MainActor.assumeIsolated {
            guard let location = locations.last else { return }
            logger.info("Significant location change: \(location.coordinate.latitude), \(location.coordinate.longitude)")

            dispatch(.significantLocationChange(LocationSnapshot(from: location)))
        }
    }

    nonisolated public func locationManager(_ manager: CLLocationManager, didVisit visit: CLVisit) {
        nonisolated(unsafe) let visit = visit
        MainActor.assumeIsolated {
            let visitEvent = VisitEvent(from: visit)
            let type = visitEvent.isArrival ? "arrival" : "departure"
            logger.info("Visit \(type): \(visit.coordinate.latitude), \(visit.coordinate.longitude)")

            dispatch(.visit(visitEvent))
        }
    }

    nonisolated public func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        nonisolated(unsafe) let error = error
        MainActor.assumeIsolated {
            logger.error("Location error: \(error.localizedDescription)")
            dispatch(.error(.locationUpdateFailed(underlying: error.localizedDescription)))
        }
    }

    nonisolated public func locationManager(_ manager: CLLocationManager, monitoringDidFailFor region: CLRegion?, withError error: Error) {
        nonisolated(unsafe) let region = region
        nonisolated(unsafe) let error = error
        MainActor.assumeIsolated {
            logger.error("Region monitoring failed: \(region?.identifier ?? "unknown") — \(error.localizedDescription)")
            dispatch(.error(.regionMonitoringFailed(
                regionIdentifier: region?.identifier,
                underlying: error.localizedDescription
            )))
        }
    }

    nonisolated public func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        nonisolated(unsafe) let manager = manager
        MainActor.assumeIsolated {
            logger.info("Authorization changed: \(String(describing: manager.authorizationStatus))")

            if manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted {
                dispatch(.error(.permissionDenied))
            }
        }
    }
}
