import Cocoa
import FlutterMacOS
import ImageIO
import UniformTypeIdentifiers
import Vision

/// Giornata main window.
///
/// - Full-size content view with a transparent title bar so the traffic
///   lights float over the sidebar (plan §2.3).
/// - A `dayart/window` method channel exposes window corner radius,
///   fullscreen, accessibility display options, Finder reveal and ImageIO
///   based derivative generation for imports.
class MainFlutterWindow: NSWindow, NSWindowDelegate {
  private var channel: FlutterMethodChannel?
  private var wallToolbar: DayArtToolbar?
  private weak var flutterController: FlutterViewController?

  /// The palette's wall colour (opaque background whenever the glass is off).
  private var wallColor = MainFlutterWindow.paletteWall()
  /// The wall colour the window opened with (launch_glass_test checks it).
  private let launchWall = MainFlutterWindow.paletteWall()
  private var glassView: NSVisualEffectView?
  private var revealed = false

  /// Wall colour of the saved palette, read before the first frame so dark
  /// palettes never flash white (intro plan §4.4, settings plan §4.4). Dart
  /// writes it as ARGB to `palette_wall` (UserDefaults `flutter.palette_wall`)
  /// whenever the palette changes and at launch. Installs that have not run
  /// that code yet fall back to the base palette names; nothing saved → 亚麻.
  static func paletteWall() -> NSColor {
    let d = UserDefaults.standard
    if let argb = d.object(forKey: "flutter.palette_wall") as? Int {
      return NSColor(
        srgbRed: CGFloat((argb >> 16) & 0xFF) / 255, green: CGFloat((argb >> 8) & 0xFF) / 255,
        blue: CGFloat(argb & 0xFF) / 255, alpha: 1)
    }
    let rgb: (CGFloat, CGFloat, CGFloat) =
      switch d.string(forKey: "flutter.palette") {
      case "lime": (0xF1, 0xF1, 0xEF)
      case "graphite": (0x14, 0x14, 0x15)
      case "night": (0x0B, 0x0D, 0x14)
      default: (0xF0, 0xEC, 0xE4)  // linen, the default
      }
    return NSColor(srgbRed: rgb.0 / 255, green: rgb.1 / 255, blue: rgb.2 / 255, alpha: 1)
  }

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    flutterViewController.backgroundColor = wallColor
    backgroundColor = wallColor
    self.contentViewController = flutterViewController
    flutterController = flutterViewController
    // Hidden until Dart knows whether this launch plays the glass (§4.4).
    alphaValue = 0
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.reveal() }

    styleMask.insert(.fullSizeContentView)
    titlebarAppearsTransparent = true
    titleVisibility = .hidden
    title = "Giornata"
    minSize = NSSize(width: 720, height: 520)
    collectionBehavior.insert(.fullScreenPrimary)
    setContentSize(NSSize(width: 1280, height: 800))
    center()
    setFrameAutosaveName("DayArtMainWindow")

    RegisterGeneratedPlugins(registry: flutterViewController)
    // Native Liquid Glass behind Flutter controls (settings plan §7.1).
    flutterViewController.registrar(forPlugin: "DayArtGlass")
      .register(GlassViewFactory(), withId: "dayart/glass")
    setUpChannel(flutterViewController)
    delegate = self
    wallToolbar = DayArtToolbar(window: self) { [weak self] method, args in
      self?.channel?.invokeMethod(method, arguments: args)
    }

    super.awakeFromNib()
  }

  // MARK: - Channel

  private func setUpChannel(_ controller: FlutterViewController) {
    let channel = FlutterMethodChannel(
      name: "dayart/window", binaryMessenger: controller.engine.binaryMessenger)
    self.channel = channel

    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return result(nil) }
      switch call.method {
      case "state":
        result(self.stateMap())
      case "toolbar":
        if let spec = call.arguments as? [String: Any] { self.wallToolbar?.apply(spec) }
        result(nil)
      case "setContentSize":  // used by integration_test/tour_test.dart
        if let a = call.arguments as? [String: Double], let w = a["w"], let h = a["h"] {
          self.setContentSize(NSSize(width: w, height: h))
        }
        result(nil)
      case "toolbarDebug":
        result(self.wallToolbar?.debugInfo() ?? [:])
      case "wallDebug":  // used by integration_test/launch_glass_test.dart
        let c = self.launchWall.usingColorSpace(.sRGB) ?? self.launchWall
        let argb =
          (0xFF << 24) | (Int(round(c.redComponent * 255)) << 16)
          | (Int(round(c.greenComponent * 255)) << 8) | Int(round(c.blueComponent * 255))
        result(["launchWall": argb])
      case "debugKeyEquivalent":  // fix_check_test: a real ⌘-key through the main menu
        let key = (call.arguments as? [String: Any])?["key"] as? String ?? "f"
        let event = NSEvent.keyEvent(
          with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
          windowNumber: self.windowNumber, context: nil, characters: key,
          charactersIgnoringModifiers: key, isARepeat: false, keyCode: 3)
        result(event.map { NSApp.mainMenu?.performKeyEquivalent(with: $0) ?? false } ?? false)
      case "glassDebug":  // used by integration_test/glass_probe_test.dart
        result(GlassHostView.debugFrames(in: self.contentView))
      case "showMenu":  // settings plan §7.2
        let a = call.arguments as? [String: Any] ?? [:]
        self.showMenu(
          items: a["items"] as? [[String: Any]] ?? [], anchor: a["anchor"] as? [Double] ?? [],
          result: result)
      case "measureSwitch":  // NSSwitch size for the self-drawn DaySwitch (§7.3)
        let sw = NSSwitch()
        sw.controlSize = .regular
        let s = sw.intrinsicContentSize
        sw.controlSize = .small
        let small = sw.intrinsicContentSize
        result(["w": Double(s.width), "h": Double(s.height),
                "smallW": Double(small.width), "smallH": Double(small.height)])
      case "windowReady":
        let a = call.arguments as? [String: Any] ?? [:]
        if a["launchGlass"] as? Bool == true { self.setLaunchGlass(true, dark: a["dark"] as? Bool ?? false) }
        self.reveal()
        result(nil)
      case "setLaunchGlass":
        let a = call.arguments as? [String: Any] ?? [:]
        self.setLaunchGlass(a["active"] as? Bool ?? false, dark: a["dark"] as? Bool ?? false)
        result(nil)
      case "toolbarFadeNext":
        let ms = (call.arguments as? [String: Any])?["ms"] as? Int ?? 200
        self.wallToolbar?.pendingFade = Double(ms) / 1000
        result(nil)
      case "toggleFullScreen":
        self.toggleFullScreen(nil)
        result(nil)
      case "startDrag":
        if let event = NSApp.currentEvent { self.performDrag(with: event) }
        result(nil)
      case "zoomWindow":
        self.performZoom(nil)
        result(nil)
      case "debugEncode":  // import_test: re-encode a sample into another format
        let a = call.arguments as? [String: Any] ?? [:]
        guard let src = a["src"] as? String, let dst = a["dst"] as? String,
          let type = a["type"] as? String,
          let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: src) as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
          let dest = CGImageDestinationCreateWithURL(
            URL(fileURLWithPath: dst) as CFURL, type as CFString, 1, nil)
        else { return result(false) }
        CGImageDestinationAddImage(dest, image, nil)
        result(CGImageDestinationFinalize(dest))
      case "pickImportSources":  // gallery + button: images and folders in one panel
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.image, .folder]
        panel.prompt = "导入"
        panel.message = "选择图片或文件夹，文件夹里的图片（含子文件夹）会自动识别"
        panel.beginSheetModal(for: self) { response in
          result(response == .OK ? panel.urls.map { $0.path } : [])
        }
      case "revealInFinder":
        if let path = call.arguments as? String {
          NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
        }
        result(nil)
      case "computeFocus":
        guard let path = (call.arguments as? [String: Any])?["path"] as? String else {
          return result(FlutterError(code: "args", message: nil, details: nil))
        }
        DispatchQueue.global(qos: .userInitiated).async {
          let out = FocusAnalyzer.compute(path: path)
          DispatchQueue.main.async { result(out) }
        }
      case "makeDerivatives":
        guard let args = call.arguments as? [String: Any] else {
          return result(FlutterError(code: "args", message: nil, details: nil))
        }
        DispatchQueue.global(qos: .userInitiated).async {
          let out = ImageDerivatives.make(args)
          DispatchQueue.main.async { result(out) }
        }
      case "freeSpace":  // content packs: room for a download (bytes, the volume of `path`)
        let path = (call.arguments as? String) ?? NSHomeDirectory()
        let values = try? URL(fileURLWithPath: path).resourceValues(
          forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        result(values?.volumeAvailableCapacityForImportantUsage.map { Int($0) })
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    let nc = NotificationCenter.default
    nc.addObserver(
      forName: NSWindow.willEnterFullScreenNotification, object: self, queue: .main
    ) { [weak self] _ in self?.channel?.invokeMethod("fullScreen", arguments: true) }
    nc.addObserver(
      forName: NSWindow.didExitFullScreenNotification, object: self, queue: .main
    ) { [weak self] _ in self?.channel?.invokeMethod("fullScreen", arguments: false) }
    for name in [NSWindow.didResizeNotification, NSWindow.didEnterFullScreenNotification,
                 NSWindow.didExitFullScreenNotification] {
      nc.addObserver(forName: name, object: self, queue: .main) { [weak self] _ in
        self?.wallToolbar?.updateSpacers(animated: false)
      }
    }
    NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
      object: nil, queue: .main
    ) { [weak self] _ in
      guard let self else { return }
      self.channel?.invokeMethod("state", arguments: self.stateMap())
    }
  }

  /// System pop-up menu under a Flutter control (settings plan §7.2). The
  /// checked item lines up with the control, as NSPopUpButton does. Answers
  /// the chosen id, or nil when dismissed. `anchor` is the control's rect
  /// in Flutter logical coordinates (top-left origin of the content view).
  private func showMenu(items: [[String: Any]], anchor: [Double], result: @escaping FlutterResult) {
    guard let content = contentView, anchor.count == 4 else { return result(nil) }
    let picker = MenuPicker()
    let menu = MenuPicker.build(items, target: picker, action: #selector(MenuPicker.pick(_:)))
    let checked = menu.items.first { $0.state == .on }
    // Top-left of the checked item's row, centred on the 32 pt control
    // (menu rows are about 22 pt high); x leaves room for the check column.
    let topY = anchor[1] + (anchor[3] - 22) / 2
    let x = anchor[0] - 10
    let y = content.isFlipped ? topY : content.bounds.height - topY
    menu.popUp(positioning: checked, at: NSPoint(x: x, y: y), in: content)
    // The item's action runs as tracking ends; answer after it.
    DispatchQueue.main.async { result(picker.picked) }
  }

  private func reveal() {
    guard !revealed else { return }
    revealed = true
    alphaValue = 1
  }

  /// Opaque wall colour from the palette; deferred while the glass is up.
  func applyWallColor(_ color: NSColor) {
    wallColor = color
    guard glassView == nil else { return }
    backgroundColor = color
    flutterController?.backgroundColor = color
  }

  /// Launch glass (§4.3, §4.4): a transparent window and Flutter view over
  /// an NSVisualEffectView that blurs the desktop. Off again: opaque
  /// palette colour, effect view removed.
  private func setLaunchGlass(_ on: Bool, dark: Bool) {
    guard let content = contentView, let frame = content.superview else { return }
    if on {
      if glassView == nil {
        let v = NSVisualEffectView(frame: frame.bounds)
        v.autoresizingMask = [.width, .height]
        v.material = .underWindowBackground
        v.blendingMode = .behindWindow
        v.state = .active
        frame.addSubview(v, positioned: .below, relativeTo: content)
        glassView = v
      }
      glassView?.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
      isOpaque = false
      backgroundColor = .clear
      flutterController?.backgroundColor = .clear
    } else {
      glassView?.removeFromSuperview()
      glassView = nil
      isOpaque = true
      backgroundColor = wallColor
      flutterController?.backgroundColor = wallColor
    }
  }

  /// Fullscreen: the toolbar auto-hides with the menu bar and returns when
  /// the pointer reaches the top edge (native counterpart of plan §5.1's
  /// idle fade).
  func window(
    _ window: NSWindow,
    willUseFullScreenPresentationOptions proposedOptions: NSApplication.PresentationOptions = []
  ) -> NSApplication.PresentationOptions {
    proposedOptions.union([.fullScreen, .autoHideMenuBar, .autoHideToolbar])
  }

  private func stateMap() -> [String: Any] {
    let ws = NSWorkspace.shared
    return [
      "cornerRadius": readCornerRadius(),
      "fullScreen": styleMask.contains(.fullScreen),
      "reduceTransparency": ws.accessibilityDisplayShouldReduceTransparency,
      "increaseContrast": ws.accessibilityDisplayShouldIncreaseContrast,
      "nativeGlass": GlassViewFactory.available,
    ]
  }

  /// Reads the private `_cornerRadius` (plan §2.3). Personal builds only; if
  /// this ever ships through the Mac App Store replace it with a constant.
  private func readCornerRadius() -> Double {
    let sel = NSSelectorFromString("_cornerRadius")
    guard responds(to: sel), let v = value(forKey: "_cornerRadius") as? NSNumber,
      v.doubleValue > 0, v.doubleValue < 64
    else { return 16 }
    return v.doubleValue
  }
}

