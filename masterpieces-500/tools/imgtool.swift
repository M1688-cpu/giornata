// imgtool: ImageIO helpers for the pack pipeline (macOS, no dependencies).
//
//   imgtool derive <list.tsv>
//       Each line: src \t thumb \t read. Writes the thumbnail (long edge 600)
//       and reading image (long edge 2400) exactly as Giornata's importer does
//       (ImageDerivatives in macos/Runner/MainFlutterWindow.swift: ImageIO
//       thumbnail with transform, JPEG quality 0.88), and prints
//       src \t w \t h \t readW \t readH \t thumbW \t thumbH per line.
//   imgtool sheet <out.jpg> <cell> <cols> <label=path>...
//       Contact sheet: each image fitted into a cell × cell square with its
//       label underneath, for reviewing works by eye.
//
// Build: swiftc -O tools/imgtool.swift -o cache/imgtool

import AppKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

func thumbnail(_ source: CGImageSource, max: Int) -> CGImage? {
  let opts: [CFString: Any] = [
    kCGImageSourceCreateThumbnailFromImageAlways: true,
    kCGImageSourceCreateThumbnailWithTransform: true,
    kCGImageSourceThumbnailMaxPixelSize: max,
    kCGImageSourceShouldCacheImmediately: true,
  ]
  return CGImageSourceCreateThumbnailAtIndex(source, 0, opts as CFDictionary)
}

func write(_ image: CGImage, to path: String, quality: Double = 0.88) -> Bool {
  let url = URL(fileURLWithPath: path)
  try? FileManager.default.createDirectory(
    at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
  guard let dest = CGImageDestinationCreateWithURL(
    url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
  else { return false }
  CGImageDestinationAddImage(
    dest, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
  return CGImageDestinationFinalize(dest)
}

func derive(_ list: String) -> Int32 {
  guard let text = try? String(contentsOfFile: list, encoding: .utf8) else { return 2 }
  var failed: Int32 = 0
  for line in text.split(separator: "\n") {
    let f = line.split(separator: "\t").map(String.init)
    guard f.count == 3 else { continue }
    autoreleasepool {
      guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: f[0]) as CFURL, nil),
        let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
        var w = props[kCGImagePropertyPixelWidth] as? Int,
        var h = props[kCGImagePropertyPixelHeight] as? Int
      else { FileHandle.standardError.write("unreadable \(f[0])\n".data(using: .utf8)!); failed = 1; return }
      if let o = props[kCGImagePropertyOrientation] as? Int, o >= 5 { swap(&w, &h) }
      let longEdge = max(w, h)
      guard let read = thumbnail(source, max: min(2400, longEdge)),
        let thumb = thumbnail(source, max: min(600, longEdge)),
        write(read, to: f[2]), write(thumb, to: f[1])
      else { FileHandle.standardError.write("encode failed \(f[0])\n".data(using: .utf8)!); failed = 1; return }
      print([f[0], "\(w)", "\(h)", "\(read.width)", "\(read.height)", "\(thumb.width)", "\(thumb.height)"].joined(separator: "\t"))
    }
  }
  return failed
}

func sheet(_ out: String, cell: Int, cols: Int, items: [(String, String)]) -> Int32 {
  let label = 28
  let rows = (items.count + cols - 1) / cols
  let W = cols * cell, H = rows * (cell + label)
  guard let ctx = CGContext(
    data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpace(name: CGColorSpace.sRGB)!,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
  else { return 2 }
  ctx.setFillColor(CGColor(gray: 0.5, alpha: 1))
  ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
  NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
  for (i, (name, path)) in items.enumerated() {
    let col = i % cols, row = i / cols
    let x = col * cell, top = H - row * (cell + label)
    if let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
      let img = thumbnail(src, max: cell - 8) {
      let s = min(Double(cell - 8) / Double(img.width), Double(cell - 8) / Double(img.height))
      let w = Double(img.width) * s, h = Double(img.height) * s
      ctx.draw(img, in: CGRect(
        x: Double(x) + (Double(cell) - w) / 2, y: Double(top - cell) + (Double(cell) - h) / 2,
        width: w, height: h))
    }
    let attrs: [NSAttributedString.Key: Any] = [
      .font: NSFont.boldSystemFont(ofSize: 20), .foregroundColor: NSColor.white,
    ]
    NSString(string: name).draw(at: NSPoint(x: x + 6, y: top - cell - label + 3), withAttributes: attrs)
  }
  guard let img = ctx.makeImage(), write(img, to: out, quality: 0.8) else { return 1 }
  return 0
}

let a = CommandLine.arguments
switch a.count > 1 ? a[1] : "" {
case "derive" where a.count == 3:
  exit(derive(a[2]))
case "sheet" where a.count >= 5:
  let items = a[5...].map { s -> (String, String) in
    let p = s.split(separator: "=", maxSplits: 1).map(String.init)
    return (p[0], p[1])
  }
  exit(sheet(a[2], cell: Int(a[3]) ?? 400, cols: Int(a[4]) ?? 4, items: items))
default:
  FileHandle.standardError.write("usage: imgtool derive <list.tsv> | sheet <out> <cell> <cols> <label=path>...\n".data(using: .utf8)!)
  exit(2)
}
