import CoreGraphics
import Foundation
import Metal
import MetalKit

// MARK: - FoilShadersRenderer

/// Main-actor renderer for live `MTKView` presentation and offscreen image capture.
@MainActor public final class FoilShadersRenderer: NSObject {
  public enum ShaderKind: CaseIterable, Sendable {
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
  private let metalContext: FoilShadersMetalContext
  private var device: MTLDevice { metalContext.device }
  private var commandQueue: MTLCommandQueue { metalContext.commandQueue }
  private var textureLoader: MTKTextureLoader { metalContext.textureLoader }
  private var pipelineState: MTLRenderPipelineState?
  private var vertexBuffer: MTLBuffer?
  private var imageTexture: MTLTexture?
  private var heatmapImageTexture: MTLTexture?
  private var fallbackImageTexture: MTLTexture?
  private var noiseTexture: MTLTexture? { metalContext.noiseTexture }
  private var fallbackNoiseTexture: MTLTexture? { metalContext.fallbackNoiseTexture }
  private var imageAspectRatio: Float = 1.0
  private var heatmapImageAspectRatio: Float = 1.0

  // Time management (mirrors WebGL implementation)
  private var currentFrame: Float = 0.0
  private var lastRenderTime: CFTimeInterval = 0.0
  private var speed: Float = 0.0
  private var isRenderingPaused = false

  // Uniforms
  private var time: Float = 0.0
  private var resolution: SIMD2<Float> = SIMD2<Float>(0, 0)
  private var pixelRatio: Float = 1.0

  // Sizing params
  private var sizingParams: ShaderSizingParams = AnimatedMeshGradientPreset.default.sizing
  private var motionParams: ShaderMotionParams = AnimatedMeshGradientPreset.default.motion

  // Backing-store resolution controls (mirrors the web `minPixelRatio` /
  // `maxPixelCount`): raise the render scale to at least `minPixelRatio` for
  // sharper output, and cap total drawable pixels at `maxPixelCount`.
  private var renderOptions: ShaderRenderOptions = .default

  // Shader params
  private var meshGradientParams: AnimatedMeshGradientParams = AnimatedMeshGradientPreset.default
    .params
  private var staticMeshGradientParams: StaticMeshGradientParams =
    StaticMeshGradientPreset.default.params
  private var staticRadialGradientParams: StaticRadialGradientParams =
    StaticRadialGradientPreset.default.params
  private var swirlParams: SwirlParams = SwirlPreset.default.params
  private var spiralParams: SpiralParams = SpiralPreset.default.params
  private var dotGridParams: DotGridParams = DotGridPreset.default.params
  private var simplexNoiseParams: SimplexNoiseParams = SimplexNoisePreset.default.params
  private var perlinNoiseParams: PerlinNoiseParams = PerlinNoisePreset.default.params
  private var neuroNoiseParams: NeuroNoiseParams = NeuroNoisePreset.default.params
  private var wavesParams: WavesParams = WavesPreset.default.params
  private var ditheringParams: DitheringParams = DitheringPreset.default.params
  private var colorPanelsParams: ColorPanelsParams = ColorPanelsPreset.default.params
  private var dotOrbitParams: DotOrbitParams = DotOrbitPreset.default.params
  private var godRaysParams: GodRaysParams = GodRaysPreset.default.params
  private var grainGradientParams: GrainGradientParams = GrainGradientPreset.default.params
  private var metaballsParams: MetaballsParams = MetaballsPreset.default.params
  private var warpParams: WarpParams = WarpPreset.default.params
  private var voronoiParams: VoronoiParams = VoronoiPreset.default.params
  private var pulsingBorderParams: PulsingBorderParams = PulsingBorderPreset.default.params
  private var smokeRingParams: SmokeRingParams = SmokeRingPreset.default.params
  private var imageDitheringParams: ImageDitheringParams = ImageDitheringPreset.default.params
  private var halftoneDotsParams: HalftoneDotsParams = HalftoneDotsPreset.default.params
  private var halftoneCMYKParams: HalftoneCMYKParams = HalftoneCMYKPreset.default.params
  private var heatmapParams: HeatmapParams = HeatmapPreset.default.params
  private var liquidMetalParams: LiquidMetalParams = LiquidMetalPreset.default.params
  private var paperTextureParams: PaperTextureParams = PaperTexturePreset.default.params
  private var lensDistortionParams: LensDistortionParams = LensDistortionPreset.default.params
  private var waterParams: WaterParams = WaterPreset.default.params
  private var flutedGlassParams: FlutedGlassParams = FlutedGlassPreset.default.params
  private var gemSmokeParams: GemSmokeParams = GemSmokePreset.default.params
  private var activeShader: ShaderKind = .animatedMeshGradient

  private var library: MTLLibrary?

  // Last-applied configuration values, used to diff on `apply(_:)` so that
  // repeated SwiftUI updates don't reset the animation, reload the image, or
  // re-trigger network fetches. `nil` means "not yet applied".
  private var appliedImage: ShaderImage?
  private var appliedImageIsSet = false
  private var appliedFrame: Float?
  private var appliedSpeed: Float?

  // Incremented on every image request so an in-flight async (remote) load can
  // tell whether its result is still the most recent one before installing it.
  private var imageRequestID: UInt64 = 0

  // Guards against re-entrancy: `MTKView.setDrawableSize` invokes the delegate's
  // `drawableSizeWillChange` synchronously (before committing the new value), so
  // without this flag `updateDrawableSizing` would recurse forever.
  private var isUpdatingDrawableSize = false

  // Weak reference to the view to control animation
  private weak var mtkView: MTKView?
  private lazy var viewDelegate = FoilShadersRendererViewDelegate(renderer: self)

  /// Creates a renderer using the supplied Metal device.
  ///
  /// Renderers created with the same device share Metal setup resources that are safe to reuse.
  ///
  /// - Throws: `FoilShadersError.deviceError` if the device cannot create a command queue.
  public init(device: MTLDevice) throws {
    self.metalContext = try FoilShadersMetalContext.shared(for: device)
    super.init()

    setupVertexBuffer()
    setupFallbackTextures()
  }

  init(context: FoilShadersMetalContext) {
    self.metalContext = context
    super.init()

    setupVertexBuffer()
    setupFallbackTextures()
  }

  private func setupFallbackTextures() {
    if fallbackImageTexture == nil {
      fallbackImageTexture = makeSolidTexture(color: SIMD4<UInt8>(255, 255, 255, 255))
    }
  }

  private func makeSolidTexture(color: SIMD4<UInt8>) -> MTLTexture? {
    let descriptor = MTLTextureDescriptor.texture2DDescriptor(
      pixelFormat: .rgba8Unorm,
      width: 1,
      height: 1,
      mipmapped: false
    )
    descriptor.usage = [.shaderRead]
    guard let texture = device.makeTexture(descriptor: descriptor) else {
      return nil
    }
    var pixel = [color.x, color.y, color.z, color.w]
    texture.replace(
      region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: &pixel, bytesPerRow: 4)
    return texture
  }

  private func makeTexture(pixels: UnsafeRawPointer, width: Int, height: Int, mipmapped: Bool = false)
    -> MTLTexture?
  {
    let descriptor = MTLTextureDescriptor.texture2DDescriptor(
      pixelFormat: .rgba8Unorm,
      width: width,
      height: height,
      mipmapped: mipmapped
    )
    descriptor.usage = [.shaderRead]
    guard let texture = device.makeTexture(descriptor: descriptor) else {
      return nil
    }
    texture.replace(
      region: MTLRegionMake2D(0, 0, width, height),
      mipmapLevel: 0, withBytes: pixels, bytesPerRow: width * 4
    )
    if mipmapped,
      let commandBuffer = commandQueue.makeCommandBuffer(),
      let blitEncoder = commandBuffer.makeBlitCommandEncoder()
    {
      blitEncoder.generateMipmaps(for: texture)
      blitEncoder.endEncoding()
      commandBuffer.commit()
      commandBuffer.waitUntilCompleted()
    }
    return texture
  }

