import Foundation
import MapKit
import CoreLocation

struct TripTravelEstimate: Equatable {
    enum DistanceKind: Equatable {
        case route
        case straightLine
    }

    var distanceMeters: Double
    var distanceKind: DistanceKind
    var walkingSeconds: TimeInterval?
    var drivingSeconds: TimeInterval?

    var distanceLabel: String {
        let prefix = distanceKind == .route ? "路程" : "直线"
        if distanceMeters >= 1_000 {
            return String(format: "%@ %.1f 公里", prefix, distanceMeters / 1_000)
        }
        return String(format: "%@ %.0f 米", prefix, distanceMeters)
    }

    var durationLabel: String? {
        var parts: [String] = []
        if let walkingSeconds {
            parts.append("步行 \(Self.durationText(walkingSeconds))")
        }
        if let drivingSeconds {
            parts.append("驾车 \(Self.durationText(drivingSeconds))")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private static func durationText(_ seconds: TimeInterval) -> String {
        let minutes = max(Int((seconds / 60).rounded()), 1)
        if minutes < 60 { return "\(minutes) 分钟" }
        let hours = minutes / 60
        let remain = minutes % 60
        return remain == 0 ? "\(hours) 小时" : "\(hours) 小时 \(remain) 分"
    }
}

enum TripTravelService {
    static func estimate(from start: CLLocationCoordinate2D, to end: CLLocationCoordinate2D) async -> TripTravelEstimate {
        async let walking = route(from: start, to: end, transport: .walking)
        async let driving = route(from: start, to: end, transport: .automobile)
        let walkingRoute = await walking
        let drivingRoute = await driving

        if let drivingRoute {
            return TripTravelEstimate(
                distanceMeters: drivingRoute.distance,
                distanceKind: .route,
                walkingSeconds: walkingRoute?.expectedTravelTime,
                drivingSeconds: drivingRoute.expectedTravelTime
            )
        }
        if let walkingRoute {
            return TripTravelEstimate(
                distanceMeters: walkingRoute.distance,
                distanceKind: .route,
                walkingSeconds: walkingRoute.expectedTravelTime,
                drivingSeconds: nil
            )
        }

        let straight = CLLocation(latitude: start.latitude, longitude: start.longitude)
            .distance(from: CLLocation(latitude: end.latitude, longitude: end.longitude))
        return TripTravelEstimate(
            distanceMeters: straight,
            distanceKind: .straightLine,
            walkingSeconds: nil,
            drivingSeconds: nil
        )
    }

    private static func route(
        from start: CLLocationCoordinate2D,
        to end: CLLocationCoordinate2D,
        transport: MKDirectionsTransportType
    ) async -> MKRoute? {
        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: start))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: end))
        request.transportType = transport
        request.requestsAlternateRoutes = false
        do {
            let response = try await MKDirections(request: request).calculate()
            return response.routes.first
        } catch {
            return nil
        }
    }
}
