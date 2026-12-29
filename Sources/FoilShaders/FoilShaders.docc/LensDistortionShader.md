# Lens Distortion

Image filter with chromatic dispersion, barrel/pincushion warping, focus, swirl, noise, and grain.

Use ``LensDistortion``, ``LensDistortionParams``, and ``LensDistortionPreset``. Tracks Paper Shaders 0.0.84.

![Default preset preview](preview-lens-distortion.png)

## Example

```swift
import SwiftUI
import FoilShaders

LensDistortion(
  spread: 0.6,
  lensBulge: 0.5,
  image: ShaderImage.bundledResource(name: "Photo", extension: "jpg")
)
  .frame(width: 320, height: 240)
```

## Parameters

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

See <doc:ParameterRanges> for shared sizing, motion, and render options.

## Related Symbols

- ``LensDistortion``
- ``LensDistortionParams``
- ``LensDistortionPreset``
