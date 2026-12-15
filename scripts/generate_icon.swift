#!/usr/bin/env swift
import AppKit
import Foundation

let scriptURL = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
let rootDir = scriptURL.deletingLastPathComponent().deletingLastPathComponent()
let resourcesDir = rootDir.appendingPathComponent("Resources", isDirectory: true)
let icnsURL = resourcesDir.appendingPathComponent("AppIcon.icns")

var sourceImagePath: String? = nil
var previewOutPath: String? = nil
var cropInset: CGFloat = 200

var i = 1
while i < CommandLine.arguments.count {
  let arg = CommandLine.arguments[i]
  if arg == "--preview", i + 1 < CommandLine.arguments.count {
    previewOutPath = CommandLine.arguments[i + 1]
    i += 2
  } else if arg == "--inset", i + 1 < CommandLine.arguments.count, let v = Double(CommandLine.arguments[i + 1]) {
    cropInset = CGFloat(v)
    i += 2
  } else if sourceImagePath == nil {
    sourceImagePath = arg
    i += 1
  } else if let v = Double(arg) {
    cropInset = CGFloat(v)
    i += 1
  } else {
    i += 1
  }
}

func loadCroppedSourceCGImage(path: String, inset: CGFloat) -> CGImage? {
  let url = URL(fileURLWithPath: path)
  guard let nsImage = NSImage(contentsOf: url),
        let cgImage = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    return nil
  }
  let w = CGFloat(cgImage.width)
  let h = CGFloat(cgImage.height)
  let rect = CGRect(
    x: inset,
    y: inset,
    width: max(1, w - inset * 2),
    height: max(1, h - inset * 2)
  ).integral
  return cgImage.cropping(to: rect)
}

let croppedSourceCG: CGImage? = sourceImagePath.flatMap { path in
  guard let cg = loadCroppedSourceCGImage(path: path, inset: cropInset) else {
    fputs("Failed to load or crop source image: \(path)\n", stderr)
    exit(1)
  }
  return cg
}

try FileManager.default.createDirectory(at: resourcesDir, withIntermediateDirectories: true)

let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("VedioSoulIcon-\(UUID().uuidString)", isDirectory: true)
let iconsetURL = tempRoot.appendingPathComponent("AppIcon.iconset", isDirectory: true)
try FileManager.default.createDirectory(at: iconsetURL, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: tempRoot) }

