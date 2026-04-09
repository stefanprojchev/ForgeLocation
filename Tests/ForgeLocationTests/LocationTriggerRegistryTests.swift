import Testing
import Foundation
import ForgeObservers
@testable import ForgeLocation

/// Tests `LocationTriggerRegistry` handler registration and dispatch routing.
///
/// Note: We don't test `CLLocationManager` delegate callbacks directly — those require a real
/// CoreLocation environment. Instead we use the internal `dispatchForTesting` entry point to
/// verify that handlers are routed correctly based on their declared interests.
@Suite("LocationTriggerRegistry")
struct LocationTriggerRegistryTests {

    // MARK: - Handler Registration

    @Test("Adding a handler stores it in the registry")
    @MainActor
    func addsHandler() {
        let registry = LocationTriggerRegistry(
            connectivity: StubConnectivity(),
            protectedData: StubProtectedData()
        )
        let handler = RecordingHandler(id: "h1", interests: [.regionEnter])
        registry.addHandler(handler)

        #expect(registry.registeredHandlerIDs == ["h1"])
    }

    @Test("Adding a duplicate handler ID is ignored")
    @MainActor
    func rejectsDuplicates() {
        let registry = LocationTriggerRegistry(
            connectivity: StubConnectivity(),
            protectedData: StubProtectedData()
        )
        registry.addHandler(RecordingHandler(id: "h1", interests: [.regionEnter]))
        registry.addHandler(RecordingHandler(id: "h1", interests: [.visit]))

        #expect(registry.registeredHandlerIDs == ["h1"])
    }

    @Test("Removing a handler takes it out of the registry")
    @MainActor
    func removesHandler() {
        let registry = LocationTriggerRegistry(
            connectivity: StubConnectivity(),
            protectedData: StubProtectedData()
        )
        registry.addHandler(RecordingHandler(id: "h1", interests: [.regionEnter]))
        registry.addHandler(RecordingHandler(id: "h2", interests: [.visit]))

        registry.removeHandler("h1")

        #expect(registry.registeredHandlerIDs == ["h2"])
    }

    @Test("Removing a non-existent handler is a no-op")
    @MainActor
    func removesMissingHandler() {
        let registry = LocationTriggerRegistry(
            connectivity: StubConnectivity(),
            protectedData: StubProtectedData()
        )
        registry.addHandler(RecordingHandler(id: "h1", interests: [.regionEnter]))

        registry.removeHandler("nonexistent")

        #expect(registry.registeredHandlerIDs == ["h1"])
    }

    // MARK: - Dispatch Routing

    @Test("Only handlers interested in regionEnter receive regionEntered events")
    @MainActor
    func routesRegionEntered() async {
        let registry = LocationTriggerRegistry(
            connectivity: StubConnectivity(),
            protectedData: StubProtectedData()
        )

        let interested = RecordingHandler(id: "regionH", interests: [.regionEnter])
        let uninterested = RecordingHandler(id: "visitH", interests: [.visit])

        registry.addHandler(interested)
        registry.addHandler(uninterested)

        registry.dispatchForTesting(.regionEntered(makeRegionEvent(identifier: "office")))

        // Give dispatched tasks a moment to run.
        try? await Task.sleep(for: .milliseconds(100))

        let interestedCount = await interested.receivedCount
        let uninterestedCount = await uninterested.receivedCount
        #expect(interestedCount == 1)
        #expect(uninterestedCount == 0)
    }

    @Test("Multiple handlers with overlapping interests all receive the event")
    @MainActor
    func routesToMultipleHandlers() async {
        let registry = LocationTriggerRegistry(
            connectivity: StubConnectivity(),
            protectedData: StubProtectedData()
        )

        let a = RecordingHandler(id: "a", interests: [.visit])
        let b = RecordingHandler(id: "b", interests: [.visit])
        let c = RecordingHandler(id: "c", interests: [.visit, .regionEnter])

        registry.addHandler(a)
        registry.addHandler(b)
        registry.addHandler(c)

        registry.dispatchForTesting(.visit(makeVisitEvent()))

        try? await Task.sleep(for: .milliseconds(100))

        #expect(await a.receivedCount == 1)
        #expect(await b.receivedCount == 1)
        #expect(await c.receivedCount == 1)
    }

