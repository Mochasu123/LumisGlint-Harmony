#include <napi/native_api.h>
#include <EGL/egl.h>
#include <GLES3/gl3.h>
#include <native_window/external_window.h>
#include <hilog/log.h>

#include <atomic>
#include <chrono>
#include <cmath>
#include <condition_variable>
#include <cstdint>
#include <cstring>
#include <deque>
#include <mutex>
#include <string>
#include <thread>
#include <unordered_map>
#include <vector>

#undef LOG_DOMAIN
#undef LOG_TAG
#define LOG_DOMAIN 0x0000
#define LOG_TAG "GlintShaderGL"

namespace {

const char* kVertexShaderSrc = R"(#version 300 es
layout(location = 0) in vec2 aPos;
out vec2 vUv;
void main() {
    vUv = aPos * 0.5 + 0.5;
    gl_Position = vec4(aPos, 0.0, 1.0);
}
)";

// High-precision GPU procedural GLSL ES 3.00 shaders for LumisGlint's 6 curated palettes:
// 0: sky (晴空纯净), 1: paper (流光宣纸), 2: celadon (雾光玉青),
// 3: blossom (丝绒绯红), 4: sage (树影年轮), 5: slate (月光石板)
const char* kFragmentShaderSrc = R"(#version 300 es
precision highp float;

in vec2 vUv;
out vec4 fragColor;

uniform float uTime;
uniform vec2 uRes;
uniform float uTheme; // 0:sky 1:paper 2:celadon 3:blossom 4:sage 5:slate
uniform float uDark;  // 0.0: light, 1.0: dark

vec2 hash2(vec2 p) {
    p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
    return fract(sin(p) * 43758.5453123);
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    float a = fract(sin(dot(i, vec2(127.1, 311.7))) * 43758.5453123);
    float b = fract(sin(dot(i + vec2(1.0, 0.0), vec2(127.1, 311.7))) * 43758.5453123);
    float c = fract(sin(dot(i + vec2(0.0, 1.0), vec2(127.1, 311.7))) * 43758.5453123);
    float d = fract(sin(dot(i + vec2(1.0, 1.0), vec2(127.1, 311.7))) * 43758.5453123);
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 4; i++) {
        v += a * noise(p);
        p = p * 2.03 + vec2(1.7, 9.2);
        a *= 0.5;
    }
    return v;
}

vec2 voronoi(vec2 x, float t) {
    vec2 n = floor(x);
    vec2 f = fract(x);
    float md = 8.0;
    float md2 = 8.0;
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            vec2 g = vec2(float(i), float(j));
            vec2 o = 0.5 + 0.42 * sin(t + 6.2831853 * hash2(n + g));
            vec2 r = g + o - f;
            float d = dot(r, r);
            if (d < md) {
                md2 = md;
                md = d;
            } else if (d < md2) {
                md2 = d;
            }
        }
    }
    return vec2(sqrt(md), sqrt(md2) - sqrt(md));
}

