# Foil Shaders — Shader Catalog

Every shader, its SwiftUI view type, whether it animates, its Paper-derived
presets, and its parameters with practical value ranges. This catalog is the
authoritative parameter reference; ranges combine Paper 0.0.84 parameter definitions and values used
by the parity suite. Most numeric values are passed straight through to Metal, so
values outside a listed range are usually allowed for stronger effects unless a
row notes shader-side clamping. Color channels are normalized RGBA in `0...1`;
angles are degrees where noted. `` `` marks a Foil Shaders type.

## How to read an entry

Each shader has a line like `**View:** ... · **Type:** ... · **Presets:** ...`.
- **View** is the SwiftUI type you instantiate, e.g. `AnimatedMeshGradient`.
- **Type** is Animated, Static, or Image-based. Image-based shaders render an
  input `ShaderImage`; without one they fall back to a built-in texture.
- **Presets** are passed as the first argument, e.g. `AnimatedMeshGradient(.beach)`.
  Every listed parameter is also a labeled argument on the flat initializer.

## Contents

- Shared Controls (below) — sizing, motion, and render options every view accepts.
- Then one section per shader, in the same order as the view list in SKILL.md.

## Shared Controls

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `fit` | ``ShaderFit``: `.none`, `.contain`, `.cover` | Coordinate fitting mode. |
| `scale` | Unitless multiplier; presets use `0.3...5` | Values above `1` zoom in; values below `1` zoom out. |
| `rotation` | Degrees; presets use `0...90` | Clockwise rotation. |
| `originX`, `originY` | Normalized fraction; presets use `0.5` | `0.5` is centered. |
| `offsetX`, `offsetY` | Normalized coordinate offset; presets use `-0.3...1` | Positive and negative values pan the shader content. |
| `worldWidth`, `worldHeight` | Rendered coordinate units; `0` means automatic | Use nonzero values to size the shader coordinate box explicitly. |
| `speed` | Animation multiplier; presets use `0.1...4` | `0` freezes automatic time progression. |
| `frame` | Milliseconds | Fixed timeline position. Parity previews use `0` and `5000`. |
| `minPixelRatio` | Scale multiplier; default `2` | Minimum backing-store scale. |
| `maxPixelCount` | Pixel count; default `1920 * 1080 * 4` | Caps drawable pixels before reducing scale. |
## Mesh Gradient

**View:** `AnimatedMeshGradient` · **Type:** Animated · **Presets:** `.ink`, `.purple`, `.beach`

Animated mesh gradient with flowing color fields and optional grain.

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `colors` | `2...4` colors | Array of ``ShaderColor`` values; this shader keeps at most 10 colors. |
| `distortion` | `0.8...1` | Unitless distortion amount. |
| `swirl` | `0.1...1` | Unitless swirl amount. |
| `grainMixer` | `0` | Normalized grain mix amount. |
| `grainOverlay` | ≥ 0 (try `0...1`) | Grain strength. Values above 1 increase the effect more gradually. |

## Smoke Ring

**View:** `SmokeRing` · **Type:** Animated · **Presets:** `.line`, `.solar`, `.cloud`

Animated smoke ring with layered noise and radial color bands.

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `colorBack` | `0...1` RGBA | Background ``ShaderColor``; RGBA components use `0...1`. |
| `colors` | `1...4` colors | Array of ``ShaderColor`` values; this shader keeps at most 10 colors. |
| `noiseScale` | `1.1...3` | Noise scale multiplier. |
| `thickness` | `0.01...0.8` | Normalized ring or border thickness. |
| `radius` | `0.25...0.5` | Normalized radius. |
| `innerShape` | `0...2` | Inner ring shape exponent amount. |
| `noiseIterations` | `1...8` | Noise iteration count. |

## Neuro Noise

**View:** `NeuroNoise` · **Type:** Animated · **Presets:** `.sensation`, `.bloodstream`, `.ghost`

Animated organic noise field with front, mid, and background color blending.

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `colorFront` | `0...1` RGBA | Foreground ``ShaderColor``; RGBA components use `0...1`. |
| `colorMid` | `0...1` RGBA | Middle ``ShaderColor``; RGBA components use `0...1`. |
| `colorBack` | `0...1` RGBA | Background ``ShaderColor``; RGBA components use `0...1`. |
| `brightness` | `0...0.24` | Brightness offset. |
| `contrast` | `0.12...1` | Contrast multiplier or amount. |

## Dot Orbit

**View:** `DotOrbit` · **Type:** Animated · **Presets:** `.bubbles`, `.shine`, `.hallucinatory`