func renderIcon(pixelSize: Int) -> Data? {
  guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: pixelSize,
    pixelsHigh: pixelSize,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
  ) else {
    return nil
  }

  guard let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = nsCtx
  let cg = nsCtx.cgContext
  let scale = CGFloat(pixelSize) / 1024.0
  cg.scaleBy(x: scale, y: scale)
  cg.clear(CGRect(x: 0, y: 0, width: 1024, height: 1024))
  cg.interpolationQuality = .high
  cg.setAllowsAntialiasing(true)
  cg.setShouldAntialias(true)

  let cs = CGColorSpaceCreateDeviceRGB()

  // HIG squircle geometry centered in 1024x1024
  let cardRect = CGRect(x: 100, y: 100, width: 824, height: 824)
  let cornerRadius: CGFloat = 190
  let cardPath = CGPath(
    roundedRect: cardRect,
    cornerWidth: cornerRadius,
    cornerHeight: cornerRadius,
    transform: nil
  )

  // Subtle drop shadow under squircle on transparent background
  cg.saveGState()
  cg.setShadow(
    offset: CGSize(width: 0, height: -14),
    blur: 28,
    color: CGColor(red: 0x0A / 255.0, green: 0x15 / 255.0, blue: 0x18 / 255.0, alpha: 0.40)
  )
  cg.addPath(cardPath)
  cg.setFillColor(CGColor(red: 0x16 / 255.0, green: 0x29 / 255.0, blue: 0x2D / 255.0, alpha: 1.0))
  cg.fillPath()
  cg.restoreGState()

  cg.saveGState()
  cg.addPath(cardPath)
  cg.clip()

  if let sourceCG = croppedSourceCG {
    // Slightly over-fill inside the clip so zero exterior dark corner pixels leak inside the mask
    cg.draw(sourceCG, in: cardRect.insetBy(dx: -3, dy: -3))
  } else {
    // Procedural Peacock Teal (#16292D -> #2F4F56) x Vintage Silk (#D9D0C3) fallback
    if let bgGrad = CGGradient(
      colorsSpace: cs,
      colors: [
        CGColor(red: 0x16 / 255.0, green: 0x29 / 255.0, blue: 0x2D / 255.0, alpha: 1.0),
        CGColor(red: 0x2F / 255.0, green: 0x4F / 255.0, blue: 0x56 / 255.0, alpha: 1.0)
      ] as CFArray,
      locations: [0.0, 1.0]
    ) {
      cg.drawLinearGradient(
        bgGrad,
        start: CGPoint(x: 160, y: 880),
        end: CGPoint(x: 880, y: 140),
        options: []
      )
    }

    if let silkGlow = CGGradient(
      colorsSpace: cs,
      colors: [
        CGColor(red: 0xD9 / 255.0, green: 0xD0 / 255.0, blue: 0xC3 / 255.0, alpha: 0.34),
        CGColor(red: 0xD9 / 255.0, green: 0xD0 / 255.0, blue: 0xC3 / 255.0, alpha: 0.0)
      ] as CFArray,
      locations: [0.0, 1.0]
    ) {
      cg.drawRadialGradient(
        silkGlow,
        startCenter: CGPoint(x: 780, y: 220),
        startRadius: 20,
        endCenter: CGPoint(x: 760, y: 260),
        endRadius: 560,
        options: []
      )
    }

    // Optically centered rounded-corner vintage silk play triangle
    let p1 = CGPoint(x: 422, y: 652)
    let p2 = CGPoint(x: 668, y: 512)
    let p3 = CGPoint(x: 422, y: 372)
    let playCorner: CGFloat = 26

    let triPath = CGMutablePath()
    let mid31 = CGPoint(x: (p3.x + p1.x) / 2, y: (p3.y + p1.y) / 2)
    triPath.move(to: mid31)
    triPath.addArc(tangent1End: p1, tangent2End: p2, radius: playCorner)
    triPath.addArc(tangent1End: p2, tangent2End: p3, radius: playCorner)
    triPath.addArc(tangent1End: p3, tangent2End: p1, radius: playCorner)
    triPath.closeSubpath()

    cg.saveGState()
    cg.setShadow(
      offset: CGSize(width: 0, height: -8),
      blur: 18,
      color: CGColor(red: 0x0A / 255.0, green: 0x15 / 255.0, blue: 0x18 / 255.0, alpha: 0.45)
    )
    cg.addPath(triPath)
    cg.setFillColor(CGColor(red: 0xF2 / 255.0, green: 0xEC / 255.0, blue: 0xE2 / 255.0, alpha: 1.0))
    cg.fillPath()
    cg.restoreGState()
  }

  // Crisp inner silk-tinted glass rim highlight
  let rimPath = CGPath(
    roundedRect: cardRect.insetBy(dx: 1.25, dy: 1.25),
    cornerWidth: cornerRadius - 1.25,
    cornerHeight: cornerRadius - 1.25,
    transform: nil
  )
  cg.saveGState()
  cg.addPath(rimPath)
  cg.setLineWidth(2.5)
  cg.replacePathWithStrokedPath()
  cg.clip()
  if let rimGrad = CGGradient(
    colorsSpace: cs,
    colors: [
      CGColor(red: 0xF2 / 255.0, green: 0xEC / 255.0, blue: 0xE2 / 255.0, alpha: 0.12),
      CGColor(red: 0xF2 / 255.0, green: 0xEC / 255.0, blue: 0xE2 / 255.0, alpha: 0.30)
    ] as CFArray,
    locations: [0.0, 1.0]
  ) {
    cg.drawLinearGradient(
      rimGrad,
      start: CGPoint(x: 512, y: 100),
      end: CGPoint(x: 512, y: 924),
      options: []
    )
  }
  cg.restoreGState()

  cg.restoreGState() // end card clip
  NSGraphicsContext.restoreGraphicsState()

  return rep.representation(using: .png, properties: [:])
}

let specs: [(String, Int)] = [
  ("icon_16x16.png", 16),
  ("icon_16x16@2x.png", 32),
  ("icon_32x32.png", 32),
  ("icon_32x32@2x.png", 64),
  ("icon_128x128.png", 128),
  ("icon_128x128@2x.png", 256),
  ("icon_256x256.png", 256),
  ("icon_256x256@2x.png", 512),
  ("icon_512x512.png", 512),
  ("icon_512x512@2x.png", 1024)
]

for (filename, size) in specs {
  guard let data = renderIcon(pixelSize: size) else {
    fputs("Failed to render \(filename)\n", stderr)
    exit(1)
  }
  let outURL = iconsetURL.appendingPathComponent(filename)
  try data.write(to: outURL)
  if size == 1024, let previewOutPath {
    try data.write(to: URL(fileURLWithPath: previewOutPath))
  }
}

let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", iconsetURL.path, "-o", icnsURL.path]
try proc.run()
proc.waitUntilExit()
if proc.terminationStatus != 0 {
  fputs("iconutil exited with \(proc.terminationStatus)\n", stderr)
  exit(proc.terminationStatus)
}

print("Generated \(icnsURL.path)")