/// `dayart/glass` platform views (settings plan §7.1, plan A): a bare
/// NSGlassEffectView under a Flutter control. Text, icons and clicks stay in
/// Flutter, so the view never takes mouse events. Creation parameters:
/// `radius` (corner radius, pt) and `dark` (theme brightness, which can
/// differ from the system appearance).
final class GlassViewFactory: NSObject, FlutterPlatformViewFactory {
  static var available: Bool {
    if #available(macOS 26.0, *) { return true }
    return false
  }

  func create(withViewIdentifier viewId: Int64, arguments args: Any?) -> NSView {
    let a = args as? [String: Any] ?? [:]
    return GlassHostView(
      radius: CGFloat(a["radius"] as? Double ?? 16), dark: a["dark"] as? Bool ?? false,
      inset: CGFloat(a["inset"] as? Double ?? 0))
  }

  func createArgsCodec() -> (NSObjectProtocol & FlutterMessageCodec)? {
    FlutterStandardMessageCodec.sharedInstance()
  }
}

final class GlassHostView: NSView {
  private static let all = NSHashTable<GlassHostView>.weakObjects()

  private let inset: CGFloat
  private var glass: NSView?

  /// `inset`: Dart makes this view larger than the capsule on every side so
  /// the glass rim and shadow are not clipped at the view edge; the glass
  /// itself sits that far in, exactly on the Flutter capsule.
  init(radius: CGFloat, dark: Bool, inset: CGFloat) {
    self.inset = inset
    super.init(frame: .zero)
    appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    wantsLayer = true
    layer?.masksToBounds = false
    if #available(macOS 26.0, *) {
      let glass = NSGlassEffectView(frame: bounds)
      glass.cornerRadius = radius
      addSubview(glass)
      self.glass = glass
    }
    Self.all.add(self)
  }

  override func layout() {
    super.layout()
    glass?.frame = bounds.insetBy(dx: inset, dy: inset)
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    glass?.frame = bounds.insetBy(dx: inset, dy: inset)
  }

  required init?(coder: NSCoder) { fatalError("not used") }

  /// Clicks fall through to the Flutter view.
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// Window-space frames (top-left origin) of every live glass view.
  static func debugFrames(in content: NSView?) -> [[Double]] {
    guard let content else { return [] }
    return all.allObjects.compactMap { v in
      guard v.window != nil else { return nil }
      let r = v.convert(v.bounds.insetBy(dx: v.inset, dy: v.inset), to: content)
      let top = content.isFlipped ? r.minY : content.bounds.height - r.maxY
      return [r.minX, top, r.width, r.height].map(Double.init)
    }
  }
}

