#include <metal_stdlib>
#include "Common.h"
#include "ShaderTypes.h"

using namespace metal;

struct SpiralUniforms {
    float u_time;
    float4 u_colorBack;
    float4 u_colorFront;
    float u_density;
    float u_distortion;
    float u_strokeWidth;
    float u_strokeCap;
    float u_strokeTaper;
    float u_noise;
    float u_noiseFrequency;
    float u_softness;
};

fragment float4 spiral_fragment(VertexOutput in [[stage_in]],
                                constant SpiralUniforms &uniforms [[buffer(0)]]) {
    float2 uv = 2.0 * in.patternUV;
    float t = uniforms.u_time;
    float r = max(length(uv), 1e-6);
    float density = clamp(uniforms.u_density, 0.0, 1.0);
    float l = pow(r, density);
    float angle = atan2(uv.y, uv.x) - t;
    float angleNormalised = angle / TWO_PI;

    if (uniforms.u_noise > 0.0) {
        angleNormalised += 0.125 * uniforms.u_noise * snoise(16.0 * pow(uniforms.u_noiseFrequency, 3.0) * uv);
    }

    float offset = l + angleNormalised;
    offset -= uniforms.u_distortion * (sin(4.0 * l - 0.5 * t) * cos(PI + l + 0.5 * t));
    float stripe = fract(offset);

    float shape = 2.0 * abs(stripe - 0.5);

    // Differentiate the angular term analytically across the atan2 seam.
    float2 uvDx = dfdx(uv);
    float2 uvDy = dfdy(uv);
    float rGrad = max(r, 1e-3);
    float2 angleGrad = float2(uv.x * uvDx.y - uv.y * uvDx.x, uv.x * uvDy.y - uv.y * uvDy.x) / rGrad / rGrad / TWO_PI;
    float smoothOffset = offset - angle / TWO_PI;
    float2 offsetGrad = float2(dfdx(smoothOffset), dfdy(smoothOffset)) + angleGrad;
    float fw = length(offsetGrad);
    float pixelSize = fw;
    float softness = uniforms.u_softness;

    float cap = sqrt(sqrt(density)) * clamp(uniforms.u_strokeCap, 0.0, 1.0);
    if (cap > 0.0) {
        float capDensity = max(density, 1e-3);
        float radialGrad = capDensity * l / r;
        float widthFix = radialGrad / length(float2(radialGrad, 1.0 / (TWO_PI * r)));
        widthFix = mix(1.0, widthFix, sqrt(cap));
        float strokeDist = 0.5 * (1.0 - shape) * widthFix;
        float halfWidth = 0.5 * clamp(uniforms.u_strokeWidth, 0.0, 1.0);
        float capU = (1.0 - cap) * halfWidth;
        float capAngle = t - TWO_PI * (capU - uniforms.u_distortion * sin(4.0 * capU - 0.5 * t) * cos(PI + capU + 0.5 * t));
        float2 capCenter = pow(capU, 1.0 / capDensity) * float2(cos(capAngle), sin(capAngle));
        float capDist = length(uv - capCenter) * max(capDensity * pow(0.5, capDensity - 1.0), 1.0);
        float blend = max(cap * halfWidth, 1e-4);
        capDist += (1.0 - cap) * halfWidth;
        float h = clamp(0.5 + 0.5 * (capDist - strokeDist) / blend, 0.0, 1.0);
        float dist = mix(capDist, strokeDist, h) - blend * h * (1.0 - h);
        float capShape = 1.0 - 2.0 * dist;
        float distPixel = length(float2(dfdx(dist), dfdy(dist)));
        float grow = step(shape, capShape);
        pixelSize = mix(pixelSize, mix(distPixel, fw * widthFix, step(1.0, h)), grow);
        float2 capGrad = float2(dfdx(capDist), dfdy(capDist));
        float2 strokeGrad = widthFix * offsetGrad;
        float side = clamp(4.0 * sin(TWO_PI * stripe), -1.0, 1.0);
        float blended = length(mix(capGrad, sign(side) * strokeGrad, h));
        float crossing = length(float2((1.0 - h) * length(capGrad), h * length(strokeGrad)));
        softness *= mix(crossing, blended, abs(side) * (1.0 - smoothstep(0.1, 0.5, uniforms.u_softness))) / max(fw, 1e-5);
        shape = max(shape, capShape);
    }

    float minWidth = min(pixelSize, 0.5);
    float baseWidth = clamp(uniforms.u_strokeWidth, minWidth, 1.0 - minWidth);
    float taper = clamp(uniforms.u_strokeTaper, -1.0, 1.0);
    float taperFactor = 1.0 - max(taper, 0.0) * l - max(-taper, 0.0) * (1.0 - l);
    float taperCut = 0.5 * minWidth / max(baseWidth, 1e-5);
    float taperPixel = max(fwidth(taperFactor), 1e-5);
    float taperSoftness = abs(taper) * uniforms.u_softness;
    float taperEnd = clamp((taperFactor - taperCut + 0.5 * taperPixel) / (taperPixel + taperSoftness), 0.0, 1.0);
    taperEnd = mix(taperEnd, taperEnd * taperEnd * (3.0 - 2.0 * taperEnd), taperSoftness / (taperSoftness + taperPixel));
    float strokeWidth = min(max(baseWidth * taperFactor, minWidth), 1.0);
    float width = 1.0 - strokeWidth;

    float edgeWidth = max(pixelSize + softness, 1e-6);
    float edge = clamp((shape - width + edgeWidth) / (2.0 * edgeWidth), 0.0, 1.0);
    float res = mix(edge, edge * edge * (3.0 - 2.0 * edge), softness / edgeWidth);
    res *= taperEnd;
    res = mix(res, 1.0, clamp(1.0 - width / max(pixelSize, 1e-4), 0.0, 1.0));
    res = mix(res, clamp(uniforms.u_strokeWidth, 0.0, 1.0) * clamp(taperFactor, 0.0, 1.0), smoothstep(0.3, 0.7, fw));

    float3 fgColor = uniforms.u_colorFront.rgb * uniforms.u_colorFront.a;
    float fgOpacity = uniforms.u_colorFront.a;
    float3 bgColor = uniforms.u_colorBack.rgb * uniforms.u_colorBack.a;
    float bgOpacity = uniforms.u_colorBack.a;

    float3 color = fgColor * res;
    float opacity = fgOpacity * res;

    float3 colorLinear = pow(uniforms.u_colorFront.rgb, float3(2.2)) * opacity + pow(uniforms.u_colorBack.rgb, float3(2.2)) * bgOpacity * (1.0 - opacity);

    color += bgColor * (1.0 - opacity);
    opacity += bgOpacity * (1.0 - opacity);

    colorLinear = pow(colorLinear / max(opacity, 1e-4), float3(1.0 / 2.2)) * opacity;
    color = mix(color, colorLinear, pixelSize / edgeWidth);

    color = applyColorBandingFix(color, in.position.xy);

    return float4(color, opacity);
}