void main() {
    vec2 uv = vUv;
    float aspect = uRes.x / max(1.0, uRes.y);
    vec2 p = vec2(uv.x * aspect, uv.y);

    if (uTheme < 0.5) {
        // 0: SKY — Pure Mist-Blue Daylight Silk / Deep Sapphire Aurora
        float t = uTime * 0.42;
        vec2 q = p * 1.42;
        float w1 = fbm(q + vec2(t * 0.22, -t * 0.14));
        float w2 = fbm(q * 1.65 + vec2(w1 * 1.85, -w1 * 1.40) + vec2(-t * 0.14, t * 0.11));
        float wave = sin((p.x * 3.1 - p.y * 2.2) + w2 * 4.8 - t * 0.85) * 0.5 + 0.5;
        float sheen = pow(smoothstep(0.46, 0.98, wave), 2.2);
        float ribbon = exp(-pow((w2 - 0.52) * 14.0, 2.0));

        vec3 baseA = mix(vec3(0.945, 0.968, 0.996), vec3(0.055, 0.088, 0.165), uDark);
        vec3 baseB = mix(vec3(0.840, 0.908, 0.988), vec3(0.095, 0.165, 0.305), uDark);
        vec3 azure = mix(vec3(0.580, 0.775, 0.988), vec3(0.165, 0.345, 0.640), uDark);
        vec3 glint = mix(vec3(1.000, 1.000, 1.000), vec3(0.450, 0.680, 0.980), uDark);

        vec3 col = mix(baseA, baseB, smoothstep(0.15, 0.85, w1 * 0.58 + uv.x * 0.42));
        col = mix(col, azure, smoothstep(0.38, 0.88, w2) * 0.42);
        col = mix(col, glint, sheen * 0.44 + ribbon * 0.22);
        fragColor = vec4(col, 1.0);
    } else if (uTheme < 1.5) {
        // 1: PAPER SILK — Flowing Watercolor Parchment × Crisp Gold Silk Ridges
        float t = uTime * 0.50;
        vec2 q = p * 1.48;
        float w1 = fbm(q + vec2(t * 0.24, -t * 0.15));
        float w2 = fbm(q * 1.68 + vec2(w1 * 2.25, -w1 * 1.85) + vec2(-t * 0.16, t * 0.12));

        float fold = sin((p.x * 3.8 - p.y * 2.4) + w2 * 5.8 - t * 1.05) * 0.5 + 0.5;
        float crest = pow(smoothstep(0.42, 0.98, fold), 2.1);

        float edge1 = exp(-pow((w2 - 0.54) * 16.0, 2.0));
        float edge2 = exp(-pow((w2 - 0.34) * 18.0, 2.0));
        float edge3 = exp(-pow((w1 - 0.58) * 18.0, 2.0));
        float inkEdge = clamp(edge1 * 0.68 + edge2 * 0.50 + edge3 * 0.28, 0.0, 1.0);

        float sunWash = smoothstep(-0.15, 1.05, (uv.x * 0.55 + uv.y * 0.75) + (w1 - 0.5) * 0.32);

        vec3 paperIvory = mix(vec3(0.968, 0.942, 0.896), vec3(0.165, 0.130, 0.098), uDark);
        vec3 warmSand   = mix(vec3(0.875, 0.808, 0.718), vec3(0.110, 0.084, 0.064), uDark);
        vec3 apricot    = mix(vec3(0.930, 0.802, 0.678), vec3(0.285, 0.195, 0.125), uDark);
        vec3 celadon    = mix(vec3(0.790, 0.862, 0.852), vec3(0.145, 0.185, 0.178), uDark);
        vec3 sunSilk    = mix(vec3(1.000, 0.984, 0.944), vec3(0.440, 0.330, 0.215), uDark);
        vec3 goldOchre  = mix(vec3(0.705, 0.555, 0.395), vec3(0.650, 0.485, 0.310), uDark);

        vec3 col = mix(warmSand, paperIvory, smoothstep(0.18, 0.78, w1 * 0.52 + fold * 0.48));
        col = mix(col, apricot, smoothstep(0.40, 0.86, w2) * 0.48);
        col = mix(col, celadon, smoothstep(0.48, 0.88, 1.0 - w1) * 0.34);
        col = mix(col, sunSilk, crest * 0.56 + sunWash * 0.18);
        col = mix(col, goldOchre, inkEdge * 0.44);
        fragColor = vec4(col, 1.0);
    } else if (uTheme < 2.5) {
        // 2: CELADON (ZERO) — Crystalline Jade Water Caustics (Voronoi f2 - f1 web)
        float t = uTime * 0.72;
        vec2 q = p * 3.1 + 0.22 * vec2(sin(p.y * 3.5 + t), cos(p.x * 3.2 - t * 0.85));
        vec2 v1 = voronoi(q, t);
        vec2 v2 = voronoi(q * 1.7 + vec2(0.4, -t * 0.22), t * 1.15);

        float web1 = smoothstep(0.21, 0.0, v1.y);
        float web2 = smoothstep(0.16, 0.0, v2.y);
        float sharpRidge = pow(smoothstep(0.12, 0.0, v1.y), 1.6);
        float caustic = clamp(web1 * 0.72 + web2 * 0.30 + pow(clamp(1.0 - v1.x, 0.0, 1.0), 3.0) * 0.26, 0.0, 1.0);

        vec3 deepTeal = mix(vec3(0.075, 0.39, 0.34), vec3(0.04, 0.22, 0.19), uDark);
        vec3 jade     = mix(vec3(0.22, 0.62, 0.54),  vec3(0.11, 0.36, 0.31), uDark);
        vec3 mistAqua = mix(vec3(0.64, 0.89, 0.84),  vec3(0.26, 0.52, 0.47), uDark);
        vec3 glintCol = mix(vec3(0.93, 0.995, 0.98), vec3(0.58, 0.84, 0.79), uDark);

        vec3 col = mix(deepTeal, jade, clamp(uv.y * 0.85 + 0.15 * sin(uv.x * 3.0 + t * 0.3), 0.0, 1.0));
        col = mix(col, mistAqua, smoothstep(0.15, 0.95, 1.0 - uv.y) * 0.36);
        col = mix(col, glintCol, caustic * 0.52 + sharpRidge * 0.26);
        fragColor = vec4(col, 1.0);
    } else if (uTheme < 3.5) {
        // 3: BLOSSOM (LAMA) — Velvet Crimson Liquid + Crisp Top-Right Voronoi Pearl Foam
        float t = uTime * 0.52;
        vec2 q = p * 2.25;
        float w1 = fbm(q + vec2(t * 0.28, -t * 0.19));
        float w2 = fbm(q * 1.82 + vec2(w1 * 2.15, -w1 * 1.55) + vec2(t * 0.18, t * 0.14));
        float ripple = sin((p.x * 11.5 + p.y * 5.2) + w2 * 7.4 - t * 1.35) * 0.5 + 0.5;
        float fluid = clamp(w2 * 0.70 + ripple * 0.30, 0.0, 1.0);

        float lum = mix(1.0, 0.64, uDark);
        vec3 darkRuby = vec3(0.39, 0.055, 0.072) * lum;
        vec3 deepCrim = vec3(0.73, 0.135, 0.145) * lum;
        vec3 scarlet  = vec3(0.89, 0.240, 0.220) * lum;
        vec3 softPink = vec3(0.96, 0.600, 0.570) * mix(1.0, 0.76, uDark);

        vec3 col = mix(darkRuby, deepCrim, smoothstep(0.14, 0.60, fluid));
        col = mix(col, scarlet, smoothstep(0.54, 0.94, fluid));

        float silkLine = exp(-pow((ripple - 0.82) * 11.0, 2.0));
        col = mix(col, softPink, silkLine * 0.18);

        // Top-right corner Voronoi coral-pearl foam (gracefully scales across both portrait fullscreen & header)
        float diag = (uv.x * 0.78 + uv.y * 0.84) + (w1 - 0.5) * 0.20;
        float foamMask = smoothstep(1.16, 1.34, diag);
        float seam = exp(-pow((diag - 1.21) * 24.0, 2.0));
        if (foamMask > 0.005) {
            vec2 cell = voronoi(p * 6.8 + vec2(w1 * 0.72, -t * 0.18), t * 0.75);
            float bubble = smoothstep(0.045, 0.14, cell.y);
            float glint = pow(clamp(1.0 - cell.x, 0.0, 1.0), 3.0);
            vec3 pearl = mix(scarlet, softPink, 0.55 + 0.45 * (1.0 - cell.x)) + vec3(0.14, 0.09, 0.09) * glint;
            vec3 foamCol = mix(darkRuby * 1.05, clamp(pearl, 0.0, 1.0), bubble);
            col = mix(col, foamCol, foamMask * 0.92);
        }
        col = mix(col, darkRuby * 0.55, seam * 0.72);
        fragColor = vec4(col, 1.0);
    } else if (uTheme < 4.5) {
        // 4: SAGE (KOMOREBI RINGS) — Dappled Afternoon Canopy × Razor-Sharp Topographic Contours
        float t = uTime * 0.44;
        vec2 drift = vec2(t * 0.16, -t * 0.10);
        float e1 = fbm(p * 1.35 + drift);
        float e2 = fbm(p * 2.45 + vec2(e1 * 1.5, -e1 * 1.2) - drift * 0.7);
        float elev = e1 * 0.62 + e2 * 0.38;

        float phase = elev * 8.2 + sin(t * 0.55 + p.x * 0.9) * 0.18;
        float contourLine = smoothstep(0.056, 0.008, abs(fract(phase) - 0.5));
        float majorLine   = smoothstep(0.038, 0.006, abs(fract(phase * 0.5) - 0.5));

        float angle = 0.56;
        mat2 rot = mat2(cos(angle), -sin(angle), sin(angle), cos(angle));
        vec2 sp = rot * p;
        float sway = sin(t * 1.10 + sp.y * 1.8) * 0.15 + cos(t * 0.78 - sp.x * 1.4) * 0.10;
        float canopyA = fbm(vec2(sp.x * 2.1 + sway, sp.y * 1.35 - t * 0.14));
        float canopyB = fbm(vec2(sp.x * 3.6 - sway * 1.2, sp.y * 2.4 + t * 0.11) + canopyA * 0.8);
        float leafShadow = smoothstep(0.42, 0.72, canopyA * 0.55 + canopyB * 0.45);
        float sunCorridor = smoothstep(-0.18, 0.95, (uv.x * 0.65 + uv.y * 0.85) - 0.14 + (e1 - 0.5) * 0.26);
        float sunbeam = clamp((1.0 - leafShadow * 0.76) * sunCorridor, 0.0, 1.0);

        vec3 ivory     = mix(vec3(0.956, 0.930, 0.884), vec3(0.135, 0.180, 0.148), uDark);
        vec3 warmLinen = mix(vec3(0.892, 0.844, 0.774), vec3(0.088, 0.122, 0.098), uDark);
        vec3 leafShade = mix(vec3(0.774, 0.720, 0.642), vec3(0.055, 0.082, 0.065), uDark);
        vec3 mistSage  = mix(vec3(0.822, 0.858, 0.824), vec3(0.175, 0.245, 0.195), uDark);
        vec3 sunGold   = mix(vec3(1.000, 0.976, 0.912), vec3(0.275, 0.365, 0.295), uDark);
        vec3 umberInk  = mix(vec3(0.560, 0.475, 0.375), vec3(0.450, 0.575, 0.480), uDark);

        vec3 col = mix(warmLinen, ivory, smoothstep(0.24, 0.78, elev));
        col = mix(col, mistSage, smoothstep(0.55, 0.88, e2) * 0.30);
        col = mix(col, leafShade, leafShadow * 0.40);
        col = mix(col, sunGold, sunbeam * 0.50);
        col = mix(col, umberInk, contourLine * 0.30 + majorLine * 0.24);
        fragColor = vec4(col, 1.0);
    } else {
        // 5: SLATE — Nordic Moonlight Silver-Indigo Silk × Mineral Aurora
        float t = uTime * 0.46;
        vec2 q = p * 1.75;
        float w1 = fbm(q + vec2(t * 0.20, -t * 0.15));
        float w2 = fbm(q * 1.78 + vec2(w1 * 2.0, -w1 * 1.6) + vec2(-t * 0.14, t * 0.12));
        float fold = sin((p.x * 4.4 + p.y * 2.8) + w2 * 5.6 - t * 0.92) * 0.5 + 0.5;
        float ridge = pow(smoothstep(0.48, 0.98, fold), 2.2);
        float vein = exp(-pow((w2 - 0.50) * 16.0, 2.0)) + exp(-pow((w1 - 0.42) * 18.0, 2.0)) * 0.65;

        vec3 deepSlate  = mix(vec3(0.155, 0.220, 0.345), vec3(0.068, 0.095, 0.165), uDark);
        vec3 nordicBlue = mix(vec3(0.320, 0.435, 0.625), vec3(0.140, 0.200, 0.335), uDark);
        vec3 moonLilac  = mix(vec3(0.620, 0.640, 0.865), vec3(0.295, 0.305, 0.515), uDark);
        vec3 silverMist = mix(vec3(0.895, 0.935, 0.992), vec3(0.620, 0.715, 0.895), uDark);

        vec3 col = mix(deepSlate, nordicBlue, smoothstep(0.15, 0.76, w1 * 0.60 + fold * 0.40));
        col = mix(col, moonLilac, smoothstep(0.45, 0.90, w2) * 0.48);
        col = mix(col, silverMist, ridge * 0.46 + clamp(vein, 0.0, 1.0) * 0.28);
        fragColor = vec4(col, 1.0);
    }
}
)";