/// Builds system menus from Dart entries `{id, title, checked, enabled,
/// symbol, separator}` (toolbar "more" menu and `showMenu`) and records the
/// chosen id.
final class MenuPicker: NSObject {
  private(set) var picked: String?

  @objc func pick(_ sender: NSMenuItem) { picked = sender.representedObject as? String }

  static func build(_ entries: [[String: Any]], target: AnyObject, action: Selector) -> NSMenu {
    let menu = NSMenu()
    menu.autoenablesItems = false
    for entry in entries {
      if entry["separator"] as? Bool == true {
        menu.addItem(.separator())
        continue
      }
      let mi = NSMenuItem(title: entry["title"] as? String ?? "", action: action, keyEquivalent: "")
      mi.target = target
      mi.representedObject = entry["id"] as? String
      mi.isEnabled = entry["enabled"] as? Bool ?? true
      mi.state = entry["checked"] as? Bool == true ? .on : .off
      if let symbol = entry["symbol"] as? String {
        mi.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
      }
      menu.addItem(mi)
    }
    return menu
  }
}

/// Subject data for the intro layout (intro plan §1.2). Same definitions as
/// design-refs/tools/saliency.swift `gridStats` and intro-shared.js `focus`:
/// the image is drawn at 192 × 192 (aspect not kept), 6 × 6 px per cell.
///
/// - saliency: Vision attention heatmap, 4 × 4 bilinear samples per cell,
///   divided by the grid maximum
/// - luminance: mean relative luminance Y
/// - busyness: L* standard deviation / 100 + mean L* gradient / 100
/// - rgb: mean sRGB per cell
/// - faces: confidence ≥ 0.5, top-left origin, clipped to 0–1 (Dart filters)
enum FocusAnalyzer {
  static let n = 32
  static let side = n * 6