Animated orbital dot pattern driven by Voronoi-style cells.

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `colorBack` | `0...1` RGBA | Background ``ShaderColor``; RGBA components use `0...1`. |
| `colors` | `1...5` colors | Array of ``ShaderColor`` values; this shader keeps at most 10 colors. |
| `stepsPerColor` | `2...4` | Number of quantization steps per color stop. |
| `size` | ≥ 0 (try `0...1`) | Shader-specific size control; see the range for practical values. |
| `sizeRange` | ≥ 0 (try `0...1`) | Random variation in dot size. |
| `spreading` | `-2...2` | Negative values reverse the displacement of the dots. |

## Dot Grid

**View:** `DotGrid` · **Type:** Static · **Presets:** `.triangles`, `.treeLine`, `.wallpaper`

Static procedural dot grid with variable shape, spacing, stroke, size, and opacity.

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `colorBack` | `0...1` RGBA | Background ``ShaderColor``; RGBA components use `0...1`. |
| `colorFill` | `0...1` RGBA | Fill ``ShaderColor``; RGBA components use `0...1`. |
| `colorStroke` | `0...1` RGBA | Stroke ``ShaderColor``; RGBA components use `0...1`. |
| `dotSize` | `2...9` | Dot radius in rendered pixels. |
| `gapX` | `20...32` | Horizontal dot spacing in rendered pixels. |
| `gapY` | `32...90` | Vertical dot spacing in rendered pixels. |
| `strokeWidth` | `0...1` | Stroke width. Dot Grid uses pixels; Spiral uses a normalized width. |
| `sizeRange` | `0...1` | Normalized random size variation. |
| `opacityRange` | `0...0.6` | Normalized random opacity variation. |
| `shape` | ``DotGridShape``: `.circle`, `.diamond`, `.square`, `.triangle`. | Shape selector. |

## Simplex Noise

**View:** `SimplexNoise` · **Type:** Animated · **Presets:** `.spots`, `.firstContact`, `.bubblegum`

Animated stepped simplex-noise color bands.

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `colors` | `3...5` colors | Array of ``ShaderColor`` values; this shader keeps at most 10 colors. |
| `stepsPerColor` | `1...2` | Number of quantization steps per color stop. |
| `softness` | `0...1` | The old maximum smoothing now occurs at 0.5. Use 1 for continuous interpolation. |

## Metaballs

**View:** `Metaballs` · **Type:** Animated · **Presets:** `.inkDrops`, `.solar`, `.background`

Animated metaball blobs with color gradients.

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `colorBack` | `0...1` RGBA | Background ``ShaderColor``; RGBA components use `0...1`. |
| `colors` | `1...5` colors | Array of ``ShaderColor`` values; this shader keeps at most 8 colors. |
| `count` | `7...18` | Number of animated metaballs. |
| `size` | `0.1...0.83` | Shader-specific size control; see the range for practical values. |
| `sizeRange` | `0.2` | Normalized random size variation. |

## Waves

**View:** `Waves` · **Type:** Static · **Presets:** `.groovy`, `.tangledUp`, `.rideTheWave`

Static wave-line pattern with shape, spacing, amplitude, and softness controls.

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `colorFront` | `0...1` RGBA | Foreground ``ShaderColor``; RGBA components use `0...1`. |
| `colorBack` | `0...1` RGBA | Background ``ShaderColor``; RGBA components use `0...1`. |
| `shape` | `0...3` | Continuous shape selector; fractional values intentionally morph between wave shapes. |
| `frequency` | `0.2...0.5` | Wave frequency multiplier. |
| `amplitude` | `0.25...1` | Wave amplitude multiplier. |
| `spacing` | `1.05...1.25` | Wave spacing multiplier. |
| `proportion` | `0.1...1` | Normalized threshold or color proportion. |
| `softness` | `0` | Soft-edge amount; most shaders use `0` as hard and `1` as soft. |

## Perlin Noise

**View:** `PerlinNoise` · **Type:** Animated · **Presets:** `.nintendoWater`, `.moss`, `.worms`

Animated Perlin-noise threshold pattern with octave controls.

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `colorFront` | `0...1` RGBA | Foreground ``ShaderColor``; RGBA components use `0...1`. |
| `colorBack` | `0...1` RGBA | Background ``ShaderColor``; RGBA components use `0...1`. |
| `proportion` | `0.35...0.65` | Normalized threshold or color proportion. |
| `softness` | ≥ 0 (try `0...1`) | Soft-edge amount; most shaders use `0` as hard and `1` as soft. |
| `octaveCount` | `1...6` | Noise octave count; the shader clamps to `1...8`. |
| `persistence` | `0.55...1` | Perlin octave persistence multiplier; values are clamped below `1` in the shader. |
| `lacunarity` | `1.5...2.55` | Perlin octave frequency multiplier. |