// Native GPU Ice-Crystal Shatter & Flowing Water Dissolve Shader (premultiplied RGBA)
const char* kShatterFragmentShaderSrc = R"(#version 300 es
precision highp float;

in vec2 vUv;
out vec4 fragColor;

uniform float uProgress;   // 0.0 -> 1.0 over shatter duration
uniform vec2 uRes;         // surface pixel dims
uniform float uDir;        // -1.0 (swipe left) or +1.0 (swipe right)
uniform float uTheme;      // 0..5 active theme code
uniform vec4 uCardRect;    // (minX, minY, maxX, maxY) in [0,1] UV space (y=0 bottom)
uniform float uHasTex;     // 1.0 if real card snapshot bound, 0.0 procedural fallback
uniform sampler2D uCardTex;

vec2 hash2s(vec2 p) {
    p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
    return fract(sin(p) * 43758.5453123);
}

float noiseS(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    float a = fract(sin(dot(i, vec2(127.1, 311.7))) * 43758.5453123);
    float b = fract(sin(dot(i + vec2(1.0, 0.0), vec2(127.1, 311.7))) * 43758.5453123);
    float c = fract(sin(dot(i + vec2(0.0, 1.0), vec2(127.1, 311.7))) * 43758.5453123);
    float d = fract(sin(dot(i + vec2(1.0, 1.0), vec2(127.1, 311.7))) * 43758.5453123);
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbmS(vec2 p) {
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 4; i++) {
        v += a * noiseS(p);
        p = p * 2.04 + vec2(3.1, 7.4);
        a *= 0.5;
    }
    return v;
}

// Returns vec3(cellHashX, cellHashY, edgeDistance) for crystalline Voronoi ice shards
vec3 voronoiIce(vec2 x) {
    vec2 n = floor(x);
    vec2 f = fract(x);
    float md = 8.0;
    float md2 = 8.0;
    vec2 bestCell = vec2(0.0);
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            vec2 g = vec2(float(i), float(j));
            vec2 o = 0.16 + 0.68 * hash2s(n + g);
            vec2 r = g + o - f;
            float d = dot(r, r);
            if (d < md) {
                md2 = md;
                md = d;
                bestCell = n + g;
            } else if (d < md2) {
                md2 = d;
            }
        }
    }
    vec2 ch = hash2s(bestCell);
    return vec3(ch.x, ch.y, sqrt(md2) - sqrt(md));
}

float roundedRectMask(vec2 p, vec2 b, float r) {
    vec2 q = abs(p) - b + vec2(r);
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
    return 1.0 - smoothstep(-0.008, 0.008, d);
}

vec3 themeIceColor(float th) {
    if (th < 0.5) return vec3(0.76, 0.91, 1.00);       // sky: crystalline azure-ice
    if (th < 1.5) return vec3(0.98, 0.90, 0.72);       // paper: warm liquid gold-water
    if (th < 2.5) return vec3(0.68, 0.98, 0.90);       // celadon: jade-crystal water
    if (th < 3.5) return vec3(1.00, 0.84, 0.78);       // blossom: rose-gold crystal water
    if (th < 4.5) return vec3(0.86, 0.95, 0.82);       // sage: misty emerald-amber water
    return vec3(0.84, 0.90, 1.00);                     // slate: moonlit silver-ice
}

vec3 themeGoldAccent(float th) {
    if (th < 0.5) return vec3(0.99, 0.92, 0.68);
    if (th < 1.5) return vec3(0.98, 0.82, 0.42);
    if (th < 2.5) return vec3(0.95, 0.90, 0.58);
    if (th < 3.5) return vec3(1.00, 0.84, 0.50);
    if (th < 4.5) return vec3(0.96, 0.84, 0.48);
    return vec3(0.92, 0.95, 1.00);
}

