import CoreGraphics
import CryptoKit
import Foundation
import OSLog
import simd

#if canImport(SwiftUI)
  import SwiftUI
#endif
#if canImport(UIKit)
  import UIKit
#elseif canImport(AppKit)
  import AppKit
#endif

#if DEBUG
  private let shaderColorDiagnosticsLogger = Logger(
    subsystem: "FoilShaders",
    category: "ShaderColor"
  )
#endif

/// A normalized RGBA color passed to Metal shader uniforms.
///
/// Component values use the `0...1` range. String literals and string parsing accept
/// CSS-style hex, `rgb()`/`rgba()`, and `hsl()`/`hsla()` values and normalize them to
/// the same component range. Invalid string literals fall back to neutral gray; use
/// `ShaderColor(value)` with a `String`-typed value when you need to detect parse
/// failures.
public struct ShaderColor: Equatable, Hashable, Sendable, Codable, ExpressibleByStringLiteral {
  /// Red channel in the `0...1` range.
  public var red: Float
  /// Green channel in the `0...1` range.
  public var green: Float
  /// Blue channel in the `0...1` range.
  public var blue: Float
  /// Alpha channel in the `0...1` range, where `0` is transparent and `1` is opaque.
  public var alpha: Float

  /// Creates a color from normalized RGBA components.
  ///
  /// - Parameters:
  ///   - red: Red channel in the `0...1` range.
  ///   - green: Green channel in the `0...1` range.
  ///   - blue: Blue channel in the `0...1` range.
  ///   - alpha: Alpha channel in the `0...1` range.
  public init(red: Float, green: Float, blue: Float, alpha: Float = 1) {
    self.red = red
    self.green = green
    self.blue = blue
    self.alpha = alpha
  }

  /// Creates a color from a normalized RGBA vector.
  ///
  /// - Parameter rgba: Components in red, green, blue, alpha order, each using `0...1`.
  public init(_ rgba: SIMD4<Float>) {
    self.init(red: rgba.x, green: rgba.y, blue: rgba.z, alpha: rgba.w)
  }

  /// Creates a color by converting a Core Graphics color to sRGB RGBA components.
  ///
  /// Returns `nil` when Core Graphics cannot convert the color, such as for some
  /// pattern-backed colors.
  ///
  /// - Parameter cgColor: A Core Graphics color to convert to sRGB.
  public init?(_ cgColor: CGColor) {
    let srgbColorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    guard
      let color = cgColor.converted(to: srgbColorSpace, intent: .defaultIntent, options: nil),
      let components = color.components,
      color.numberOfComponents >= 4
    else {
      return nil
    }

    self.init(
      red: Float(components[0]).clamped01,
      green: Float(components[1]).clamped01,
      blue: Float(components[2]).clamped01,
      alpha: Float(components[3]).clamped01
    )
  }

  /// Creates a color from a CSS-style color string literal.
  ///
  /// Invalid strings fall back to neutral gray because string-literal initialization cannot
  /// fail. Use `ShaderColor(value)` with a `String`-typed value when parsing user input
  /// or other values that need validation.
  public init(stringLiteral value: String) {
    if let color = ShaderColor(value) {
      self = color
    } else {
      #if DEBUG
        shaderColorDiagnosticsLogger.warning(
          "Invalid ShaderColor string literal \(value, privacy: .public); using neutral gray. Use ShaderColor(_:) to validate input."
        )
      #endif
      self = ShaderColor(red: 0.5, green: 0.5, blue: 0.5)
    }
  }

  /// Creates a color from a CSS-style color string.
  ///
  /// Supported formats include `#rgb`, `#rgba`, `#rrggbb`, `#rrggbbaa`, `rgb()`,
  /// `rgba()`, `hsl()`, and `hsla()`. Returns `nil` for unparseable `String` values.
  public init?(_ value: String) {
    let text = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if let color = Self.parseHex(text) ?? Self.parseRGB(text) ?? Self.parseHSL(text) {
      self = color
    } else {
      return nil
    }
  }

  /// The normalized RGBA components as a SIMD vector.
  public var rgba: SIMD4<Float> {
    SIMD4(red, green, blue, alpha)
  }

  /// A lowercased hex string representation in `#rrggbb` or `#rrggbbaa` form.
  public var hexString: String {
    let r = Int((red.clamped01 * 255).rounded())
    let g = Int((green.clamped01 * 255).rounded())
    let b = Int((blue.clamped01 * 255).rounded())
    let a = Int((alpha.clamped01 * 255).rounded())
    if a == 255 {
      return String(format: "#%02x%02x%02x", r, g, b)
    }
    return String(format: "#%02x%02x%02x%02x", r, g, b, a)
  }

  /// Fully transparent black.
  public static let clear = ShaderColor(red: 0, green: 0, blue: 0, alpha: 0)
  /// Opaque black.
  public static let black = ShaderColor(red: 0, green: 0, blue: 0, alpha: 1)
  /// Opaque white.
  public static let white = ShaderColor(red: 1, green: 1, blue: 1, alpha: 1)

  private static func parseHex(_ text: String) -> ShaderColor? {
    guard text.hasPrefix("#") else { return nil }
    let hex = String(text.dropFirst())
    let expanded: String
    switch hex.count {
    case 3:
      expanded = hex.map { "\($0)\($0)" }.joined()
    case 4:
      expanded = hex.map { "\($0)\($0)" }.joined()
    case 6, 8:
      expanded = hex
    default:
      return nil
    }

    guard let value = UInt32(expanded, radix: 16) else { return nil }
    if expanded.count == 6 {
      return ShaderColor(
        red: Float((value >> 16) & 0xff) / 255,
        green: Float((value >> 8) & 0xff) / 255,
        blue: Float(value & 0xff) / 255
      )
    }
    return ShaderColor(
      red: Float((value >> 24) & 0xff) / 255,
      green: Float((value >> 16) & 0xff) / 255,
      blue: Float((value >> 8) & 0xff) / 255,
      alpha: Float(value & 0xff) / 255
    )
  }