  private func makeHeatmapImageTexture(from image: CGImage) -> (
    texture: MTLTexture, aspectRatio: Float
  )? {
    let canvasSize = 1000
    let maxBlur = Int(floor(Double(canvasSize) * 0.15))
    let padding = Int(ceil(Double(maxBlur) * 2.5))
    let ratio = Double(image.width) / max(1.0, Double(image.height))
    var imageWidth = canvasSize
    var imageHeight = canvasSize
    if ratio > 1.0 {
      imageHeight = Int(floor(Double(canvasSize) / ratio))
    } else {
      imageWidth = Int(floor(Double(canvasSize) * ratio))
    }

    let width = imageWidth + 2 * padding
    let height = imageHeight + 2 * padding
    var rgba = [UInt8](repeating: 255, count: width * height * 4)
    guard
      let context = CGContext(
        data: &rgba,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
          .union(.byteOrder32Big).rawValue
      )
    else {
      return nil
    }

    context.interpolationQuality = .default
    context.draw(
      image,
      in: CGRect(x: padding, y: padding, width: imageWidth, height: imageHeight))

    let pixelCount = width * height
    var gray = [UInt8](repeating: 0, count: pixelCount)
    for i in 0..<pixelCount {
      let base = i * 4
      let r = Double(rgba[base])
      let g = Double(rgba[base + 1])
      let b = Double(rgba[base + 2])
      gray[i] = UInt8(max(0, min(255, Int(0.299 * r + 0.587 * g + 0.114 * b))))
    }

    let bigBlur = multiPassBlurGray(gray, width: width, height: height, radius: maxBlur, passes: 3)
    let innerBlur = multiPassBlurGray(
      gray, width: width, height: height, radius: max(1, Int((0.12 * Double(maxBlur)).rounded())),
      passes: 3)
    let contour = multiPassBlurGray(gray, width: width, height: height, radius: 5, passes: 1)

    var processed = [UInt8](repeating: 255, count: pixelCount * 4)
    for i in 0..<pixelCount {
      let base = i * 4
      processed[base] = contour[i]
      processed[base + 1] = bigBlur[i]
      processed[base + 2] = innerBlur[i]
      processed[base + 3] = 255
    }

    guard let texture = makeTexture(pixels: processed, width: width, height: height, mipmapped: true)
    else {
      return nil
    }
    return (texture, Float(width) / Float(height))
  }

  private func multiPassBlurGray(
    _ gray: [UInt8], width: Int, height: Int, radius: Int, passes: Int
  ) -> [UInt8] {
    if radius <= 0 || passes <= 1 {
      return blurGray(gray, width: width, height: height, radius: radius)
    }

    var input = gray
    var output = gray
    for _ in 0..<passes {
      output = blurGray(input, width: width, height: height, radius: radius)
      input = output
    }
    return output
  }

  private func blurGray(_ gray: [UInt8], width: Int, height: Int, radius: Int) -> [UInt8] {
    if radius <= 0 {
      return gray
    }

    var output = [UInt8](repeating: 0, count: width * height)
    var integral = [UInt32](repeating: 0, count: width * height)
    for y in 0..<height {
      var rowSum: UInt32 = 0
      for x in 0..<width {
        let index = y * width + x
        rowSum += UInt32(gray[index])
        integral[index] = rowSum + (y > 0 ? integral[index - width] : 0)
      }
    }

    for y in 0..<height {
      let y1 = max(0, y - radius)
      let y2 = min(height - 1, y + radius)
      for x in 0..<width {
        let x1 = max(0, x - radius)
        let x2 = min(width - 1, x + radius)
        let a = integral[y2 * width + x2]
        let b = x1 > 0 ? integral[y2 * width + x1 - 1] : 0
        let c = y1 > 0 ? integral[(y1 - 1) * width + x2] : 0
        let d = x1 > 0 && y1 > 0 ? integral[(y1 - 1) * width + x1 - 1] : 0
        let sum = Int(a) - Int(b) - Int(c) + Int(d)
        let area = (x2 - x1 + 1) * (y2 - y1 + 1)
        output[y * width + x] = UInt8(max(0, min(255, Int((Double(sum) / Double(area)).rounded()))))
      }
    }
    return output
  }

  private var activeImageAspectRatio: Float {
    if activeShader == .heatmap, heatmapImageTexture != nil {
      return heatmapImageAspectRatio
    }
    return imageAspectRatio
  }

  private var activeImageTexture: MTLTexture? {
    if activeShader == .heatmap {
      return heatmapImageTexture ?? imageTexture ?? fallbackImageTexture
    }
    return imageTexture ?? fallbackImageTexture
  }

  // Paper filters premultiplied texels. Multiplying after sampling causes color
  // fringes at transparent edges, particularly in the smaller mip levels.
  private func makeSourceTexture(from image: CGImage) -> MTLTexture? {
    switch image.alphaInfo {
    case .none, .noneSkipFirst, .noneSkipLast:
      return try? textureLoader.newTexture(
        cgImage: image, options: [.SRGB: false, .generateMipmaps: true])
    default:
      let width = image.width
      let height = image.height
      guard let space = CGColorSpace(name: CGColorSpace.sRGB),
        let context = CGContext(
          data: nil, width: width, height: height, bitsPerComponent: 8,
          bytesPerRow: width * 4, space: space,
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ), let pixels = context.data
      else { return nil }
      context.setBlendMode(.copy)
      context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
      return withExtendedLifetime(context) {
        makeTexture(pixels: pixels, width: width, height: height, mipmapped: true)
      }
    }
  }

  private func installImage(_ image: CGImage?) {
    guard let image else {
      imageTexture = nil
      heatmapImageTexture = nil
      imageAspectRatio = 1.0
      heatmapImageAspectRatio = 1.0
      return
    }
    imageTexture = makeSourceTexture(from: image)
    imageAspectRatio = Float(image.width) / max(1.0, Float(image.height))
    if let heatmapImage = makeHeatmapImageTexture(from: image) {
      heatmapImageTexture = heatmapImage.texture
      heatmapImageAspectRatio = heatmapImage.aspectRatio
    } else {
      heatmapImageTexture = nil
      heatmapImageAspectRatio = imageAspectRatio
    }
  }

  /// Sets or clears the source image from a `ShaderImage` descriptor.
  public func setImage(_ shaderImage: ShaderImage?) {
    // Any new image request supersedes an in-flight remote load.
    imageRequestID &+= 1
    guard let shaderImage else {
      installImage(nil)
      return
    }
    switch shaderImage.storage {
    case .cgImage(let image, _):
      installImage(image)
    case .url(let url):
      if url.isRemoteImageURL {
        loadRemoteImage(from: url, requestID: imageRequestID)
      } else {
        installImage(FoilShadersDefaultImageLoader.loadCGImage(from: url))
      }
    case .bundledResource(let resource):
      let url = resource.bundle.url(
        forResource: resource.name,
        withExtension: resource.fileExtension
      )
      installImage(url.flatMap(FoilShadersDefaultImageLoader.loadCGImage(from:)))
    }
  }

  /// Loads a remote image off the main thread and installs it once ready. If a
  /// newer image has been requested in the meantime, the stale result is dropped.
  private func loadRemoteImage(from url: URL, requestID: UInt64) {
    Task { [weak self] in
      let image = await Task.detached(priority: .userInitiated) {
        FoilShadersDefaultImageLoader.loadCGImage(from: url)
      }.value
      guard let self, self.imageRequestID == requestID else { return }
      self.installImage(image)
      // A static shader won't redraw on its own, so nudge it.
      if self.isDemandDriven {
        self.mtkView?.setNeedsDisplay(self.mtkView?.bounds ?? .zero)
      }
    }
  }

  /// Applies a new image only when it differs from the last one applied,
  /// so repeated SwiftUI updates don't re-decode or re-fetch the same image.
  private func updateImage(_ image: ShaderImage?) {
    if appliedImageIsSet && appliedImage == image { return }
    appliedImage = image
    appliedImageIsSet = true
    setImage(image)
  }

  private func setupVertexBuffer() {
    // Full-screen quad (two triangles) to match WebGL UV mapping
    let vertices: [Float] = [
      -1.0, -1.0,
      1.0, -1.0,
      -1.0, 1.0,
      -1.0, 1.0,
      1.0, -1.0,
      1.0, 1.0,
    ]
    vertexBuffer = device.makeBuffer(
      bytes: vertices, length: vertices.count * MemoryLayout<Float>.stride, options: [])
  }

  private func setupPipeline(fragmentFunctionName: String, library: MTLLibrary) throws {
    pipelineState = try metalContext.pipelineState(
      fragmentFunctionName: fragmentFunctionName,
      library: library
    )
  }