void main() {
    float prog = clamp(uProgress, 0.0, 1.0);
    if (prog <= 0.0001 || prog >= 0.9999) {
        fragColor = vec4(0.0);
        return;
    }

    vec2 uv = vUv;
    vec2 rectMin = uCardRect.xy;
    vec2 rectMax = uCardRect.zw;
    vec2 rectSize = max(vec2(0.05), rectMax - rectMin);

    // Local coordinates relative to card box
    vec2 localUv = (uv - rectMin) / rectSize;

    // Sweeping organic tidal melt front along swipe direction (starts from leading edge)
    float leadEdge = (uDir < 0.0) ? clamp(localUv.x, 0.0, 1.0) : clamp(1.0 - localUv.x, 0.0, 1.0);
    float tideNoise = fbmS(uv * vec2(4.2, 6.5) - vec2(uDir * prog * 2.2, prog * 0.7));
    float localT = clamp((prog * 1.52 - leadEdge * 0.48 + (tideNoise - 0.5) * 0.22) / 0.84, 0.0, 1.0);

    // Phase 1: Crystalline Voronoi Ice Fracture & Shard Advection
    vec2 iceGrid = uv * vec2(5.8, 9.2) - vec2(uDir * pow(prog, 1.18) * 1.25, -pow(prog, 1.30) * 0.42);
    vec3 vor = voronoiIce(iceGrid);
    float cellSpeed = 0.50 + 0.85 * vor.x;
    float cellDrop = 0.22 + 0.72 * vor.y;

    // Phase 2: Liquid Water Flow Advection (ice melting into streaming water rivulets)
    float meltAmt = smoothstep(0.08, 0.65, localT);
    vec2 flowCoord = uv * vec2(4.8, 7.2) - vec2(uDir * prog * 3.4, -prog * 1.25);
    float w1 = fbmS(flowCoord);
    float w2 = fbmS(flowCoord * 1.85 + vec2(w1 * 1.9, -w1 * 1.4));

    // Backward-trace source UV from drifting shattered ice + rushing water stream
    vec2 shardOffset = vec2(
        uDir * (0.10 + 0.22 * cellSpeed) * pow(localT, 1.32),
        -(0.02 + 0.08 * cellDrop) * pow(localT, 1.55)
    );
    vec2 liquidStretch = vec2(
        uDir * (0.07 + 0.22 * w1) * meltAmt * prog,
        (w2 - 0.54) * 0.14 * meltAmt
    );
    vec2 srcUv = uv - shardOffset - liquidStretch;
    vec2 srcCardUv = (srcUv - rectMin) / rectSize;

    // Smooth rounded-card mask around traced source coordinates
    vec2 centeredSrc = srcCardUv - 0.5;
    float baseMask = roundedRectMask(centeredSrc, vec2(0.5), 0.065);

    // Water-foam spill trails extend gracefully past card edges along the swipe stream
    float trailMask = roundedRectMask(
        centeredSrc + vec2(uDir * 0.16 * meltAmt, 0.03 * meltAmt),
        vec2(0.56, 0.53),
        0.11
    );
    float streamMask = mix(baseMask, max(baseMask, trailMask * smoothstep(0.32, 0.78, w2)), meltAmt * 0.82);

    if (streamMask <= 0.002) {
        fragColor = vec4(0.0);
        return;
    }

    vec3 iceCol = themeIceColor(uTheme);
    vec3 goldCol = themeGoldAccent(uTheme);

    // Sample actual outgoing card pixels (flipped Y because PixelMap row 0 is top)
    vec3 cardCol = mix(iceCol * 0.86, goldCol * 0.94, clamp(w1, 0.0, 1.0));
    if (uHasTex > 0.5) {
        vec2 sampleUv = clamp(vec2(srcCardUv.x, 1.0 - srcCardUv.y), vec2(0.002), vec2(0.998));
        // Ice-prism chromatic dispersion along melting edges
        float disp = 0.011 * meltAmt * (1.0 - prog * 0.35);
        float rC = texture(uCardTex, clamp(sampleUv + vec2(uDir * disp, 0.0), vec2(0.002), vec2(0.998))).r;
        float gC = texture(uCardTex, sampleUv).g;
        float bC = texture(uCardTex, clamp(sampleUv - vec2(uDir * disp, 0.004 * meltAmt), vec2(0.002), vec2(0.998))).b;
        cardCol = vec3(rC, gC, bC);
    }

    // Luminous crystalline ice-crack veins along Voronoi borders
    float crackWidth = mix(0.055, 0.115, meltAmt);
    float crackLine = smoothstep(crackWidth, 0.0, vor.z) * smoothstep(0.01, 0.18, localT) * (1.0 - smoothstep(0.62, 0.96, localT));

    // Liquid caustic highlights & flowing water rivulet streaks (silky translucent, zero blown-out white)
    float caustic = pow(clamp(1.0 - abs(w2 - 0.50) * 3.6, 0.0, 1.0), 2.3);
    float rivulet = smoothstep(0.36, 0.86, sin(uv.y * 30.0 + w1 * 8.2 - uDir * prog * 16.0) * 0.5 + 0.5);
    float sparkle = pow(smoothstep(0.72, 0.98, noiseS(uv * 28.0 - vec2(uDir * prog * 17.0, -prog * 5.0))), 3.0);

    // Blend real artwork -> crystalline fractured ice -> translucent rushing ice-water stream
    vec3 waterBody = mix(cardCol, mix(iceCol * 0.92, cardCol * 1.06, 0.48), meltAmt * 0.62);
    vec3 col = waterBody;
    col = mix(col, mix(vec3(0.95, 0.99, 1.0), goldCol, 0.36), crackLine * 0.78);
    col += iceCol * (caustic * 0.34 * meltAmt + rivulet * 0.16 * meltAmt);
    col += mix(vec3(1.0), goldCol, 0.42) * (sparkle * 0.58 * meltAmt);
    // Soft Reinhard-style highlight rolloff keeps ice crystals translucent instead of clipping flat white
    col = col / (vec3(1.0) + max(vec3(0.0), col - vec3(0.78)) * 0.95);
    col = clamp(col, vec3(0.0), vec3(1.0));

    // Droplet & mist breakup as water finishes flowing away
    float dropletBreakup = smoothstep(localT * 0.85 - 0.10, localT * 0.85 + 0.16, w2 * 0.62 + vor.x * 0.38);
    float dissolveFade = 1.0 - smoothstep(0.55, 0.99, localT);
    float globalTail = 1.0 - smoothstep(0.80, 1.0, prog);

    float alpha = streamMask * mix(1.0, dropletBreakup, meltAmt * 0.70) * dissolveFade * globalTail;
    alpha = clamp(alpha + crackLine * baseMask * 0.42 * globalTail, 0.0, 1.0);

    // Premultiplied RGBA for HarmonyOS XComponent(TEXTURE) compositing
    fragColor = vec4(col * alpha, alpha);
}
)";

enum class CmdType {
    Attach,
    AttachShatter,
    TriggerShatter,
    Resize,
    Update,
    Detach
};

struct Command {
    CmdType type = CmdType::Update;
    uint64_t surfaceId = 0;
    int width = 0;
    int height = 0;
    int themeCode = 0;
    bool isDark = false;
    float phaseOffset = 0.0f;
    bool paused = false;
    float dir = -1.0f;
    float cardMinX = 0.08f;
    float cardMinY = 0.04f;
    float cardMaxX = 0.92f;
    float cardMaxY = 0.96f;
    float durationSec = 0.66f;
    int texW = 0;
    int texH = 0;
    std::vector<uint8_t> pixels;
};

struct SurfaceSlot {
    uint64_t surfaceId = 0;
    OHNativeWindow* nativeWindow = nullptr;
    EGLSurface eglSurface = EGL_NO_SURFACE;
    int width = 640;
    int height = 320;
    int themeCode = 0;
    bool isDark = false;
    float phaseOffset = 0.0f;
    bool paused = false;
    bool dirtyOnce = true;

    // Shatter-mode fields (used only when isShatter == true)
    bool isShatter = false;
    bool shatterActive = false;
    bool shatterNeedsStart = false;
    float shatterStartSec = 0.0f;
    float shatterDurationSec = 0.66f;
    float shatterDir = -1.0f;
    float cardMinX = 0.08f;
    float cardMinY = 0.04f;
    float cardMaxX = 0.92f;
    float cardMaxY = 0.96f;
    GLuint cardTex = 0;
    bool hasCardTex = false;
};

class ShaderEngine {
public:
    static ShaderEngine& Instance() {
        static ShaderEngine eng;
        return eng;
    }

    void Enqueue(const Command& cmd) {
        EnsureStarted();
        {
            std::lock_guard<std::mutex> lock(mutex_);
            commands_.push_back(cmd);
        }
        cv_.notify_one();
    }

private:
    ShaderEngine() = default;
    ~ShaderEngine() {
        running_.store(false);
        cv_.notify_all();
        if (renderThread_.joinable()) {
            renderThread_.join();
        }
    }

    void EnsureStarted() {
        bool expected = false;
        if (started_.compare_exchange_strong(expected, true)) {
            running_.store(true);
            renderThread_ = std::thread(&ShaderEngine::RenderLoop, this);
        }
    }