  private static func parseRGB(_ text: String) -> ShaderColor? {
    guard text.hasPrefix("rgb(") || text.hasPrefix("rgba(") else { return nil }
    let values = cssFunctionValues(text)
    guard values.count >= 3 else { return nil }
    let r = component(values[0])
    let g = component(values[1])
    let b = component(values[2])
    let a = values.count >= 4 ? alphaComponent(values[3]) : 1
    return ShaderColor(red: r, green: g, blue: b, alpha: a)
  }

  private static func parseHSL(_ text: String) -> ShaderColor? {
    guard text.hasPrefix("hsl(") || text.hasPrefix("hsla(") else { return nil }
    let values = cssFunctionValues(text)
    guard values.count >= 3 else { return nil }
    let h = (Float(values[0].replacingOccurrences(of: "deg", with: "")) ?? 0) / 360
    let s = percent(values[1])
    let l = percent(values[2])
    let a = values.count >= 4 ? alphaComponent(values[3]) : 1

    if s == 0 {
      return ShaderColor(red: l, green: l, blue: l, alpha: a)
    }

    let q = l < 0.5 ? l * (1 + s) : l + s - l * s
    let p = 2 * l - q
    return ShaderColor(
      red: hueToRGB(p: p, q: q, t: h + 1 / 3),
      green: hueToRGB(p: p, q: q, t: h),
      blue: hueToRGB(p: p, q: q, t: h - 1 / 3),
      alpha: a
    )
  }

  private static func cssFunctionValues(_ text: String) -> [String] {
    guard let open = text.firstIndex(of: "("), let close = text.lastIndex(of: ")"), open < close
    else {
      return []
    }
    return text[text.index(after: open)..<close]
      .replacingOccurrences(of: "/", with: " ")
      .split { $0 == "," || $0 == " " || $0 == "\t" || $0 == "\n" }
      .map(String.init)
  }

  private static func component(_ value: String) -> Float {
    if value.hasSuffix("%") {
      return percent(value)
    }
    return ((Float(value) ?? 0) / 255).clamped01
  }

  private static func percent(_ value: String) -> Float {
    let stripped = value.replacingOccurrences(of: "%", with: "")
    return ((Float(stripped) ?? 0) / 100).clamped01
  }

  private static func alphaComponent(_ value: String) -> Float {
    value.hasSuffix("%") ? percent(value) : (Float(value) ?? 1).clamped01
  }

  private static func hueToRGB(p: Float, q: Float, t raw: Float) -> Float {
    var t = raw
    if t < 0 { t += 1 }
    if t > 1 { t -= 1 }
    if t < 1 / 6 { return p + (q - p) * 6 * t }
    if t < 1 / 2 { return q }
    if t < 2 / 3 { return p + (q - p) * (2 / 3 - t) * 6 }
    return p
  }
}

#if canImport(SwiftUI)
  extension ShaderColor {
    /// Creates a color by resolving a SwiftUI color in the supplied environment.
    ///
    /// Use this initializer from a SwiftUI view body when the source color may be
    /// dynamic, such as an asset-catalog color with light and dark variants.
    ///
    /// - Parameters:
    ///   - color: A SwiftUI color to resolve.
    ///   - environment: The SwiftUI environment used for dynamic color resolution.
    @available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *)
    public init(_ color: Color, in environment: EnvironmentValues) {
      let resolved = color.resolve(in: environment)
      self.init(
        red: resolved.red.clamped01,
        green: resolved.green.clamped01,
        blue: resolved.blue.clamped01,
        alpha: resolved.opacity.clamped01
      )
    }

    /// Creates a color from a SwiftUI color using the platform color bridge.
    ///
    /// Returns `nil` when the platform bridge cannot expose sRGB RGBA components.
    /// Prefer ``init(_:in:)`` inside SwiftUI view bodies on newer OS versions when
    /// the source color is dynamic.
    ///
    /// - Parameter color: A SwiftUI color to convert.
    public init?(_ color: Color) {
      #if canImport(UIKit)
        self.init(UIColor(color))
      #elseif canImport(AppKit)
        self.init(NSColor(color))
      #else
        guard let cgColor = color.cgColor else { return nil }
        self.init(cgColor)
      #endif
    }
  }
#endif

#if canImport(UIKit)
  extension ShaderColor {
    /// Creates a color from a UIKit color by reading sRGB RGBA components.
    ///
    /// Dynamic colors are resolved with UIKit's current trait collection. Use
    /// `color.resolvedColor(with:)` first when a specific trait collection is needed.
    ///
    /// - Parameter color: A UIKit color to convert.
    public init?(_ color: UIColor) {
      let resolved = color.resolvedColor(with: UITraitCollection.current)
      var red: CGFloat = 0
      var green: CGFloat = 0
      var blue: CGFloat = 0
      var alpha: CGFloat = 0
      guard resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else {
        return nil
      }
      self.init(
        red: Float(red).clamped01,
        green: Float(green).clamped01,
        blue: Float(blue).clamped01,
        alpha: Float(alpha).clamped01
      )
    }
  }
#elseif canImport(AppKit)
  extension ShaderColor {
    /// Creates a color from an AppKit color by converting it to sRGB RGBA components.
    ///
    /// Returns `nil` when AppKit cannot convert the color to the sRGB color space.
    ///
    /// - Parameter color: An AppKit color to convert.
    public init?(_ color: NSColor) {
      guard let resolved = color.usingColorSpace(.sRGB) else {
        return nil
      }
      self.init(
        red: Float(resolved.redComponent).clamped01,
        green: Float(resolved.greenComponent).clamped01,
        blue: Float(resolved.blueComponent).clamped01,
        alpha: Float(resolved.alphaComponent).clamped01
      )
    }
  }
#endif

