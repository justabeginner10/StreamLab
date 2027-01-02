// Draws the app icon. Run from the project folder: swift Design/make-icon.swift
//
// The idea: a play symbol cut into segments, the way HLS cuts a video. The orange
// one is on screen now, and the faint one hasn't been downloaded yet.
import AppKit

let size = 1024.0
let folder = "StreamLab/Assets.xcassets/AppIcon.appiconset"

struct Style {
    let name: String
    let top: NSColor
    let bottom: NSColor
    let segment: NSColor
    let playing: NSColor
}

func color(_ hex: UInt32) -> NSColor {
    NSColor(srgbRed: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, alpha: 1)
}

let styles = [
    Style(name: "light", top: color(0x3C97F5), bottom: color(0x1549A8), segment: .white, playing: color(0xFF8A3D)),
    Style(name: "dark", top: color(0x1B2433), bottom: color(0x0A0E16), segment: color(0x5AAAF8), playing: color(0xFF8A3D)),
    // iOS colors this one itself, so only brightness matters.
    Style(name: "tinted", top: color(0x1C1C1C), bottom: color(0x0A0A0A), segment: color(0xA8A8A8), playing: .white),
]

/// Where each segment starts and ends, and how strong it is.
let segments: [(from: Double, to: Double, opacity: Double)] = [
    (270, 412, 1), (446, 568, 1), (602, 704, 1), (738, 860, 0.5),
]
let playingIndex = 2

/// A play triangle with soft corners.
let triangle = CGMutablePath()
let corners = [CGPoint(x: 290, y: 176), CGPoint(x: 290, y: 848), CGPoint(x: 872, y: 512)]
triangle.move(to: CGPoint(x: 290, y: 512))
for index in 0..<3 {
    let corner = corners[(index + 1) % 3]
    triangle.addArc(tangent1End: corner, tangent2End: corners[(index + 2) % 3], radius: 64)
}
triangle.closeSubpath()

for style in styles {
    // No alpha channel: the App Store rejects icons that have one.
    let context = CGContext(
        data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    )!
    let gradient = CGGradient(
        colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
        colors: [style.top.cgColor, style.bottom.cgColor] as CFArray, locations: [0, 1]
    )!
    context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: size), end: CGPoint(x: size * 0.4, y: 0), options: [.drawsAfterEndLocation])

    context.addPath(triangle)
    context.clip()
    for (index, segment) in segments.enumerated() {
        let base = index == playingIndex ? style.playing : style.segment
        context.setFillColor(base.withAlphaComponent(segment.opacity).cgColor)
        context.fill(CGRect(x: segment.from, y: 0, width: segment.to - segment.from, height: size))
    }
    let image = NSBitmapImageRep(cgImage: context.makeImage()!)
    try image.representation(using: .png, properties: [:])!.write(to: URL(filePath: "\(folder)/\(style.name).png"))
}