    GLuint CompileShader(GLenum type, const char* src) {
        GLuint sh = glCreateShader(type);
        glShaderSource(sh, 1, &src, nullptr);
        glCompileShader(sh);
        GLint ok = 0;
        glGetShaderiv(sh, GL_COMPILE_STATUS, &ok);
        if (!ok) {
            char logBuf[512];
            glGetShaderInfoLog(sh, sizeof(logBuf), nullptr, logBuf);
            OH_LOG_ERROR(LOG_APP, "Shader compile failed: %{public}s", logBuf);
            glDeleteShader(sh);
            return 0;
        }
        return sh;
    }

    bool InitEGLAndProgram() {
        display_ = eglGetDisplay(EGL_DEFAULT_DISPLAY);
        if (display_ == EGL_NO_DISPLAY) {
            OH_LOG_ERROR(LOG_APP, "eglGetDisplay failed");
            return false;
        }
        EGLint major = 0, minor = 0;
        if (!eglInitialize(display_, &major, &minor)) {
            OH_LOG_ERROR(LOG_APP, "eglInitialize failed");
            return false;
        }
        const EGLint cfgAttribs[] = {
            EGL_SURFACE_TYPE, EGL_WINDOW_BIT | EGL_PBUFFER_BIT,
            EGL_RED_SIZE, 8,
            EGL_GREEN_SIZE, 8,
            EGL_BLUE_SIZE, 8,
            EGL_ALPHA_SIZE, 8,
            EGL_RENDERABLE_TYPE, EGL_OPENGL_ES3_BIT,
            EGL_NONE
        };
        EGLint numCfg = 0;
        if (!eglChooseConfig(display_, cfgAttribs, &config_, 1, &numCfg) || numCfg < 1) {
            OH_LOG_ERROR(LOG_APP, "eglChooseConfig failed");
            return false;
        }
        const EGLint ctxAttribs[] = {
            EGL_CONTEXT_CLIENT_VERSION, 3,
            EGL_NONE
        };
        context_ = eglCreateContext(display_, config_, EGL_NO_CONTEXT, ctxAttribs);
        if (context_ == EGL_NO_CONTEXT) {
            OH_LOG_ERROR(LOG_APP, "eglCreateContext failed");
            return false;
        }
        const EGLint pbAttribs[] = {
            EGL_WIDTH, 1,
            EGL_HEIGHT, 1,
            EGL_NONE
        };
        pbuffer_ = eglCreatePbufferSurface(display_, config_, pbAttribs);
        if (pbuffer_ == EGL_NO_SURFACE) {
            OH_LOG_ERROR(LOG_APP, "eglCreatePbufferSurface failed");
            return false;
        }
        if (!eglMakeCurrent(display_, pbuffer_, pbuffer_, context_)) {
            OH_LOG_ERROR(LOG_APP, "eglMakeCurrent(pbuffer) failed");
            return false;
        }

        GLuint vs = CompileShader(GL_VERTEX_SHADER, kVertexShaderSrc);
        GLuint fs = CompileShader(GL_FRAGMENT_SHADER, kFragmentShaderSrc);
        if (!vs || !fs) {
            return false;
        }
        program_ = glCreateProgram();
        glAttachShader(program_, vs);
        glAttachShader(program_, fs);
        glLinkProgram(program_);
        glDeleteShader(vs);
        glDeleteShader(fs);

        GLint linked = 0;
        glGetProgramiv(program_, GL_LINK_STATUS, &linked);
        if (!linked) {
            char logBuf[512];
            glGetProgramInfoLog(program_, sizeof(logBuf), nullptr, logBuf);
            OH_LOG_ERROR(LOG_APP, "Program link failed: %{public}s", logBuf);
            glDeleteProgram(program_);
            program_ = 0;
            return false;
        }

        uTimeLoc_ = glGetUniformLocation(program_, "uTime");
        uResLoc_ = glGetUniformLocation(program_, "uRes");
        uThemeLoc_ = glGetUniformLocation(program_, "uTheme");
        uDarkLoc_ = glGetUniformLocation(program_, "uDark");

        // Compile Ice-Water Shatter & Flow program (shares same quad VBO & EGL context!)
        GLuint svs = CompileShader(GL_VERTEX_SHADER, kVertexShaderSrc);
        GLuint sfs = CompileShader(GL_FRAGMENT_SHADER, kShatterFragmentShaderSrc);
        if (svs && sfs) {
            shatterProgram_ = glCreateProgram();
            glAttachShader(shatterProgram_, svs);
            glAttachShader(shatterProgram_, sfs);
            glLinkProgram(shatterProgram_);
            glDeleteShader(svs);
            glDeleteShader(sfs);
            GLint sLinked = 0;
            glGetProgramiv(shatterProgram_, GL_LINK_STATUS, &sLinked);
            if (!sLinked) {
                char logBuf[512];
                glGetProgramInfoLog(shatterProgram_, sizeof(logBuf), nullptr, logBuf);
                OH_LOG_ERROR(LOG_APP, "Shatter program link failed: %{public}s", logBuf);
                glDeleteProgram(shatterProgram_);
                shatterProgram_ = 0;
            } else {
                sProgressLoc_ = glGetUniformLocation(shatterProgram_, "uProgress");
                sResLoc_ = glGetUniformLocation(shatterProgram_, "uRes");
                sDirLoc_ = glGetUniformLocation(shatterProgram_, "uDir");
                sThemeLoc_ = glGetUniformLocation(shatterProgram_, "uTheme");
                sCardRectLoc_ = glGetUniformLocation(shatterProgram_, "uCardRect");
                sHasTexLoc_ = glGetUniformLocation(shatterProgram_, "uHasTex");
                sCardTexLoc_ = glGetUniformLocation(shatterProgram_, "uCardTex");
            }
        }

        const float quadVerts[] = {
            -1.0f, -1.0f,
             1.0f, -1.0f,
            -1.0f,  1.0f,
             1.0f,  1.0f
        };
        glGenBuffers(1, &vbo_);
        glBindBuffer(GL_ARRAY_BUFFER, vbo_);
        glBufferData(GL_ARRAY_BUFFER, sizeof(quadVerts), quadVerts, GL_STATIC_DRAW);
        glBindBuffer(GL_ARRAY_BUFFER, 0);

        OH_LOG_INFO(LOG_APP, "EGL + GLES 3.0 GlintShaderEngine initialized");
        return true;
    }

    void DestroySlot(SurfaceSlot& slot) {
        if (slot.cardTex != 0) {
            eglMakeCurrent(display_, pbuffer_, pbuffer_, context_);
            glDeleteTextures(1, &slot.cardTex);
            slot.cardTex = 0;
            slot.hasCardTex = false;
        }
        if (slot.eglSurface != EGL_NO_SURFACE) {
            eglMakeCurrent(display_, pbuffer_, pbuffer_, context_);
            eglDestroySurface(display_, slot.eglSurface);
            slot.eglSurface = EGL_NO_SURFACE;
        }
        if (slot.nativeWindow != nullptr) {
            OH_NativeWindow_DestroyNativeWindow(slot.nativeWindow);
            slot.nativeWindow = nullptr;
        }
    }

