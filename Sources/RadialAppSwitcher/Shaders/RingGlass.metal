#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// The sampled photograph and the clear window share the same coordinate system.
// The moving contour supplies the optical normal at the thick outer lip.
[[stitchable]] half4 ringGlass(float2 position, SwiftUI::Layer backdrop,
                              float2 center, float radius, float2 tilt,
                              device const float *rim, int rimCount,
                              device const float *discs, int discFloats,
                              float refractionStrength, float dispersionStrength) {
    float2 origin = center;
    float2 ray = position - origin;
    float angle = fract(atan2(ray.x, -ray.y) / (2 * M_PI_F) + 1);
    float sample = angle * rimCount;
    int left = int(sample) % rimCount;
    int right = (left + 1) % rimCount;
    float boundary = radius * (1 + mix(rim[left], rim[right], fract(sample)));
    float slope = (rim[right] - rim[left]) * rimCount / (2 * M_PI_F);
    for (int i = 0; i + 2 < discFloats; i += 3) {
        float2 delta = position - float2(discs[i], discs[i + 1]);
        float discRadius = discs[i + 2];
        if (dot(delta, delta) <= discRadius * discRadius) {
            ray = delta;
            boundary = discRadius;
            slope = 0;
            break;
        }
    }
    float distance = length(ray);
    float2 radial = ray / max(0.01f, distance);
    float2 normal = normalize(radial - float2(-radial.y, radial.x) * slope + float2(0.00001f));
    float t = saturate(distance / max(1.f, boundary));
    float lip = smoothstep(0.74f, 1.f, t);
    float2 bend = (-ray * 0.095f + normal * (lip * lip * 0.235f * boundary)) * refractionStrength;
    float2 refraction = position + bend - tilt * (0.023f + lip * 0.025f) * boundary;
    half4 colour = backdrop.sample(refraction);
    float2 light = normalize(float2(-0.62f, -0.79f) + tilt * 0.27f);
    half reflection = half(pow(saturate(dot(normal, light)), 5.f) * lip * lip);
    if (lip > 0.1f) {
        float2 dispersion = normal * (lip * 0.036f * boundary * dispersionStrength);
        half amount = half(lip * 0.45f);
        colour.r = mix(colour.r, backdrop.sample(refraction - dispersion).r, amount);
        colour.b = mix(colour.b, backdrop.sample(refraction + dispersion).b, amount);
    }
    colour.rgb += half3(0.065h, 0.087h, 0.11h) * reflection * colour.a;
    return colour;
}