## Voronoi

**View:** `Voronoi` · **Type:** Animated · **Presets:** `.lights`, `.cells`, `.bubbles`

Animated Voronoi cells with gap, glow, and distortion controls.

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `colors` | `1...3` colors | Array of ``ShaderColor`` values; this shader keeps at most 5 colors. |
| `stepsPerColor` | `1...3` | Number of quantization steps per color stop. |
| `colorGap` | `0...1` RGBA | Gap ``ShaderColor``; RGBA components use `0...1`. |
| `colorGlow` | `0...1` RGBA | Glow ``ShaderColor``; RGBA components use `0...1`. |
| `distortion` | `0.38...0.5` | Unitless distortion amount. |
| `gap` | `0...0.04` | Normalized cell gap width. |
| `glow` | `0...1` | Normalized glow amount. |

## Warp

**View:** `Warp` · **Type:** Animated · **Presets:** `.cauldronPot`, `.liveInk`, `.kelp`, `.nectar`, `.passion`

Animated warped color bands based on checks, stripes, or edge patterns.

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `colors` | `3...4` colors | Array of ``ShaderColor`` values; this shader keeps at most 10 colors. |
| `proportion` | Any finite value (try `0...1`) | Normalized threshold or color proportion. |
| `softness` | `0...1` | Soft-edge amount; most shaders use `0` as hard and `1` as soft. |
| `shape` | ``WarpPattern``: `.checks`, `.stripes`, `.edge`. | Shape selector. |
| `shapeScale` | `0.1...1` | Pattern scale multiplier. |
| `distortion` | `0...0.25` | Unitless distortion amount. |
| `swirl` | `0.2...0.9` | Unitless swirl amount. |
| `swirlIterations` | `3...10` | Number of swirl iterations. |

## God Rays

**View:** `GodRays` · **Type:** Animated · **Presets:** `.warp`, `.linear`, `.ether`

Animated radial light rays with bloom and spot controls.

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `colorBack` | `0...1` RGBA | Background ``ShaderColor``; RGBA components use `0...1`. |
| `colorBloom` | `0...1` RGBA | Bloom ``ShaderColor``; RGBA components use `0...1`. |
| `colors` | `3...4` colors | Array of ``ShaderColor`` values; this shader keeps at most 5 colors. |
| `density` | `0.03...0.45` | Unitless density amount. |
| `spotty` | `0.15...0.77` | Normalized ray spot variation. |
| `midSize` | `0.1...0.33` | Normalized middle glow size. |
| `midIntensity` | `0.4...0.75` | Normalized middle glow intensity. |
| `intensity` | ≥ 0 (try `0...1`) | Intensity multiplier. |
| `bloom` | `0.4...1` | Bloom amount. |

## Spiral

**View:** `Spiral` · **Type:** Animated · **Presets:** `.jungle`, `.droplet`, `.swirl`

Animated spiral stroke with density, cap, taper, noise, and softness controls.

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `colorBack` | `0...1` RGBA | Background ``ShaderColor``; RGBA components use `0...1`. |
| `colorFront` | `0...1` RGBA | Foreground ``ShaderColor``; RGBA components use `0...1`. |
| `density` | `0.2...1` | Unitless density amount. |
| `distortion` | `0` | Unitless distortion amount. |
| `strokeWidth` | `0...1` | Normalized stroke width. |
| `strokeTaper` | `-1...1` | Positive values thin the stroke toward the outside. Negative values thin it toward the center. |
| `strokeCap` | `0...1` | A value of 0 gives a pointed start and 1 gives a round start. |
| `noise` | `0...1` | Normalized noise amount. |
| `noiseFrequency` | `0...2` | Noise frequency multiplier. |
| `softness` | `0...0.5` | Soft-edge amount; most shaders use `0` as hard and `1` as soft. |

## Swirl

**View:** `Swirl` · **Type:** Animated · **Presets:** `.preset007`, `.opening`, `.candy`

Animated radial swirl bands with twist, center, softness, and noise controls.

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `colorBack` | `0...1` RGBA | Background ``ShaderColor``; RGBA components use `0...1`. |
| `colors` | `1...3` colors | Array of ``ShaderColor`` values; this shader keeps at most 10 colors. |
| `bandCount` | `2...5` | Band count; fractional values are accepted but the shader rounds visible bands. |
| `twist` | ≥ 0 (try `0...1`) | Unitless twist amount. |
| `center` | `0...0.2` | Normalized center offset. |
| `proportion` | `-1...2` | Values below 0 lift the low end of the pattern. Values above 1 reduce its peaks. |
| `softness` | `0...1` | Soft-edge amount; most shaders use `0` as hard and `1` as soft. |
| `noise` | `0...0.2` | Normalized noise amount. |
| `noiseFrequency` | `0...0.5` | Noise frequency multiplier. |

