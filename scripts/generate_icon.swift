#!/usr/bin/env swift
import AppKit
import Foundation
import ImageIO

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

func makeRoundedPlayTrianglePath(in rect: CGRect, cornerRadiusFraction: CGFloat = 0.20) -> CGPath {
  let p0 = CGPoint(x: rect.minX + rect.width * 0.12, y: rect.minY + rect.height * 0.08)
  let p1 = CGPoint(x: rect.maxX - rect.width * 0.04, y: rect.midY)
  let p2 = CGPoint(x: rect.minX + rect.width * 0.12, y: rect.maxY - rect.height * 0.08)
  let points = [p0, p1, p2]
  let radius = min(rect.width, rect.height) * cornerRadiusFraction

  let path = CGMutablePath()
  for idx in 0..<3 {
    let prev = points[(idx + 2) % 3]
    let curr = points[idx]
    let next = points[(idx + 1) % 3]

    let v1 = CGVector(dx: prev.x - curr.x, dy: prev.y - curr.y)
    let v2 = CGVector(dx: next.x - curr.x, dy: next.y - curr.y)
    let len1 = hypot(v1.dx, v1.dy)
    let len2 = hypot(v2.dx, v2.dy)
    let r1 = min(radius, len1 * 0.4)
    let r2 = min(radius, len2 * 0.4)

    let startPt = CGPoint(x: curr.x + v1.dx / len1 * r1, y: curr.y + v1.dy / len1 * r1)
    let endPt = CGPoint(x: curr.x + v2.dx / len2 * r2, y: curr.y + v2.dy / len2 * r2)

    if idx == 0 {
      path.move(to: startPt)
    } else {
      path.addLine(to: startPt)
    }
    path.addQuadCurve(to: endPt, control: curr)
  }
  path.closeSubpath()
  return path
}

