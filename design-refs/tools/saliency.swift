// 用法：swift design-refs/tools/saliency.swift day_art/assets/samples > design-refs/intro-data.js
//
// 为开场参考图计算每幅样本的「主题」数据，供 intro-shared.js 里的裁切与避让算法使用。
// 只读图片，不改应用代码。输出坐标一律归一化到 0–1，原点在左上角。
//
//   sal      Apple Vision 注意力显著图（VNGenerateAttentionBasedSaliencyImageRequest），Mac 首选来源
//   ft       频率调谐显著图（Achanta 2009，Lab 色彩与整图均值的距离），纯计算，Android / 无 Vision 时的回退
//   objects  Vision 显著物体框；objectness 物体框；faces 人脸框；humans 人体框
//   lum/std/edge/rgb  32×32 网格：平均相对亮度、亮度标准差、边缘强度、平均 sRGB，用于判定文字可读性

import CoreGraphics
import Foundation
import ImageIO
import Vision

let N = 32  // 网格边长
let S = N * 6  // 统计用的缩略图边长（每格 6×6 像素）

func loadImage(_ url: URL) -> CGImage {
  guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
    let img = CGImageSourceCreateImageAtIndex(src, 0, nil)
  else { fatalError("cannot read \(url.path)") }
  return img
}

/// Vision 的框原点在左下，翻转为左上。
func box(_ r: CGRect, _ c: Float) -> [String: Double] {
  ["x": r.minX, "y": 1 - r.maxY, "w": r.width, "h": r.height, "c": Double(c)]
}

func round3(_ v: Double) -> Double { (v * 1000).rounded() / 1000 }

func readHeatmap(_ pb: CVPixelBuffer) -> [String: Any] {
  CVPixelBufferLockBaseAddress(pb, .readOnly)
  defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
  let w = CVPixelBufferGetWidth(pb), h = CVPixelBufferGetHeight(pb)
  let bpr = CVPixelBufferGetBytesPerRow(pb)
  let base = CVPixelBufferGetBaseAddress(pb)!
  var v = [Double]()
  var mx = 0.0
  for y in 0..<h {
    let row = base.advanced(by: y * bpr).assumingMemoryBound(to: Float32.self)
    for x in 0..<w {
      let d = Double(row[x])
      v.append(d)
      mx = max(mx, d)
    }
  }
  if mx > 0 { v = v.map { round3($0 / mx) } }
  return ["w": w, "h": h, "data": v]
}

/// sRGB 8 位 → 线性
func lin(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }

func lab(_ r: Double, _ g: Double, _ b: Double) -> (Double, Double, Double) {
  let R = lin(r), G = lin(g), B = lin(b)
  let X = (0.4124 * R + 0.3576 * G + 0.1805 * B) / 0.95047
  let Y = 0.2126 * R + 0.7152 * G + 0.0722 * B
  let Z = (0.0193 * R + 0.1192 * G + 0.9505 * B) / 1.08883
  func f(_ t: Double) -> Double { t > 0.008856 ? cbrt(t) : 7.787 * t + 16 / 116 }
  return (116 * f(Y) - 16, 500 * (f(X) - f(Y)), 200 * (f(Y) - f(Z)))
}