/// A source image descriptor for shaders that sample image input.
///
/// `CGImage` values compare by a deterministic pixel fingerprint when possible,
/// with a per-value fallback identity only if fingerprinting fails.
/// Create runtime `CGImage` descriptors once and reuse them, such as from view
/// state or a model, instead of constructing them inline in a SwiftUI `body`.
public struct ShaderImage: Equatable, Hashable, @unchecked Sendable, Codable {
  enum Storage: Equatable, Hashable {
    case cgImage(CGImage, ImageFingerprint)
    case url(URL)
    case bundledResource(BundleResource)

    static func == (lhs: Storage, rhs: Storage) -> Bool {
      switch (lhs, rhs) {
      case (.cgImage(_, let a), .cgImage(_, let b)):
        return a == b
      case (.url(let a), .url(let b)):
        return a == b
      case (.bundledResource(let a), .bundledResource(let b)):
        return a == b
      default:
        return false
      }
    }

    func hash(into hasher: inout Hasher) {
      switch self {
      case .cgImage(_, let fingerprint):
        hasher.combine(0)
        hasher.combine(fingerprint)
      case .url(let url):
        hasher.combine(1)
        hasher.combine(url)
      case .bundledResource(let resource):
        hasher.combine(2)
        hasher.combine(resource)
      }
    }
  }

  struct BundleResource: Equatable, Hashable {
    var name: String
    var fileExtension: String
    var bundle: Bundle

    static func == (lhs: BundleResource, rhs: BundleResource) -> Bool {
      lhs.name == rhs.name
        && lhs.fileExtension == rhs.fileExtension
        && lhs.bundle.bundleIdentifier == rhs.bundle.bundleIdentifier
        && lhs.bundle.bundleURL.standardizedFileURL == rhs.bundle.bundleURL.standardizedFileURL
    }

    func hash(into hasher: inout Hasher) {
      hasher.combine(name)
      hasher.combine(fileExtension)
      hasher.combine(bundle.bundleIdentifier)
      hasher.combine(bundle.bundleURL.standardizedFileURL)
    }
  }

  struct ImageFingerprint: Equatable, Hashable {
    var width: Int
    var height: Int
    var digest: [UInt8]?
    var fallbackID: UUID?
  }

  private final class ImageFingerprintBox {
    let fingerprint: ImageFingerprint

    init(_ fingerprint: ImageFingerprint) {
      self.fingerprint = fingerprint
    }
  }

  private final class ImageFingerprintCache: @unchecked Sendable {
    private let lock = NSLock()
    private let fingerprints = NSMapTable<CGImage, ImageFingerprintBox>(
      keyOptions: [.weakMemory, .objectPointerPersonality],
      valueOptions: .strongMemory
    )
    private var hits = 0
    private var misses = 0

    func fingerprint(for image: CGImage) -> ImageFingerprint {
      lock.lock()
      if let cached = fingerprints.object(forKey: image) {
        hits += 1
        lock.unlock()
        return cached.fingerprint
      }
      misses += 1
      lock.unlock()

      let fingerprint =
        ShaderImage.makeFingerprint(for: image)
        ?? ImageFingerprint(
          width: image.width,
          height: image.height,
          digest: nil,
          fallbackID: UUID()
        )

      lock.lock()
      if let cached = fingerprints.object(forKey: image) {
        hits += 1
        lock.unlock()
        return cached.fingerprint
      }
      fingerprints.setObject(ImageFingerprintBox(fingerprint), forKey: image)
      lock.unlock()
      return fingerprint
    }

    func resetForTesting() {
      lock.lock()
      fingerprints.removeAllObjects()
      hits = 0
      misses = 0
      lock.unlock()
    }

    var statsForTesting: (hits: Int, misses: Int) {
      lock.lock()
      let stats = (hits: hits, misses: misses)
      lock.unlock()
      return stats
    }
  }

  private static let imageFingerprintCache = ImageFingerprintCache()

  let storage: Storage

  /// Creates a runtime image descriptor from a `CGImage`.
  ///
  /// The first descriptor for a `CGImage` instance computes a pixel fingerprint
  /// synchronously. Subsequent descriptors for the same `CGImage` instance reuse
  /// a cached fingerprint, but callers should still store and reuse the returned
  /// `ShaderImage` when possible.
  public static func cgImage(_ image: CGImage) -> ShaderImage {
    ShaderImage(
      storage: .cgImage(
        image,
        imageFingerprintCache.fingerprint(for: image)
      )
    )
  }

  static func _resetCGImageFingerprintCacheForTesting() {
    imageFingerprintCache.resetForTesting()
  }

  static var _cgImageFingerprintCacheStatsForTesting: (hits: Int, misses: Int) {
    imageFingerprintCache.statsForTesting
  }

  public static func url(_ url: URL) -> ShaderImage {
    ShaderImage(storage: .url(url))
  }

  public static func bundledResource(
    name: String, extension fileExtension: String, bundle: Bundle = .main
  ) -> ShaderImage {
    ShaderImage(
      storage: .bundledResource(
        BundleResource(name: name, fileExtension: fileExtension, bundle: bundle)))
  }

  private init(storage: Storage) {
    self.storage = storage
  }

  private static func makeFingerprint(for image: CGImage) -> ImageFingerprint? {
    let width = image.width
    let height = image.height
    guard width > 0, height > 0 else { return nil }

    let pixelProduct = width.multipliedReportingOverflow(by: height)
    guard !pixelProduct.overflow, pixelProduct.partialValue <= Int.max / 4 else { return nil }
    let pixelCount = pixelProduct.partialValue
    var rgba = [UInt8](repeating: 0, count: pixelCount * 4)
    let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
      .union(.byteOrder32Big)
    guard
      let context = CGContext(
        data: &rgba,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: bitmapInfo.rawValue
      )
    else {
      return nil
    }

    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

    var hasher = SHA256()
    withUnsafeBytes(of: width.bigEndian) { hasher.update(bufferPointer: $0) }
    withUnsafeBytes(of: height.bigEndian) { hasher.update(bufferPointer: $0) }
    hasher.update(data: Data(rgba))
    return ImageFingerprint(
      width: width,
      height: height,
      digest: Array(hasher.finalize()),
      fallbackID: nil
    )
  }