  /// Attaches the renderer to a live Metal view and starts delegate-driven drawing.
  public func attach(to view: MTKView) {
    self.mtkView = view
    view.delegate = viewDelegate
    view.device = device
    view.colorPixelFormat = .bgra8Unorm
    view.framebufferOnly = true
    view.preferredFramesPerSecond = 60
    // Transparency: match the web version, where the canvas composites its
    // (premultiplied-alpha) output over the page. The shaders emit meaningful
    // alpha (e.g. FlutedGlass's transparent colorBack, mesh-gradient fractional
    // opacity), so clear to transparent and make the layer non-opaque; otherwise
    // those regions composite onto opaque black. CAMetalLayer composites using
    // premultiplied alpha, which is exactly what the shaders output.
    view.clearColor = MTLClearColorMake(0, 0, 0, 0)
    #if os(iOS)
      view.isOpaque = false
    #endif
    (view.layer as? CAMetalLayer)?.isOpaque = false
    updateAttachedViewPlayback(wasDemandDriven: true)
  }

  private func configureMeshGradient() throws {
    try ensureLibrary()
    if let library {
      try setupPipeline(fragmentFunctionName: "mesh_gradient_fragment", library: library)
      activeShader = .animatedMeshGradient
    } else {
      throw FoilShadersError.libraryError
    }
  }

  private func configureStaticMeshGradient() throws {
    try ensureLibrary()
    if let library {
      try setupPipeline(fragmentFunctionName: "static_mesh_gradient_fragment", library: library)
      activeShader = .staticMeshGradient
    } else {
      throw FoilShadersError.libraryError
    }
  }

  private func configureStaticRadialGradient() throws {
    try ensureLibrary()
    if let library {
      try setupPipeline(fragmentFunctionName: "static_radial_gradient_fragment", library: library)
      activeShader = .staticRadialGradient
    } else {
      throw FoilShadersError.libraryError
    }
  }

  private func configureSwirl() throws {
    try ensureLibrary()
    if let library {
      try setupPipeline(fragmentFunctionName: "swirl_fragment", library: library)
      activeShader = .swirl
    } else {
      throw FoilShadersError.libraryError
    }
  }

  private func configureSpiral() throws {
    try ensureLibrary()
    if let library {
      try setupPipeline(fragmentFunctionName: "spiral_fragment", library: library)
      activeShader = .spiral
    } else {
      throw FoilShadersError.libraryError
    }
  }

  private func configureDotGrid() throws {
    try ensureLibrary()
    if let library {
      try setupPipeline(fragmentFunctionName: "dot_grid_fragment", library: library)
      activeShader = .dotGrid
    } else {
      throw FoilShadersError.libraryError
    }
  }

  private func configureSimplexNoise() throws {
    try ensureLibrary()
    if let library {
      try setupPipeline(fragmentFunctionName: "simplex_noise_fragment", library: library)
      activeShader = .simplexNoise
    } else {
      throw FoilShadersError.libraryError
    }
  }

  private func configurePerlinNoise() throws {
    try ensureLibrary()
    if let library {
      try setupPipeline(fragmentFunctionName: "perlin_noise_fragment", library: library)
      activeShader = .perlinNoise
    } else {
      throw FoilShadersError.libraryError
    }
  }

  private func configureNeuroNoise() throws {
    try ensureLibrary()
    if let library {
      try setupPipeline(fragmentFunctionName: "neuro_noise_fragment", library: library)
      activeShader = .neuroNoise
    } else {
      throw FoilShadersError.libraryError
    }
  }

  private func configureWaves() throws {
    try ensureLibrary()
    if let library {
      try setupPipeline(fragmentFunctionName: "waves_fragment", library: library)
      activeShader = .waves
    } else {
      throw FoilShadersError.libraryError
    }
  }

  private func configureDithering() throws {
    try ensureLibrary()
    if let library {
      try setupPipeline(fragmentFunctionName: "dithering_fragment", library: library)
      activeShader = .dithering
    } else {
      throw FoilShadersError.libraryError
    }
  }

  private func configureColorPanels() throws {
    try ensureLibrary()
    if let library {
      try setupPipeline(fragmentFunctionName: "color_panels_fragment", library: library)
      activeShader = .colorPanels
    } else {
      throw FoilShadersError.libraryError
    }
  }

  private func configureDotOrbit() throws {
    try ensureLibrary()
    if let library {
      try setupPipeline(fragmentFunctionName: "dot_orbit_fragment", library: library)
      activeShader = .dotOrbit
    } else {
      throw FoilShadersError.libraryError
    }
  }

  private func configureGodRays() throws {
    try ensureLibrary()
    if let library {
      try setupPipeline(fragmentFunctionName: "god_rays_fragment", library: library)
      activeShader = .godRays
    } else {
      throw FoilShadersError.libraryError
    }
  }

  private func configureGrainGradient() throws {
    try ensureLibrary()
    if let library {
      try setupPipeline(fragmentFunctionName: "grain_gradient_fragment", library: library)
      activeShader = .grainGradient
    } else {
      throw FoilShadersError.libraryError
    }
  }

  private func configureMetaballs() throws {
    try ensureLibrary()
    if let library {
      try setupPipeline(fragmentFunctionName: "metaballs_fragment", library: library)
      activeShader = .metaballs
    } else {
      throw FoilShadersError.libraryError
    }
  }

  private func configureWarp() throws {
    try ensureLibrary()
    if let library {
      try setupPipeline(fragmentFunctionName: "warp_fragment", library: library)
      activeShader = .warp
    } else {
      throw FoilShadersError.libraryError
    }
  }

  private func configureVoronoi() throws {
    try ensureLibrary()
    if let library {
      try setupPipeline(fragmentFunctionName: "voronoi_fragment", library: library)
      activeShader = .voronoi
    } else {
      throw FoilShadersError.libraryError
    }
  }

  private func configurePulsingBorder() throws {
    try ensureLibrary()
    if let library {
      try setupPipeline(fragmentFunctionName: "pulsing_border_fragment", library: library)
      activeShader = .pulsingBorder
    } else {
      throw FoilShadersError.libraryError
    }
  }

  private func configureSmokeRing() throws {
    try ensureLibrary()
    if let library {
      try setupPipeline(fragmentFunctionName: "smoke_ring_fragment", library: library)
      activeShader = .smokeRing
    } else {
      throw FoilShadersError.libraryError
    }
  }

  private func configureImageDithering() throws {
    try ensureLibrary()
    if let library {
      try setupPipeline(fragmentFunctionName: "image_dithering_fragment", library: library)
      activeShader = .imageDithering
    } else {
      throw FoilShadersError.libraryError
    }
  }

  private func configureHalftoneDots() throws {
    try ensureLibrary()
    if let library {
      try setupPipeline(fragmentFunctionName: "halftone_dots_fragment", library: library)
      activeShader = .halftoneDots
    } else {
      throw FoilShadersError.libraryError
    }
  }

  private func configureHalftoneCMYK() throws {
    try ensureLibrary()
    if let library {
      try setupPipeline(fragmentFunctionName: "halftone_cmyk_fragment", library: library)
      activeShader = .halftoneCMYK
    } else {
      throw FoilShadersError.libraryError
    }
  }

  private func configureHeatmap() throws {
    try ensureLibrary()
    if let library {
      try setupPipeline(fragmentFunctionName: "heatmap_fragment", library: library)
      activeShader = .heatmap
    } else {
      throw FoilShadersError.libraryError
    }
  }

  private func configureLiquidMetal() throws {
    try ensureLibrary()
    if let library {
      try setupPipeline(fragmentFunctionName: "liquid_metal_fragment", library: library)
      activeShader = .liquidMetal
    } else {
      throw FoilShadersError.libraryError
    }
  }

  private func configurePaperTexture() throws {
    try ensureLibrary()
    if let library {
      try setupPipeline(fragmentFunctionName: "paper_texture_fragment", library: library)
      activeShader = .paperTexture
    } else {
      throw FoilShadersError.libraryError
    }
  }

  private func configureLensDistortion() throws {
    try ensureLibrary()
    if let library {
      try setupPipeline(fragmentFunctionName: "lens_distortion_fragment", library: library)
      activeShader = .lensDistortion
    } else {
      throw FoilShadersError.libraryError
    }
  }