  static func compute(path: String) -> [String: Any] {
    let started = Date()
    let url = URL(fileURLWithPath: path)
    let opts: [CFString: Any] = [kCGImageSourceShouldCache: false]
    guard let src = CGImageSourceCreateWithURL(url as CFURL, opts as CFDictionary),
      let img = CGImageSourceCreateImageAtIndex(src, 0, nil)
    else { return ["error": "unreadable"] }

    let attention = VNGenerateAttentionBasedSaliencyImageRequest()
    let faces = VNDetectFaceRectanglesRequest()
    do {
      try VNImageRequestHandler(cgImage: img, options: [:]).perform([attention, faces])
    } catch {
      return ["error": "vision: \(error.localizedDescription)"]
    }
    guard let heat = attention.results?.first?.pixelBuffer else { return ["error": "no saliency"] }
    var out = gridStats(img)
    out["saliency"] = resample(heat)
    out["faces"] = (faces.results ?? []).map { f -> [String: Double] in
      let r = f.boundingBox  // origin bottom-left → top-left
      return ["x": r.minX, "y": 1 - r.maxY, "w": r.width, "h": r.height, "c": Double(f.confidence)]
    }
    out["source"] = "vision"
    out["w"] = img.width
    out["h"] = img.height
    out["ms"] = Date().timeIntervalSince(started) * 1000
    return out
  }

  private static func resample(_ pb: CVPixelBuffer) -> [Double] {
    CVPixelBufferLockBaseAddress(pb, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
    let w = CVPixelBufferGetWidth(pb), h = CVPixelBufferGetHeight(pb)
    let bpr = CVPixelBufferGetBytesPerRow(pb)
    let base = CVPixelBufferGetBaseAddress(pb)!
    var d = [Double](repeating: 0, count: w * h)
    var mx = 0.0
    for y in 0..<h {
      let row = base.advanced(by: y * bpr).assumingMemoryBound(to: Float32.self)
      for x in 0..<w {
        d[y * w + x] = Double(row[x])
        mx = max(mx, d[y * w + x])
      }
    }
    if mx > 0 { d = d.map { $0 / mx } }  // as stored by saliency.swift
    func at(_ x: Int, _ y: Int) -> Double { d[y * w + x] }
    var g = [Double](repeating: 0, count: n * n)
    for gy in 0..<n {
      for gx in 0..<n {
        var s = 0.0
        for sy in 0..<4 {
          for sx in 0..<4 {
            let x = ((Double(gx) + (Double(sx) + 0.5) / 4) / Double(n)) * Double(w) - 0.5
            let y = ((Double(gy) + (Double(sy) + 0.5) / 4) / Double(n)) * Double(h) - 0.5
            let x0 = min(max(Int(floor(x)), 0), w - 1), y0 = min(max(Int(floor(y)), 0), h - 1)
            let x1 = min(w - 1, x0 + 1), y1 = min(h - 1, y0 + 1)
            let fx = min(max(x - Double(x0), 0), 1), fy = min(max(y - Double(y0), 0), 1)
            s += at(x0, y0) * (1 - fx) * (1 - fy) + at(x1, y0) * fx * (1 - fy)
              + at(x0, y1) * (1 - fx) * fy + at(x1, y1) * fx * fy
          }
        }
        g[gy * n + gx] = s / 16
      }
    }
    let gmax = g.max() ?? 0
    return gmax > 0 ? g.map { $0 / gmax } : g
  }

  private static func lin(_ c: Double) -> Double {
    c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
  }

  /// L* of an sRGB colour (0–1 channels).
  private static func lstar(_ y: Double) -> Double {
    let f = y > 0.008856 ? cbrt(y) : 7.787 * y + 16 / 116
    return 116 * f - 16
  }

  private static func gridStats(_ img: CGImage) -> [String: Any] {
    let S = side
    var px = [UInt8](repeating: 0, count: S * S * 4)
    guard
      let ctx = CGContext(
        data: &px, width: S, height: S, bitsPerComponent: 8, bytesPerRow: S * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return [:] }
    ctx.interpolationQuality = .high
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: S, height: S))  // row 0 = top of the image