  private enum CodingKeys: String, CodingKey {
    case type
    case url
    case name
    case fileExtension
    case bundleIdentifier
    case bundleURL
  }

  private enum ImageType: String, Codable {
    case url
    case bundleResource
    case remoteURL
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let type = try container.decode(ImageType.self, forKey: .type)
    switch type {
    case .url, .remoteURL:
      self = .url(try container.decode(URL.self, forKey: .url))
    case .bundleResource:
      let bundleIdentifier = try container.decodeIfPresent(String.self, forKey: .bundleIdentifier)
      let bundleURL = try container.decodeIfPresent(URL.self, forKey: .bundleURL)
      guard
        let bundle =
          bundleIdentifier.flatMap(Bundle.init(identifier:))
          ?? bundleURL.flatMap(Bundle.init(url:))
      else {
        throw DecodingError.dataCorrupted(
          DecodingError.Context(
            codingPath: container.codingPath,
            debugDescription:
              "Unable to resolve ShaderImage bundled resource bundle from encoded bundleIdentifier \(bundleIdentifier ?? "nil") or bundleURL \(bundleURL?.absoluteString ?? "nil")."
          )
        )
      }
      self = .bundledResource(
        name: try container.decode(String.self, forKey: .name),
        extension: try container.decode(String.self, forKey: .fileExtension),
        bundle: bundle
      )
    }
  }

  public func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    switch storage {
    case .cgImage:
      throw EncodingError.invalidValue(
        self,
        EncodingError.Context(
          codingPath: encoder.codingPath,
          debugDescription:
            "ShaderImage.cgImage is a runtime image handle and cannot be encoded. Use a URL or bundled resource image descriptor for Codable configurations."
        )
      )
    case .url(let url):
      try container.encode(ImageType.url, forKey: .type)
      try container.encode(url, forKey: .url)
    case .bundledResource(let resource):
      try container.encode(ImageType.bundleResource, forKey: .type)
      try container.encode(resource.name, forKey: .name)
      try container.encode(resource.fileExtension, forKey: .fileExtension)
      try container.encodeIfPresent(resource.bundle.bundleIdentifier, forKey: .bundleIdentifier)
      try container.encode(resource.bundle.bundleURL, forKey: .bundleURL)
    }
  }
}

/// Resolution controls for the Metal backing texture used by a shader view.
///
/// Use these options to keep output sharp while preventing extremely large
/// drawable textures. SwiftUI view size comes from caller-owned layout
/// modifiers, such as `frame(width:height:)`.
public struct ShaderRenderOptions: Equatable, Hashable, Sendable, Codable {
  /// Default maximum rendered pixel count, equal to four 1080p frames.
  public static let defaultMaxPixelCount = 1920 * 1080 * 4

  /// Minimum backing-store scale relative to the view size. Typical values are `1...3`.
  public var minPixelRatio: Float
  /// Maximum rendered pixel count before the renderer lowers the effective pixel ratio.
  public var maxPixelCount: Int

  /// Default render options: `minPixelRatio` `2` and ``defaultMaxPixelCount``.
  public static let `default` = ShaderRenderOptions()

  /// Creates render resolution controls.
  ///
  /// - Parameters:
  ///   - minPixelRatio: Minimum backing-store scale relative to the view size.
  ///     Values in `1...3` are typical; the default is `2`.
  ///   - maxPixelCount: Maximum rendered pixel count before the renderer lowers
  ///     the effective pixel ratio.
  public init(
    minPixelRatio: Float = 2,
    maxPixelCount: Int = ShaderRenderOptions.defaultMaxPixelCount
  ) {
    self.minPixelRatio = minPixelRatio
    self.maxPixelCount = maxPixelCount
  }
}

public struct ShaderPreset<Params: Equatable & Sendable>: Equatable, Identifiable, Sendable {
  public var name: String
  public var params: Params
  public var sizing: ShaderSizingParams
  public var motion: ShaderMotionParams
  public var renderOptions: ShaderRenderOptions
  public var image: ShaderImage?
  public var id: String { name }

  public init(
    name: String,
    params: Params,
    sizing: ShaderSizingParams = .defaultPatternSizing,
    motion: ShaderMotionParams = ShaderMotionParams(),
    renderOptions: ShaderRenderOptions = .default,
    image: ShaderImage? = nil
  ) {
    self.name = name
    self.params = params
    self.sizing = sizing
    self.motion = motion
    self.renderOptions = renderOptions
    self.image = image
  }
}

extension ShaderPreset: Codable where Params: Codable {}
extension ShaderPreset: Hashable where Params: Hashable {}

public enum DotGridShape: Float, CaseIterable, Equatable, Hashable, Sendable, Codable {
  case circle = 0
  case diamond = 1
  case square = 2
  case triangle = 3
}

public enum DitheringShape: Float, CaseIterable, Equatable, Hashable, Sendable, Codable {
  case simplex = 1
  case warp = 2
  case dots = 3
  case wave = 4
  case ripple = 5
  case swirl = 6
  case sphere = 7
}

public enum DitheringType: Float, CaseIterable, Equatable, Hashable, Sendable, Codable {
  case random = 1
  case twoByTwo = 2
  case fourByFour = 3
  case eightByEight = 4
}

public enum WarpPattern: Float, CaseIterable, Equatable, Hashable, Sendable, Codable {
  case checks = 0
  case stripes = 1
  case edge = 2
}

public enum GrainGradientShape: Float, CaseIterable, Equatable, Hashable, Sendable, Codable {
  case wave = 1
  case dots = 2
  case truchet = 3
  case corners = 4
  case ripple = 5
  case blob = 6
  case sphere = 7
}