## Dithering

**View:** `Dithering` · **Type:** Animated · **Presets:** `.warp`, `.sineWave`, `.ripple`, `.bugs`, `.swirl`

Procedural dither pattern over generated shapes.

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `colorBack` | `0...1` RGBA | Background ``ShaderColor``; RGBA components use `0...1`. |
| `colorFront` | `0...1` RGBA | Foreground ``ShaderColor``; RGBA components use `0...1`. |
| `shape` | ``DitheringShape``: `.simplex`, `.warp`, `.dots`, `.wave`, `.ripple`, `.swirl`, `.sphere`. | Shape selector. |
| `type` | ``DitheringType``: `.random`, `.twoByTwo`, `.fourByFour`, `.eightByEight`. | Style or matrix selector. |
| `size` | `2...11` | Shader-specific size control; see the range for practical values. |

## Grain Gradient

**View:** `GrainGradient` · **Type:** Static · **Presets:** `.wave`, `.dots`, `.truchet`, `.ripple`, `.blob`

Grainy static gradient pattern with selectable shape masks.

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `colorBack` | `0...1` RGBA | Background ``ShaderColor``; RGBA components use `0...1`. |
| `colors` | `3...4` colors | Array of ``ShaderColor`` values; this shader keeps at most 7 colors. |
| `softness` | `0...1` | Soft-edge amount; most shaders use `0` as hard and `1` as soft. |
| `intensity` | `0.15...1` | Intensity multiplier. |
| `noise` | `0.25...1` | Normalized noise amount. |
| `shape` | ``GrainGradientShape``: `.wave`, `.dots`, `.truchet`, `.corners`, `.ripple`, `.blob`, `.sphere`. | Shape selector. |

## Pulsing Border

**View:** `PulsingBorder` · **Type:** Animated · **Presets:** `.circle`, `.northernLights`, `.solidLine`

Animated glowing border with rounded corners, pulse, smoke, spots, and bloom.

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `colorBack` | `0...1` RGBA | Background ``ShaderColor``; RGBA components use `0...1`. |
| `colors` | `1...5` colors | Array of ``ShaderColor`` values; this shader keeps at most 5 colors. |
| `roundness` | `0...1` | Normalized corner radius. |
| `thickness` | `0...1` | Normalized ring or border thickness. |
| `marginLeft` | `0` | Normalized left inset. |
| `marginRight` | `0` | Normalized right inset. |
| `marginTop` | `0` | Normalized top inset. |
| `marginBottom` | `0` | Normalized bottom inset. |
| `aspectRatio` | ``PulsingBorderAspectRatio``: `.auto`, `.square`. | Unitless shader control. |
| `softness` | `0...1` | Soft-edge amount; most shaders use `0` as hard and `1` as soft. |
| `intensity` | `0...0.2` | Intensity multiplier. |
| `bloom` | `0.15...0.45` | Bloom amount. |
| `spots` | `3...5` | Number of animated border spots. |
| `spotSize` | `-1...1` | Negative values shrink the spots until they disappear at −1. |
| `pulse` | `0...0.5` | Normalized pulse amount. |
| `smoke` | `0...1` | Normalized smoke amount. |
| `smokeSize` | `0...0.6` | Normalized smoke scale. |

## Color Panels

**View:** `ColorPanels` · **Type:** Animated · **Presets:** `.glass`, `.gradient`, `.opening`

Layered color panels with density, taper, fade, blur, and gradient controls.

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `colors` | `1...7` colors | Array of ``ShaderColor`` values; this shader keeps at most 7 colors. |
| `colorBack` | `0...1` RGBA | Background ``ShaderColor``; RGBA components use `0...1`. |
| `density` | `1.6...3` | Unitless density amount. |
| `angle1` | `-1...0.4` | Panel taper amount for one side; unitless, not degrees. |
| `angle2` | `-1...0.4` | Panel taper amount for the opposite side; unitless, not degrees. |
| `length` | `0.52...3` | Panel length multiplier. |
| `edges` | `0...1` | Normalized edge fade or edge distortion amount. |
| `blur` | `0...0.5` | Normalized blur amount. |
| `fadeIn` | `0...1` | Normalized fade-in amount. |
| `fadeOut` | `0.3...1` | Normalized fade-out amount. |
| `gradient` | `0...0.78` | Normalized gradient blend amount. |

## Static Mesh Gradient