  private func configureWater() throws {
    try ensureLibrary()
    if let library {
      try setupPipeline(fragmentFunctionName: "water_fragment", library: library)
      activeShader = .water
    } else {
      throw FoilShadersError.libraryError
    }
  }

  private func configureFlutedGlass() throws {
    try ensureLibrary()
    if let library {
      try setupPipeline(fragmentFunctionName: "fluted_glass_fragment", library: library)
      activeShader = .flutedGlass
    } else {
      throw FoilShadersError.libraryError
    }
  }

  private func configureGemSmoke() throws {
    try ensureLibrary()
    if let library {
      try setupPipeline(fragmentFunctionName: "gem_smoke_fragment", library: library)
      activeShader = .gemSmoke
    } else {
      throw FoilShadersError.libraryError
    }
  }

  /// Selects the shader pipeline used by subsequent live draws or captures.
  ///
  /// - Throws: `FoilShadersError` when the shader library, shader functions, or Metal pipeline
  ///   cannot be loaded or compiled.
  public func configure(_ shaderKind: ShaderKind) throws {
    switch shaderKind {
    case .animatedMeshGradient: try configureMeshGradient()
    case .staticMeshGradient: try configureStaticMeshGradient()
    case .staticRadialGradient: try configureStaticRadialGradient()
    case .swirl: try configureSwirl()
    case .spiral: try configureSpiral()
    case .dotGrid: try configureDotGrid()
    case .simplexNoise: try configureSimplexNoise()
    case .perlinNoise: try configurePerlinNoise()
    case .neuroNoise: try configureNeuroNoise()
    case .waves: try configureWaves()
    case .dithering: try configureDithering()
    case .colorPanels: try configureColorPanels()
    case .dotOrbit: try configureDotOrbit()
    case .godRays: try configureGodRays()
    case .grainGradient: try configureGrainGradient()
    case .metaballs: try configureMetaballs()
    case .warp: try configureWarp()
    case .voronoi: try configureVoronoi()
    case .pulsingBorder: try configurePulsingBorder()
    case .smokeRing: try configureSmokeRing()
    case .imageDithering: try configureImageDithering()
    case .halftoneDots: try configureHalftoneDots()
    case .halftoneCMYK: try configureHalftoneCMYK()
    case .heatmap: try configureHeatmap()
    case .liquidMetal: try configureLiquidMetal()
    case .paperTexture: try configurePaperTexture()
    case .lensDistortion: try configureLensDistortion()
    case .water: try configureWater()
    case .flutedGlass: try configureFlutedGlass()
    case .gemSmoke: try configureGemSmoke()
    }
  }

  private func configureIfNeeded(_ shaderKind: ShaderKind) throws {
    if pipelineState == nil || activeShader != shaderKind {
      try configure(shaderKind)
    }
  }

  /// Configures the renderer for the supplied configuration if needed, then applies it.
  ///
  /// Use this for offscreen capture paths, or for an already-attached renderer.
  ///
  /// - Throws: `FoilShadersError` when the shader library, shader functions, or Metal pipeline
  ///   cannot be loaded or compiled.
  public func render(_ configuration: ShaderConfiguration) throws {
    try configureIfNeeded(configuration.kind)
    apply(configuration)
  }

  /// Attaches the renderer to a live Metal view, configures it if needed, then applies it.
  ///
  /// - Throws: `FoilShadersError` when the shader library, shader functions, or Metal pipeline
  ///   cannot be loaded or compiled.
  public func render(_ configuration: ShaderConfiguration, in view: MTKView) throws {
    try configureIfNeeded(configuration.kind)
    attach(to: view)
    apply(configuration)
  }

  /// Applies shader parameters, sizing, motion, render options, and image input.
  public func apply(_ configuration: ShaderConfiguration) {
    sizingParams = configuration.sizing
    motionParams = configuration.motion
    switch configuration.parameters {
    case .animatedMeshGradient(let params): meshGradientParams = params
    case .staticMeshGradient(let params): staticMeshGradientParams = params
    case .staticRadialGradient(let params): staticRadialGradientParams = params
    case .swirl(let params): swirlParams = params
    case .spiral(let params): spiralParams = params
    case .dotGrid(let params): dotGridParams = params
    case .simplexNoise(let params): simplexNoiseParams = params
    case .perlinNoise(let params): perlinNoiseParams = params
    case .neuroNoise(let params): neuroNoiseParams = params
    case .waves(let params): wavesParams = params
    case .dithering(let params): ditheringParams = params
    case .colorPanels(let params): colorPanelsParams = params
    case .dotOrbit(let params): dotOrbitParams = params
    case .godRays(let params): godRaysParams = params
    case .grainGradient(let params): grainGradientParams = params
    case .metaballs(let params): metaballsParams = params
    case .warp(let params): warpParams = params
    case .voronoi(let params): voronoiParams = params
    case .pulsingBorder(let params): pulsingBorderParams = params
    case .smokeRing(let params): smokeRingParams = params
    case .imageDithering(let params): imageDitheringParams = params
    case .halftoneDots(let params): halftoneDotsParams = params
    case .halftoneCMYK(let params): halftoneCMYKParams = params
    case .heatmap(let params): heatmapParams = params
    case .liquidMetal(let params): liquidMetalParams = params
    case .paperTexture(let params): paperTextureParams = params
    case .lensDistortion(let params): lensDistortionParams = params
    case .water(let params): waterParams = params
    case .flutedGlass(let params): flutedGlassParams = params
    case .gemSmoke(let params): gemSmokeParams = params
    }
    updateImage(configuration.image)
    // Only reset the frame / speed when the values actually change, otherwise a
    // routine SwiftUI update (e.g. an unrelated parent state change) would
    // restart the animation. Mirrors the React wrapper, which calls setFrame
    // only when the `frame` prop changes.
    if appliedFrame != configuration.motion.frame {
      appliedFrame = configuration.motion.frame
      setFrame(configuration.motion.frame)
    }
    if appliedSpeed != configuration.motion.speed {
      appliedSpeed = configuration.motion.speed
      setSpeed(configuration.motion.speed)
    }
    // Re-clamp the drawable if the resolution controls changed (e.g. a new
    // maxPixelCount), matching the reference which re-runs its resize handler.
    if renderOptions != configuration.renderOptions {
      renderOptions = configuration.renderOptions
      if let mtkView {
        updateDrawableSizing(for: mtkView)
      }
    }
  }

  private func ensureLibrary() throws {
    if library == nil {
      library = try metalContext.library()
    }
  }

  /// Pauses or resumes delegate-driven rendering for an attached live view.
  ///
  /// This does not change `ShaderMotionParams.speed`: while paused, the renderer
  /// holds the current frame and switches the attached `MTKView` to demand-driven
  /// drawing until rendering is resumed.
  public func setRenderingPaused(_ isPaused: Bool) {
    let wasDemandDriven = isDemandDriven
    isRenderingPaused = isPaused
    updateAttachedViewPlayback(wasDemandDriven: wasDemandDriven)
  }

  private var isDemandDriven: Bool {
    speed == 0.0 || isRenderingPaused
  }

  private func setSpeed(_ speed: Float) {
    let wasDemandDriven = isDemandDriven
    self.speed = speed
    updateAttachedViewPlayback(wasDemandDriven: wasDemandDriven)
  }

  private func updateAttachedViewPlayback(wasDemandDriven: Bool) {
    let shouldUseDemandDrivenDrawing = isDemandDriven
    if let mtkView {
      mtkView.enableSetNeedsDisplay = shouldUseDemandDrivenDrawing
      mtkView.isPaused = shouldUseDemandDrivenDrawing
    }
    if wasDemandDriven && !shouldUseDemandDrivenDrawing {
      lastRenderTime = CACurrentMediaTime()
    }
    if shouldUseDemandDrivenDrawing, let mtkView {
      mtkView.setNeedsDisplay(mtkView.bounds)
    }
  }

  private func setFrame(_ frame: Float) {
    self.currentFrame = frame
    self.lastRenderTime = CACurrentMediaTime()
  }

  fileprivate func drawableSizeWillChange(in view: MTKView) {
    updateDrawableSizing(for: view)
  }