public enum PulsingBorderAspectRatio: Float, CaseIterable, Equatable, Hashable, Sendable, Codable {
  case auto = 0
  case square = 1
}

public enum HalftoneDotsType: Float, CaseIterable, Equatable, Hashable, Sendable, Codable {
  case classic = 0
  case gooey = 1
  case holes = 2
  case soft = 3
}

public enum HalftoneDotsGrid: Float, CaseIterable, Equatable, Hashable, Sendable, Codable {
  case square = 0
  case hex = 1
}

public enum HalftoneCMYKType: Float, CaseIterable, Equatable, Hashable, Sendable, Codable {
  case dots = 0
  case ink = 1
  case sharp = 2
}

public enum LiquidMetalShape: Float, CaseIterable, Equatable, Hashable, Sendable, Codable {
  case none = 0
  case circle = 1
  case daisy = 2
  case diamond = 3
  case metaballs = 4
}

public enum GlassGridShape: Float, CaseIterable, Equatable, Hashable, Sendable, Codable {
  case lines = 1
  case linesIrregular = 2
  case wave = 3
  case zigzag = 4
  case pattern = 5
}

public enum GlassDistortionShape: Float, CaseIterable, Equatable, Hashable, Sendable, Codable {
  case prism = 1
  case lens = 2
  case contour = 3
  case cascade = 4
  case flat = 5
}

public enum GemSmokeShape: Float, CaseIterable, Equatable, Hashable, Sendable, Codable {
  case none = 0
  case circle = 1
  case daisy = 2
  case diamond = 3
  case metaballs = 4
}

extension DotGridShape {
  private static let wireValues: [DotGridShape: String] = [
    .circle: "circle",
    .diamond: "diamond",
    .square: "square",
    .triangle: "triangle",
  ]

  public init(from decoder: Decoder) throws {
    self = try ShaderEnumWireCoding.decode(Self.self, from: decoder, wireValues: Self.wireValues)
  }

  public func encode(to encoder: Encoder) throws {
    try ShaderEnumWireCoding.encode(self, to: encoder, wireValues: Self.wireValues)
  }
}

extension DitheringShape {
  private static let wireValues: [DitheringShape: String] = [
    .simplex: "simplex",
    .warp: "warp",
    .dots: "dots",
    .wave: "wave",
    .ripple: "ripple",
    .swirl: "swirl",
    .sphere: "sphere",
  ]

  public init(from decoder: Decoder) throws {
    self = try ShaderEnumWireCoding.decode(Self.self, from: decoder, wireValues: Self.wireValues)
  }

  public func encode(to encoder: Encoder) throws {
    try ShaderEnumWireCoding.encode(self, to: encoder, wireValues: Self.wireValues)
  }
}

extension DitheringType {
  private static let wireValues: [DitheringType: String] = [
    .random: "random",
    .twoByTwo: "2x2",
    .fourByFour: "4x4",
    .eightByEight: "8x8",
  ]

  public init(from decoder: Decoder) throws {
    self = try ShaderEnumWireCoding.decode(Self.self, from: decoder, wireValues: Self.wireValues)
  }

  public func encode(to encoder: Encoder) throws {
    try ShaderEnumWireCoding.encode(self, to: encoder, wireValues: Self.wireValues)
  }
}

extension WarpPattern {
  private static let wireValues: [WarpPattern: String] = [
    .checks: "checks",
    .stripes: "stripes",
    .edge: "edge",
  ]

  public init(from decoder: Decoder) throws {
    self = try ShaderEnumWireCoding.decode(Self.self, from: decoder, wireValues: Self.wireValues)
  }

  public func encode(to encoder: Encoder) throws {
    try ShaderEnumWireCoding.encode(self, to: encoder, wireValues: Self.wireValues)
  }
}

extension GrainGradientShape {
  private static let wireValues: [GrainGradientShape: String] = [
    .wave: "wave",
    .dots: "dots",
    .truchet: "truchet",
    .corners: "corners",
    .ripple: "ripple",
    .blob: "blob",
    .sphere: "sphere",
  ]

  public init(from decoder: Decoder) throws {
    self = try ShaderEnumWireCoding.decode(Self.self, from: decoder, wireValues: Self.wireValues)
  }

  public func encode(to encoder: Encoder) throws {
    try ShaderEnumWireCoding.encode(self, to: encoder, wireValues: Self.wireValues)
  }
}

extension PulsingBorderAspectRatio {
  private static let wireValues: [PulsingBorderAspectRatio: String] = [
    .auto: "auto",
    .square: "square",
  ]

  public init(from decoder: Decoder) throws {
    self = try ShaderEnumWireCoding.decode(Self.self, from: decoder, wireValues: Self.wireValues)
  }

  public func encode(to encoder: Encoder) throws {
    try ShaderEnumWireCoding.encode(self, to: encoder, wireValues: Self.wireValues)
  }
}

extension HalftoneDotsType {
  private static let wireValues: [HalftoneDotsType: String] = [
    .classic: "classic",
    .gooey: "gooey",
    .holes: "holes",
    .soft: "soft",
  ]

  public init(from decoder: Decoder) throws {
    self = try ShaderEnumWireCoding.decode(Self.self, from: decoder, wireValues: Self.wireValues)
  }

  public func encode(to encoder: Encoder) throws {
    try ShaderEnumWireCoding.encode(self, to: encoder, wireValues: Self.wireValues)
  }
}

extension HalftoneDotsGrid {
  private static let wireValues: [HalftoneDotsGrid: String] = [
    .square: "square",
    .hex: "hex",
  ]

  public init(from decoder: Decoder) throws {
    self = try ShaderEnumWireCoding.decode(Self.self, from: decoder, wireValues: Self.wireValues)
  }

  public func encode(to encoder: Encoder) throws {
    try ShaderEnumWireCoding.encode(self, to: encoder, wireValues: Self.wireValues)
  }
}

extension HalftoneCMYKType {
  private static let wireValues: [HalftoneCMYKType: String] = [
    .dots: "dots",
    .ink: "ink",
    .sharp: "sharp",
  ]