**View:** `StaticMeshGradient` · **Type:** Static · **Presets:** `.preset1960s`, `.sunset`, `.sea`

Static mesh gradient variant with wave and grain controls.

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `colors` | `4` colors | Array of ``ShaderColor`` values; this shader keeps at most 10 colors. |
| `positions` | `0...42` | Unitless mesh point distribution amount. |
| `waveX` | `0.45...1` | Horizontal wave amplitude multiplier. |
| `waveXShift` | `0...0.7` | Horizontal wave phase shift as a fraction of a cycle. |
| `waveY` | `0.7...1` | Vertical wave amplitude multiplier. |
| `waveYShift` | `0...0.7` | Vertical wave phase shift as a fraction of a cycle. |
| `mixing` | `0...1` | Use values below 0.2 for sharp boundaries and above 0.75 for flatter blends. |
| `grainMixer` | `0...0.37` | Normalized grain mix amount. |
| `grainOverlay` | ≥ 0 (try `0...1`) | Grain strength. Values above 1 increase the effect more gradually. |

## Static Radial Gradient

**View:** `StaticRadialGradient` · **Type:** Static · **Presets:** `.loFi`, `.crossSection`, `.radial`

Static radial gradient with focal point, falloff, distortion, and grain controls.

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `colorBack` | `0...1` RGBA | Background ``ShaderColor``; RGBA components use `0...1`. |
| `colors` | `3...4` colors | Array of ``ShaderColor`` values; this shader keeps at most 10 colors. |
| `radius` | `0.8...1` | Normalized radius. |
| `focalDistance` | `0...0.99` | Normalized distance from the center. |
| `focalAngle` | `0` | Angle in degrees. |
| `falloff` | `0...0.9` | Normalized falloff width. |
| `mixing` | ≥ 0 (try `0...1`) | Values above 1 widen color transitions while preserving the outer edge. |
| `distortion` | `0...1` | Unitless distortion amount. |
| `distortionShift` | `0` | Normalized distortion phase shift. |
| `distortionFreq` | `12` | Distortion frequency multiplier. |
| `grainMixer` | `0...1` | Normalized grain mix amount. |
| `grainOverlay` | ≥ 0 (try `0...1`) | Grain strength. Values above 1 increase the effect more gradually. |

## Paper Texture

Procedural paper or an image filter with three-color shading, crumples, wrinkles, straight folds, fiber, roughness, and drops.

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `colorBack` | `0...1 RGBA` | Color behind the paper sheet in RGBA |
| `colorPaper` | `0...1 RGBA` | Color of the paper sheet in RGBA |
| `colorShadow` | `0...1 RGBA` | Color of the patterns over the paper sheet in RGBA |
| `blending` | `0...1` | Amount of image-to-paper blending, needs image |
| `distortion` | `-1...1` | How much the image bends with the paper surface, needs image |
| `clip` | `Bool` | Cuts the paper sheet to the image frame, needs image |
| `angle` | `0...360` | Direction the surface is lit from in degrees, also the roughness rows direction, needs crumples, wrinkles, folds, roughnessRows or drops > 0 |
| `seed` | `0...1000` | Seed applied to every pattern |
| `roughness` | `0...1` | Fine grain covering the surface evenly |
| `roughnessSize` | ≥ 0 (try `0...1`) | Scale of the roughness grain, needs roughness > 0 |
| `roughnessRows` | `0...1` | Lines the roughness up into stripes, 0 = even scatter, 1 = laid-paper rows, needs roughness > 0 |
| `fiber` | `0...1` | Curly thread-like noise covering the surface evenly |
| `fiberSize` | ≥ 0 (try `0...1`) | Scale of the fiber noise, needs fiber > 0 |
| `folds` | `0...1` | Straight vertical and horizontal fold lines producing ridges and valleys |
| `foldSizeX` | ≥ 0 (try `0...1`) | Size of the vertical folds, needs folds > 0 |
| `foldSizeY` | ≥ 0 (try `0...1`) | Size of the horizontal folds, needs folds > 0 |
| `foldOffsetX` | `0...1` | Shifts the vertical folds across the surface, needs folds > 0 |
| `foldOffsetY` | `0...1` | Shifts the horizontal folds across the surface, needs folds > 0 |
| `wrinkles` | `0...1` | Crumple-like facets repeating across the surface |
| `wrinkleSize` | ≥ 0 (try `0...1`) | Scale of the wrinkle facets, needs wrinkles > 0 |
| `crumples` | `0...1` | A set of irregular folding lines |
| `crumpleCount` | `2...15` | Number of facets in the crumple field, needs crumples > 0 |
| `drops` | `0...1` | Visibility of the speckle pattern, darkens the image instead of coloring it |
## Fluted Glass

