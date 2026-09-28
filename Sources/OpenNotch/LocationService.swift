import CoreLocation
import MapKit
import NotchCore

/// One-shot location for "Use my location" in Weather. Nothing runs in the background: a fix is requested
/// only when the forecast refreshes and the last one is older than `maxAge`, and it is city-level accuracy.
@MainActor final class LocationService: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var waiters: [CheckedContinuation<CLLocation?, Never>] = []
    private var last: (place: WeatherPlace, at: Date)?
    static let maxAge: TimeInterval = 30 * 60

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }
    var denied: Bool { [.denied, .restricted].contains(manager.authorizationStatus) }

    /// The current place, named after its city. Asks for permission the first time; nil if denied or unavailable.
    func currentPlace() async -> WeatherPlace? {
        if let last, Date().timeIntervalSince(last.at) < Self.maxAge { return last.place }
        guard !denied, let location = await fix() else { return nil }
        let place = WeatherPlace(name: await cityName(location) ?? "Current location",
                                 latitude: location.coordinate.latitude, longitude: location.coordinate.longitude)
        last = (place, Date())
        return place
    }
    private func fix() async -> CLLocation? {
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
            guard waiters.count == 1 else { return }
            if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
            else { manager.requestLocation() }
            // Give up after 20 s (no fix, or the permission prompt left unanswered).
            DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in self?.finish(nil) }
        }
    }
    private func finish(_ location: CLLocation?) {
        let pending = waiters; waiters = []
        pending.forEach { $0.resume(returning: location) }
    }
    private func cityName(_ location: CLLocation) async -> String? {
        if #available(macOS 26, *) {
            guard let request = MKReverseGeocodingRequest(location: location),
                  let item = try? await request.mapItems.first else { return nil }
            return item.addressRepresentations?.cityWithContext ?? item.name
        }
        let mark = try? await CLGeocoder().reverseGeocodeLocation(location).first
        return [mark?.locality, mark?.administrativeArea].compactMap { $0 }.joined(separator: ", ").nilIfEmpty
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        MainActor.assumeIsolated {
            guard !waiters.isEmpty else { return }
            switch manager.authorizationStatus {
            case .notDetermined: break
            case .denied, .restricted: finish(nil)
            default: manager.requestLocation()
            }
        }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        MainActor.assumeIsolated { finish(locations.last) }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        MainActor.assumeIsolated { finish(nil) }
    }
}

private extension String { var nilIfEmpty: String? { isEmpty ? nil : self } }