  public init(from decoder: Decoder) throws {
    self = try ShaderEnumWireCoding.decode(Self.self, from: decoder, wireValues: Self.wireValues)
  }

  public func encode(to encoder: Encoder) throws {
    try ShaderEnumWireCoding.encode(self, to: encoder, wireValues: Self.wireValues)
  }
}

extension LiquidMetalShape {
  private static let wireValues: [LiquidMetalShape: String] = [
    .none: "none",
    .circle: "circle",
    .daisy: "daisy",
    .diamond: "diamond",
    .metaballs: "metaballs",
  ]

  public init(from decoder: Decoder) throws {
    self = try ShaderEnumWireCoding.decode(Self.self, from: decoder, wireValues: Self.wireValues)
  }

  public func encode(to encoder: Encoder) throws {
    try ShaderEnumWireCoding.encode(self, to: encoder, wireValues: Self.wireValues)
  }
}

extension GlassGridShape {
  private static let wireValues: [GlassGridShape: String] = [
    .lines: "lines",
    .linesIrregular: "linesIrregular",
    .wave: "wave",
    .zigzag: "zigzag",
    .pattern: "pattern",
  ]

  public init(from decoder: Decoder) throws {
    self = try ShaderEnumWireCoding.decode(Self.self, from: decoder, wireValues: Self.wireValues)
  }

  public func encode(to encoder: Encoder) throws {
    try ShaderEnumWireCoding.encode(self, to: encoder, wireValues: Self.wireValues)
  }
}

extension GlassDistortionShape {
  private static let wireValues: [GlassDistortionShape: String] = [
    .prism: "prism",
    .lens: "lens",
    .contour: "contour",
    .cascade: "cascade",
    .flat: "flat",
  ]

  public init(from decoder: Decoder) throws {
    self = try ShaderEnumWireCoding.decode(Self.self, from: decoder, wireValues: Self.wireValues)
  }

  public func encode(to encoder: Encoder) throws {
    try ShaderEnumWireCoding.encode(self, to: encoder, wireValues: Self.wireValues)
  }
}

extension GemSmokeShape {
  private static let wireValues: [GemSmokeShape: String] = [
    .none: "none",
    .circle: "circle",
    .daisy: "daisy",
    .diamond: "diamond",
    .metaballs: "metaballs",
  ]

  public init(from decoder: Decoder) throws {
    self = try ShaderEnumWireCoding.decode(Self.self, from: decoder, wireValues: Self.wireValues)
  }

  public func encode(to encoder: Encoder) throws {
    try ShaderEnumWireCoding.encode(self, to: encoder, wireValues: Self.wireValues)
  }
}

public enum ShaderParameters: Equatable, Hashable, Sendable, Codable {
  case animatedMeshGradient(AnimatedMeshGradientParams)
  case staticMeshGradient(StaticMeshGradientParams)
  case staticRadialGradient(StaticRadialGradientParams)
  case swirl(SwirlParams)
  case spiral(SpiralParams)
  case dotGrid(DotGridParams)
  case simplexNoise(SimplexNoiseParams)
  case perlinNoise(PerlinNoiseParams)
  case neuroNoise(NeuroNoiseParams)
  case waves(WavesParams)
  case dithering(DitheringParams)
  case colorPanels(ColorPanelsParams)
  case dotOrbit(DotOrbitParams)
  case godRays(GodRaysParams)
  case grainGradient(GrainGradientParams)
  case metaballs(MetaballsParams)
  case warp(WarpParams)
  case voronoi(VoronoiParams)
  case pulsingBorder(PulsingBorderParams)
  case smokeRing(SmokeRingParams)
  case imageDithering(ImageDitheringParams)
  case halftoneDots(HalftoneDotsParams)
  case halftoneCMYK(HalftoneCMYKParams)
  case heatmap(HeatmapParams)
  case liquidMetal(LiquidMetalParams)
  case paperTexture(PaperTextureParams)
  case lensDistortion(LensDistortionParams)
  case water(WaterParams)
  case flutedGlass(FlutedGlassParams)
  case gemSmoke(GemSmokeParams)

  private enum CodingKeys: String, CodingKey {
    case type
    case params
  }

  private enum ParameterType: String, Codable {
    case animatedMeshGradient
    case staticMeshGradient
    case staticRadialGradient
    case swirl
    case spiral
    case dotGrid
    case simplexNoise
    case perlinNoise
    case neuroNoise
    case waves
    case dithering
    case colorPanels
    case dotOrbit
    case godRays
    case grainGradient
    case metaballs
    case warp
    case voronoi
    case pulsingBorder
    case smokeRing
    case imageDithering
    case halftoneDots
    case halftoneCMYK
    case heatmap
    case liquidMetal
    case paperTexture
    case lensDistortion
    case water
    case flutedGlass
    case gemSmoke
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    self = try Self.decodeStable(from: container)
  }

