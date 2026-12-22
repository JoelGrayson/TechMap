//
//  LocationVM.swift
//  TechMap
//
//  Created by Joel Grayson on 6/29/25.
//

import Foundation
import CoreLocation
import MapKit

@Observable
class LocationVM: NSObject, CLLocationManagerDelegate {
    // Called/set by the user
    var company: Company? { //company to reference all the calculations to
        didSet {
            if company?.id != oldValue?.id {
                clearCalculations() //so the previous company's distance is not shown for this one
                calculate()
            }
        }
    }
    var transportationMethod: Settings.TransportMethod = Settings.defaultSettings.transportationMethod {
        didSet {
            if transportationMethod != oldValue {
                clearCalculations()
                calculate()
            }
        }
    }
    func startTracking() {
        locationManager.startUpdatingLocation()
        locationManager.startUpdatingHeading()
    }
    func stopTracking() {
        locationManager.stopUpdatingLocation()
        locationManager.stopUpdatingHeading()
    }
    
    func requestLocationPermission() {
        locationManager.requestWhenInUseAuthorization()
    }
    
    // Calculated published properties. Accessed by the user
    var time: String?
    var rawTimeInterval: TimeInterval?
    var distance: String?
    var currentLocation: CLLocation?
    var heading: CLLocationDirection = 0
    
    override init() {
        super.init()
        locationManager.delegate = self
        locationManager.requestWhenInUseAuthorization()
    }
    
    // Internal stuff to make sure it works
    private var locationManager = CLLocationManager()
    private var directions: MKDirections?
    private var lastCalculatedLocation: CLLocation?
    private let recalculationDistance: CLLocationDistance = 50 //meters. Apple limits how often directions can be requested.
    
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        currentLocation = locations.last //useful for the map centering at the start
        
        // When moving around, recalculate from the new location
        guard let currentLocation else { return }
        if let lastCalculatedLocation, currentLocation.distance(from: lastCalculatedLocation) < recalculationDistance { return }
        calculate()
    }
    
    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        // trueHeading is negative when it could not be determined
        heading = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
    }
    
    private func clearCalculations() {
        directions?.cancel()
        directions = nil
        lastCalculatedLocation = nil
        time = nil
        rawTimeInterval = nil
        distance = nil
    }
    
    func calculate() {
        guard let company else { return }
        directions?.cancel()
        lastCalculatedLocation = currentLocation
        
        let request = MKDirections.Request()
        request.source = MKMapItem.forCurrentLocation()
        request.destination = MKMapItem(
            placemark: MKPlacemark(
                coordinate: CLLocationCoordinate2D(latitude: company.lat, longitude: company.lng)
            )
        )
        request.transportType = jTransportationTypeToMK(transportationMethod)
        
        let directions = MKDirections(request: request)
        self.directions = directions
        directions.calculateETA { response, error in
            DispatchQueue.main.async {
                guard self.directions === directions else { return } //a newer calculation replaced this one
                if let response = response {
                    // Format distance using MeasurementFormatter
                    let distanceFormatter = MeasurementFormatter()
                    distanceFormatter.unitOptions = .naturalScale
                    distanceFormatter.numberFormatter.maximumFractionDigits = 1
                    let distance = Measurement(value: response.distance, unit: UnitLength.meters)
                    self.distance = distanceFormatter.string(from: distance)
                    
                    // Format time using DateComponentsFormatter
                    let timeFormatter = DateComponentsFormatter()
                    timeFormatter.unitsStyle = .abbreviated
                    timeFormatter.allowedUnits = [.hour, .minute]
                    self.time = timeFormatter.string(from: response.expectedTravelTime)
                    self.rawTimeInterval = response.expectedTravelTime
                }
            }
        }
    }
}

