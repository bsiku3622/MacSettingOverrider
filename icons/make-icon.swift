// Regenerates icons/appicon-1024.png. Run: swift icons/make-icon.swift
//
// Two toggles — one on, one off — for the app's whole job: the same key holding
// different values in different places.
import AppKit
import CoreGraphics
import Foundation

let side = 1024
let space = CGColorSpaceCreateDeviceRGB()
guard let ctx = CGContext(
    data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else { fatalError("could not create context") }

// Rounded-rect plate, inset the way macOS app icons are.
let plate = CGRect(x: 100, y: 100, width: 824, height: 824)
let platePath = CGPath(roundedRect: plate, cornerWidth: 185, cornerHeight: 185, transform: nil)

ctx.saveGState()
ctx.addPath(platePath)
ctx.clip()
let gradient = CGGradient(
    colorsSpace: space,
    colors: [
        CGColor(red: 0.30, green: 0.28, blue: 0.72, alpha: 1),
        CGColor(red: 0.55, green: 0.28, blue: 0.78, alpha: 1),
    ] as CFArray,
    locations: [0, 1]
)!
ctx.drawLinearGradient(
    gradient,
    start: CGPoint(x: plate.minX, y: plate.maxY),
    end: CGPoint(x: plate.maxX, y: plate.minY),
    options: []
)
ctx.restoreGState()

func toggle(y: CGFloat, isOn: Bool) {
    let track = CGRect(x: 342, y: y, width: 340, height: 160)
    let trackPath = CGPath(roundedRect: track, cornerWidth: 80, cornerHeight: 80, transform: nil)

    if isOn {
        ctx.addPath(trackPath)
        ctx.setFillColor(CGColor(gray: 1, alpha: 0.95))
        ctx.fillPath()
    } else {
        ctx.addPath(trackPath)
        ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.45))
        ctx.setLineWidth(22)
        ctx.strokePath()
    }

    let knobX = isOn ? track.maxX - 80 : track.minX + 80
    let knob = CGRect(x: knobX - 54, y: track.midY - 54, width: 108, height: 108)
    ctx.addEllipse(in: knob)
    if isOn {
        ctx.setFillColor(CGColor(red: 0.38, green: 0.26, blue: 0.75, alpha: 1))
    } else {
        ctx.setFillColor(CGColor(gray: 1, alpha: 0.55))
    }
    ctx.fillPath()
}

toggle(y: 542, isOn: true)
toggle(y: 322, isOn: false)

guard let image = ctx.makeImage() else { fatalError("could not render") }
let out = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    .appendingPathComponent("icons/appicon-1024.png")
guard let dest = CGImageDestinationCreateWithURL(out as CFURL, "public.png" as CFString, 1, nil) else {
    fatalError("could not open \(out.path)")
}
CGImageDestinationAddImage(dest, image, nil)
CGImageDestinationFinalize(dest)
print("Wrote \(out.path)")