    @Test("Error events only reach handlers interested in .error")
    @MainActor
    func routesError() async {
        let registry = LocationTriggerRegistry(
            connectivity: StubConnectivity(),
            protectedData: StubProtectedData()
        )

        let errorHandler = RecordingHandler(id: "err", interests: [.error])
        let regionHandler = RecordingHandler(id: "reg", interests: [.regionEnter, .regionExit])

        registry.addHandler(errorHandler)
        registry.addHandler(regionHandler)

        registry.dispatchForTesting(.error(.permissionDenied))

        try? await Task.sleep(for: .milliseconds(100))

        #expect(await errorHandler.receivedCount == 1)
        #expect(await regionHandler.receivedCount == 0)
    }

    @Test("Dispatch with no matching handlers is a no-op")
    @MainActor
    func noMatchingHandlers() async {
        let registry = LocationTriggerRegistry(
            connectivity: StubConnectivity(),
            protectedData: StubProtectedData()
        )

        let unrelated = RecordingHandler(id: "u", interests: [.significantLocationChange])
        registry.addHandler(unrelated)

        // Event type doesn't match any handler's interests
        registry.dispatchForTesting(.regionEntered(makeRegionEvent(identifier: "nowhere")))

        try? await Task.sleep(for: .milliseconds(50))

        #expect(await unrelated.receivedCount == 0)
    }

    @Test("Handlers receive context reflecting current connectivity and protected data state")
    @MainActor
    func contextReflectsState() async {
        let registry = LocationTriggerRegistry(
            connectivity: StubConnectivity(connected: true),
            protectedData: StubProtectedData(available: true)
        )

        let handler = RecordingHandler(id: "ctx", interests: [.visit])
        registry.addHandler(handler)

        registry.dispatchForTesting(.visit(makeVisitEvent()))

        try? await Task.sleep(for: .milliseconds(100))

        let observedContext = await handler.lastContext
        #expect(observedContext?.connectivity.isConnected == true)
        #expect(observedContext?.protectedDataAvailable == true)
    }
}

// MARK: - Mocks

private actor RecordingHandler: LocationTriggerHandler {
    nonisolated let id: String
    nonisolated let interests: Set<LocationTriggerInterest>
    private(set) var receivedCount = 0
    private(set) var lastEvent: LocationTriggerEvent?
    private(set) var lastContext: LocationTriggerContext?

    init(id: String, interests: Set<LocationTriggerInterest>) {
        self.id = id
        self.interests = interests
    }

    func handle(_ event: LocationTriggerEvent, context: LocationTriggerContext) async {
        receivedCount += 1
        lastEvent = event
        lastContext = context
    }
}

private struct StubConnectivity: ConnectivityObserving {
    let connected: Bool
    init(connected: Bool = false) { self.connected = connected }

    var status: ConnectivityStatus {
        ConnectivityStatus(
            isConnected: connected,
            interface: connected ? .wifi : .none,
            isExpensive: false,
            isConstrained: false
        )
    }
    var statusStream: AsyncStream<ConnectivityStatus> {
        AsyncStream { continuation in continuation.finish() }
    }
}

private struct StubProtectedData: ProtectedDataObserving {
    let available: Bool
    init(available: Bool = false) { self.available = available }

    var state: ProtectedDataState { available ? .available : .unavailable }
    var stateStream: AsyncStream<ProtectedDataState> {
        AsyncStream { continuation in continuation.finish() }
    }
    func waitUntilAvailable() async {}
}

// MARK: - Fixtures

private func makeRegionEvent(identifier: String) -> RegionEvent {
    RegionEvent(
        regionIdentifier: identifier,
        center: Coordinate(latitude: 0, longitude: 0),
        radius: 100,
        location: nil
    )
}

private func makeVisitEvent() -> VisitEvent {
    // VisitEvent has a CLVisit-based internal init; we need to build one another way.
    // Since the internal init requires CLVisit, we use a workaround via a Fake CLVisit.
    VisitEvent(
        coordinate: Coordinate(latitude: 0, longitude: 0),
        horizontalAccuracy: 10,
        arrivalDate: Date(),
        departureDate: nil
    )
}
