# ForgeLocation

Location-based background triggers for iOS — geofencing, significant location changes, and visits.

## Requirements

- iOS 16+
- Swift 6.0+

## Installation

### Swift Package Manager

Add ForgeLocation to your project via Xcode:

1. **File > Add Package Dependencies...**
2. Enter the repository URL
3. Select the version rule and add to your target

Or add it directly to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/stefanprojchev/ForgeLocation.git", from: "1.0.0")
]
```

## Quick Start

```swift
import ForgeLocation

// 1. Create the registry
let registry = LocationTriggerRegistry(
    connectivity: connectivityObserver,
    protectedData: protectedDataObserver
)

// 2. Register handlers
registry.addHandler(GeofenceNotificationHandler())
registry.addHandler(LocationAnalyticsHandler())

// 3. Start monitoring
registry.requestAlwaysAuthorization()
registry.addRegion(
    identifier: "office",
    center: Coordinate(latitude: 41.9981, longitude: 21.4254),
    radius: 200
)
registry.startSignificantLocationChanges()
registry.startVisitMonitoring()
```

## LocationTriggerEvent

A unified event type wrapping all location trigger types:

| Case | Payload | Trigger |
|------|---------|---------|
| `.regionEntered(RegionEvent)` | Region ID, center, radius, location | User entered a geofence |
| `.regionExited(RegionEvent)` | Region ID, center, radius, location | User exited a geofence |
| `.significantLocationChange(LocationSnapshot)` | Lat, lng, altitude, accuracy, timestamp | ~500m movement |
| `.visit(VisitEvent)` | Coordinate, arrival/departure dates | User arrived at or left a place |
| `.error(LocationTriggerError)` | Error details | Monitoring failure or permission denial |

## LocationTriggerHandler

Handlers declare which events they care about via `interests` and receive only matching events:

```swift
final class GeofenceNotificationHandler: LocationTriggerHandler {
    let id = "geofence.notification"
    let interests: Set<LocationTriggerInterest> = [.regionEnter, .regionExit]

    func handle(_ event: LocationTriggerEvent, context: LocationTriggerContext) async {
        switch event {
        case .regionEntered(let region):
            await notify("Arrived at \(region.regionIdentifier)")
        case .regionExited(let region):
            await notify("Left \(region.regionIdentifier)")
        default:
            break
        }
    }
}
```

Available interests: `.regionEnter`, `.regionExit`, `.significantLocationChange`, `.visit`, `.error`.

## LocationTriggerRegistry

Manages `CLLocationManager` setup, delegate callbacks, and handler dispatch:

```swift
// Geofencing
registry.addRegion(identifier: "home", center: coord, radius: 100)
registry.removeRegion(identifier: "home")
registry.monitoredRegionIdentifiers // current set

// Significant location changes (survives app termination)
registry.startSignificantLocationChanges()
registry.stopSignificantLocationChanges()

// Visit monitoring (lowest battery impact)
registry.startVisitMonitoring()
registry.stopVisitMonitoring()

// Permissions
registry.requestWhenInUseAuthorization()
registry.requestAlwaysAuthorization()

// Stop everything
registry.stopAll()
```

Multiple handlers can react to the same event concurrently — e.g., one sends a notification, another logs analytics, another triggers a sync.

## Background Delivery

All three monitoring types deliver events in the background:

- **Region monitoring** — wakes the app on enter/exit
- **Significant location changes** — wakes the app on ~500m movement, may relaunch after termination
- **Visit monitoring** — wakes the app on arrive/depart

Your Info.plist must include `NSLocationAlwaysAndWhenInUseUsageDescription` for background location access.

## Thread Safety

`LocationTriggerRegistry` is `@unchecked Sendable`. Handlers are protected with `NSLock`. `CLLocationManager` is created once and delegate callbacks are dispatched into `Task` blocks. All event models (`RegionEvent`, `LocationSnapshot`, `VisitEvent`, `Coordinate`) are `Sendable` value types.

## Forge Ecosystem

ForgeLocation is part of the **Forge** family of Swift packages for iOS:

| Package | Description |
|---------|-------------|
| [ForgeCore](https://github.com/stefanprojchev/ForgeCore) | Thread-safe utilities — `LockedState` and `SendableFileManager` |
| [ForgeInject](https://github.com/stefanprojchev/ForgeInject) | Lightweight dependency injection with property wrapper |
| [ForgeObservers](https://github.com/stefanprojchev/ForgeObservers) | Reactive system observers (connectivity, lifecycle, keyboard, and more) |
| [ForgeStorage](https://github.com/stefanprojchev/ForgeStorage) | Type-safe persistence — key-value, file storage, and Keychain |
| [ForgeBackgroundTasks](https://github.com/stefanprojchev/ForgeBackgroundTasks) | BGTaskScheduler registration, scheduling, and dispatch |
| **ForgeLocation** | Location-based triggers — geofencing, significant changes, visits |
| [ForgePush](https://github.com/stefanprojchev/ForgePush) | Push notification management — permissions, tokens, silent and visible routing |
| [ForgeOrchestrator](https://github.com/stefanprojchev/ForgeOrchestrator) | Sequence, pipeline, and monitor orchestrators for iOS app flows |

## License

MIT License. See [LICENSE](LICENSE) for details.