  /// Sizes the view's drawable to honor `minPixelRatio` / `maxPixelCount`, then
  /// records the resulting resolution and render scale. Mirrors the reference's
  /// resize handler. `autoResizeDrawable` stays enabled, so this re-runs whenever
  /// the view's bounds or backing scale change and overrides MTKView's default
  /// native-scale drawable.
  private func updateDrawableSizing(for view: MTKView) {
    // Ignore the delegate callback triggered by our own `drawableSize` write.
    if isUpdatingDrawableSize { return }

    let pointSize = view.bounds.size
    guard pointSize.width > 0, pointSize.height > 0 else {
      // Bounds not laid out yet; fall back to whatever MTKView computed.
      let fallback = view.drawableSize
      resolution = SIMD2<Float>(Float(fallback.width), Float(fallback.height))
      pixelRatio = Float(backingScale(for: view))
      return
    }
    let nativeScale = backingScale(for: view)
    let (clamped, renderScale) = clampedDrawableSize(
      pointSize: pointSize, nativeScale: nativeScale)
    if view.drawableSize != clamped {
      isUpdatingDrawableSize = true
      view.drawableSize = clamped
      isUpdatingDrawableSize = false
    }
    resolution = SIMD2<Float>(Float(clamped.width), Float(clamped.height))
    pixelRatio = renderScale
    if isDemandDriven {
      view.setNeedsDisplay(view.bounds)
    }
  }

  private func backingScale(for view: MTKView) -> CGFloat {
    #if os(iOS)
      view.layer.contentsScale
    #else
      view.layer?.contentsScale ?? 1.0
    #endif
  }

  /// Computes the clamped drawable pixel size and the corresponding render scale
  /// (the `u_pixelRatio` uniform = drawable pixels per point).
  private func clampedDrawableSize(pointSize: CGSize, nativeScale: CGFloat) -> (
    size: CGSize, renderScale: Float
  ) {
    let pointWidth = max(1.0, Double(pointSize.width))
    let pointHeight = max(1.0, Double(pointSize.height))
    // Never downscale below the native backing scale, but reach at least minPixelRatio.
    let targetScale = max(Double(nativeScale), Double(renderOptions.minPixelRatio))
    var targetWidth = pointWidth * targetScale
    var targetHeight = pointHeight * targetScale
    // Cap the total pixel count.
    let maxPixels = Double(renderOptions.maxPixelCount)
    let targetPixels = targetWidth * targetHeight
    if maxPixels > 0, targetPixels > maxPixels {
      let downscale = (maxPixels / targetPixels).squareRoot()
      targetWidth *= downscale
      targetHeight *= downscale
    }
    let width = max(1.0, targetWidth.rounded())
    let height = max(1.0, targetHeight.rounded())
    return (CGSize(width: width, height: height), Float(width / pointWidth))
  }

  private func setRenderSize(width: Int, height: Int, pixelRatio: Float = 1) {
    resolution = SIMD2<Float>(Float(width), Float(height))
    self.pixelRatio = pixelRatio
  }