  public func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    switch self {
    case .animatedMeshGradient(let params):
      try encode(.animatedMeshGradient, params, to: &container)
    case .staticMeshGradient(let params):
      try encode(.staticMeshGradient, params, to: &container)
    case .staticRadialGradient(let params):
      try encode(.staticRadialGradient, params, to: &container)
    case .swirl(let params):
      try encode(.swirl, params, to: &container)
    case .spiral(let params):
      try encode(.spiral, params, to: &container)
    case .dotGrid(let params):
      try encode(.dotGrid, params, to: &container)
    case .simplexNoise(let params):
      try encode(.simplexNoise, params, to: &container)
    case .perlinNoise(let params):
      try encode(.perlinNoise, params, to: &container)
    case .neuroNoise(let params):
      try encode(.neuroNoise, params, to: &container)
    case .waves(let params):
      try encode(.waves, params, to: &container)
    case .dithering(let params):
      try encode(.dithering, params, to: &container)
    case .colorPanels(let params):
      try encode(.colorPanels, params, to: &container)
    case .dotOrbit(let params):
      try encode(.dotOrbit, params, to: &container)
    case .godRays(let params):
      try encode(.godRays, params, to: &container)
    case .grainGradient(let params):
      try encode(.grainGradient, params, to: &container)
    case .metaballs(let params):
      try encode(.metaballs, params, to: &container)
    case .warp(let params):
      try encode(.warp, params, to: &container)
    case .voronoi(let params):
      try encode(.voronoi, params, to: &container)
    case .pulsingBorder(let params):
      try encode(.pulsingBorder, params, to: &container)
    case .smokeRing(let params):
      try encode(.smokeRing, params, to: &container)
    case .imageDithering(let params):
      try encode(.imageDithering, params, to: &container)
    case .halftoneDots(let params):
      try encode(.halftoneDots, params, to: &container)
    case .halftoneCMYK(let params):
      try encode(.halftoneCMYK, params, to: &container)
    case .heatmap(let params):
      try encode(.heatmap, params, to: &container)
    case .liquidMetal(let params):
      try encode(.liquidMetal, params, to: &container)
    case .paperTexture(let params):
      try encode(.paperTexture, params, to: &container)
    case .lensDistortion(let params):
      try encode(.lensDistortion, params, to: &container)
    case .water(let params):
      try encode(.water, params, to: &container)
    case .flutedGlass(let params):
      try encode(.flutedGlass, params, to: &container)
    case .gemSmoke(let params):
      try encode(.gemSmoke, params, to: &container)
    }
  }

  public var kind: FoilShadersRenderer.ShaderKind {
    switch self {
    case .animatedMeshGradient: .animatedMeshGradient
    case .staticMeshGradient: .staticMeshGradient
    case .staticRadialGradient: .staticRadialGradient
    case .swirl: .swirl
    case .spiral: .spiral
    case .dotGrid: .dotGrid
    case .simplexNoise: .simplexNoise
    case .perlinNoise: .perlinNoise
    case .neuroNoise: .neuroNoise
    case .waves: .waves
    case .dithering: .dithering
    case .colorPanels: .colorPanels
    case .dotOrbit: .dotOrbit
    case .godRays: .godRays
    case .grainGradient: .grainGradient
    case .metaballs: .metaballs
    case .warp: .warp
    case .voronoi: .voronoi
    case .pulsingBorder: .pulsingBorder
    case .smokeRing: .smokeRing
    case .imageDithering: .imageDithering
    case .halftoneDots: .halftoneDots
    case .halftoneCMYK: .halftoneCMYK
    case .heatmap: .heatmap
    case .liquidMetal: .liquidMetal
    case .paperTexture: .paperTexture
    case .lensDistortion: .lensDistortion
    case .water: .water
    case .flutedGlass: .flutedGlass
    case .gemSmoke: .gemSmoke
    }
  }

  private func encode<Params: Encodable>(
    _ type: ParameterType,
    _ params: Params,
    to container: inout KeyedEncodingContainer<CodingKeys>
  ) throws {
    try container.encode(type, forKey: .type)
    try container.encode(params, forKey: .params)
  }

  private static func decodeStable(
    from container: KeyedDecodingContainer<CodingKeys>
  ) throws -> ShaderParameters {
    let type = try container.decode(ParameterType.self, forKey: .type)
    switch type {
    case .animatedMeshGradient:
      return try decodeStable(
        AnimatedMeshGradientParams.self, from: container,
        wrap: ShaderParameters.animatedMeshGradient)
    case .staticMeshGradient:
      return try decodeStable(
        StaticMeshGradientParams.self, from: container, wrap: ShaderParameters.staticMeshGradient)
    case .staticRadialGradient:
      return try decodeStable(
        StaticRadialGradientParams.self, from: container,
        wrap: ShaderParameters.staticRadialGradient)
    case .swirl:
      return try decodeStable(SwirlParams.self, from: container, wrap: ShaderParameters.swirl)
    case .spiral:
      return try decodeStable(SpiralParams.self, from: container, wrap: ShaderParameters.spiral)
    case .dotGrid:
      return try decodeStable(DotGridParams.self, from: container, wrap: ShaderParameters.dotGrid)
    case .simplexNoise:
      return try decodeStable(
        SimplexNoiseParams.self, from: container, wrap: ShaderParameters.simplexNoise)
    case .perlinNoise:
      return try decodeStable(
        PerlinNoiseParams.self, from: container, wrap: ShaderParameters.perlinNoise)
    case .neuroNoise:
      return try decodeStable(
        NeuroNoiseParams.self, from: container, wrap: ShaderParameters.neuroNoise)
    case .waves:
      return try decodeStable(WavesParams.self, from: container, wrap: ShaderParameters.waves)
    case .dithering:
      return try decodeStable(
        DitheringParams.self, from: container, wrap: ShaderParameters.dithering)
    case .colorPanels:
      return try decodeStable(
        ColorPanelsParams.self, from: container, wrap: ShaderParameters.colorPanels)
    case .dotOrbit:
      return try decodeStable(DotOrbitParams.self, from: container, wrap: ShaderParameters.dotOrbit)
    case .godRays:
      return try decodeStable(GodRaysParams.self, from: container, wrap: ShaderParameters.godRays)
    case .grainGradient:
      return try decodeStable(
        GrainGradientParams.self, from: container, wrap: ShaderParameters.grainGradient)
    case .metaballs:
      return try decodeStable(
        MetaballsParams.self, from: container, wrap: ShaderParameters.metaballs)
    case .warp:
      return try decodeStable(WarpParams.self, from: container, wrap: ShaderParameters.warp)
    case .voronoi:
      return try decodeStable(VoronoiParams.self, from: container, wrap: ShaderParameters.voronoi)
    case .pulsingBorder:
      return try decodeStable(
        PulsingBorderParams.self, from: container, wrap: ShaderParameters.pulsingBorder)
    case .smokeRing:
      return try decodeStable(
        SmokeRingParams.self, from: container, wrap: ShaderParameters.smokeRing)
    case .imageDithering:
      return try decodeStable(
        ImageDitheringParams.self, from: container, wrap: ShaderParameters.imageDithering)
    case .halftoneDots:
      return try decodeStable(
        HalftoneDotsParams.self, from: container, wrap: ShaderParameters.halftoneDots)
    case .halftoneCMYK:
      return try decodeStable(
        HalftoneCMYKParams.self, from: container, wrap: ShaderParameters.halftoneCMYK)
    case .heatmap:
      return try decodeStable(HeatmapParams.self, from: container, wrap: ShaderParameters.heatmap)
    case .liquidMetal:
      return try decodeStable(
        LiquidMetalParams.self, from: container, wrap: ShaderParameters.liquidMetal)
    case .paperTexture:
      return try decodeStable(
        PaperTextureParams.self, from: container, wrap: ShaderParameters.paperTexture)
    case .lensDistortion:
      return try decodeStable(
        LensDistortionParams.self, from: container, wrap: ShaderParameters.lensDistortion)
    case .water:
      return try decodeStable(WaterParams.self, from: container, wrap: ShaderParameters.water)
    case .flutedGlass:
      return try decodeStable(
        FlutedGlassParams.self, from: container, wrap: ShaderParameters.flutedGlass)
    case .gemSmoke:
      return try decodeStable(GemSmokeParams.self, from: container, wrap: ShaderParameters.gemSmoke)
    }
  }

  private static func decodeStable<Params: Decodable>(
    _: Params.Type,
    from container: KeyedDecodingContainer<CodingKeys>,
    wrap: (Params) -> ShaderParameters
  ) throws -> ShaderParameters {
    try wrap(container.decode(Params.self, forKey: .params))
  }
}

