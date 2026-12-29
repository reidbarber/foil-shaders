#include <metal_stdlib>
#include "Common.h"
#include "ShaderTypes.h"
using namespace metal;

// Ported from Paper Shaders 0.0.84 (0b37965).
struct LensDistortionUniforms {
  float u_spread;
  float u_bias;
  float u_angle;
  float u_perspective;
  float u_count;
  float u_dispersion;
  float u_dispersionShift;
  float u_dispersionColor;
  float u_focusCenter;
  float u_focusEdges;
  float u_swirl;
  float u_noise;
  float u_noiseFrequency;
  float u_noiseOffset;
  float u_lensBulge;
  float u_lensCircle;
  float u_grainMixer;
  float u_grainOverlay;
  float u_imageX;
  float u_imageY;
};

struct LensDistortionEffect {
  constant LensDistortionUniforms& uniforms;
  texture2d<float> imageTexture;
  texture2d<float> noiseTexture;
  float2 imageUVInput;
  float imageAspectRatio;








float valueNoise(float2 st) {
  float2 i = floor(st);
  float2 f = fract(st);
  float a = hash21(i);
  float b = hash21(i + float2(1., 0.));
  float c = hash21(i + float2(0., 1.));
  float d = hash21(i + float2(1., 1.));
  float2 u = f * f * (3. - 2. * f);
  return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float getUvFrame(float2 uv) {
  float2 invAA = 1. / clamp(fwidth(uv), 1e-5, .02);
  float2 lo = clamp(uv * invAA + .5, 0., 1.);
  float2 hi = clamp((1. - uv) * invAA + .5, 0., 1.);
  return lo.x * hi.x * lo.y * hi.y;
}

float4 sampleOverWhite(float2 uv) {
  float4 img = imageTexture.sample(linearMipSampler, uv);
  float frame = getUvFrame(uv);
  float cover = img.a * frame;
  return float4(1. - cover + img.rgb * frame, cover);
}

float3 hueColor(float hue) {
  float3 rgb = clamp(abs(mod(hue * 6. + float3(0., 4., 2.), 6.) - 3.) - 1., 0., 1.);
  rgb = rgb * rgb * (3. - 2. * rgb);
  return rgb;
}
                                            
float boxInradius() {
  return .5 * min(imageAspectRatio, 1.);
}

float boxOutradius() {
  return .5 * length(float2(imageAspectRatio, 1.));
}

float spreadReach() {
  float spread = abs(uniforms.u_spread);
  return .7 * pow(spread, 1.3 + 2.7 * spread);
}

float innerCircleMask(float radius, float inradius) {
  return 1. - smoothstep(.5 * inradius, 1.1 * inradius, radius);
}

float dispersionCurve(float t, float biasPow) {
  float mirroredT = uniforms.u_bias < 0. ? 1. - t : t;
  float curved = pow(mirroredT, biasPow);
  return uniforms.u_bias < 0. ? 1. - curved : curved;
}

float2 getSpread(float2 fromCenter, float radius, float2 warpedUV, float edgeAA, float inradius, float outradius, float reach, thread float& outStrength) {
  float angleRad = radians(uniforms.u_angle);
  float2 uniformDir = float2(cos(angleRad), sin(angleRad));

  float invInradius = 1. / inradius;
  float2 radialDir = fromCenter * invInradius;
  float maxLen = (outradius + reach) * invInradius;
  float radialLen = radius * invInradius;
  if (radialLen > maxLen) radialDir *= maxLen / radialLen;
  float2 spreadDir = mix(uniformDir, radialDir, uniforms.u_perspective);

  float bandProximity = smoothstep(inradius * .8, inradius, radius);
  float lensCircleMaxing = bandProximity * uniforms.u_lensCircle * uniforms.u_lensCircle * uniforms.u_lensCircle;
  spreadDir = mix(spreadDir, radialDir, lensCircleMaxing);

  float2 warpedAbs = abs(warpedUV - .5);
  float inner = mix(1., smoothstep(0., mix(inradius, outradius, uniforms.u_focusCenter), radius), uniforms.u_focusCenter);
  float boxDist = max(warpedAbs.x, warpedAbs.y) * 2.;
  float outer = mix(1., 1. - min(boxDist, 1.), uniforms.u_focusEdges);
  float strength = inner * outer;

  strength *= mix(1., mix(.15, .03, max(-uniforms.u_lensBulge, 0.)), lensCircleMaxing);

  float2 outside = max(warpedAbs - .5, 0.);
  float margin = max(reach * length(spreadDir) * (1. - uniforms.u_lensCircle), edgeAA);
  strength *= 1. - smoothstep(0., margin, length(outside));

  outStrength = strength;
  float2 axis = spreadDir * (reach * strength);

  if (uniforms.u_noise > 0.) {
    float turn = (valueNoise(fromCenter * uniforms.u_noiseFrequency * 18. + uniforms.u_noiseOffset * 30.) - .5) * 2. * uniforms.u_noise;
    float cs = cos(turn), sn = sin(turn);
    axis = float2x2(cs, -sn, sn, cs) * axis;
  }

  axis.x /= imageAspectRatio;
  return axis;
}

float2 lensWarp(float2 fromCenter, float radius, float inradius, thread float& bulgeFade) {
  bulgeFade = 1.;
  if (uniforms.u_lensBulge == 0. && uniforms.u_lensCircle <= 0.) return fromCenter;
  if (radius < 1e-5) return fromCenter;
  
  float r = radius;

  if (uniforms.u_lensBulge != 0.) {
    float rn = radius / inradius;
    float bulge = abs(uniforms.u_lensBulge) * (uniforms.u_lensBulge > 0. ? 1.4 : 1.2);
    if (uniforms.u_lensBulge > 0.) bulgeFade = 1. - smoothstep(1.45, 1.53, rn * bulge);
    float map = uniforms.u_lensBulge > 0.
      ? tan(min(rn * bulge, 1.53)) / tan(bulge)
      : atan(rn * tan(bulge)) / bulge;
    float bulgeScale = map / rn;
    fromCenter *= bulgeScale;
    r *= bulgeScale;
  }

  if (uniforms.u_lensCircle > 0.) {
    float2 dir = fromCenter / max(r, 1e-5);
    float2 halfBox = float2(imageAspectRatio, 1.) * .5;
    float rBox = min(halfBox.x / max(abs(dir.x), 1e-4), halfBox.y / max(abs(dir.y), 1e-4));
    float band = inradius * mix(.03, .2, .5 * (uniforms.u_lensBulge + 1.));
    float innerEdge = inradius - band;
    float over = smoothstep(0., 1., (r - innerEdge) / band);
    float g = r + (rBox - inradius) * pow(over, 14.);
    fromCenter = dir * mix(r, g, uniforms.u_lensCircle);
  }

  return fromCenter;
}

float4 render() {
  float4 fragColor;
  float2 uv = imageUVInput;

  float invAspect = 1. / imageAspectRatio;
  float inradius = boxInradius();
  float outradius = boxOutradius();
  float reach = spreadReach();

  float2 fromCenter = uv - .5;
  fromCenter.x *= imageAspectRatio;
  float radius = length(fromCenter);

  float bulgeFade;
  float2 warpedFromCenter = lensWarp(fromCenter, radius, inradius, bulgeFade);
  float2 baseUV = float2(warpedFromCenter.x * invAspect, warpedFromCenter.y) + .5;

  float2 baseDerivative = fwidth(baseUV);
  float edgeAA = clamp(2. * max(baseDerivative.x, baseDerivative.y), .001, .02);

  float spreadStrength;
  float2 spreadAxis = getSpread(fromCenter, radius, baseUV, edgeAA, inradius, outradius, reach, spreadStrength);
  if (uniforms.u_spread < 0.) spreadAxis = -spreadAxis;

  float2 grainUV = float2(0.);
  if (uniforms.u_grainMixer > 0. || uniforms.u_grainOverlay > 0.) {
    float2 dudx = dfdx(imageUVInput);
    float2 dudy = dfdy(imageUVInput);
    grainUV = (imageUVInput - .5) * (.8 / float2(length(dudx), length(dudy))) + .5;
  }

  if (uniforms.u_grainMixer > 0.) {
    float grainSeed = valueNoise(grainUV);
    float2 jit = fract(grainSeed * float2(157.31, 113.57)) * 2. - 1.;
    spreadAxis += jit * .3 * uniforms.u_grainMixer * length(spreadAxis);
  }

  float count = floor(uniforms.u_count);
  int countInteger = int(count);

  float invCount = 1. / count;
  float invSpan = 1. / max(count - 1., 1.);
  float hueBase = uniforms.u_dispersionColor + .5;
  float biasPower = 1. + 2. * abs(uniforms.u_bias);
  float2 tapBias = .5 - float2(uniforms.u_imageX, uniforms.u_imageY);

  float centerAmount = clamp(1. - uniforms.u_dispersionShift, 0., 1.);
  float edgesAmount = clamp(1. + uniforms.u_dispersionShift, 0., 1.);
  float shiftCircle = exp2(uniforms.u_dispersionShift - clamp(uniforms.u_dispersionShift, -1., 1.));
  float dispersion = uniforms.u_dispersion * mix(edgesAmount, centerAmount, innerCircleMask(radius, inradius * shiftCircle));
  float dispersionPower = pow(dispersion, .8);

  float warpedRadius = length(warpedFromCenter);
  float swirlAngle = uniforms.u_swirl * .4 * PI * spreadStrength * uniforms.u_spread * min(1., inradius / max(warpedRadius, 1e-4));

  float3 colorSum = float3(0.);
  float3 weightSum = float3(0.);
  float coverSum = 0.;

  for (int i = 0; i < 50; i++) {
    if (i >= countInteger) break;

    float layer = float(i);
    float hue = hueBase + layer * invCount;

    float spread = layer * invSpan;
    if (uniforms.u_bias != 0.) spread = dispersionCurve(spread, biasPower);

    // mix(axis, -axis, spread) is axis scaled by the signed position along the fan
    float fanPos = 1. - 2. * spread;
    float2 tapUV = baseUV + spreadAxis * fanPos - .5;

    if (uniforms.u_swirl != 0.) {
      tapUV.x *= imageAspectRatio;
      tapUV = rotate(tapUV, swirlAngle * fanPos);
      tapUV.x *= invAspect;
    }

    float4 tap = sampleOverWhite(tapUV + tapBias);
    float3 weight = 1. - dispersionPower * hueColor(hue);

    colorSum += tap.rgb * weight;
    weightSum += weight;
    coverSum += tap.a;
  }

  float3 color = colorSum / max(weightSum, 1e-4);
  float coverAvg = coverSum * invCount;

  float ground = min(color.r, min(color.g, color.b));
  float alpha = max(coverAvg, 1. - ground);
  float3 premult = max(color - (1. - alpha), 0.);
  fragColor = float4(premult, alpha) * bulgeFade;

  if (uniforms.u_grainOverlay > 0.) {
    float grain = valueNoise(rotate(grainUV, 1.) + float2(3.));
    grain = mix(grain, valueNoise(rotate(grainUV, 2.) + float2(-1.)), .5);
    grain = pow(grain, 1.3);
    float grainV = grain * 2. - 1.;
    float grainStrength = pow(overlayAmount(uniforms.u_grainOverlay) * abs(grainV), .8) * fragColor.a;
    fragColor.rgb = mix(fragColor.rgb, float3(step(0., grainV)) * fragColor.a, min(1.0, .35 * grainStrength));
  }
  return fragColor;
}

};

fragment float4 lens_distortion_fragment(
  VertexOutput in [[stage_in]],
  constant LensDistortionUniforms& uniforms [[buffer(0)]],
  constant VertexUniforms& vertexUniforms [[buffer(1)]],
  texture2d<float> imageTexture [[texture(0)]],
  texture2d<float> noiseTexture [[texture(1)]]) {
  LensDistortionEffect effect{uniforms, imageTexture, noiseTexture, in.imageUV, vertexUniforms.u_imageAspectRatio};
  return effect.render();
}
