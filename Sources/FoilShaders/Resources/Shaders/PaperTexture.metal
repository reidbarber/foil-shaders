#include <metal_stdlib>
#include "Common.h"
#include "ShaderTypes.h"
using namespace metal;

// Ported from Paper Shaders 0.0.84 (0b37965).
struct PaperTextureUniforms {
  uint u_isImage;
  float4 u_colorBack;
  float4 u_colorPaper;
  float4 u_colorShadow;
  float u_blending;
  float u_distortion;
  uint u_clip;
  float u_angle;
  float u_seed;
  float u_roughness;
  float u_roughnessSize;
  float u_roughnessRows;
  float u_fiber;
  float u_fiberSize;
  float u_folds;
  float u_foldSizeX;
  float u_foldSizeY;
  float u_foldOffsetX;
  float u_foldOffsetY;
  float u_wrinkles;
  float u_wrinkleSize;
  float u_crumples;
  float u_crumpleCount;
  float u_drops;
};

struct PaperTextureEffect {
  constant PaperTextureUniforms& uniforms;
  texture2d<float> imageTexture;
  texture2d<float> noiseTexture;
  float2 imageUVInput;
  float imageAspectRatio;







float getUvFrame(float2 uv) {
  float2 invAA = .5 / clamp(fwidth(uv), 1e-5, .02);
  float2 lo = clamp(uv * invAA + .5, 0., 1.);
  float2 hi = clamp((1. - uv) * invAA + .5, 0., 1.);
  return lo.x * hi.x * lo.y * hi.y;
}

float lst(float edge0, float edge1, float x) {
  return clamp((x - edge0) / (edge1 - edge0), 0.0, 1.0);
}





float getRoughness(float2 p, float2 lightDir, float2 seedShift, float basePixel) {
  float2 u = p / float2(2, 4);
  float w = 100. * basePixel;
  float eps = 4. * w;

  float size = sizeScale(uniforms.u_roughnessSize, 3.2, .8);
  float logLac = log2(2.1);
  float level = -log2(w + 1e-8) / logLac;
  float baseLevel = floor(level) - 2.;
  float fade = fract(level);

  float2 px = (u.x + float2(eps, -eps)) * .1;
  float py = u.y * .1;

  float2 sum = float2(0.);
  float norm = 0., amp = .5;
  float freq = exp2(baseLevel * logLac);
  for (int i = 0; i < 4; i++) {
    float absIdx = baseLevel + float(i);
    float2 qx = size * px * freq;
    float qy = size * py * freq;

    float wi = 1.;
    if (i == 0) wi = 1. - fade;
    if (i == 3) wi = fade;

    float2 fx = fract(qx);
    float fy = fract(qy);
    float2 shift = .5 + absIdx * .3 + seedShift;
    float uvY = floor(qy) / 50. + shift.y;
    float2 s0a = noiseTexture.sample(linearSampler, fract(float2(floor(qx.x) / 50. + shift.x, uvY)), metal::level(0.)).rg;
    float2 s1a = noiseTexture.sample(linearSampler, fract(float2( ceil(qx.x) / 50. + shift.x, uvY)), metal::level(0.)).rg;
    float2 s0b = noiseTexture.sample(linearSampler, fract(float2(floor(qx.y) / 50. + shift.x, uvY)), metal::level(0.)).rg;
    float2 s1b = noiseTexture.sample(linearSampler, fract(float2( ceil(qx.y) / 50. + shift.x, uvY)), metal::level(0.)).rg;
    float2 ny0 = mix(float2(s0a.r, s0b.r), float2(s0a.g, s0b.g), fy);
    float2 ny1 = mix(float2(s1a.r, s1b.r), float2(s1a.g, s1b.g), fy);
    float2 n = mix(ny0, ny1, fx);

    sum += amp * wi * n;
    norm += amp * wi;
    amp *= .8;
    freq *= 2.1;
  }

  float2 r = sum / norm;
  float dx = .5 + r.x - r.y;
  float grain = 3. * dx * dx - .7;

  float rowBand = fract(dot(p, lightDir) * .05 * size);
  return grain + .6 * uniforms.u_roughnessRows * (rowBand - .5);
}

float getFiber(float2 p, float2 seedShift, float basePixel) {
  float size = sizeScale(uniforms.u_fiberSize, 4., 1.);
  float w = 50. * basePixel;
  float level = -log2(w + 1e-8);
  float baseLevel = floor(level) - 3.;
  float fade = fract(level);

  float2 grad = float2(0.);
  float scale = 1.;
  float amp = 1.;
  float freq = pow(1.7, baseLevel);
  for (int i = 0; i < 5; i++) {
    float absIdx = baseLevel + float(i);
    float2 q = size * p * freq;

    float an = absIdx * .8;
    float rc = cos(an), rs = sin(an);
    q = float2(rc * q.x - rs * q.y, rs * q.x + rc * q.y);

    float wi = 1.;
    if (i == 0) wi = 1. - fade;
    if (i == 4) wi = fade;

    float2 iq = floor(q);
    float2 fq = fract(q);
    float shift = absIdx * .3;
    float4 uv = fract(float4(iq, iq + 1.) / 50. + .5 + shift + seedShift.xyxy);
    float aF = noiseTexture.sample(linearSampler, uv.xy, metal::level(0.)).b;
    float bF = noiseTexture.sample(linearSampler, uv.zy, metal::level(0.)).b;
    float cF = noiseTexture.sample(linearSampler, uv.xw, metal::level(0.)).b;
    float dF = noiseTexture.sample(linearSampler, uv.zw, metal::level(0.)).b;
    float2 u = fq * fq * (3. - 2. * fq);
    float2 du = 8. * fq * (1. - fq);
    float dx = du.x * mix(bF - aF, dF - cF, u.y);
    float dy = du.y * mix(cF - aF, dF - bF, u.x);
    grad += wi * amp * scale * float2(rc * dx + rs * dy, -rs * dx + rc * dy);
    scale *= 1.7;
    amp *= .5;
    freq *= 1.7;
  }

  return clamp(.333 * length(grad), 0., 1.);
}

float2 smoothNoise(float2 p) {
  float2 t = p * 50. - .5;
  float2 i = floor(t);
  float2 f = fract(t);
  f = f * f * (3. - 2. * f);
  return noiseTexture.sample(linearSampler, fract((i + f + .5) / float2(50.)), metal::level(0.)).rg;
}

float getDrops(float2 uv, float2 seedShift) {
  float2 iDropsUV = floor(uv);
  float2 fDropsUV = fract(uv);
  float dropsMinDist = 1.;
  for (int y = -1; y < 2; y += 1) {
    for (int x = -1; x < 2; x += 1) {
      float2 neighbor = float2(float(y), float(x));
      float2 offset = hash22(iDropsUV + neighbor + 50. * seedShift);
      float2 pos = neighbor + offset - fDropsUV;
      dropsMinDist *= min(1., dot(pos, pos));
    }
  }
  return .5 * lst(.09, .08, sqrt(sqrt(dropsMinDist)));
}

float2 getCellTilt(float idx, float radius) {
  float2 rand = hash22(float2(idx + 31., idx * uniforms.u_seed + 17.));
  float an = rand.x * TWO_PI;
  return float2(cos(an), sin(an)) * mix(.3, 1.7, rand.y * rand.y) * mix(.7, 1., radius);
}

float2 getCrumpleDetail(float2 uv, float freq, float shift, float basePixel, thread float& depth) {
  depth = 0.;
  float2 v = uv * freq;
  float pixel = .9 * freq * basePixel;
  float2 base = floor(v);
  float n1 = 9., n2 = 9.;
  float2 s1 = float2(0.), s2 = float2(0.), q1 = float2(0.), q2 = float2(0.);

  for (int y = -1; y <= 1; y++) {
    for (int x = -1; x <= 1; x++) {
      float2 cell = base + float2(float(x), float(y));
      float2 q = hash22(float2(cell.y * 1.9 + 3.1 + shift, cell.x * 1.3 + .11 * uniforms.u_seed));
      float keep = .8;
      if (q.y > keep) continue;

      float2 r = hash22(float2(cell.x + .37 * uniforms.u_seed + shift + 11.1, cell.y - .21 * uniforms.u_seed + 5.7));
      float2 s = cell + .06 + .88 * r;

      float2 d = v - s;
      float dsq = dot(d, d);
      if (dsq < n1) {
        n2 = n1;
        s2 = s1;
        q2 = q1;
        n1 = dsq;
        s1 = s;
        q1 = q;
      } else if (dsq < n2) {
        n2 = dsq;
        s2 = s;
        q2 = q;
      }
    }
  }

  if (n1 > 8.) return float2(0.);

  float an1 = q1.x * TWO_PI, mag1 = q1.y / .8;
  float2 t1 = float2(cos(an1), sin(an1)) * mix(.3, 1.7, mag1 * mag1);
  float an2 = q2.x * TWO_PI, mag2 = q2.y / .8;
  float2 t2 = float2(cos(an2), sin(an2)) * mix(.3, 1.7, mag2 * mag2);

  float2 span = s1 - s2;
  float spanLen = max(length(span), 1e-4);
  float toEdge = (n2 - n1) / (2. * spanLen);

  float pair = hash21(s1 + s2 + 1.7 * abs(s1 - s2));
  float pairSoft = .05 + .1 * step(pair, .4);
  float b = clamp(toEdge / max(1.5 * pixel, .5 * pairSoft), 0., 1.);
  b = b * b * (3. - 2. * b);
  float d1 = max(sqrt(n1), 1e-4);
  depth = .2 * d1;
  float shoulderAmt = max(0., 1. - toEdge / .42) * b;
  float2 shoulder = float2(0.);
  if (shoulderAmt > 0.) {
    float d2 = max(sqrt(n2), 1e-4);
    shoulder = shoulderAmt * ((v - s2) / d2 - (v - s1) / d1);
  }

  float2 mid = .5 * (t1 + t2);
  return mid + (t1 - mid) * b + .9 * shoulder;
}

float4 getCrumples(float2 uv) {
  float crumpleN = max(2., floor(uniforms.u_crumpleCount + .5));
  float near = 60000., nearB = 60000.;
  float idx = 0., rad = 0.;
  float2 nearP = float2(0.), nearPb = float2(0.);
  float4 seeds[15];
  for (int i = 0; i < 15; i++) {
    if (float(i) >= crumpleN) break;
    float2 rand = hash22(float2(float(i), float(i) * uniforms.u_seed));
    float an = rand.x * TWO_PI;
    float2 p = float2(cos(an), sin(an)) * rand.y;
    seeds[i] = float4(p, rand);

    float2 d = uv - p;
    float dsq = dot(d, d);
    if (dsq < near) {
      nearB = near;
      nearPb = nearP;
      near = dsq;
      idx = float(i);
      rad = rand.y;
      nearP = p;
    } else if (dsq < nearB) {
      nearB = dsq;
      nearPb = p;
    }
  }
  float l = sqrt(near), lb = sqrt(nearB);
  float2 dir = (uv - nearP) / max(l, 1e-4);
  float edge = lst(0., .5, lb - l);

  float shoulderLimit = l + .5;

  float2 tilt = getCellTilt(idx, rad);
  float tiltSum = 1.;
  float2 wide = float2(0.);
  float wideSum = 0.;
  float toEdge = 9., edgeSoft = 0.;

  for (int i = 0; i < 15; i++) {
    if (float(i) >= crumpleN) break;
    if (float(i) == idx) continue;
    float4 seed = seeds[i];
    float2 p = seed.xy;
    float2 rand = seed.zw;

    float2 d = uv - p;
    float dsq = dot(d, d);

    if (dsq < shoulderLimit * shoulderLimit) {
      float di = sqrt(dsq);
      float shoulder = lst(.5, 0., di - l);
      wide += shoulder * (d / max(di, 1e-4) - dir);
      wideSum += shoulder;
    }

    float pairSoft = .01 + .05 * step(.2, rand.x) + .3 * rand.y;
    float toBisector = (dsq - near) / (.2 * max(length(p - nearP), 1e-4));
    if (toBisector < toEdge) {
      toEdge = toBisector;
      edgeSoft = pairSoft;
    }

    float w = 1. - toBisector / pairSoft;
    if (w > 0.) {
      w *= w;
      tilt += w * getCellTilt(float(i), rand.y);
      tiltSum += w;
    }
  }

  float blend = clamp(toEdge / edgeSoft, 0., 1.);
  float2 sharp = (1. - edge) * ((uv - nearPb) / max(lb, 1e-4) - dir);
  float2 rounding = mix(sharp, wide / max(wideSum, 1.), min(2. * edgeSoft, 1.));
  float radial = l / max(l + toEdge, 1e-4);

  return float4(tilt / tiltSum + rounding * blend * radial, .2 * l, edge);
}

void getFolds(float2 coord, float2 offset, float2 count, float2 noise, float2 baseFwidth, thread float2& slope, thread float2& dark, thread float2& lift) {
  float2 g = coord * count + .5 * offset + noise;
  float2 dx = fract(g) - .5;
  float2 adx = abs(dx);
  float foldRadius = .3;
  float2 t = clamp(adx / foldRadius, 0., 1.);
  dark = t * t * (3. - 2. * t);
  lift = 1. - t;
  lift *= lift;

  float2 crease = clamp(dx / max(count * baseFwidth, 1e-5), -1., 1.);
  slope = crease * (1. - dark);

  float2 lineWidth = .02 * count * mix(float2(2.5), float2(.8), dark.yx) + .1 * noise;
  slope -= 1. - smoothstep(float2(0.), lineWidth, adx);
}

float4 render() {
  float4 fragColor;

  float2 patternUV = (imageUVInput - .5) * float2(imageAspectRatio, 1.);
  float basePixel = max(length(dfdx(patternUV)), length(dfdy(patternUV)));
  float2 baseFwidth = fwidth(patternUV);

  float pattern = 0.;

  float crumpleDepth = 0.;
  float wrinkleDepth = 0.;
  float foldDepth = 0.;
  float roughness = 0.;
  float fiber = 0.;
  float drops = 0.;

  float grazing = 0.7;
  float lightRad = radians(uniforms.u_angle);
  float2 lightDir = float2(sin(lightRad), -cos(lightRad));
  float foldAngleInSector = mod(uniforms.u_angle, 90.);
  float foldLightRad = radians(uniforms.u_angle - foldAngleInSector + mix(12., 78., foldAngleInSector / 90.));
  float2 foldLightDir = float2(sin(foldLightRad), -cos(foldLightRad));
  float2 relief = float2(0.);
  float2 foldSlope = float2(0.);
  float reliefAmount = 0.;
  float foldInk = 1.;
  float2 crumpleFlow = float2(0.);

  float2 warpNoise = float2(0.);
  if (uniforms.u_crumples > 0. || uniforms.u_folds > 0. || uniforms.u_wrinkles > 0.) {
    warpNoise = smoothNoise(patternUV * .1 + .2 + .6 * fract(.017 * uniforms.u_seed)) - .5;
  }
  float2 crumplesUV = (patternUV * .9) + .012 * warpNoise;

  if (uniforms.u_crumples > 0.) {
    float4 crumples = getCrumples(crumplesUV);

    float2 crumpleTilt = .5 * uniforms.u_crumples * crumples.xy;
    crumpleTilt -= .1 * max(dot(crumpleTilt, lightDir), 0.) * lightDir;
    relief += crumpleTilt;
    reliefAmount += .6 * uniforms.u_crumples;
    crumpleFlow = crumples.w * crumpleTilt;

    crumpleDepth = clamp(5. * crumples.z, 0., 1.);
  }

  if (uniforms.u_wrinkles > 0.) {
    float detailFreq = sizeScale(uniforms.u_wrinkleSize, 10., 1.);
    float detailAmp = .2;
    float2 detailGrad = float2(0.);
    float detailDepth = 0., depthSum = 0.;
    for (int i = 0; i < 3; i++) {
      float layerDepth;
      detailGrad += detailAmp * getCrumpleDetail(crumplesUV, detailFreq, 31. * float(i), basePixel, layerDepth);
      detailDepth += detailAmp * layerDepth;
      depthSum += detailAmp;
      detailAmp *= (.5 + .2 * detailGrad.x);
      detailFreq *= 2.1;
    }

    float2 detailTilt = 1.5 * uniforms.u_wrinkles * detailGrad;
    detailTilt -= .65 * max(dot(detailTilt, lightDir), 0.) * lightDir;
    relief += detailTilt;
    reliefAmount += .6 * uniforms.u_wrinkles;

    wrinkleDepth = clamp(5. * detailDepth / max(depthSum, 1e-4), 0., 1.);
  }

  if (uniforms.u_folds > 0.) {
    float2 foldOffset = float2(1. - 2. * uniforms.u_foldOffsetX, 1. - 2. * uniforms.u_foldOffsetY);
    float2 foldCount = float2(sizeScale(uniforms.u_foldSizeX, 3., .5), sizeScale(uniforms.u_foldSizeY, 3., .5));
    float2 foldNoise = .005 * warpNoise * foldCount;
    float2 uv = patternUV + .03 * crumpleFlow;

    float2 slope, dark, lift;
    getFolds(uv, foldOffset, foldCount, foldNoise, baseFwidth, slope, dark, lift);

    foldSlope = uniforms.u_folds * slope;
    reliefAmount += 1. * uniforms.u_folds;
    float2 ink = mix(float2(.96), float2(1.), dark);
    float flatness = dark.x * dark.y;
    foldInk *= mix(1., ink.x * ink.y * mix(.5, .3, flatness), uniforms.u_folds);

    foldDepth = uniforms.u_folds * (lift.y * foldLightDir.y - lift.x * foldLightDir.x);
  }

  float unlit = cos(grazing);
  float lit = unlit;

  if (reliefAmount > 0.) {
    float lightFalloff = clamp(.5 + dot(imageUVInput - .5, lightDir), 0., 1.);
    float lightPower = mix(.5, 1., lightFalloff);
    float slope = clamp(dot(relief, lightDir) + dot(foldSlope, foldLightDir), -1.2, 1.2);
    lit = max(cos(slope + grazing), 0.);

    pattern += (clamp(reliefAmount, 0., 1.) * unlit + (lit - unlit)) * foldInk * lightPower;
  }

  patternUV += .04 * crumpleFlow;

  float2 seedShift = floor(fract(uniforms.u_seed * float2(.7548776662, .5698402909)) * 50.) / 50.;

  if (uniforms.u_roughness > 0.) {
    roughness = uniforms.u_roughness * getRoughness(1000. * patternUV, lightDir, seedShift, basePixel);
    pattern += roughness;
  }

  if (uniforms.u_fiber > 0.) {
    fiber = uniforms.u_fiber * getFiber(50. * patternUV, seedShift, basePixel);
    pattern += fiber;
  }

  if (uniforms.u_drops > 0.) {
    drops = uniforms.u_drops * getDrops(patternUV * 10., seedShift);
  }

  pattern = clamp(pattern, 0., 1.);

  float3 backColor = uniforms.u_colorBack.rgb * uniforms.u_colorBack.a;
  float backOpacity = uniforms.u_colorBack.a;
  float3 baseColor = uniforms.u_colorPaper.rgb * uniforms.u_colorPaper.a;
  float baseOpacity = uniforms.u_colorPaper.a;
  float3 shadowColor = uniforms.u_colorShadow.rgb * uniforms.u_colorShadow.a;
  float shadowOpacity = uniforms.u_colorShadow.a;

  float notClipped = uniforms.u_clip ? .1 : 1.;
  float2 imageCenteredUV = imageUVInput - .5;
  float edgeDist = 2. * max(abs(imageCenteredUV.x), abs(imageCenteredUV.y));
  float wrinkleDistortion = mix(.38, .0175, smoothstep(0., 1., edgeDist));
  float scaleDistortion = .15 * uniforms.u_crumples * (crumpleDepth - .5) + wrinkleDistortion * uniforms.u_wrinkles * (wrinkleDepth - .5) + .05 * foldDepth;
  float2 linearDistortion = notClipped * .002 * lightDir * drops;
  float radialDistortion = notClipped * .02 * (roughness + fiber);
  float2 centeredUV = imageCenteredUV * (1. - uniforms.u_distortion * scaleDistortion);
  centeredUV -= uniforms.u_distortion * linearDistortion;
  float2 imageUV = .5 + centeredUV * (1. - abs(uniforms.u_distortion) * radialDistortion * dot(centeredUV, centeredUV));

  float3 color = shadowColor * pattern;
  float opacity = shadowOpacity * pattern;
  color += baseColor * (1. - opacity);
  opacity += baseOpacity * (1. - opacity);

  if (uniforms.u_isImage) {
    float frame = getUvFrame(imageUV);
    float4 image = straightColor(imageTexture.sample(linearMipSampler, imageUV));
    frame *= image.a;

    float maxC = max(max(image.r, image.g), image.b);
    float minC = min(min(image.r, image.g), image.b);
    float sat = maxC > 0. ? (maxC - minC) / maxC : 0.;
    float midC = image.r + image.g + image.b - maxC - minC;
    float secondaryness = maxC > minC ? (midC - minC) / (maxC - minC) : 0.;
    float satDampen = sat * (1. - .5 * secondaryness);
    float darkDampen = 1. - dot(float3(.2126, .7152, .0722), image.rgb);
    float dampen = mix(0., .7, uniforms.u_blending) * max(satDampen, darkDampen);

    float3 paper = float3(1.) - opacity + color;
    float3 pic = image.rgb * paper * uniforms.u_blending + image.rgb * (1. - uniforms.u_blending);
    pic = mix(pic, float3(1.), .6 * pow(dampen, 2. + 3. * pattern));

    color = mix(color, pic, frame);
    opacity = frame + opacity * (1. - frame);

    if (uniforms.u_clip) {
      color *= frame;
      opacity *= frame;
    }
  }

  color *= mix(float3(1.), .5 * uniforms.u_colorShadow.rgb, drops * shadowOpacity);

  color += backColor * (1. - opacity);
  opacity += backOpacity * (1. - opacity);

  fragColor = float4(color, opacity);
  return fragColor;
}

};

fragment float4 paper_texture_fragment(
  VertexOutput in [[stage_in]],
  constant PaperTextureUniforms& uniforms [[buffer(0)]],
  constant VertexUniforms& vertexUniforms [[buffer(1)]],
  texture2d<float> imageTexture [[texture(0)]],
  texture2d<float> noiseTexture [[texture(1)]]) {
  PaperTextureEffect effect{uniforms, imageTexture, noiseTexture, in.imageUV, vertexUniforms.u_imageAspectRatio};
  return effect.render();
}