  fileprivate func draw(in view: MTKView) {
    guard let drawable = view.currentDrawable,
      let renderPassDescriptor = view.currentRenderPassDescriptor,
      let pipelineState = pipelineState,
      let vertexBuffer = vertexBuffer
    else {
      return
    }

    // Update time
    let currentTime = CACurrentMediaTime()
    if lastRenderTime > 0 {
      let dt = Float(currentTime - lastRenderTime) * 1000.0  // Convert to milliseconds
      if speed != 0.0 && !isRenderingPaused {
        currentFrame += dt * speed
      }
    } else {
      lastRenderTime = currentTime
    }
    lastRenderTime = currentTime
    time = currentFrame * 0.001  // Convert to seconds (matches WebGL implementation)

    guard let commandBuffer = commandQueue.makeCommandBuffer(),
      let renderEncoder = commandBuffer.makeRenderCommandEncoder(descriptor: renderPassDescriptor)
    else {
      return
    }

    renderEncoder.setRenderPipelineState(pipelineState)
    renderEncoder.setVertexBuffer(vertexBuffer, offset: 0, index: 0)

    var vertexUniforms = VertexUniforms(
      u_resolution: resolution,
      u_pixelRatio: pixelRatio,
      u_imageAspectRatio: activeImageAspectRatio,
      u_originX: sizingParams.originX,
      u_originY: sizingParams.originY,
      u_worldWidth: sizingParams.worldWidth,
      u_worldHeight: sizingParams.worldHeight,
      u_fit: sizingParams.fit.rawValue,
      u_scale: sizingParams.scale,
      u_rotation: sizingParams.rotation,
      u_offsetX: sizingParams.offsetX,
      u_offsetY: sizingParams.offsetY
    )
    renderEncoder.setVertexBytes(
      &vertexUniforms,
      length: MemoryLayout<VertexUniforms>.stride,
      index: 1)
    renderEncoder.setFragmentBytes(
      &vertexUniforms,
      length: MemoryLayout<VertexUniforms>.stride,
      index: 1)
    renderEncoder.setFragmentTexture(activeImageTexture, index: 0)
    renderEncoder.setFragmentTexture(noiseTexture ?? fallbackNoiseTexture, index: 1)

    switch activeShader {
    case .animatedMeshGradient:
      var meshUniforms = MeshGradientUniformsRaw(time: time, params: meshGradientParams)
      renderEncoder.setFragmentBytes(
        &meshUniforms,
        length: MemoryLayout<MeshGradientUniformsRaw>.stride,
        index: 0)
    case .staticMeshGradient:
      var staticMeshUniforms = StaticMeshGradientUniformsRaw(params: staticMeshGradientParams)
      renderEncoder.setFragmentBytes(
        &staticMeshUniforms,
        length: MemoryLayout<StaticMeshGradientUniformsRaw>.stride,
        index: 0)
    case .staticRadialGradient:
      var staticRadialUniforms = StaticRadialGradientUniformsRaw(params: staticRadialGradientParams)
      renderEncoder.setFragmentBytes(
        &staticRadialUniforms,
        length: MemoryLayout<StaticRadialGradientUniformsRaw>.stride,
        index: 0)
    case .swirl:
      var swirlUniforms = SwirlUniformsRaw(time: time, params: swirlParams)
      renderEncoder.setFragmentBytes(
        &swirlUniforms,
        length: MemoryLayout<SwirlUniformsRaw>.stride,
        index: 0)
    case .spiral:
      var spiralUniforms = SpiralUniformsRaw(time: time, params: spiralParams)
      renderEncoder.setFragmentBytes(
        &spiralUniforms,
        length: MemoryLayout<SpiralUniformsRaw>.stride,
        index: 0)
    case .dotGrid:
      var dotGridUniforms = DotGridUniformsRaw(params: dotGridParams)
      renderEncoder.setFragmentBytes(
        &dotGridUniforms,
        length: MemoryLayout<DotGridUniformsRaw>.stride,
        index: 0)
    case .simplexNoise:
      var simplexUniforms = SimplexNoiseUniformsRaw(time: time, params: simplexNoiseParams)
      renderEncoder.setFragmentBytes(
        &simplexUniforms,
        length: MemoryLayout<SimplexNoiseUniformsRaw>.stride,
        index: 0)
    case .perlinNoise:
      var perlinUniforms = PerlinNoiseUniformsRaw(time: time, params: perlinNoiseParams)
      renderEncoder.setFragmentBytes(
        &perlinUniforms,
        length: MemoryLayout<PerlinNoiseUniformsRaw>.stride,
        index: 0)
    case .neuroNoise:
      var neuroUniforms = NeuroNoiseUniformsRaw(time: time, params: neuroNoiseParams)
      renderEncoder.setFragmentBytes(
        &neuroUniforms,
        length: MemoryLayout<NeuroNoiseUniformsRaw>.stride,
        index: 0)
    case .waves:
      var wavesUniforms = WavesUniformsRaw(params: wavesParams)
      renderEncoder.setFragmentBytes(
        &wavesUniforms,
        length: MemoryLayout<WavesUniformsRaw>.stride,
        index: 0)
    case .dithering:
      var ditheringUniforms = DitheringUniformsRaw(time: time, params: ditheringParams)
      renderEncoder.setFragmentBytes(
        &ditheringUniforms,
        length: MemoryLayout<DitheringUniformsRaw>.stride,
        index: 0)
    case .colorPanels:
      var colorPanelsUniforms = ColorPanelsUniformsRaw(
        time: time, scale: sizingParams.scale, params: colorPanelsParams)
      renderEncoder.setFragmentBytes(
        &colorPanelsUniforms,
        length: MemoryLayout<ColorPanelsUniformsRaw>.stride,
        index: 0)
    case .dotOrbit:
      var dotOrbitUniforms = DotOrbitUniformsRaw(time: time, params: dotOrbitParams)
      renderEncoder.setFragmentBytes(
        &dotOrbitUniforms,
        length: MemoryLayout<DotOrbitUniformsRaw>.stride,
        index: 0)
    case .godRays:
      var godRaysUniforms = GodRaysUniformsRaw(time: time, params: godRaysParams)
      renderEncoder.setFragmentBytes(
        &godRaysUniforms,
        length: MemoryLayout<GodRaysUniformsRaw>.stride,
        index: 0)
    case .grainGradient:
      var grainGradientUniforms = GrainGradientUniformsRaw(time: time, params: grainGradientParams)
      renderEncoder.setFragmentBytes(
        &grainGradientUniforms,
        length: MemoryLayout<GrainGradientUniformsRaw>.stride,
        index: 0)
    case .metaballs:
      var metaballsUniforms = MetaballsUniformsRaw(time: time, params: metaballsParams)
      renderEncoder.setFragmentBytes(
        &metaballsUniforms,
        length: MemoryLayout<MetaballsUniformsRaw>.stride,
        index: 0)
    case .warp:
      var warpUniforms = WarpUniformsRaw(time: time, scale: sizingParams.scale, params: warpParams)
      renderEncoder.setFragmentBytes(
        &warpUniforms,
        length: MemoryLayout<WarpUniformsRaw>.stride,
        index: 0)
    case .voronoi:
      var voronoiUniforms = VoronoiUniformsRaw(
        time: time, scale: sizingParams.scale, params: voronoiParams)
      renderEncoder.setFragmentBytes(
        &voronoiUniforms,
        length: MemoryLayout<VoronoiUniformsRaw>.stride,
        index: 0)
    case .pulsingBorder:
      var pulsingBorderUniforms = PulsingBorderUniformsRaw(time: time, params: pulsingBorderParams)
      renderEncoder.setFragmentBytes(
        &pulsingBorderUniforms,
        length: MemoryLayout<PulsingBorderUniformsRaw>.stride,
        index: 0)
    case .smokeRing:
      var smokeRingUniforms = SmokeRingUniformsRaw(time: time, params: smokeRingParams)
      renderEncoder.setFragmentBytes(
        &smokeRingUniforms,
        length: MemoryLayout<SmokeRingUniformsRaw>.stride,
        index: 0)
    case .imageDithering:
      var imageDitheringUniforms = ImageDitheringUniformsRaw(params: imageDitheringParams)
      renderEncoder.setFragmentBytes(
        &imageDitheringUniforms,
        length: MemoryLayout<ImageDitheringUniformsRaw>.stride,
        index: 0)
    case .halftoneDots:
      var halftoneDotsUniforms = HalftoneDotsUniformsRaw(time: time, params: halftoneDotsParams)
      renderEncoder.setFragmentBytes(
        &halftoneDotsUniforms,
        length: MemoryLayout<HalftoneDotsUniformsRaw>.stride,
        index: 0)
    case .halftoneCMYK:
      var halftoneCMYKUniforms = HalftoneCMYKUniformsRaw(params: halftoneCMYKParams)
      renderEncoder.setFragmentBytes(
        &halftoneCMYKUniforms,
        length: MemoryLayout<HalftoneCMYKUniformsRaw>.stride,
        index: 0)
    case .heatmap:
      var heatmapUniforms = HeatmapUniformsRaw(time: time, params: heatmapParams)
      renderEncoder.setFragmentBytes(
        &heatmapUniforms,
        length: MemoryLayout<HeatmapUniformsRaw>.stride,
        index: 0)
    case .liquidMetal:
      var liquidMetalUniforms = LiquidMetalUniformsRaw(time: time, params: liquidMetalParams)
      liquidMetalUniforms.u_isImage = imageTexture == nil ? 0 : 1
      renderEncoder.setFragmentBytes(
        &liquidMetalUniforms,
        length: MemoryLayout<LiquidMetalUniformsRaw>.stride,
        index: 0)
    case .paperTexture:
      var paperTextureUniforms = PaperTextureUniformsRaw(params: paperTextureParams)
      paperTextureUniforms.u_isImage = imageTexture == nil ? 0 : 1
      renderEncoder.setFragmentBytes(
        &paperTextureUniforms,
        length: MemoryLayout<PaperTextureUniformsRaw>.stride,
        index: 0)
    case .lensDistortion:
      var lensDistortionUniforms = LensDistortionUniformsRaw(params: lensDistortionParams)
      renderEncoder.setFragmentBytes(
        &lensDistortionUniforms,
        length: MemoryLayout<LensDistortionUniformsRaw>.stride,
        index: 0)
    case .water:
      var waterUniforms = WaterUniformsRaw(time: time, params: waterParams)
      renderEncoder.setFragmentBytes(
        &waterUniforms,
        length: MemoryLayout<WaterUniformsRaw>.stride,
        index: 0)
    case .flutedGlass:
      var flutedGlassUniforms = FlutedGlassUniformsRaw(
        resolution: resolution,
        pixelRatio: pixelRatio,
        rotation: sizingParams.rotation,
        params: flutedGlassParams)
      renderEncoder.setFragmentBytes(
        &flutedGlassUniforms,
        length: MemoryLayout<FlutedGlassUniformsRaw>.stride,
        index: 0)
    case .gemSmoke:
      var gemSmokeUniforms = GemSmokeUniformsRaw(time: time, params: gemSmokeParams)
      gemSmokeUniforms.u_isImage = imageTexture == nil ? 0 : 1
      renderEncoder.setFragmentBytes(
        &gemSmokeUniforms,
        length: MemoryLayout<GemSmokeUniformsRaw>.stride,
        index: 0)
    }

    renderEncoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6)
    renderEncoder.endEncoding()

    commandBuffer.present(drawable)
    commandBuffer.commit()
  }

  /// Renders the current shader configuration offscreen at the requested pixel size.
  ///
  /// - Throws: `FoilShadersError` when capture dimensions are invalid, the renderer has not been
  ///   configured, Metal cannot allocate or encode the capture pass, or the captured pixels cannot
  ///   be converted to a `CGImage`.
  public func captureImage(width: Int, height: Int, pixelRatio: Float = 1) throws -> CGImage {
    let capture = try capturePixels(width: width, height: height, pixelRatio: pixelRatio)
    guard let image = makeImage(from: capture) else {
      throw FoilShadersError.captureImageCreationFailed
    }
    return image
  }

  func capturePixels(width: Int, height: Int, pixelRatio: Float = 1) throws -> (
    rgba: [UInt8], width: Int, height: Int
  ) {
    guard width > 0, height > 0, pixelRatio > 0, pixelRatio.isFinite else {
      throw FoilShadersError.captureInvalidSize(
        width: width,
        height: height,
        pixelRatio: pixelRatio
      )
    }
    guard width <= Int.max / height / 4 else {
      throw FoilShadersError.captureInvalidSize(
        width: width,
        height: height,
        pixelRatio: pixelRatio
      )
    }
    setRenderSize(width: width, height: height, pixelRatio: pixelRatio)
    return try captureCurrentPixels()
  }

  private func makeImage(from capture: (rgba: [UInt8], width: Int, height: Int)) -> CGImage? {
    let bytesPerRow = capture.width * 4
    guard let provider = CGDataProvider(data: Data(capture.rgba) as CFData) else { return nil }
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    // The shaders output premultiplied alpha (each composites `color.rgb *= a`),
    // so the rendered texture holds premultiplied data — hence `premultipliedLast`.
    let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
      .union(.byteOrder32Big)
    return CGImage(
      width: capture.width,
      height: capture.height,
      bitsPerComponent: 8,
      bitsPerPixel: 32,
      bytesPerRow: bytesPerRow,
      space: colorSpace,
      bitmapInfo: bitmapInfo,
      provider: provider,
      decode: nil,
      shouldInterpolate: false,
      intent: .defaultIntent
    )
  }