    void ApplyCommand(const Command& cmd) {
        if (cmd.type == CmdType::Attach) {
            auto it = surfaces_.find(cmd.surfaceId);
            if (it != surfaces_.end()) {
                it->second.themeCode = cmd.themeCode;
                it->second.isDark = cmd.isDark;
                it->second.phaseOffset = cmd.phaseOffset;
                it->second.paused = cmd.paused;
                it->second.dirtyOnce = true;
                return;
            }
            OHNativeWindow* win = nullptr;
            int32_t ret = OH_NativeWindow_CreateNativeWindowFromSurfaceId(cmd.surfaceId, &win);
            if (ret != 0 || win == nullptr) {
                OH_LOG_ERROR(LOG_APP, "CreateNativeWindowFromSurfaceId failed: %{public}d", ret);
                return;
            }
            EGLSurface surf = eglCreateWindowSurface(
                display_, config_, reinterpret_cast<EGLNativeWindowType>(win), nullptr);
            if (surf == EGL_NO_SURFACE) {
                OH_LOG_ERROR(LOG_APP, "eglCreateWindowSurface failed: 0x%{public}x", eglGetError());
                OH_NativeWindow_DestroyNativeWindow(win);
                return;
            }
            SurfaceSlot slot;
            slot.surfaceId = cmd.surfaceId;
            slot.nativeWindow = win;
            slot.eglSurface = surf;
            slot.themeCode = cmd.themeCode;
            slot.isDark = cmd.isDark;
            slot.phaseOffset = cmd.phaseOffset;
            slot.paused = cmd.paused;
            slot.dirtyOnce = true;

            EGLint w = 0, h = 0;
            eglQuerySurface(display_, surf, EGL_WIDTH, &w);
            eglQuerySurface(display_, surf, EGL_HEIGHT, &h);
            if (w > 8 && h > 8) {
                slot.width = w;
                slot.height = h;
            }
            surfaces_[cmd.surfaceId] = slot;
        } else if (cmd.type == CmdType::AttachShatter) {
            auto it = surfaces_.find(cmd.surfaceId);
            if (it != surfaces_.end()) {
                it->second.isShatter = true;
                it->second.shatterActive = false;
                it->second.paused = true;
                it->second.dirtyOnce = true;
                return;
            }
            OHNativeWindow* win = nullptr;
            int32_t ret = OH_NativeWindow_CreateNativeWindowFromSurfaceId(cmd.surfaceId, &win);
            if (ret != 0 || win == nullptr) {
                OH_LOG_ERROR(LOG_APP, "CreateNativeWindowFromSurfaceId(shatter) failed: %{public}d", ret);
                return;
            }
            EGLSurface surf = eglCreateWindowSurface(
                display_, config_, reinterpret_cast<EGLNativeWindowType>(win), nullptr);
            if (surf == EGL_NO_SURFACE) {
                OH_LOG_ERROR(LOG_APP, "eglCreateWindowSurface(shatter) failed: 0x%{public}x", eglGetError());
                OH_NativeWindow_DestroyNativeWindow(win);
                return;
            }
            SurfaceSlot slot;
            slot.surfaceId = cmd.surfaceId;
            slot.nativeWindow = win;
            slot.eglSurface = surf;
            slot.isShatter = true;
            slot.shatterActive = false;
            slot.paused = true;
            slot.dirtyOnce = true;

            EGLint w = 0, h = 0;
            eglQuerySurface(display_, surf, EGL_WIDTH, &w);
            eglQuerySurface(display_, surf, EGL_HEIGHT, &h);
            if (w > 8 && h > 8) {
                slot.width = w;
                slot.height = h;
            }
            surfaces_[cmd.surfaceId] = slot;
        } else if (cmd.type == CmdType::TriggerShatter) {
            auto it = surfaces_.find(cmd.surfaceId);
            if (it == surfaces_.end() || !it->second.isShatter) {
                return;
            }
            SurfaceSlot& slot = it->second;
            slot.themeCode = cmd.themeCode;
            slot.shatterDir = cmd.dir < 0.0f ? -1.0f : 1.0f;
            slot.cardMinX = cmd.cardMinX;
            slot.cardMinY = cmd.cardMinY;
            slot.cardMaxX = cmd.cardMaxX;
            slot.cardMaxY = cmd.cardMaxY;
            slot.shatterDurationSec = cmd.durationSec > 0.15f ? cmd.durationSec : 0.64f;
            slot.shatterActive = true;
            slot.shatterNeedsStart = true;
            slot.paused = false;
            slot.dirtyOnce = true;

            if (cmd.texW > 8 && cmd.texH > 8 &&
                cmd.pixels.size() >= static_cast<size_t>(cmd.texW) * static_cast<size_t>(cmd.texH) * 4) {
                eglMakeCurrent(display_, pbuffer_, pbuffer_, context_);
                if (slot.cardTex == 0) {
                    glGenTextures(1, &slot.cardTex);
                }
                glBindTexture(GL_TEXTURE_2D, slot.cardTex);
                glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
                glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
                glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
                glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
                glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
                glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, cmd.texW, cmd.texH, 0,
                             GL_RGBA, GL_UNSIGNED_BYTE, cmd.pixels.data());
                glBindTexture(GL_TEXTURE_2D, 0);
                slot.hasCardTex = true;
            } else {
                slot.hasCardTex = false;
            }
            OH_LOG_INFO(LOG_APP, "Shatter triggered dir=%{public}.1f hasTex=%{public}d tex=%{public}dx%{public}d rect=(%{public}.2f,%{public}.2f,%{public}.2f,%{public}.2f)",
                        slot.shatterDir, slot.hasCardTex ? 1 : 0, cmd.texW, cmd.texH,
                        slot.cardMinX, slot.cardMinY, slot.cardMaxX, slot.cardMaxY);
        } else if (cmd.type == CmdType::Resize) {
            auto it = surfaces_.find(cmd.surfaceId);
            if (it == surfaces_.end()) {
                return;
            }
            int w = cmd.width < 32 ? 32 : cmd.width;
            int h = cmd.height < 32 ? 32 : cmd.height;
            // Proportionally cap max dimension to 1280px so full-screen portrait shaders keep exact aspect at 60fps
            constexpr int kMaxDim = 1280;
            if (w > kMaxDim || h > kMaxDim) {
                float scale = static_cast<float>(kMaxDim) / static_cast<float>(w > h ? w : h);
                w = static_cast<int>(w * scale);
                h = static_cast<int>(h * scale);
                if (w < 32) w = 32;
                if (h < 32) h = 32;
            }
            it->second.width = w;
            it->second.height = h;
            if (it->second.nativeWindow != nullptr) {
                OH_NativeWindow_NativeWindowHandleOpt(it->second.nativeWindow, SET_BUFFER_GEOMETRY, w, h);
            }
            it->second.dirtyOnce = true;
        } else if (cmd.type == CmdType::Update) {
            auto it = surfaces_.find(cmd.surfaceId);
            if (it == surfaces_.end()) {
                return;
            }
            it->second.themeCode = cmd.themeCode;
            it->second.isDark = cmd.isDark;
            it->second.paused = cmd.paused;
            it->second.dirtyOnce = true;
        } else if (cmd.type == CmdType::Detach) {
            auto it = surfaces_.find(cmd.surfaceId);
            if (it != surfaces_.end()) {
                DestroySlot(it->second);
                surfaces_.erase(it);
            }
        }
    }

    void DrawSlot(SurfaceSlot& slot, float elapsedSec) {
        if (slot.eglSurface == EGL_NO_SURFACE || program_ == 0) {
            return;
        }
        if (!eglMakeCurrent(display_, slot.eglSurface, slot.eglSurface, context_)) {
            return;
        }
        eglSwapInterval(display_, 0);

        EGLint sw = 0, sh = 0;
        eglQuerySurface(display_, slot.eglSurface, EGL_WIDTH, &sw);
        eglQuerySurface(display_, slot.eglSurface, EGL_HEIGHT, &sh);
        int vw = sw > 8 ? sw : slot.width;
        int vh = sh > 8 ? sh : slot.height;
        if (vw < 8 || vh < 8) {
            return;
        }

        glViewport(0, 0, vw, vh);
        if (slot.isShatter) {
            if (!slot.shatterActive || shatterProgram_ == 0) {
                glClearColor(0.0f, 0.0f, 0.0f, 0.0f);
                glClear(GL_COLOR_BUFFER_BIT);
                eglSwapBuffers(display_, slot.eglSurface);
                slot.paused = true;
                slot.dirtyOnce = false;
                return;
            }
            if (slot.shatterNeedsStart) {
                slot.shatterStartSec = elapsedSec;
                slot.shatterNeedsStart = false;
            }
            float prog = (elapsedSec - slot.shatterStartSec) / slot.shatterDurationSec;
            if (prog >= 1.0f) {
                glClearColor(0.0f, 0.0f, 0.0f, 0.0f);
                glClear(GL_COLOR_BUFFER_BIT);
                eglSwapBuffers(display_, slot.eglSurface);
                slot.shatterActive = false;
                slot.paused = true;
                slot.dirtyOnce = false;
                return;
            }
            if (prog < 0.002f) {
                prog = 0.002f;
            }
            glDisable(GL_BLEND);
            glClearColor(0.0f, 0.0f, 0.0f, 0.0f);
            glClear(GL_COLOR_BUFFER_BIT);
            glUseProgram(shatterProgram_);
            glUniform1f(sProgressLoc_, prog);
            glUniform2f(sResLoc_, static_cast<float>(vw), static_cast<float>(vh));
            glUniform1f(sDirLoc_, slot.shatterDir);
            glUniform1f(sThemeLoc_, static_cast<float>(slot.themeCode));
            glUniform4f(sCardRectLoc_, slot.cardMinX, slot.cardMinY, slot.cardMaxX, slot.cardMaxY);
            glUniform1f(sHasTexLoc_, (slot.hasCardTex && slot.cardTex != 0) ? 1.0f : 0.0f);
            if (slot.hasCardTex && slot.cardTex != 0) {
                glActiveTexture(GL_TEXTURE0);
                glBindTexture(GL_TEXTURE_2D, slot.cardTex);
                glUniform1i(sCardTexLoc_, 0);
            }
            glBindBuffer(GL_ARRAY_BUFFER, vbo_);
            glEnableVertexAttribArray(0);
            glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, 0, nullptr);
            glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
            glDisableVertexAttribArray(0);
            glBindBuffer(GL_ARRAY_BUFFER, 0);
            if (slot.hasCardTex && slot.cardTex != 0) {
                glBindTexture(GL_TEXTURE_2D, 0);
            }
            eglSwapBuffers(display_, slot.eglSurface);
            slot.dirtyOnce = false;
            return;
        }

        glUseProgram(program_);
        glUniform1f(uTimeLoc_, elapsedSec + slot.phaseOffset);
        glUniform2f(uResLoc_, static_cast<float>(vw), static_cast<float>(vh));
        glUniform1f(uThemeLoc_, static_cast<float>(slot.themeCode));
        glUniform1f(uDarkLoc_, slot.isDark ? 1.0f : 0.0f);

        glBindBuffer(GL_ARRAY_BUFFER, vbo_);
        glEnableVertexAttribArray(0);
        glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, 0, nullptr);
        glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
        glDisableVertexAttribArray(0);
        glBindBuffer(GL_ARRAY_BUFFER, 0);

        eglSwapBuffers(display_, slot.eglSurface);
        slot.dirtyOnce = false;
    }

    void RenderLoop() {
        if (!InitEGLAndProgram()) {
            return;
        }
        const auto t0 = std::chrono::steady_clock::now();
        constexpr auto kFramePeriod = std::chrono::microseconds(16666);

        while (running_.load()) {
            std::deque<Command> batch;
            {
                std::unique_lock<std::mutex> lock(mutex_);
                bool anyActive = false;
                for (const auto& kv : surfaces_) {
                    if (!kv.second.paused || kv.second.dirtyOnce) {
                        anyActive = true;
                        break;
                    }
                }
                if (commands_.empty() && !anyActive) {
                    cv_.wait(lock, [this]() {
                        return !running_.load() || !commands_.empty();
                    });
                }
                if (!running_.load()) {
                    break;
                }
                batch.swap(commands_);
            }

            for (const auto& cmd : batch) {
                ApplyCommand(cmd);
            }

            const auto frameStart = std::chrono::steady_clock::now();
            const float elapsedSec =
                std::chrono::duration<float>(frameStart - t0).count();

            bool anyAnimated = false;
            for (auto& kv : surfaces_) {
                SurfaceSlot& slot = kv.second;
                if (!slot.paused || slot.dirtyOnce) {
                    DrawSlot(slot, elapsedSec);
                    if (!slot.paused) {
                        anyAnimated = true;
                    }
                }
            }

            if (anyAnimated) {
                std::unique_lock<std::mutex> lock(mutex_);
                if (commands_.empty() && running_.load()) {
                    cv_.wait_until(lock, frameStart + kFramePeriod, [this]() {
                        return !running_.load() || !commands_.empty();
                    });
                }
            }
        }

        for (auto& kv : surfaces_) {
            DestroySlot(kv.second);
        }
        surfaces_.clear();

        if (vbo_ != 0) {
            glDeleteBuffers(1, &vbo_);
            vbo_ = 0;
        }
        if (program_ != 0) {
            glDeleteProgram(program_);
            program_ = 0;
        }
        if (shatterProgram_ != 0) {
            glDeleteProgram(shatterProgram_);
            shatterProgram_ = 0;
        }
        if (display_ != EGL_NO_DISPLAY) {
            eglMakeCurrent(display_, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
            if (pbuffer_ != EGL_NO_SURFACE) {
                eglDestroySurface(display_, pbuffer_);
                pbuffer_ = EGL_NO_SURFACE;
            }
            if (context_ != EGL_NO_CONTEXT) {
                eglDestroyContext(display_, context_);
                context_ = EGL_NO_CONTEXT;
            }
            eglTerminate(display_);
            display_ = EGL_NO_DISPLAY;
        }
    }

    std::atomic<bool> started_{false};
    std::atomic<bool> running_{false};
    std::thread renderThread_;
    std::mutex mutex_;
    std::condition_variable cv_;
    std::deque<Command> commands_;
    std::unordered_map<uint64_t, SurfaceSlot> surfaces_;

    EGLDisplay display_ = EGL_NO_DISPLAY;
    EGLConfig config_ = nullptr;
    EGLContext context_ = EGL_NO_CONTEXT;
    EGLSurface pbuffer_ = EGL_NO_SURFACE;

    GLuint program_ = 0;
    GLuint shatterProgram_ = 0;
    GLuint vbo_ = 0;
    GLint uTimeLoc_ = -1;
    GLint uResLoc_ = -1;
    GLint uThemeLoc_ = -1;
    GLint uDarkLoc_ = -1;

    GLint sProgressLoc_ = -1;
    GLint sResLoc_ = -1;
    GLint sDirLoc_ = -1;
    GLint sThemeLoc_ = -1;
    GLint sCardRectLoc_ = -1;
    GLint sHasTexLoc_ = -1;
    GLint sCardTexLoc_ = -1;
};