private typealias ShaderConfigurationDefaults = (
  sizing: ShaderSizingParams,
  motion: ShaderMotionParams,
  renderOptions: ShaderRenderOptions
)

extension ShaderPreset {
  fileprivate var configurationDefaults: ShaderConfigurationDefaults {
    (sizing: sizing, motion: motion, renderOptions: renderOptions)
  }
}

extension ShaderParameters {
  fileprivate var defaultConfiguration: ShaderConfigurationDefaults {
    switch self {
    case .animatedMeshGradient:
      AnimatedMeshGradientPreset.default.configurationDefaults
    case .staticMeshGradient:
      StaticMeshGradientPreset.default.configurationDefaults
    case .staticRadialGradient:
      StaticRadialGradientPreset.default.configurationDefaults
    case .swirl:
      SwirlPreset.default.configurationDefaults
    case .spiral:
      SpiralPreset.default.configurationDefaults
    case .dotGrid:
      DotGridPreset.default.configurationDefaults
    case .simplexNoise:
      SimplexNoisePreset.default.configurationDefaults
    case .perlinNoise:
      PerlinNoisePreset.default.configurationDefaults
    case .neuroNoise:
      NeuroNoisePreset.default.configurationDefaults
    case .waves:
      WavesPreset.default.configurationDefaults
    case .dithering:
      DitheringPreset.default.configurationDefaults
    case .colorPanels:
      ColorPanelsPreset.default.configurationDefaults
    case .dotOrbit:
      DotOrbitPreset.default.configurationDefaults
    case .godRays:
      GodRaysPreset.default.configurationDefaults
    case .grainGradient:
      GrainGradientPreset.default.configurationDefaults
    case .metaballs:
      MetaballsPreset.default.configurationDefaults
    case .warp:
      WarpPreset.default.configurationDefaults
    case .voronoi:
      VoronoiPreset.default.configurationDefaults
    case .pulsingBorder:
      PulsingBorderPreset.default.configurationDefaults
    case .smokeRing:
      SmokeRingPreset.default.configurationDefaults
    case .imageDithering:
      ImageDitheringPreset.default.configurationDefaults
    case .halftoneDots:
      HalftoneDotsPreset.default.configurationDefaults
    case .halftoneCMYK:
      HalftoneCMYKPreset.default.configurationDefaults
    case .heatmap:
      HeatmapPreset.default.configurationDefaults
    case .liquidMetal:
      LiquidMetalPreset.default.configurationDefaults
    case .paperTexture:
      PaperTexturePreset.default.configurationDefaults
    case .lensDistortion:
      LensDistortionPreset.default.configurationDefaults
    case .water:
      WaterPreset.default.configurationDefaults
    case .flutedGlass:
      FlutedGlassPreset.default.configurationDefaults
    case .gemSmoke:
      GemSmokePreset.default.configurationDefaults
    }
  }
}

public struct ShaderConfiguration: Equatable, Hashable, Sendable, Codable {
  public var parameters: ShaderParameters
  public var sizing: ShaderSizingParams
  public var motion: ShaderMotionParams
  public var renderOptions: ShaderRenderOptions
  public var image: ShaderImage?

  public var kind: FoilShadersRenderer.ShaderKind { parameters.kind }

  /// Creates a shader configuration.
  ///
  /// Omitted sizing, motion, and render options use the matching shader's default preset values.
  public init(
    parameters: ShaderParameters,
    sizing: ShaderSizingParams? = nil,
    motion: ShaderMotionParams? = nil,
    renderOptions: ShaderRenderOptions? = nil,
    image: ShaderImage? = nil
  ) {
    let defaults = parameters.defaultConfiguration
    self.parameters = parameters
    self.sizing = sizing ?? defaults.sizing
    self.motion = motion ?? defaults.motion
    self.renderOptions = renderOptions ?? defaults.renderOptions
    self.image = image
  }
}

extension ShaderSizingParams {
  public static let defaultObjectSizing = ShaderSizingParams(fit: .contain)
  public static let defaultPatternSizing = ShaderSizingParams(fit: .none)
}

extension Float {
  fileprivate var clamped01: Float {
    min(1, max(0, self))
  }
}