**View:** `FlutedGlass` · **Type:** Image-based (requires an `image:` input) · **Presets:** `.abstract`, `.waves`, `.folds`

Image-based fluted glass distortion with grids, blur, margins, highlights, and grain.

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `colorBack` | `0...1` RGBA | Background ``ShaderColor``; RGBA components use `0...1`. |
| `colorShadow` | `0...1` RGBA | Shadow ``ShaderColor``; RGBA components use `0...1`. |
| `colorHighlight` | `0...1` RGBA | Highlight ``ShaderColor``; RGBA components use `0...1`. |
| `shadows` | `0...0.4` | Normalized shadow strength. |
| `size` | ≥ 0 (try `0...1`) | Shader-specific size control; see the range for practical values. |
| `angle` | `0...30` | Angle in degrees. |
| `distortion` | `0.5...1` | Unitless distortion amount. |
| `shift` | `0` | Normalized pattern phase shift. |
| `blur` | `0...1` | Normalized blur amount. |
| `edges` | `0.25...0.5` | Normalized edge fade or edge distortion amount. |
| `marginLeft` | `0...1` | Normalized inset. The mask inverts along this axis when opposite insets total more than 1. |
| `marginRight` | `0...1` | Normalized inset. The mask inverts along this axis when opposite insets total more than 1. |
| `marginTop` | `0...1` | Normalized inset. The mask inverts along this axis when opposite insets total more than 1. |
| `marginBottom` | `0...1` | Normalized inset. The mask inverts along this axis when opposite insets total more than 1. |
| `stretch` | `0...1` | Normalized stretch amount. |
| `distortionShape` | ``GlassDistortionShape``: `.prism`, `.lens`, `.contour`, `.cascade`, `.flat`. | Glass distortion shape selector. |
| `highlights` | `0...0.1` | Normalized highlight amount. |
| `shape` | ``GlassGridShape``: `.lines`, `.linesIrregular`, `.wave`, `.zigzag`, `.pattern`. | Shape selector. |
| `grainMixer` | `0...0.1` | Normalized grain mix amount. |
| `grainOverlay` | ≥ 0 (try `0...1`) | Grain strength. Values above 1 increase the effect more gradually. |

## Water

**View:** `Water` · **Type:** Image-based (requires an `image:` input) · **Presets:** `.slowMo`, `.abstract`, `.streaming`

Image-based water caustic distortion with highlights, waves, edges, and layering.

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `colorBack` | `0...1` RGBA | Background ``ShaderColor``; RGBA components use `0...1`. |
| `colorHighlight` | `0...1` RGBA | Highlight ``ShaderColor``; RGBA components use `0...1`. |
| `highlights` | `0...0.4` | Normalized highlight amount. |
| `layering` | `0...0.5` | Normalized caustic layer amount. |
| `edges` | `0...1` | Normalized edge fade or edge distortion amount. |
| `caustic` | `0...0.4` | Normalized caustic distortion amount. |
| `waves` | `0...1` | Normalized wave distortion amount. |
| `size` | `0.15...1` | Shader-specific size control; see the range for practical values. |

## Image Dithering

**View:** `ImageDithering` · **Type:** Image-based (requires an `image:` input) · **Presets:** `.noise`, `.retro`, `.natural`

Image-based dithering with color quantization, ordered dither type, and optional original colors.

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `colorFront` | `0...1` RGBA | Foreground ``ShaderColor``; RGBA components use `0...1`. |
| `colorBack` | `0...1` RGBA | Background ``ShaderColor``; RGBA components use `0...1`. |
| `colorHighlight` | `0...1` RGBA | Highlight ``ShaderColor``; RGBA components use `0...1`. |
| `type` | ``DitheringType``: `.random`, `.twoByTwo`, `.fourByFour`, `.eightByEight`. | Style or matrix selector. |
| `size` | `1...3` | Shader-specific size control; see the range for practical values. |
| `colorSteps` | `1...5` | Number of quantized color steps. |
| `originalColors` | `Bool` | `true` keeps source image colors. |
| `inverted` | `Bool` | `true` inverts the source image luminance. |

## Heatmap

**View:** `Heatmap` · **Type:** Image-based (requires an `image:` input) · **Presets:** `.sepia`

Image-based heatmap coloring with contour, angle, noise, and glow controls.

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `colorBack` | `0...1` RGBA | Background ``ShaderColor``; RGBA components use `0...1`. |
| `colors` | `2...7` colors | Array of ``ShaderColor`` values; this shader keeps at most 10 colors. |
| `contour` | `0.5` | Normalized contour threshold. |
| `angle` | `0` | Angle in degrees. |
| `noise` | `0...0.75` | Normalized noise amount. |
| `innerGlow` | `0.5` | Normalized inner glow amount. |
| `outerGlow` | `0.5` | Normalized outer glow amount. |

