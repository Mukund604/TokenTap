//
//  visualizer.metal
//  boringNotch
//

#include <metal_stdlib>
using namespace metal;

vertex float4 vertexShader(uint vertexID [[vertex_id]],
                           constant float2 *vertices [[buffer(0)]]) {
    return float4(vertices[vertexID], 0, 1);
}

fragment float4 fragmentShader(constant float4 &color [[buffer(0)]]) {
    return color;
}

// Flowing silk-like aurora ribbons weaving two colors across dark glass.
[[stitchable]] half4 silkAuroraShader(
    float2 position,
    half4 currentColor,
    float2 size,
    float time,
    half4 accentA,
    half4 accentB,
    float intensity
) {
    float2 safeSize = max(size, float2(1.0, 1.0));
    float2 uv = position / safeSize;

    float waveA = 0.36 + 0.14 * sin(uv.x * 3.8 + time * 0.55) + 0.06 * cos(uv.x * 2.0 - time * 0.35);
    float waveB = 0.64 + 0.16 * cos(uv.x * 3.4 - time * 0.42 + 1.1) + 0.06 * sin(uv.x * 2.4 + time * 0.3);

    float distA = abs(uv.y - waveA);
    float distB = abs(uv.y - waveB);

    float ribbonA = exp(-(distA * distA) / 0.14);
    float ribbonB = exp(-(distB * distB) / 0.17);
    float sheen = exp(-pow(uv.y - mix(waveA, waveB, 0.5), 2.0) / 0.06) * 0.28;

    half3 base = half3(0.022h, 0.022h, 0.032h);
    half3 aurora = base
        + accentA.rgb * half(ribbonA * intensity)
        + accentB.rgb * half(ribbonB * intensity * 0.92)
        + mix(accentA.rgb, accentB.rgb, 0.5h) * half(sheen * intensity);

    float vignette = mix(1.0, 0.78, smoothstep(0.3, 1.0, uv.y));
    aurora *= half(vignette);

    float n = fract(sin(dot(position, float2(12.9898, 78.233))) * 43758.5453);
    aurora += half((n - 0.5) * 0.006);

    return half4(clamp(aurora, 0.0h, 1.0h), currentColor.a);
}
