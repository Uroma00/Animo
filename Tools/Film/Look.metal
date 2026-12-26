// The look of the film: the wallpaper on the display, then bloom, tone, grain.
#include <metal_stdlib>
using namespace metal;

// MARK: - Wallpaper: light rippling out of the notch

static float2 slopes(int2 p) {
    uint x = uint(p.x) * 1664525u + uint(p.y) * 1013904223u;
    x ^= x >> 16; x *= 0x7feb352du; x ^= x >> 15; x *= 0x846ca68bu; x ^= x >> 16;
    float angle = float(x) * 0x1p-32f * 6.2831853f;
    return float2(cos(angle), sin(angle));
}

static float noise(float2 p) {
    int2 i = int2(floor(p));
    float2 f = fract(p), u = f * f * f * (f * (f * 6 - 15) + 10);
    float a = dot(slopes(i), f), b = dot(slopes(i + int2(1, 0)), f - float2(1, 0));
    float c = dot(slopes(i + int2(0, 1)), f - float2(0, 1)), d = dot(slopes(i + int2(1, 1)), f - 1);
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

constant int SHEETS = 8;

struct Wave {
    float time;
    float front;  // how far the light has traveled from the notch, in points
    float rest;   // what glows beyond it
    float crest;  // brightness of the front itself
};

/// Eight sheets of silk, one inside the other, all of them shaped by the notch. Each is lit at its rim and
/// falls into the shadow of the one above it.
kernel void paint(constant Wave& wave [[buffer(0)]], texture2d<float, access::write> out [[texture(0)]], uint2 at [[thread_position_in_grid]]) {
    const float3 rims[SHEETS] = {
        float3(1.00f, 0.66f, 0.44f), float3(1.00f, 0.38f, 0.36f), float3(0.92f, 0.20f, 0.48f), float3(0.56f, 0.15f, 0.80f),
        float3(0.24f, 0.17f, 0.92f), float3(0.07f, 0.25f, 0.88f), float3(0.03f, 0.27f, 0.66f), float3(0.02f, 0.15f, 0.40f),
    };
    float2 uv = (float2(at) + 0.5f) / float2(out.get_width(), out.get_height());
    float2 p = float2((uv.x - 0.5f) * 1512, uv.y * 982);
    float t = wave.time * 0.10f;
    // The distance from the notch, seen as a segment with soft ends, and the direction.
    float side_ = (abs(p.x) - 50) / 2, far = length(float2(side_ + sqrt(side_ * side_ + 900), p.y - 4)), angle = atan2(p.x, p.y + 60);
    float3 color = float3(0.004f, 0.008f, 0.030f) * exp(-far / 900);
    for (int i = SHEETS - 1; i >= 0; i--) {
        float reach = 62 * pow(1.50f, float(i));
        // Every sheet waves in its own way, slowly.
        float2 along = float2(angle * 0.62f + float(i) * 7.37f, t + float(i) * 3.1f);
        float edge = reach * (1.04f + 0.46f * noise(along) + 0.07f * sin(angle * 1.9f + float(i) * 2.4f + t * 2));
        float blur = 0.9f + 0.010f * reach, inside = smoothstep(blur, -blur, far - edge);
        if (inside <= 0) { continue; }
        float x = saturate(far / edge), inner = i == 0 ? 0 : 0.60f;
        float depth = saturate((x - inner) / (1 - inner));
        // Dark under the sheet above, then light gathers towards the rim, with a thin bright line on it.
        float light = 0.030f + 0.60f * pow(depth, 2.4f) + 0.42f * pow(depth, 14.0f);
        // The light comes from a side: the ripples don't look like a target.
        float side = 0.66f + 0.34f * sin(angle * 1.15f + 0.8f + float(i) * 0.62f + t);
        float3 tint = mix(rims[i], rims[min(i + 1, SHEETS - 1)], 0.45f * (1 - depth));
        color = mix(color, tint * light * side * mix(1.0f, 0.55f, float(i) / SHEETS), inside);
    }
    float lit = smoothstep(wave.front, wave.front * 0.55f - 1, far);
    float crest = wave.crest * exp(-pow((far - wave.front * 0.86f) / (30 + 0.10f * wave.front), 2));
    color = color * mix(wave.rest, 1.0f, lit) + color * crest * 2.2f + float3(0.40f, 0.36f, 0.62f) * crest * 0.05f;
    out.write(float4(color, 1), at);
}

// MARK: - Development

kernel void develop(device const float4* film [[buffer(0)]], constant uint2& size [[buffer(1)]], texture2d<float, access::write> image [[texture(0)]], uint2 at [[thread_position_in_grid]]) {
    float4 c = film[at.y * size.x + at.x];
    image.write(float4(c.rgb / max(c.w, 1.0f), 1), at);
}

struct Corner {
    float4 position [[position]];
    float2 uv;
};

vertex Corner cover(uint id [[vertex_id]]) {
    float2 p = float2((id << 1) & 2, id & 2);
    return {float4(p * float2(2, -2) + float2(-1, 1), 0, 1), p};
}

constexpr sampler smooth_(filter::linear, mip_filter::nearest, address::clamp_to_edge);

/// A cubic reading of a small mip level: no squares in the glow.
static float3 soft(texture2d<float> image, float2 uv, uint mip) {
    float2 size = float2(image.get_width(mip), image.get_height(mip)), p = uv * size - 0.5f, f = fract(p);
    p -= f;
    float2 a = (1 - f) * (1 - f) * (1 - f) / 6, b = (4 - 6 * f * f + 3 * f * f * f) / 6, d = f * f * f / 6, c = 1 - a - b - d;
    float2 g0 = a + b, g1 = c + d, h0 = (p + b / g0 - 0.5f) / size, h1 = (p + d / g1 + 1.5f) / size;
    auto lod = level(float(mip));
    return (image.sample(smooth_, float2(h0.x, h0.y), lod).rgb * g0.x + image.sample(smooth_, float2(h1.x, h0.y), lod).rgb * g1.x) * g0.y
         + (image.sample(smooth_, float2(h0.x, h1.y), lod).rgb * g0.x + image.sample(smooth_, float2(h1.x, h1.y), lod).rgb * g1.x) * g1.y;
}

struct Look {
    float4 light;  // exposure, bloom, vignette, fade to black
    float4 title;  // opacity of the lettering, aberration, shade under it, -
};

static float3 shoulder(float3 x) {
    const float m = 0.52f;
    return select(m + (1 - m) * (1 - exp(-(x - m) / (1 - m))), x, x < m);
}

fragment float4 grade(Corner in [[stage_in]], constant Look& look [[buffer(0)]], texture2d<float> image [[texture(0)]], texture2d<float> title [[texture(1)]]) {
    float2 uv = in.uv, off = (uv - 0.5f) * look.title.y;
    float3 color = float3(image.sample(smooth_, uv + off, level(0)).r, image.sample(smooth_, uv, level(0)).g, image.sample(smooth_, uv - off, level(0)).b);
    uint top = image.get_num_mip_levels();
    float3 bloom = 0;
    float total = 0;
    for (uint mip = 2; mip < min(top, 9u); mip++) {
        float weight = 1 / (1 + 0.35f * mip);
        bloom += soft(image, uv, mip) * weight;
        total += weight;
    }
    color = mix(color, bloom / total, look.light.y) * look.light.x;
    float2 q = (uv - 0.5f) * float2(1, 0.72f);
    color *= 1 - look.light.z * smoothstep(0.10f, 0.52f, dot(q, q) * 1.7f);
    color *= 1 - look.title.z * smoothstep(0.52f, 0.96f, uv.y);
    if (look.title.x > 0) {
        float4 t = title.sample(smooth_, uv, level(0));
        color = color * (1 - t.a * look.title.x) + pow(max(t.rgb, 0.0f), 2.2f) * 1.25f * look.title.x;
    }
    color = shoulder(max(color * look.light.w, 0.0f));
    return float4(select(1.055f * pow(color, 1 / 2.4f) - 0.055f, color * 12.92f, color <= 0.0031308f), 1);
}

static uint scramble(uint x) { x ^= x >> 16; x *= 0x7feb352du; x ^= x >> 15; x *= 0x846ca68bu; return x ^ (x >> 16); }

/// Grain and dithering are the last thing, at the size of the file being written.
fragment float4 press(Corner in [[stage_in]], constant float4& grain [[buffer(0)]], texture2d<float> image [[texture(0)]]) {
    float3 color = image.sample(smooth_, in.uv, level(0)).rgb;
    uint2 at = uint2(in.position.xy);
    uint seed = scramble(at.x + scramble(at.y + scramble(uint(grain.y))));
    float a = float(seed & 0xffff) / 65535, b = float(seed >> 16) / 65535;
    float luma = dot(color, float3(0.2126f, 0.7152f, 0.0722f));
    color += (a + b - 1) * grain.x * (0.35f + 0.65f * smoothstep(0.0f, 0.35f, luma)) * (1 - 0.6f * luma) + (a - 0.5f) * grain.z;
    return float4(saturate(color), 1);
}