func makeCGColor(_ hex: UInt32, alpha: CGFloat = 1.0) -> CGColor {
  let r = CGFloat((hex >> 16) & 0xFF) / 255.0
  let g = CGFloat((hex >> 8) & 0xFF) / 255.0
  let b = CGFloat(hex & 0xFF) / 255.0
  return CGColor(red: r, green: g, blue: b, alpha: alpha)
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
    offset: CGSize(width: 0, height: -12),
    blur: 24,
    color: makeCGColor(0x0A0B0E, alpha: 0.34)
  )
  cg.addPath(cardPath)
  cg.setFillColor(makeCGColor(0x0B0C11, alpha: 1.0))
  cg.fillPath()
  cg.restoreGState()

  cg.saveGState()
  cg.addPath(cardPath)
  cg.clip()

  if let sourceCG = croppedSourceCG {
    cg.draw(sourceCG, in: cardRect.insetBy(dx: -3, dy: -3))
  } else {
    // Deep obsidian Energy canvas (#0B0C11 -> #141722)
    if let bgGrad = CGGradient(
      colorsSpace: cs,
      colors: [makeCGColor(0x0B0C11), makeCGColor(0x141722)] as CFArray,
      locations: [0.0, 1.0]
    ) {
      cg.drawLinearGradient(
        bgGrad,
        start: CGPoint(x: 160, y: 900),
        end: CGPoint(x: 880, y: 120),
        options: []
      )
    }

    // Upper-left cool Energy glow (#4C8DF6 -> #5CE1E6)
    if let coolGlow = CGGradient(
      colorsSpace: cs,
      colors: [
        makeCGColor(0x4C8DF6, alpha: 0.24),
        makeCGColor(0x5CE1E6, alpha: 0.10),
        makeCGColor(0x5CE1E6, alpha: 0.0)
      ] as CFArray,
      locations: [0.0, 0.55, 1.0]
    ) {
      cg.drawRadialGradient(
        coolGlow,
        startCenter: CGPoint(x: 280, y: 760),
        startRadius: 0,
        endCenter: CGPoint(x: 280, y: 760),
        endRadius: 560,
        options: [.drawsBeforeStartLocation]
      )
    }

    // Lower-right warm Energy glow (#A78BFA -> #FF7B89)
    if let warmGlow = CGGradient(
      colorsSpace: cs,
      colors: [
        makeCGColor(0xA78BFA, alpha: 0.22),
        makeCGColor(0xFF7B89, alpha: 0.10),
        makeCGColor(0xFF7B89, alpha: 0.0)
      ] as CFArray,
      locations: [0.0, 0.55, 1.0]
    ) {
      cg.drawRadialGradient(
        warmGlow,
        startCenter: CGPoint(x: 760, y: 260),
        startRadius: 0,
        endCenter: CGPoint(x: 760, y: 260),
        endRadius: 540,
        options: [.drawsBeforeStartLocation]
      )
    }

    // 6 whisper-subtle background silky arcs
    if pixelSize >= 128 {
      let ribbonCount = 6
      for idx in 0..<ribbonCount {
        let frac = CGFloat(idx) / CGFloat(ribbonCount - 1)
        let startY: CGFloat = 380 + frac * 170
        let endY: CGFloat = 620 - frac * 150
        let c1Y: CGFloat = 580 - frac * 90
        let c2Y: CGFloat = 390 + (1.0 - frac) * 110

        let arcPath = CGMutablePath()
        arcPath.move(to: CGPoint(x: 80, y: startY))
        arcPath.addCurve(
          to: CGPoint(x: 944, y: endY),
          control1: CGPoint(x: 360, y: c1Y),
          control2: CGPoint(x: 670, y: c2Y)
        )

        let alpha = 0.06 + 0.04 * sin(Double(frac) * .pi)
        cg.saveGState()
        cg.addPath(arcPath)
        cg.setLineWidth(2.2)
        cg.replacePathWithStrokedPath()
        cg.clip()
        if let arcGrad = CGGradient(
          colorsSpace: cs,
          colors: [
            makeCGColor(0x4C8DF6, alpha: 0.0),
            makeCGColor(0x5CE1E6, alpha: CGFloat(alpha)),
            makeCGColor(0xA78BFA, alpha: CGFloat(alpha)),
            makeCGColor(0xA78BFA, alpha: 0.0)
          ] as CFArray,
          locations: [0.0, 0.35, 0.68, 1.0]
        ) {
          cg.drawLinearGradient(
            arcGrad,
            start: CGPoint(x: 100, y: startY),
            end: CGPoint(x: 924, y: endY),
            options: []
          )
        }
        cg.restoreGState()
      }
    }

    // Hero Dual-Prism Play Mark (matching VedioSoulLogoMark)
    let prismWidth: CGFloat = 448
    let prismHeight: CGFloat = 482
    let localPrismRect = CGRect(
      x: -prismWidth / 2,
      y: -prismHeight / 2,
      width: prismWidth,
      height: prismHeight
    )
    let localPrismPath = makeRoundedPlayTrianglePath(in: localPrismRect, cornerRadiusFraction: 0.20)

    // Back prism (cool blue -> cyan, tilted 7 deg counter-clockwise in y-up Quartz)
    cg.saveGState()
    cg.translateBy(x: 512 - 56, y: 512 + 22)
    cg.rotate(by: 7.0 * .pi / 180.0)
    cg.saveGState()
    cg.setShadow(
      offset: CGSize(width: 0, height: -4),
      blur: 34,
      color: makeCGColor(0x4C8DF6, alpha: 0.40)
    )
    cg.addPath(localPrismPath)
    cg.setFillColor(makeCGColor(0x4C8DF6, alpha: 0.82))
    cg.fillPath()
    cg.restoreGState()

    cg.addPath(localPrismPath)
    cg.clip()
    if let backGrad = CGGradient(
      colorsSpace: cs,
      colors: [makeCGColor(0x4C8DF6, alpha: 0.82), makeCGColor(0x5CE1E6, alpha: 0.82)] as CFArray,
      locations: [0.0, 1.0]
    ) {
      cg.drawLinearGradient(
        backGrad,
        start: CGPoint(x: localPrismRect.minX, y: localPrismRect.maxY),
        end: CGPoint(x: localPrismRect.maxX, y: localPrismRect.minY),
        options: []
      )
    }
    cg.restoreGState()

    // Front intersecting prism (sky -> iris -> coral) + specular rim
    cg.saveGState()
    cg.translateBy(x: 512 + 48, y: 512 - 20)

    cg.saveGState()
    cg.addPath(localPrismPath)
    cg.clip()
    if let frontGrad = CGGradient(
      colorsSpace: cs,
      colors: [
        makeCGColor(0x7CACF8, alpha: 0.88),
        makeCGColor(0xA78BFA, alpha: 0.88),
        makeCGColor(0xFF7B89, alpha: 0.88)
      ] as CFArray,
      locations: [0.0, 0.52, 1.0]
    ) {
      cg.drawLinearGradient(
        frontGrad,
        start: CGPoint(x: localPrismRect.minX, y: localPrismRect.maxY),
        end: CGPoint(x: localPrismRect.maxX, y: localPrismRect.minY),
        options: []
      )
    }
    cg.restoreGState()

    cg.saveGState()
    cg.addPath(localPrismPath)
    cg.setLineWidth(2.6)
    cg.replacePathWithStrokedPath()
    cg.clip()
    if let prismRim = CGGradient(
      colorsSpace: cs,
      colors: [makeCGColor(0xFFFFFF, alpha: 0.40), makeCGColor(0xFFFFFF, alpha: 0.12)] as CFArray,
      locations: [0.0, 1.0]
    ) {
      cg.drawLinearGradient(
        prismRim,
        start: CGPoint(x: 0, y: localPrismRect.maxY),
        end: CGPoint(x: 0, y: localPrismRect.minY),
        options: []
      )
    }
    cg.restoreGState()
    cg.restoreGState()
  }

  // Subtle 2.0pt inner squircle glass rim
  let rimPath = CGPath(
    roundedRect: cardRect.insetBy(dx: 1.0, dy: 1.0),
    cornerWidth: cornerRadius - 1.0,
    cornerHeight: cornerRadius - 1.0,
    transform: nil
  )
  cg.saveGState()
  cg.addPath(rimPath)
  cg.setLineWidth(2.0)
  cg.replacePathWithStrokedPath()
  cg.clip()
  if let rimGrad = CGGradient(
    colorsSpace: cs,
    colors: [makeCGColor(0xFFFFFF, alpha: 0.20), makeCGColor(0xFFFFFF, alpha: 0.06)] as CFArray,
    locations: [0.0, 1.0]
  ) {
    cg.drawLinearGradient(
      rimGrad,
      start: CGPoint(x: 512, y: 924),
      end: CGPoint(x: 512, y: 100),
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

func compressLargeICNSSlots(_ url: URL, quality: CGFloat = 0.90) throws {
  let raw = try Data(contentsOf: url)
  guard raw.count >= 8 else { return }

  func readUInt32BE(_ data: Data, at offset: Int) -> UInt32 {
    (UInt32(data[offset]) << 24)
      | (UInt32(data[offset + 1]) << 16)
      | (UInt32(data[offset + 2]) << 8)
      | UInt32(data[offset + 3])
  }

  func appendUInt32BE(_ data: inout Data, _ value: UInt32) {
    data.append(UInt8((value >> 24) & 0xFF))
    data.append(UInt8((value >> 16) & 0xFF))
    data.append(UInt8((value >> 8) & 0xFF))
    data.append(UInt8(value & 0xFF))
  }

  let pngMagic = Data([0x89, 0x50, 0x4E, 0x47])
  let compressibleTags: Set<String> = ["ic08", "ic09", "ic10", "ic13", "ic14"]
  var chunks: [(tag: Data, payload: Data)] = []

  var pos = 8
  while pos + 8 <= raw.count {
    let tagData = raw.subdata(in: pos..<(pos + 4))
    let chunkLen = Int(readUInt32BE(raw, at: pos + 4))
    guard chunkLen >= 8, pos + chunkLen <= raw.count else { break }
    var payload = raw.subdata(in: (pos + 8)..<(pos + chunkLen))
    let tagStr = String(data: tagData, encoding: .ascii) ?? ""

    if compressibleTags.contains(tagStr),
       payload.prefix(4) == pngMagic,
       let src = CGImageSourceCreateWithData(payload as CFData, nil),
       let cgImg = CGImageSourceCreateImageAtIndex(src, 0, nil) {
      let outData = NSMutableData()
      if let dest = CGImageDestinationCreateWithData(outData, "public.jpeg-2000" as CFString, 1, nil) {
        let opts: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        CGImageDestinationAddImage(dest, cgImg, opts as CFDictionary)
        if CGImageDestinationFinalize(dest), outData.length < payload.count {
          payload = outData as Data
        }
      }
    }

    chunks.append((tagData, payload))
    pos += chunkLen
  }

  var rebuilt = Data("icns".utf8)
  let totalSize = 8 + chunks.reduce(0) { $0 + 8 + $1.payload.count }
  appendUInt32BE(&rebuilt, UInt32(totalSize))
  for (tag, payload) in chunks {
    rebuilt.append(tag)
    appendUInt32BE(&rebuilt, UInt32(8 + payload.count))
    rebuilt.append(payload)
  }
  try rebuilt.write(to: url)
}

try compressLargeICNSSlots(icnsURL, quality: 0.90)
print("Generated \(icnsURL.path)")
