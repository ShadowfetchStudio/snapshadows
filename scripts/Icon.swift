// swift scripts/Icon.swift [master.png]
// Package the SP artwork for the macOS app icon asset catalog. With no argument,
// rebuild the smaller representations from the checked-in 1024 px master.
import Foundation
import ImageIO
import UniformTypeIdentifiers

let catalog = URL(fileURLWithPath: "SnapShadows/Resources/Assets.xcassets/AppIcon.appiconset")
let master = catalog.appendingPathComponent("SnapShadows-512@2x.png")
let input = CommandLine.arguments.dropFirst().first.map { URL(fileURLWithPath: $0) } ?? master

guard let source = CGImageSourceCreateWithURL(input as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
      image.width == image.height, image.width >= 1024 else {
    fatalError("Expected square master artwork at least 1024 pixels wide")
}

var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "SnapShadows-\(points)@\(scale)x.png"
        let url = catalog.appendingPathComponent(name)
        images.append(["filename": name, "idiom": "mac", "scale": "\(scale)x", "size": "\(points)x\(points)"])
        if input.standardizedFileURL == url.standardizedFileURL { continue }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                         kCGImageSourceThumbnailMaxPixelSize: points * scale]
        guard let icon = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { fatalError("Could not prepare \(name)") }
        precondition(icon.width == points * scale && icon.height == points * scale)
        CGImageDestinationAddImage(destination, icon, nil)
        precondition(CGImageDestinationFinalize(destination))
    }
}
let info: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
let data = try JSONSerialization.data(withJSONObject: info, options: [.prettyPrinted, .sortedKeys])
try data.write(to: catalog.appendingPathComponent("Contents.json"), options: .atomic)