  /// Renders the current shader offscreen and returns the raw RGBA8 bytes
  /// (premultiplied alpha, top-down row order), exactly as produced by the
  /// fragment shader with no color management applied.
  private func captureCurrentPixels() throws -> (rgba: [UInt8], width: Int, height: Int) {
    guard let pipelineState = pipelineState,
      let vertexBuffer = vertexBuffer
    else {
      throw FoilShadersError.captureNotConfigured
    }
    let width = Int(resolution.x)
    let height = Int(resolution.y)
    if width <= 0 || height <= 0 {
      throw FoilShadersError.captureInvalidSize(
        width: width,
        height: height,
        pixelRatio: pixelRatio
      )
    }

    // The export path never runs `draw(in:)`, so compute the shader time from
    // the current frame here; otherwise captures always encode `time == 0`.
    time = currentFrame * 0.001  // seconds (matches WebGL implementation)

    let textureDescriptor = MTLTextureDescriptor.texture2DDescriptor(
      pixelFormat: .bgra8Unorm,
      width: width,
      height: height,
      mipmapped: false
    )
    textureDescriptor.usage = [.renderTarget, .shaderRead]
    guard let texture = device.makeTexture(descriptor: textureDescriptor) else {
      throw FoilShadersError.captureTextureCreationFailed(width: width, height: height)
    }

    let passDescriptor = MTLRenderPassDescriptor()
    passDescriptor.colorAttachments[0].texture = texture
    passDescriptor.colorAttachments[0].loadAction = .clear
    passDescriptor.colorAttachments[0].storeAction = .store
    passDescriptor.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)

    guard let commandBuffer = commandQueue.makeCommandBuffer(),
      let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: passDescriptor)
    else {
      throw FoilShadersError.captureCommandEncodingFailed
    }

    var vertexUniforms = VertexUniforms(
      u_resolution: resolution,
      u_pixelRatio: pixelRatio,
      u_imageAspectRatio: activeImageAspectRatio,
      u_originX: sizingParams.originX,
      u_originY: sizingParams.originY,
      u_worldWidth: sizingParams.worldWidth,
      u_worldHeight: sizingParams.worldHeight,
      u_fit: sizingParams.fit.rawValue,
      u_scale: sizingParams.scale,
      u_rotation: sizingParams.rotation,
      u_offsetX: sizingParams.offsetX,
      u_offsetY: sizingParams.offsetY
    )
    encoder.setRenderPipelineState(pipelineState)
    encoder.setVertexBuffer(vertexBuffer, offset: 0, index: 0)
    encoder.setVertexBytes(&vertexUniforms, length: MemoryLayout<VertexUniforms>.stride, index: 1)
    encoder.setFragmentBytes(&vertexUniforms, length: MemoryLayout<VertexUniforms>.stride, index: 1)
    encoder.setFragmentTexture(activeImageTexture, index: 0)
    encoder.setFragmentTexture(noiseTexture ?? fallbackNoiseTexture, index: 1)
    switch activeShader {
    case .animatedMeshGradient:
      var meshUniforms = MeshGradientUniformsRaw(time: time, params: meshGradientParams)
      encoder.setFragmentBytes(
        &meshUniforms, length: MemoryLayout<MeshGradientUniformsRaw>.stride, index: 0)
    case .staticMeshGradient:
      var staticMeshUniforms = StaticMeshGradientUniformsRaw(params: staticMeshGradientParams)
      encoder.setFragmentBytes(
        &staticMeshUniforms, length: MemoryLayout<StaticMeshGradientUniformsRaw>.stride, index: 0)
    case .staticRadialGradient:
      var staticRadialUniforms = StaticRadialGradientUniformsRaw(params: staticRadialGradientParams)
      encoder.setFragmentBytes(
        &staticRadialUniforms, length: MemoryLayout<StaticRadialGradientUniformsRaw>.stride,
        index: 0)
    case .swirl:
      var swirlUniforms = SwirlUniformsRaw(time: time, params: swirlParams)
      encoder.setFragmentBytes(
        &swirlUniforms, length: MemoryLayout<SwirlUniformsRaw>.stride, index: 0)
    case .spiral:
      var spiralUniforms = SpiralUniformsRaw(time: time, params: spiralParams)
      encoder.setFragmentBytes(
        &spiralUniforms, length: MemoryLayout<SpiralUniformsRaw>.stride, index: 0)
    case .dotGrid:
      var dotGridUniforms = DotGridUniformsRaw(params: dotGridParams)
      encoder.setFragmentBytes(
        &dotGridUniforms, length: MemoryLayout<DotGridUniformsRaw>.stride, index: 0)
    case .simplexNoise:
      var simplexUniforms = SimplexNoiseUniformsRaw(time: time, params: simplexNoiseParams)
      encoder.setFragmentBytes(
        &simplexUniforms, length: MemoryLayout<SimplexNoiseUniformsRaw>.stride, index: 0)
    case .perlinNoise:
      var perlinUniforms = PerlinNoiseUniformsRaw(time: time, params: perlinNoiseParams)
      encoder.setFragmentBytes(
        &perlinUniforms, length: MemoryLayout<PerlinNoiseUniformsRaw>.stride, index: 0)
    case .neuroNoise:
      var neuroUniforms = NeuroNoiseUniformsRaw(time: time, params: neuroNoiseParams)
      encoder.setFragmentBytes(
        &neuroUniforms, length: MemoryLayout<NeuroNoiseUniformsRaw>.stride, index: 0)
    case .waves:
      var wavesUniforms = WavesUniformsRaw(params: wavesParams)
      encoder.setFragmentBytes(
        &wavesUniforms, length: MemoryLayout<WavesUniformsRaw>.stride, index: 0)
    case .dithering:
      var ditheringUniforms = DitheringUniformsRaw(time: time, params: ditheringParams)
      encoder.setFragmentBytes(
        &ditheringUniforms, length: MemoryLayout<DitheringUniformsRaw>.stride, index: 0)
    case .colorPanels:
      var colorPanelsUniforms = ColorPanelsUniformsRaw(
        time: time, scale: sizingParams.scale, params: colorPanelsParams)
      encoder.setFragmentBytes(
        &colorPanelsUniforms, length: MemoryLayout<ColorPanelsUniformsRaw>.stride, index: 0)
    case .dotOrbit:
      var dotOrbitUniforms = DotOrbitUniformsRaw(time: time, params: dotOrbitParams)
      encoder.setFragmentBytes(
        &dotOrbitUniforms, length: MemoryLayout<DotOrbitUniformsRaw>.stride, index: 0)
    case .godRays:
      var godRaysUniforms = GodRaysUniformsRaw(time: time, params: godRaysParams)
      encoder.setFragmentBytes(
        &godRaysUniforms, length: MemoryLayout<GodRaysUniformsRaw>.stride, index: 0)
    case .grainGradient:
      var grainGradientUniforms = GrainGradientUniformsRaw(time: time, params: grainGradientParams)
      encoder.setFragmentBytes(
        &grainGradientUniforms, length: MemoryLayout<GrainGradientUniformsRaw>.stride, index: 0)
    case .metaballs:
      var metaballsUniforms = MetaballsUniformsRaw(time: time, params: metaballsParams)
      encoder.setFragmentBytes(
        &metaballsUniforms, length: MemoryLayout<MetaballsUniformsRaw>.stride, index: 0)
    case .warp:
      var warpUniforms = WarpUniformsRaw(time: time, scale: sizingParams.scale, params: warpParams)
      encoder.setFragmentBytes(
        &warpUniforms, length: MemoryLayout<WarpUniformsRaw>.stride, index: 0)
    case .voronoi:
      var voronoiUniforms = VoronoiUniformsRaw(
        time: time, scale: sizingParams.scale, params: voronoiParams)
      encoder.setFragmentBytes(
        &voronoiUniforms, length: MemoryLayout<VoronoiUniformsRaw>.stride, index: 0)
    case .pulsingBorder:
      var pulsingBorderUniforms = PulsingBorderUniformsRaw(time: time, params: pulsingBorderParams)
      encoder.setFragmentBytes(
        &pulsingBorderUniforms, length: MemoryLayout<PulsingBorderUniformsRaw>.stride, index: 0)
    case .smokeRing:
      var smokeRingUniforms = SmokeRingUniformsRaw(time: time, params: smokeRingParams)
      encoder.setFragmentBytes(
        &smokeRingUniforms, length: MemoryLayout<SmokeRingUniformsRaw>.stride, index: 0)
    case .imageDithering:
      var imageDitheringUniforms = ImageDitheringUniformsRaw(params: imageDitheringParams)
      encoder.setFragmentBytes(
        &imageDitheringUniforms, length: MemoryLayout<ImageDitheringUniformsRaw>.stride, index: 0)
    case .halftoneDots:
      var halftoneDotsUniforms = HalftoneDotsUniformsRaw(time: time, params: halftoneDotsParams)
      encoder.setFragmentBytes(
        &halftoneDotsUniforms, length: MemoryLayout<HalftoneDotsUniformsRaw>.stride, index: 0)
    case .halftoneCMYK:
      var halftoneCMYKUniforms = HalftoneCMYKUniformsRaw(params: halftoneCMYKParams)
      encoder.setFragmentBytes(
        &halftoneCMYKUniforms, length: MemoryLayout<HalftoneCMYKUniformsRaw>.stride, index: 0)
    case .heatmap:
      var heatmapUniforms = HeatmapUniformsRaw(time: time, params: heatmapParams)
      encoder.setFragmentBytes(
        &heatmapUniforms, length: MemoryLayout<HeatmapUniformsRaw>.stride, index: 0)
    case .liquidMetal:
      var liquidMetalUniforms = LiquidMetalUniformsRaw(time: time, params: liquidMetalParams)
      liquidMetalUniforms.u_isImage = imageTexture == nil ? 0 : 1
      encoder.setFragmentBytes(
        &liquidMetalUniforms, length: MemoryLayout<LiquidMetalUniformsRaw>.stride, index: 0)
    case .paperTexture:
      var paperTextureUniforms = PaperTextureUniformsRaw(params: paperTextureParams)
      paperTextureUniforms.u_isImage = imageTexture == nil ? 0 : 1
      encoder.setFragmentBytes(
        &paperTextureUniforms, length: MemoryLayout<PaperTextureUniformsRaw>.stride, index: 0)
    case .lensDistortion:
      var lensDistortionUniforms = LensDistortionUniformsRaw(params: lensDistortionParams)
      encoder.setFragmentBytes(
        &lensDistortionUniforms, length: MemoryLayout<LensDistortionUniformsRaw>.stride, index: 0)
    case .water:
      var waterUniforms = WaterUniformsRaw(time: time, params: waterParams)
      encoder.setFragmentBytes(
        &waterUniforms, length: MemoryLayout<WaterUniformsRaw>.stride, index: 0)
    case .flutedGlass:
      var flutedGlassUniforms = FlutedGlassUniformsRaw(
        resolution: resolution,
        pixelRatio: pixelRatio,
        rotation: sizingParams.rotation,
        params: flutedGlassParams)
      encoder.setFragmentBytes(
        &flutedGlassUniforms, length: MemoryLayout<FlutedGlassUniformsRaw>.stride, index: 0)
    case .gemSmoke:
      var gemSmokeUniforms = GemSmokeUniformsRaw(time: time, params: gemSmokeParams)
      gemSmokeUniforms.u_isImage = imageTexture == nil ? 0 : 1
      encoder.setFragmentBytes(
        &gemSmokeUniforms, length: MemoryLayout<GemSmokeUniformsRaw>.stride, index: 0)
    }
    encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6)
    encoder.endEncoding()

    commandBuffer.commit()
    commandBuffer.waitUntilCompleted()
    if let error = commandBuffer.error {
      throw FoilShadersError.captureCommandFailed(error)
    }

    var raw = [UInt8](repeating: 0, count: width * height * 4)
    let bytesPerRow = width * 4
    texture.getBytes(
      &raw, bytesPerRow: bytesPerRow, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
    for i in stride(from: 0, to: raw.count, by: 4) {
      let b = raw[i]
      let g = raw[i + 1]
      let r = raw[i + 2]
      let a = raw[i + 3]
      raw[i] = r
      raw[i + 1] = g
      raw[i + 2] = b
      raw[i + 3] = a
    }

    return (rgba: raw, width: width, height: height)
  }
}

