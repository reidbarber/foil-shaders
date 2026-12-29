# ``FoilShaders``

@Metadata {
  @DisplayName("Foil Shaders")
}

Metal-based SwiftUI ports of Paper Shaders for iOS and macOS.

## Overview

Foil Shaders provides SwiftUI views backed by Metal fragment shaders. Each shader can be created from a Paper-derived preset, from a typed `*Params` value, or from the flat SwiftUI initializer generated for that component.

Foil 0.8.0 tracks all 30 shaders in Paper Shaders 0.0.84. The previews use the WebGL reference images from the parity suite. Parameter tables combine Paper’s documented ranges with values exercised by the presets.

## Topics

### Getting Started

- <doc:GettingStarted>
- <doc:ParameterRanges>
- <doc:APIEvolution>

### Shader Pages

- <doc:AnimatedMeshGradientShader>
- <doc:SmokeRingShader>
- <doc:NeuroNoiseShader>
- <doc:DotOrbitShader>
- <doc:DotGridShader>
- <doc:SimplexNoiseShader>
- <doc:MetaballsShader>
- <doc:WavesShader>
- <doc:PerlinNoiseShader>
- <doc:VoronoiShader>
- <doc:WarpShader>
- <doc:GodRaysShader>
- <doc:SpiralShader>
- <doc:SwirlShader>
- <doc:DitheringShader>
- <doc:GrainGradientShader>
- <doc:PulsingBorderShader>
- <doc:ColorPanelsShader>
- <doc:StaticMeshGradientShader>
- <doc:StaticRadialGradientShader>
- <doc:PaperTextureShader>
- <doc:LensDistortionShader>
- <doc:FlutedGlassShader>
- <doc:WaterShader>
- <doc:ImageDitheringShader>
- <doc:HeatmapShader>
- <doc:LiquidMetalShader>
- <doc:HalftoneDotsShader>
- <doc:HalftoneCmykShader>
- <doc:GemSmokeShader>

### Shader Views

- ``AnimatedMeshGradient``
- ``SmokeRing``
- ``NeuroNoise``
- ``DotOrbit``
- ``DotGrid``
- ``SimplexNoise``
- ``Metaballs``
- ``Waves``
- ``PerlinNoise``
- ``Voronoi``
- ``Warp``
- ``GodRays``
- ``Spiral``
- ``Swirl``
- ``Dithering``
- ``GrainGradient``
- ``PulsingBorder``
- ``ColorPanels``
- ``StaticMeshGradient``
- ``StaticRadialGradient``
- ``PaperTexture``
- ``LensDistortion``
- ``FlutedGlass``
- ``Water``
- ``ImageDithering``
- ``Heatmap``
- ``LiquidMetal``
- ``HalftoneDots``
- ``HalftoneCMYK``
- ``GemSmoke``

### Parameter Types

- ``AnimatedMeshGradientParams``
- ``SmokeRingParams``
- ``NeuroNoiseParams``
- ``DotOrbitParams``
- ``DotGridParams``
- ``SimplexNoiseParams``
- ``MetaballsParams``
- ``WavesParams``
- ``PerlinNoiseParams``
- ``VoronoiParams``
- ``WarpParams``
- ``GodRaysParams``
- ``SpiralParams``
- ``SwirlParams``
- ``DitheringParams``
- ``GrainGradientParams``
- ``PulsingBorderParams``
- ``ColorPanelsParams``
- ``StaticMeshGradientParams``
- ``StaticRadialGradientParams``
- ``PaperTextureParams``
- ``LensDistortionParams``
- ``FlutedGlassParams``
- ``WaterParams``
- ``ImageDitheringParams``
- ``HeatmapParams``
- ``LiquidMetalParams``
- ``HalftoneDotsParams``
- ``HalftoneCMYKParams``
- ``GemSmokeParams``

### Shared Configuration

- ``ShaderColor``
- ``ShaderImage``
- ``ShaderSizingParams``
- ``ShaderMotionParams``
- ``ShaderRenderOptions``
- ``ShaderPreset``
- ``ShaderConfiguration``