func gridStats(_ img: CGImage) -> [String: Any] {
  var px = [UInt8](repeating: 0, count: S * S * 4)
  let ctx = CGContext(
    data: &px, width: S, height: S, bitsPerComponent: 8, bytesPerRow: S * 4,
    space: CGColorSpace(name: CGColorSpace.sRGB)!,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  ctx.interpolationQuality = .high
  ctx.draw(img, in: CGRect(x: 0, y: 0, width: S, height: S))  // 内存第 0 行 = 图像顶部

  var L = [Double](repeating: 0, count: S * S)  // 相对亮度 Y
  var LS = [Double](repeating: 0, count: S * S)  // L*（感知亮度，算边缘与方差）
  var labs = [(Double, Double, Double)](repeating: (0, 0, 0), count: S * S)
  for i in 0..<(S * S) {
    let r = Double(px[i * 4]) / 255, g = Double(px[i * 4 + 1]) / 255, b = Double(px[i * 4 + 2]) / 255
    L[i] = 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    labs[i] = lab(r, g, b)
    LS[i] = labs[i].0
  }

  // 频率调谐显著性：5×5 二项式模糊后的 Lab 与整图平均 Lab 的距离
  let k: [Double] = [1, 4, 6, 4, 1]
  func blur(_ src: [Double]) -> [Double] {
    var tmp = src, out = src
    for y in 0..<S {
      for x in 0..<S {
        var s = 0.0, w = 0.0
        for d in -2...2 {
          let xx = min(S - 1, max(0, x + d))
          s += src[y * S + xx] * k[d + 2]
          w += k[d + 2]
        }
        tmp[y * S + x] = s / w
      }
    }
    for y in 0..<S {
      for x in 0..<S {
        var s = 0.0, w = 0.0
        for d in -2...2 {
          let yy = min(S - 1, max(0, y + d))
          s += tmp[yy * S + x] * k[d + 2]
          w += k[d + 2]
        }
        out[y * S + x] = s / w
      }
    }
    return out
  }
  let la = blur(labs.map { $0.0 }), aa = blur(labs.map { $0.1 }), ba = blur(labs.map { $0.2 })
  let n = Double(S * S)
  let ml = labs.reduce(0) { $0 + $1.0 } / n, ma = labs.reduce(0) { $0 + $1.1 } / n,
    mb = labs.reduce(0) { $0 + $1.2 } / n
  var ft = [Double](repeating: 0, count: S * S)
  for i in 0..<(S * S) {
    ft[i] = sqrt(pow(la[i] - ml, 2) + pow(aa[i] - ma, 2) + pow(ba[i] - mb, 2))
  }

  var lum = [Double](), std = [Double](), edge = [Double](), rgb = [[Int]](), ftg = [Double]()
  for gy in 0..<N {
    for gx in 0..<N {
      var sl = 0.0, sls = 0.0, sls2 = 0.0, se = 0.0, sf = 0.0
      var sr = 0, sg = 0, sb = 0
      for y in (gy * 6)..<(gy * 6 + 6) {
        for x in (gx * 6)..<(gx * 6 + 6) {
          let i = y * S + x
          sl += L[i]
          sls += LS[i]
          sls2 += LS[i] * LS[i]
          sf += ft[i]
          sr += Int(px[i * 4]); sg += Int(px[i * 4 + 1]); sb += Int(px[i * 4 + 2])
          let xr = min(S - 1, x + 1), yd = min(S - 1, y + 1)
          se += abs(LS[y * S + xr] - LS[i]) + abs(LS[yd * S + x] - LS[i])
        }
      }
      let m = 36.0
      lum.append(round3(sl / m))
      let mean = sls / m
      std.append(round3(sqrt(max(0, sls2 / m - mean * mean)) / 100))
      edge.append(round3(se / m / 100))
      ftg.append(sf / m)
      rgb.append([sr / 36, sg / 36, sb / 36])
    }
  }
  let fmax = ftg.max() ?? 1
  return [
    "n": N, "lum": lum, "std": std, "edge": edge, "rgb": rgb,
    "ft": ftg.map { round3($0 / fmax) },
  ]
}

let dir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "day_art/assets/samples")
let samples: [(String, String)] = [
  ("sample:01", "monet"), ("sample:02", "haulers"), ("sample:03", "chess"),
  ("sample:04", "scream"), ("sample:05", "strawberries"),
]

var out = [String: Any]()
for (id, name) in samples {
  let url = dir.appendingPathComponent("\(name).jpg")
  let img = loadImage(url)
  let attention = VNGenerateAttentionBasedSaliencyImageRequest()
  let objectness = VNGenerateObjectnessBasedSaliencyImageRequest()
  let faces = VNDetectFaceRectanglesRequest()
  let humans = VNDetectHumanRectanglesRequest()
  humans.upperBodyOnly = false
  let handler = VNImageRequestHandler(cgImage: img, options: [:])
  do { try handler.perform([attention, objectness, faces, humans]) } catch {
    FileHandle.standardError.write("Vision failed for \(name): \(error)\n".data(using: .utf8)!)
  }
  var rec: [String: Any] = ["id": id, "file": name, "w": img.width, "h": img.height]
  if let a = attention.results?.first {
    rec["sal"] = readHeatmap(a.pixelBuffer)
    rec["objects"] = (a.salientObjects ?? []).map { box($0.boundingBox, $0.confidence) }
  }
  if let o = objectness.results?.first {
    rec["objectness"] = (o.salientObjects ?? []).map { box($0.boundingBox, $0.confidence) }
  }
  rec["faces"] = (faces.results ?? []).map { box($0.boundingBox, $0.confidence) }
  rec["humans"] = (humans.results ?? []).map { box($0.boundingBox, $0.confidence) }
  rec["grid"] = gridStats(img)
  out[name] = rec
}

let json = try JSONSerialization.data(withJSONObject: out, options: [.sortedKeys])
print("// 由 tools/saliency.swift 生成，勿手改。")
print("window.INTRO_DATA = " + String(data: json, encoding: .utf8)! + ";")