private final class FoilShadersRendererViewDelegate: NSObject, MTKViewDelegate {
  weak var renderer: FoilShadersRenderer?

  init(renderer: FoilShadersRenderer) {
    self.renderer = renderer
  }

  func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
    MainActor.assumeIsolated {
      renderer?.drawableSizeWillChange(in: view)
    }
  }

  func draw(in view: MTKView) {
    MainActor.assumeIsolated {
      renderer?.draw(in: view)
    }
  }
}

extension URL {
  fileprivate var isRemoteImageURL: Bool {
    guard let scheme = scheme?.lowercased() else { return false }
    return scheme == "http" || scheme == "https"
  }
}

/// Errors thrown by the public FoilShaders renderer API.
public enum FoilShadersError: Error {
  /// The platform could not provide a default Metal device for a SwiftUI shader view.
  case deviceUnavailable

  /// A Metal command queue could not be created for the supplied device.
  case deviceError

  /// A required Metal shader function could not be found in the loaded library.
  case shaderError(String)

  /// Metal failed to create the render pipeline state.
  case pipelineError(any Error)

  /// The precompiled Metal shader library could not be found or loaded.
  case libraryError

  /// The requested capture dimensions or scale cannot produce a valid image.
  case captureInvalidSize(width: Int, height: Int, pixelRatio: Float)

  /// Capture was requested before a shader pipeline was configured.
  case captureNotConfigured

  /// Metal could not allocate the offscreen texture for image capture.
  case captureTextureCreationFailed(width: Int, height: Int)

  /// Metal could not create a command buffer or render encoder for image capture.
  case captureCommandEncodingFailed

  /// Metal failed while executing the image capture command buffer.
  case captureCommandFailed(any Error)

  /// Captured pixels could not be converted into a `CGImage`.
  case captureImageCreationFailed

  /// An unexpected underlying error escaped the renderer setup path.
  case unexpectedError(any Error)
}

extension FoilShadersError: LocalizedError {
  public var errorDescription: String? {
    switch self {
    case .deviceUnavailable:
      return "FoilShaders could not find a default Metal device."
    case .deviceError:
      return "FoilShaders could not create a Metal command queue for the supplied device."
    case .shaderError(let functionName):
      return "FoilShaders could not find the required Metal shader function '\(functionName)'."
    case .pipelineError(let error):
      return "FoilShaders could not create a Metal render pipeline: \(error.localizedDescription)"
    case .libraryError:
      return "FoilShaders could not load its precompiled Metal shader library."
    case .captureInvalidSize(let width, let height, let pixelRatio):
      return
        "FoilShaders could not capture an image with width \(width), height \(height), and pixelRatio \(pixelRatio)."
    case .captureNotConfigured:
      return "FoilShaders could not capture an image before a shader was configured."
    case .captureTextureCreationFailed(let width, let height):
      return
        "FoilShaders could not create a \(width)x\(height) Metal texture for image capture."
    case .captureCommandEncodingFailed:
      return "FoilShaders could not encode the Metal image capture pass."
    case .captureCommandFailed(let error):
      return "FoilShaders image capture failed: \(error.localizedDescription)"
    case .captureImageCreationFailed:
      return "FoilShaders captured pixels but could not create a CGImage."
    case .unexpectedError(let error):
      return "FoilShaders renderer setup failed: \(error.localizedDescription)"
    }
  }

  public var failureReason: String? {
    switch self {
    case .deviceUnavailable, .deviceError:
      return "Metal is unavailable or the supplied Metal device cannot be used for rendering."
    case .shaderError, .libraryError:
      return "The shader library could not be loaded into a renderable Metal pipeline."
    case .pipelineError:
      return "Metal rejected the render pipeline descriptor."
    case .captureInvalidSize:
      return "Capture width, height, and pixel ratio must be positive finite values."
    case .captureNotConfigured:
      return "Call render(_:) or configure(_:) before capturing an image."
    case .captureTextureCreationFailed:
      return "The requested capture is too large or incompatible with the Metal device."
    case .captureCommandEncodingFailed, .captureCommandFailed:
      return "Metal could not complete the offscreen render pass."
    case .captureImageCreationFailed:
      return "Core Graphics could not wrap the captured RGBA bytes."
    case .unexpectedError:
      return "An unexpected lower-level renderer error occurred."
    }
  }
}

extension FoilShadersError {
  static func wrapping(_ error: any Error) -> FoilShadersError {
    error as? FoilShadersError ?? .unexpectedError(error)
  }
}
