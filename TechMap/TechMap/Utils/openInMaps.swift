//
//  openInMaps.swift
//  TechMap
//
//  Created by Joel Grayson on 6/28/25.
//

import SwiftUI

// Written by ChatGPT
func openInMaps(lat: Double, lng: Double, name: String, address: String) {
    // URLComponents escapes the & in names like Industrial Light & Magic
    var components = URLComponents(string: "https://maps.apple.com/")
    components?.queryItems = [
        URLQueryItem(name: "ll", value: "\(lat),\(lng)"),
        URLQueryItem(name: "q", value: "\(name): \(address)")
    ]
    guard let url = components?.url else { return }
    UIApplication.shared.open(url)
}