bool ParseSurfaceId(napi_env env, napi_value val, uint64_t& out) {
    size_t len = 0;
    if (napi_get_value_string_utf8(env, val, nullptr, 0, &len) != napi_ok || len == 0 || len > 32) {
        return false;
    }
    std::string str(len, '\0');
    napi_get_value_string_utf8(env, val, &str[0], len + 1, &len);
    try {
        out = std::stoull(str);
        return true;
    } catch (...) {
        return false;
    }
}

napi_value AttachSurface(napi_env env, napi_callback_info info) {
    size_t argc = 5;
    napi_value args[5];
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    if (argc < 5) {
        return nullptr;
    }
    uint64_t sid = 0;
    if (!ParseSurfaceId(env, args[0], sid)) {
        return nullptr;
    }
    int32_t themeCode = 0;
    bool isDark = false;
    double phase = 0.0;
    bool paused = false;
    napi_get_value_int32(env, args[1], &themeCode);
    napi_get_value_bool(env, args[2], &isDark);
    napi_get_value_double(env, args[3], &phase);
    napi_get_value_bool(env, args[4], &paused);

    Command cmd;
    cmd.type = CmdType::Attach;
    cmd.surfaceId = sid;
    cmd.themeCode = themeCode;
    cmd.isDark = isDark;
    cmd.phaseOffset = static_cast<float>(phase);
    cmd.paused = paused;
    ShaderEngine::Instance().Enqueue(cmd);
    return nullptr;
}

