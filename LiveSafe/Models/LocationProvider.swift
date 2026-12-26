import CoreLocation
import Observation
import UIKit

/// The device's position and the direction it is pointing.
@MainActor @Observable
final class LocationProvider: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    @ObservationIgnored private var orientationObservation: NSKeyValueObservation?

    private(set) var location: CLLocation?
    /// Degrees clockwise from true north, or `nil` when the device cannot tell.
    private(set) var heading: CLLocationDirection?
    private(set) var isDenied = false

    func start() {
        manager.delegate = self
        manager.requestWhenInUseAuthorization()
        manager.startUpdatingLocation()
        if CLLocationManager.headingAvailable() {
            followInterfaceOrientation()
            manager.startUpdatingHeading()
        }
    }

    func stop() {
        manager.stopUpdatingLocation()
        manager.stopUpdatingHeading()
        orientationObservation = nil
    }

    /// Keeps headings measured from the top of the interface rather than the top of the device.
    private func followInterfaceOrientation() {
        let scene = UIApplication.shared.connectedScenes.lazy
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState != .background }
        orientationObservation = scene?.observe(\.effectiveGeometry, options: .initial) { [weak self] scene, _ in
            MainActor.assumeIsolated {
                // Interface and device orientations name the landscape sides the opposite way round.
                self?.manager.headingOrientation = switch scene.effectiveGeometry.interfaceOrientation {
                case .landscapeLeft: .landscapeRight
                case .landscapeRight: .landscapeLeft
                case .portraitUpsideDown: .portraitUpsideDown
                default: .portrait
                }
            }
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        MainActor.assumeIsolated {
            isDenied = status == .denied || status == .restricted
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        MainActor.assumeIsolated {
            location = locations.last
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        let direction = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        MainActor.assumeIsolated {
            heading = direction
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {}
}