    var Y = [Double](repeating: 0, count: S * S)
    var L = [Double](repeating: 0, count: S * S)
    for i in 0..<(S * S) {
      let r = lin(Double(px[i * 4]) / 255), g = lin(Double(px[i * 4 + 1]) / 255),
        b = lin(Double(px[i * 4 + 2]) / 255)
      Y[i] = 0.2126 * r + 0.7152 * g + 0.0722 * b
      L[i] = lstar(Y[i])
    }
    var lum = [Double](), busy = [Double](), rgb = [Int]()
    for gy in 0..<n {
      for gx in 0..<n {
        var sy = 0.0, sl = 0.0, sl2 = 0.0, se = 0.0
        var sr = 0, sg = 0, sb = 0
        for y in (gy * 6)..<(gy * 6 + 6) {
          for x in (gx * 6)..<(gx * 6 + 6) {
            let i = y * S + x
            sy += Y[i]
            sl += L[i]
            sl2 += L[i] * L[i]
            sr += Int(px[i * 4]); sg += Int(px[i * 4 + 1]); sb += Int(px[i * 4 + 2])
            let xr = min(S - 1, x + 1), yd = min(S - 1, y + 1)
            se += abs(L[y * S + xr] - L[i]) + abs(L[yd * S + x] - L[i])
          }
        }
        let m = 36.0, mean = sl / m
        lum.append(sy / m)
        busy.append(sqrt(max(0, sl2 / m - mean * mean)) / 100 + se / m / 100)
        rgb.append(contentsOf: [sr / 36, sg / 36, sb / 36])
      }
    }
    return ["luminance": lum, "busyness": busy, "rgb": rgb]
  }
}

/// Thumbnail + reading image generation with ImageIO. Handles HEIC, TIFF and
/// EXIF orientation natively.
enum ImageDerivatives {
  static func make(_ args: [String: Any]) -> [String: Any] {
    guard let src = args["src"] as? String,
      let thumbPath = args["thumb"] as? String,
      let readPath = args["read"] as? String
    else { return ["error": "bad arguments"] }
    let thumbMax = (args["thumbMax"] as? Int) ?? 600
    let readMax = (args["readMax"] as? Int) ?? 2400

    let url = URL(fileURLWithPath: src)
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
      CGImageSourceGetCount(source) > 0,
      let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
      var w = props[kCGImagePropertyPixelWidth] as? Int,
      var h = props[kCGImagePropertyPixelHeight] as? Int
    else { return ["error": "unreadable"] }

    // Orientations 5–8 swap width and height.
    if let o = props[kCGImagePropertyOrientation] as? Int, o >= 5 { swap(&w, &h) }
    let longEdge = max(w, h)

    guard let read = thumbnail(source, max: min(readMax, longEdge)),
      let thumb = thumbnail(source, max: min(thumbMax, longEdge)),
      write(read, to: readPath), write(thumb, to: thumbPath)
    else { return ["error": "encode failed"] }

    return [
      "width": w, "height": h,
      "readWidth": read.width, "readHeight": read.height,
      "thumbWidth": thumb.width, "thumbHeight": thumb.height,
    ]
  }

  private static func thumbnail(_ source: CGImageSource, max: Int) -> CGImage? {
    let opts: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: max,
      kCGImageSourceShouldCacheImmediately: true,
    ]
    return CGImageSourceCreateThumbnailAtIndex(source, 0, opts as CFDictionary)
  }

  private static func write(_ image: CGImage, to path: String) -> Bool {
    let url = URL(fileURLWithPath: path)
    try? FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    guard
      let dest = CGImageDestinationCreateWithURL(
        url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
    else { return false }
    CGImageDestinationAddImage(
      dest, image, [kCGImageDestinationLossyCompressionQuality: 0.88] as CFDictionary)
    return CGImageDestinationFinalize(dest)
  }
}

/// Native wall toolbar (plan §5.2, Mac: NSToolbar; macOS 27 renders the
/// items as Liquid Glass). Dart owns the state: it sends a spec with
/// `toolbar.apply`, and every click comes back as `toolbarAction`.
///
/// Layout: [sidebar] · [lead spacer] [back | ‹ date ›] ⟷ [− zoom +] [♡ ⤢] [info …] [trail spacer]
/// The spacers keep the wall's groups over the wall rather than over the
/// sidebar / info pane (Set A: no glass over the side panes' content).
final class DayArtToolbar: NSObject, NSToolbarDelegate {
  enum ID: String {
    case sidebar, leadSpacer, back, backTitle, prev, date, next
    case zoomOut, zoom, zoomIn, favorite, fullScreen, info, more, trailSpacer
    // Image-only items in an uninterrupted run share one glass capsule, so
    // text labels are drawn as template images; `.space` splits capsules.
    var id: NSToolbarItem.Identifier { .init(rawValue) }
  }

