# Paper Texture

Procedural paper or an image filter with three-color shading, crumples, wrinkles, straight folds, fiber, roughness, and drops.

Use ``PaperTexture``, ``PaperTextureParams``, and ``PaperTexturePreset``. Tracks Paper Shaders 0.0.84.

![Default preset preview](preview-paper-texture.png)

## Example

```swift
import SwiftUI
import FoilShaders

PaperTexture(.default)
  .frame(width: 320, height: 240)
```

## Parameters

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

See <doc:ParameterRanges> for shared sizing, motion, and render options.

## Related Symbols

- ``PaperTexture``
- ``PaperTextureParams``
- ``PaperTexturePreset``