## Liquid Metal

**View:** `LiquidMetal` · **Type:** Animated · **Presets:** `.noir`, `.backdrop`, `.stripes`

Animated liquid metal pattern with tint, contour, chromatic shifts, and shape masks.

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `colorBack` | `0...1` RGBA | Background ``ShaderColor``; RGBA components use `0...1`. |
| `colorTint` | `0...1` RGBA | Tint ``ShaderColor``; RGBA components use `0...1`. |
| `repetition` | `1.5...6` | Pattern repetition count. |
| `softness` | `0.05...0.8` | Soft-edge amount; most shaders use `0` as hard and `1` as soft. |
| `shiftRed` | `0...1` | Red channel shift amount. |
| `shiftBlue` | `-1...0.3` | Blue channel shift amount; negative values shift the opposite direction. |
| `distortion` | `0...0.4` | Unitless distortion amount. |
| `contour` | `0...0.4` | Normalized contour threshold. |
| `angle` | `0...90` | Angle in degrees. |
| `shape` | ``LiquidMetalShape``: `.none`, `.circle`, `.daisy`, `.diamond`, `.metaballs`. | Shape selector. |

## Halftone Dots

**View:** `HalftoneDots` · **Type:** Image-based (requires an `image:` input) · **Presets:** `.ledScreen`, `.mosaic`, `.roundAndSquare`

Image-based halftone dots with grid, radius, contrast, grain, and style controls.

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `colorFront` | `0...1` RGBA | Foreground ``ShaderColor``; RGBA components use `0...1`. |
| `colorBack` | `0...1` RGBA | Background ``ShaderColor``; RGBA components use `0...1`. |
| `size` | ≥ 0 (try `0...1`) | Shader-specific size control; see the range for practical values. |
| `grid` | ``HalftoneDotsGrid``: `.square`, `.hex`. | Halftone dot grid selector. |
| `radius` | `1...2` | Normalized radius. |
| `contrast` | `0.01...1` | Contrast multiplier or amount. |
| `originalColors` | `Bool` | `true` keeps source image colors. |
| `inverted` | `Bool` | `true` inverts the source image luminance. |
| `grainMixer` | ≥ 0 (try `0...1`) | Values above 1 increase the area covered by grain. |
| `grainOverlay` | ≥ 0 (try `0...1`) | Grain strength. Values above 1 increase the effect more gradually. |
| `grainSize` | ≥ 0 (try `0...1`) | Normalized grain scale. |
| `type` | ``HalftoneDotsType``: `.classic`, `.gooey`, `.holes`, `.soft`. | Style or matrix selector. |

## Halftone CMYK

**View:** `HalftoneCMYK` · **Type:** Image-based (requires an `image:` input) · **Presets:** `.drops`, `.newspaper`, `.vintage`

Image-based CMYK halftone separation with flood, gain, grain, and style controls.

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `colorBack` | `0...1` RGBA | Background ``ShaderColor``; RGBA components use `0...1`. |
| `colorC` | `0...1` RGBA | Cyan ink ``ShaderColor``; RGBA components use `0...1`. |
| `colorM` | `0...1` RGBA | Magenta ink ``ShaderColor``; RGBA components use `0...1`. |
| `colorY` | `0...1` RGBA | Yellow ink ``ShaderColor``; RGBA components use `0...1`. |
| `colorK` | `0...1` RGBA | Black ink ``ShaderColor``; RGBA components use `0...1`. |
| `size` | ≥ 0 (try `0...1`) | Shader-specific size control; see the range for practical values. |
| `contrast` | `1...2` | Contrast multiplier or amount. |
| `softness` | `0...1` | Soft-edge amount; most shaders use `0` as hard and `1` as soft. |
| `grainSize` | ≥ 0 (try `0...1`) | Normalized grain scale. |
| `grainMixer` | `0...0.15` | Normalized grain mix amount. |
| `grainOverlay` | ≥ 0 (try `0...1`) | Grain strength. Values above 1 increase the effect more gradually. |
| `gridNoise` | `0.2...0.6` | Normalized random grid displacement. |
| `floodC` | Any finite value (try `-1...1`) | Cyan channel flood amount. |
| `floodM` | Any finite value (try `-1...1`) | Magenta channel flood amount. |
| `floodY` | Any finite value (try `-1...1`) | Yellow channel flood amount. |
| `floodK` | Any finite value (try `-1...1`) | Black channel flood amount. |
| `gainC` | `-0.17...1` | Cyan channel gain adjustment. |
| `gainM` | `-0.45...0.44` | Magenta channel gain adjustment. |
| `gainY` | `-1...0.2` | Yellow channel gain adjustment. |
| `gainK` | `0` | Black channel gain adjustment. |
| `type` | ``HalftoneCMYKType``: `.dots`, `.ink`, `.sharp`. | Style or matrix selector. |