  let toolbar = NSToolbar(identifier: "DayArtWallToolbar")
  private weak var window: NSWindow?
  private let send: (String, Any?) -> Void
  private var items: [ID: NSToolbarItem] = [:]
  private let leadView = NSView()
  private let trailView = NSView()
  private lazy var leadWidth = leadView.widthAnchor.constraint(equalToConstant: 0)
  private lazy var trailWidth = trailView.widthAnchor.constraint(equalToConstant: 0)
  private var spec: [String: Any] = [:]
  private var accent = NSColor.systemRed
  private var correction: DispatchWorkItem?
  private var lastLeadMinX: CGFloat = 150  // estimate; replaced by measurement
  private var lastRightPadding: CGFloat = 4

  /// Seconds over which the toolbar fades in the next time it turns
  /// visible (intro exit, launch glass); 0 shows it at once.
  var pendingFade: Double = 0
  private var lastFadeView = "none"

  init(window: NSWindow, send: @escaping (String, Any?) -> Void) {
    self.window = window
    self.send = send
    super.init()
    for v in [leadView, trailView] {
      v.translatesAutoresizingMaskIntoConstraints = false
      v.heightAnchor.constraint(equalToConstant: 1).isActive = true
    }
    leadWidth.isActive = true
    trailWidth.isActive = true
    toolbar.delegate = self
    toolbar.displayMode = .iconOnly
    toolbar.allowsUserCustomization = false
    toolbar.showsBaselineSeparator = false
    window.toolbar = toolbar
    window.toolbarStyle = .unified
    // Hidden until Dart sends the first spec (keeps it off the intro).
    toolbar.isVisible = false
  }

  // MARK: NSToolbarDelegate

  private var order: [NSToolbarItem.Identifier] {
    [
      ID.sidebar.id, .space, ID.leadSpacer.id, ID.back.id, ID.backTitle.id, ID.prev.id, ID.date.id,
      ID.next.id,
      .flexibleSpace,
      ID.zoomOut.id, ID.zoom.id, ID.zoomIn.id, .space,
      ID.favorite.id, ID.fullScreen.id, .space,
      ID.info.id, ID.more.id, ID.trailSpacer.id,
    ]
  }

  func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { order }
  func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { order }

  func toolbar(
    _ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
    willBeInsertedIntoToolbar flag: Bool
  ) -> NSToolbarItem? {
    guard let id = ID(rawValue: itemIdentifier.rawValue) else { return nil }
    let item: NSToolbarItem
    switch id {
    case .leadSpacer, .trailSpacer:
      item = NSToolbarItem(itemIdentifier: itemIdentifier)
      item.view = id == .leadSpacer ? leadView : trailView
      item.isBordered = false
      item.label = ""
    case .sidebar: item = button(id, symbol: "sidebar.left", tip: "切换侧栏  ⌃⌘S")
    case .back: item = button(id, symbol: "chevron.backward", tip: "返回")
    case .backTitle: item = button(id, tip: "返回")
    case .prev: item = button(id, symbol: "chevron.left", tip: "前一天  ⌘←")
    case .date: item = button(id, tip: "选择日期")
    case .next: item = button(id, symbol: "chevron.right", tip: "后一天  ⌘→")
    case .zoomOut: item = button(id, symbol: "minus", tip: "缩小  ⌘−")
    case .zoom: item = button(id, tip: "适合 / 100%  ⌘0")
    case .zoomIn: item = button(id, symbol: "plus", tip: "放大  ⌘+")
    case .favorite: item = button(id, symbol: "heart", tip: "收藏  ⌘D")
    case .fullScreen:
      item = button(id, symbol: "arrow.up.left.and.arrow.down.right", tip: "全屏  ⌃⌘F")
    case .info: item = button(id, symbol: "sidebar.right", tip: "切换介绍栏  ⌥⌘I")
    case .more: item = button(id, symbol: "ellipsis", tip: "更多")
    }
    items[id] = item
    return item
  }