napi_value ResizeSurface(napi_env env, napi_callback_info info) {
    size_t argc = 3;
    napi_value args[3];
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    if (argc < 3) {
        return nullptr;
    }
    uint64_t sid = 0;
    if (!ParseSurfaceId(env, args[0], sid)) {
        return nullptr;
    }
    double w = 0.0, h = 0.0;
    napi_get_value_double(env, args[1], &w);
    napi_get_value_double(env, args[2], &h);

    Command cmd;
    cmd.type = CmdType::Resize;
    cmd.surfaceId = sid;
    cmd.width = static_cast<int>(w);
    cmd.height = static_cast<int>(h);
    ShaderEngine::Instance().Enqueue(cmd);
    return nullptr;
}

napi_value UpdateSurface(napi_env env, napi_callback_info info) {
    size_t argc = 4;
    napi_value args[4];
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    if (argc < 4) {
        return nullptr;
    }
    uint64_t sid = 0;
    if (!ParseSurfaceId(env, args[0], sid)) {
        return nullptr;
    }
    int32_t themeCode = 0;
    bool isDark = false;
    bool paused = false;
    napi_get_value_int32(env, args[1], &themeCode);
    napi_get_value_bool(env, args[2], &isDark);
    napi_get_value_bool(env, args[3], &paused);

    Command cmd;
    cmd.type = CmdType::Update;
    cmd.surfaceId = sid;
    cmd.themeCode = themeCode;
    cmd.isDark = isDark;
    cmd.paused = paused;
    ShaderEngine::Instance().Enqueue(cmd);
    return nullptr;
}

napi_value DetachSurface(napi_env env, napi_callback_info info) {
    size_t argc = 1;
    napi_value args[1];
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    if (argc < 1) {
        return nullptr;
    }
    uint64_t sid = 0;
    if (!ParseSurfaceId(env, args[0], sid)) {
        return nullptr;
    }
    Command cmd;
    cmd.type = CmdType::Detach;
    cmd.surfaceId = sid;
    ShaderEngine::Instance().Enqueue(cmd);
    return nullptr;
}

napi_value AttachShatterSurface(napi_env env, napi_callback_info info) {
    size_t argc = 1;
    napi_value args[1];
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    if (argc < 1) {
        return nullptr;
    }
    uint64_t sid = 0;
    if (!ParseSurfaceId(env, args[0], sid)) {
        return nullptr;
    }
    Command cmd;
    cmd.type = CmdType::AttachShatter;
    cmd.surfaceId = sid;
    ShaderEngine::Instance().Enqueue(cmd);
    return nullptr;
}

napi_value TriggerShatter(napi_env env, napi_callback_info info) {
    size_t argc = 11;
    napi_value args[11];
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    if (argc < 8) {
        return nullptr;
    }
    uint64_t sid = 0;
    if (!ParseSurfaceId(env, args[0], sid)) {
        return nullptr;
    }
    int32_t themeCode = 0;
    double dir = -1.0;
    double minX = 0.08, minY = 0.04, maxX = 0.92, maxY = 0.96, dur = 0.66;
    napi_get_value_int32(env, args[1], &themeCode);
    napi_get_value_double(env, args[2], &dir);
    napi_get_value_double(env, args[3], &minX);
    napi_get_value_double(env, args[4], &minY);
    napi_get_value_double(env, args[5], &maxX);
    napi_get_value_double(env, args[6], &maxY);
    napi_get_value_double(env, args[7], &dur);

    Command cmd;
    cmd.type = CmdType::TriggerShatter;
    cmd.surfaceId = sid;
    cmd.themeCode = themeCode;
    cmd.dir = static_cast<float>(dir);
    cmd.cardMinX = static_cast<float>(minX);
    cmd.cardMinY = static_cast<float>(minY);
    cmd.cardMaxX = static_cast<float>(maxX);
    cmd.cardMaxY = static_cast<float>(maxY);
    cmd.durationSec = static_cast<float>(dur);

    if (argc >= 11) {
        bool isBuf = false;
        napi_is_arraybuffer(env, args[8], &isBuf);
        if (isBuf) {
            void* dataPtr = nullptr;
            size_t byteLen = 0;
            int32_t tw = 0, th = 0;
            napi_get_value_int32(env, args[9], &tw);
            napi_get_value_int32(env, args[10], &th);
            if (napi_get_arraybuffer_info(env, args[8], &dataPtr, &byteLen) == napi_ok &&
                dataPtr != nullptr && tw > 8 && th > 8 &&
                byteLen >= static_cast<size_t>(tw) * static_cast<size_t>(th) * 4) {
                cmd.texW = tw;
                cmd.texH = th;
                const uint8_t* src = static_cast<const uint8_t*>(dataPtr);
                cmd.pixels.assign(src, src + static_cast<size_t>(tw) * static_cast<size_t>(th) * 4);
            }
        }
    }

    ShaderEngine::Instance().Enqueue(cmd);
    return nullptr;
}

napi_value InitModule(napi_env env, napi_value exports) {
    napi_property_descriptor desc[] = {
        { "attachSurface", nullptr, AttachSurface, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "resizeSurface", nullptr, ResizeSurface, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "updateSurface", nullptr, UpdateSurface, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "detachSurface", nullptr, DetachSurface, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "attachShatterSurface", nullptr, AttachShatterSurface, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "triggerShatter", nullptr, TriggerShatter, nullptr, nullptr, nullptr, napi_default, nullptr },
    };
    napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
    return exports;
}

napi_module g_glintShaderModule = {
    .nm_version = 1,
    .nm_flags = 0,
    .nm_filename = nullptr,
    .nm_register_func = InitModule,
    .nm_modname = "glintshader",
    .nm_priv = nullptr,
    .reserved = { 0 },
};

} // namespace

extern "C" __attribute__((constructor)) void RegisterGlintShaderModule(void) {
    napi_module_register(&g_glintShaderModule);
}