## Gem Smoke

**View:** `GemSmoke` · **Type:** Animated · **Presets:** `.fire`, `.fluorescent`, `.infrared`

Animated gem smoke shape with inner and outer distortion, glow, offset, and color bands.

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `colors` | `2...5` colors | Array of ``ShaderColor`` values; this shader keeps at most 6 colors. |
| `colorBack` | `0...1` RGBA | Background ``ShaderColor``; RGBA components use `0...1`. |
| `colorInner` | `0...1` RGBA | Inner ``ShaderColor``; RGBA components use `0...1`. |
| `innerDistortion` | `0.6...1` | Normalized inner distortion amount. |
| `outerDistortion` | `0.6...1` | Normalized outer distortion amount. |
| `outerGlow` | `0...1` | Normalized outer glow amount. |
| `innerGlow` | `0.65...1` | Normalized inner glow amount. |
| `offset` | `0...0.2` | Normalized vertical smoke offset. |
| `angle` | `0` | Angle in degrees. |
| `size` | ≥ 0 (try `0...1`) | Shader-specific size control; see the range for practical values. |
| `shape` | ``GemSmokeShape``: `.none`, `.circle`, `.daisy`, `.diamond`, `.metaballs`. | Shape selector. |

## Lens Distortion

Image filter with chromatic dispersion, barrel/pincushion warping, focus, swirl, noise, and grain.

| Parameter | Range / unit | Notes |
| --- | --- | --- |
| `spread` | Any finite value (try `-1...1`) | Negative values reverse the direction of the color split. |
| `bias` | `-1...1` | Shifts the colors toward one end of the spread; 0 spaces them evenly, needs nonzero spread, count > 2 |
| `angle` | `0...360` | Direction of the spread in degrees, needs nonzero spread, perspective < 1 |
| `perspective` | `0...1` | Shapes the spread direction from a straight line (0) to a radial burst out from the centre (1), needs nonzero spread |
| `count` | `2...50` | Number of sampled color layers along the spread; higher is smoother and costlier, needs nonzero spread |
| `dispersion` | `0...1` | Overall amount of color dispersion; 1 gives each layer its own color from the spectrum, 0 keeps the original image color, needs nonzero spread |
| `dispersionShift` | Any finite value (try `-1...1`) | Moves the dispersion toward the center or edges. Magnitudes above 1 also change the transition radius. |
| `dispersionColor` | `0...1` | Rotates the colors around the hue wheel, 0 to 1 for a full turn, needs nonzero spread, dispersion > 0 |
| `focusCenter` | `0...1` | Reduces the spread in a circular zone at the centre; 0 keeps it full to the centre, needs nonzero spread |
| `focusEdges` | `0...1` | Reduces the spread toward the edges; 0 keeps it full to the edges, 1 restores the original image there, needs nonzero spread |
| `swirl` | `-1...1` | Rotates the color layers around the centre by an angle growing along the spread; 0 is off, needs nonzero spread |
| `noise` | `0...1` | Scatters the spread direction with noise; 0 is off, needs nonzero spread |
| `noiseFrequency` | `0...1` | Frequency of the noise, 0 to 1 mapped internally to 0 to 18; higher is finer, needs nonzero spread, noise > 0 |
| `noiseOffset` | `0...1` | Offsets the noise pattern for a different seed, 0 to 1 mapped internally to 0 to 30, needs nonzero spread, noise > 0 |
| `lensBulge` | `-1...1` | Radial lens warp of the image geometry; positive bulges out like a fisheye/barrel, negative pinches in like a pincushion; strong positive values fade out the corners |
| `lensCircle` | `0...1` | Squeezes pixels outside the inscribed circle inward so the outline becomes a circle; also turns the spread radial and damps it near the rim; 0 is off, 1 is full |
| `grainMixer` | `0...1` | Scatters the spread with grain noise, breaking up the edges of the color layers, needs nonzero spread |
| `grainOverlay` | ≥ 0 (try `0...1`) | Grain strength. Values above 1 increase the effect more gradually. |
| `imageX` | `-1...1` | Pans the image horizontally behind the effect; 0 is centred |
| `imageY` | `-1...1` | Pans the image vertically behind the effect; 0 is centred |