  /// Text rendered as a template image so it joins the neighbouring icon
  /// buttons in one glass capsule and takes the system's glass tint.
  private static func textImage(_ text: String, mono: Bool = false) -> NSImage {
    let font =
      mono
      ? NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
      : NSFont.systemFont(ofSize: 13, weight: .medium)
    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.black]
    let str = text as NSString
    let size = str.size(withAttributes: attrs)
    let minWidth: CGFloat = mono ? 40 : 0
    let w = max(ceil(size.width) + 8, minWidth)
    let img = NSImage(size: NSSize(width: w, height: ceil(size.height)), flipped: false) { rect in
      str.draw(at: NSPoint(x: (rect.width - size.width) / 2, y: 0), withAttributes: attrs)
      return true
    }
    img.isTemplate = true
    img.accessibilityDescription = text
    return img
  }

  private func setText(_ id: ID, _ text: String, mono: Bool = false) {
    guard let item = items[id], item.label != text || item.image == nil else { return }
    item.image = Self.textImage(text, mono: mono)
    item.label = text
  }

  private func button(_ id: ID, symbol: String? = nil, title: String? = nil, tip: String)
    -> NSToolbarItem
  {
    let item = NSToolbarItem(itemIdentifier: id.id)
    if let symbol { item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tip) }
    if let title { item.title = title }
    item.label = tip
    item.toolTip = tip
    item.isBordered = true
    item.autovalidates = false
    item.target = self
    item.action = #selector(tap(_:))
    return item
  }

  @objc private func tap(_ sender: NSToolbarItem) {
    guard let id = ID(rawValue: sender.itemIdentifier.rawValue) else { return }
    switch id {
    case .date: send("toolbarAction", ["action": "date", "anchor": clickAnchor()])
    case .backTitle: send("toolbarAction", ["action": "back"])
    case .more: showMoreMenu()
    default: send("toolbarAction", ["action": id.rawValue])
    }
  }

  // MARK: Spec from Dart

  func apply(_ s: [String: Any]) {
    let previous = spec
    spec = s
    guard let window else { return }

    let visible = s["visible"] as? Bool ?? true
    let appearing = visible && !toolbar.isVisible
    toolbar.isVisible = visible
    if appearing, pendingFade > 0 {
      fadeIn(pendingFade)
      pendingFade = 0
    }
    let dark = s["dark"] as? Bool ?? false
    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    if let argb = s["accent"] as? Int { accent = Self.color(argb) }
    if let bg = s["background"] as? Int {
      if let main = window as? MainFlutterWindow {
        main.applyWallColor(Self.color(bg))
      } else {
        window.backgroundColor = Self.color(bg)
      }
    }

    let mode = s["mode"] as? String ?? "page"
    let viewer = mode != "page"
    for id in [ID.back, .backTitle] { hide(id, mode != "opened") }
    for id in [ID.prev, .date, .next] { hide(id, mode != "today") }
    for id in [ID.zoomOut, .zoom, .zoomIn, .favorite, .fullScreen, .info, .more] {
      hide(id, !viewer)
    }

    setText(.date, s["dateLabel"] as? String ?? "")
    items[.prev]?.isEnabled = s["canPrev"] as? Bool ?? false
    items[.next]?.isEnabled = s["canNext"] as? Bool ?? false
    setText(.backTitle, s["backLabel"] as? String ?? "画廊")
    setText(.zoom, s["zoomLabel"] as? String ?? "适合", mono: true)
    items[.zoomOut]?.isEnabled = s["canZoomOut"] as? Bool ?? false
    items[.zoomIn]?.isEnabled = s["canZoomIn"] as? Bool ?? false
    items[.info]?.isEnabled = viewer

    let fav = s["favorite"] as? Bool ?? false
    if let item = items[.favorite] {
      let config = NSImage.SymbolConfiguration(paletteColors: [accent])
      item.image = NSImage(
        systemSymbolName: fav ? "heart.fill" : "heart", accessibilityDescription: "收藏")?
        .withSymbolConfiguration(config)
      item.toolTip = fav ? "取消收藏  ⌘D" : "收藏  ⌘D"
    }
    let fs = s["fullScreen"] as? Bool ?? false
    items[.fullScreen]?.image = NSImage(
      systemSymbolName: fs ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
      accessibilityDescription: "全屏")
    items[.fullScreen]?.toolTip = fs ? "退出全屏  ⌃⌘F" : "全屏  ⌃⌘F"
    items[.sidebar]?.toolTip = (s["sidebarExpanded"] as? Bool ?? true) ? "收起侧栏  ⌃⌘S" : "显示侧栏  ⌃⌘S"
    items[.info]?.toolTip = (s["infoExpanded"] as? Bool ?? true) ? "收起介绍  ⌥⌘I" : "显示介绍  ⌥⌘I"

    let animate =
      (previous["leadingX"] as? Double) != (s["leadingX"] as? Double)
      || (previous["trailingInset"] as? Double) != (s["trailingInset"] as? Double)
    updateSpacers(animated: animate && !previous.isEmpty)
    // AppKit animates its own relayout when items are shown or hidden, so
    // frames read now can be mid-animation. Correct once it has settled.
    scheduleCorrection()
  }

  /// S8: NSToolbar has no alpha of its own. Fade the view that hosts its
  /// items (found by class name in the title bar); the traffic lights stay.
  /// Without it the toolbar simply appears (plan §5.3).
  private func fadeIn(_ seconds: Double) {
    guard let frame = window?.contentView?.superview,
      let view = Self.find(in: frame, where: { String(describing: type(of: $0)).contains("NSToolbarView") })
    else {
      lastFadeView = "not found"
      return
    }
    lastFadeView = String(describing: type(of: view))
    view.alphaValue = 0
    NSAnimationContext.runAnimationGroup { ctx in
      ctx.duration = seconds
      ctx.timingFunction = CAMediaTimingFunction(name: .linear)
      view.animator().alphaValue = 1
    }
  }

  private static func find(in root: NSView, where match: (NSView) -> Bool) -> NSView? {
    for v in root.subviews {
      if match(v) { return v }
      if let hit = find(in: v, where: match) { return hit }
    }
    return nil
  }

  private func hide(_ id: ID, _ hidden: Bool) {
    guard let item = items[id] else { return }
    if #available(macOS 15.0, *) {
      item.isHidden = hidden
    } else {
      item.isEnabled = !hidden
    }
  }

  /// Sizes the spacers so the wall's groups start at `leadingX` and end at
  /// `trailingInset` + 16 from the right edge (window points).
  func updateSpacers(animated: Bool) {
    guard let window, toolbar.isVisible else { return }
    window.layoutIfNeeded()
    // Measured on macOS 27.2: distance from a spacer to the adjacent capsule.
    let leadGap: CGFloat = 4
    let trailGap: CGFloat = 6
    let leadingX = CGFloat(spec["leadingX"] as? Double ?? 0)
    let trailingInset = CGFloat(spec["trailingInset"] as? Double ?? 0)

    // A hidden spacer cannot be measured; fall back to the last measured
    // position and let the correction pass refine it.
    var lead: CGFloat = 0
    if leadingX > 0 {
      if leadView.window != nil { lastLeadMinX = leadView.convert(NSPoint.zero, to: nil).x }
      lead = max(0, leadingX - lastLeadMinX - leadGap)
    }
    var trail: CGFloat = 0
    if trailingInset > 0 {
      if trailView.window != nil {
        let maxX = trailView.convert(NSPoint(x: trailView.bounds.width, y: 0), to: nil).x
        lastRightPadding = window.frame.width - maxX
      }
      trail = max(0, trailingInset + 16 - lastRightPadding - trailGap)
    }
    let unhiding = (lead >= 1 && leadView.window == nil) || (trail >= 1 && trailView.window == nil)
    if lead >= 1, leadView.window == nil { leadView.setFrameSize(NSSize(width: lead, height: 1)) }
    if trail >= 1, trailView.window == nil { trailView.setFrameSize(NSSize(width: trail, height: 1)) }

    // A zero-width view item still gets a ~36 pt slot: hide it instead.
    if lead < 1 { leadWidth.constant = 0; leadView.setFrameSize(.zero) }
    if trail < 1 { trailWidth.constant = 0; trailView.setFrameSize(.zero) }
    hide(.leadSpacer, lead < 1)
    hide(.trailSpacer, trail < 1)

    NSAnimationContext.runAnimationGroup({ ctx in
      ctx.duration = animated ? 0.28 : 0
      ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.215, 0.61, 0.355, 1)  // easeOutCubic
      ctx.allowsImplicitAnimation = true
      if abs(leadWidth.constant - lead) > 0.5 { leadWidth.animator().constant = lead }
      if abs(trailWidth.constant - trail) > 0.5 { trailWidth.animator().constant = trail }
      window.layoutIfNeeded()
    }, completionHandler: { [weak self] in
      guard let self else { return }
      self.reinsertIfStale(.leadSpacer, view: self.leadView, width: self.leadWidth.constant)
      self.reinsertIfStale(.trailSpacer, view: self.trailView, width: self.trailWidth.constant)
    })
    if unhiding { scheduleCorrection() }
  }

  private func scheduleCorrection() {
    correction?.cancel()
    let work = DispatchWorkItem { [weak self] in self?.updateSpacers(animated: true) }
    correction = work
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
  }

  /// The toolbar caches a view item's size. After a window resize (which
  /// can also push a wide spacer into overflow) it may keep laying out with
  /// the old width. If the spacer's on-screen width disagrees with its
  /// constraint, re-insert the item so AppKit measures it again.
  private func reinsertIfStale(_ id: ID, view: NSView, width: CGFloat) {
    guard width >= 1 else { return }  // hidden, nothing to measure
    let visible = toolbar.visibleItems?.contains(where: { $0.itemIdentifier == id.id }) ?? false
    let shown = view.superview?.frame.width ?? -1
    guard !visible || abs(shown - width) > 1,
      let index = toolbar.items.firstIndex(where: { $0.itemIdentifier == id.id })
    else { return }
    // Off-screen views are not laid out; AppKit sizes the item from the
    // view's frame, so bring the frame in line with the constraint first.
    view.setFrameSize(NSSize(width: width, height: 1))
    toolbar.removeItem(at: index)
    toolbar.insertItem(withItemIdentifier: id.id, at: index)
  }

  func debugInfo() -> [String: Any] {
    func frame(_ v: NSView) -> [Double] {
      let r = v.convert(v.bounds, to: nil)
      return [r.minX, r.width, r.minY, r.height].map(Double.init)
    }
    return [
      "lead": frame(leadView), "leadConst": Double(leadWidth.constant),
      "trail": frame(trailView), "trailConst": Double(trailWidth.constant),
      "window": Double(window?.frame.width ?? 0),
      "leadSuper": leadView.superview.map { frame($0) } ?? [],
      "trailSuper": trailView.superview.map { frame($0) } ?? [],
      "fadeView": lastFadeView,
    ]
  }

  // MARK: Popovers

  /// Anchor under the click, in Flutter logical coordinates (top-left origin).
  private func clickAnchor() -> [String: Double] {
    guard let window, let content = window.contentView else { return [:] }
    let loc = window.mouseLocationOutsideOfEventStream
    let titlebar = content.bounds.height - window.contentLayoutRect.height
    return ["x": Double(loc.x) - 60, "y": 0, "w": 120, "h": Double(max(titlebar, 44))]
  }

  private func showMoreMenu() {
    guard let window, let content = window.contentView else { return }
    let menu = MenuPicker.build(
      spec["moreItems"] as? [[String: Any]] ?? [], target: self, action: #selector(moreItem(_:)))
    var loc = content.convert(window.mouseLocationOutsideOfEventStream, from: nil)
    loc.y -= 12
    menu.popUp(positioning: nil, at: loc, in: content)
  }

  @objc private func moreItem(_ sender: NSMenuItem) {
    guard let id = sender.representedObject as? String else { return }
    send("toolbarAction", ["action": "more:\(id)"])
  }

  private static func color(_ argb: Int) -> NSColor {
    NSColor(
      srgbRed: CGFloat((argb >> 16) & 0xFF) / 255, green: CGFloat((argb >> 8) & 0xFF) / 255,
      blue: CGFloat(argb & 0xFF) / 255, alpha: CGFloat((argb >> 24) & 0xFF) / 255)
  }
}
