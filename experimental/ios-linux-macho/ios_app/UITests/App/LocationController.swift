import CoreLocation
import UIKit

/// With --watch-location, show only what Core Location delivered to the app.
final class LocationController: ColumnController, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var position: UILabel!

    override func viewDidLoad() {
        super.viewDidLoad()
        position = label("Waiting for a fix", "position")
        manager.delegate = self
        manager.requestWhenInUseAuthorization()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse: manager.startUpdatingLocation()
        case .denied, .restricted: position.text = "Location denied"
        default: break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let coordinate = locations.last?.coordinate else { return }
        position.text = String(format: "%.6f %.6f", coordinate.latitude, coordinate.longitude)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        position.text = "No fix"
    }
}
