// The film set: a small path tracer.
//
// Everything is measured in screen points (1 pt = 0.2 mm on a 14-inch MacBook Pro). The origin is the top
// center of the display: x to the right, y up, z towards the viewer. The display is the app's own interface,
// drawn by SwiftUI; the rest (glass, aluminum, keyboard, floor, water) is traced here, one ray at a time.
#include <metal_stdlib>
using namespace metal;

constant float PI = 3.14159265358979f;
constant float FAR = 1e9f;

// MARK: - What Swift sends

struct Camera {
    float4 eye;   // position, lens shift x
    float4 at;    // target, lens shift y
    float4 up;    // up, how much the plane of focus follows the display (0 = none, 1 = all)
    float4 lens;  // tangent of half the vertical field of view, aperture radius, focus distance
};

struct Light {
    float4 center;  // position, softness of the edges
    float4 u;       // half width
    float4 v;       // half height; it shines towards cross(u, v)
    float4 color;   // radiance, whether it lights the floor too
};

struct Card {
    float4 center;  // position, picture
    float4 u;       // half width, opacity
    float4 v;       // half height, corner radius
    float4 drift;   // how far it moves while the shutter is open, how much it shines like the display
};

struct Scene {
    Camera cameras[2];  // when the shutter opens, when it closes
    Light lights[6];
    Card cards[4];
    uint4 size;        // width, height, samples (a power of two), samples per pass
    uint4 pass;        // first sample, seed, objects, lights
    uint4 counts;      // shutter slices, cards, bounces, -
    float4 interface;  // x, y, width, height of the region SwiftUI draws, y down
    float4 display;    // wallpaper brightness, interface brightness, lens glint, unlit glass
    float4 floor;      // roughness, reflectance, diffuse, ripples' height
    float4 ripples[6]; // x, z, age, strength
    float4 pill;       // x, y, half width, half height
    float4 pillLook;   // z, half thickness, glow, how far the light has spread from the middle
    float4 word;       // x, y, width, height of the lettering
    float4 wordLook;   // glow, how far the light has spread, where it starts, -
    float4 ambient;    // color, horizon
    float4 keyboard;   // backlight, strength of the reflections on the floor, -, -
};

enum : uint { LID = 1, BASE = 2, FLOOR = 4, PILL = 8, WORD = 16, WATER = 32 };
enum : uint { NOTHING, GLASS, METAL, DECK, GROUND, CAPSULE, LETTERS, PICTURE };

// MARK: - Randomness

static uint mix32(uint x) {
    x ^= x >> 16; x *= 0x7feb352du;
    x ^= x >> 15; x *= 0x846ca68bu;
    return x ^ (x >> 16);
}

/// A low-discrepancy sequence, shuffled and shifted for every pixel and every decision along the path.
struct Dice {
    uint pixel, index, mask, turn;

    float2 roll() {
        uint s = mix32(pixel + turn++ * 0x9e3779b9u);
        uint i = ((index ^ s) * ((s >> 9) | 1u)) & mask;
        uint2 x = i * uint2(3242174889u, 2447445414u) + uint2(mix32(s ^ 0x5bd1e995u), mix32(s ^ 0x1b873593u));
        return min(float2(x) * 0x1p-32f, 0.99999994f);
    }
};

static float2 onDisk(float2 u) {
    float2 a = 2 * u - 1;
    if (all(a == 0)) { return 0; }
    float r, angle;
    if (abs(a.x) > abs(a.y)) { r = a.x; angle = PI / 4 * (a.y / a.x); } else { r = a.y; angle = PI / 2 - PI / 4 * (a.x / a.y); }
    return r * float2(cos(angle), sin(angle));
}

// MARK: - Shapes

static float roundedBox(float2 p, float2 half_, float r) {
    float2 q = abs(p) - half_ + r;
    return min(max(q.x, q.y), 0.0f) + length(max(q, 0.0f)) - r;
}

/// A slab with rounded corners and rounded edges: lid, base and capsule are all made of it.
struct Slab {
    float2 half_;
    float corner, thickness, edge;

    float distance(float3 p) const {
        float2 w = float2(roundedBox(p.xy, half_, corner), abs(p.z) - thickness) + edge;
        return min(max(w.x, w.y), 0.0f) + length(max(w, 0.0f)) - edge;
    }

    float3 normal(float3 p) const {
        const float2 k = float2(1, -1);
        const float s = 0.03f;
        return normalize(k.xyy * distance(p + k.xyy * s) + k.yyx * distance(p + k.yyx * s)
                       + k.yxy * distance(p + k.yxy * s) + k.xxx * distance(p + k.xxx * s));
    }

    bool hit(float3 o, float3 d, thread float& t, thread float3& n) const {
        float3 inverse = 1 / d, reach = float3(half_, thickness);
        float3 a = (-reach - o) * inverse, b = (reach - o) * inverse;
        float3 low = min(a, b), high = max(a, b);
        float enter = max(max(low.x, low.y), max(low.z, 0.0f)), leave = min(min(high.x, high.y), min(high.z, t));
        if (enter >= leave) { return false; }
        // The flat face first: it's exact and it's most of the picture.
        float side = d.z < 0 ? 1 : -1, flat = (side * thickness - o.z) * inverse.z;
        if (flat > 0 && flat < t && roundedBox(o.xy + d.xy * flat, half_, corner) < -edge) {
            t = flat;
            n = float3(0, 0, side);
            return true;
        }
        float x = enter;
        for (int i = 0; i < 72 && x < leave; i++) {
            float s = distance(o + d * x);
            if (s < 0.003f) {
                t = x;
                n = normal(o + d * x);
                return true;
            }
            x += max(s, 0.004f);
        }
        return false;
    }
};

// MARK: - The laptop

constant float3 LID_CENTER = float3(0, -528, -11);
constant Slab LID_SLAB = {float2(782, 553), 52, 11, 6.5f};
constant float RIM = 8.5f;

/// The base has its own axes: x, height above the keyboard deck, distance from the hinge.
constant float3 HINGE = float3(0, -1070, -10);
constant float OPENING = 1.902f;  // 109 degrees
constant Slab BASE_SLAB = {float2(782, 553), 52, 28, 13};
constant float GROUND_LEVEL = -64;

static float3 toBase(float3 v) { return float3(v.x, dot(v.yz, float2(sin(OPENING), -cos(OPENING))), dot(v.yz, float2(cos(OPENING), sin(OPENING)))); }
static float3 fromBase(float3 v) { return float3(v.x, v.y * sin(OPENING) + v.z * cos(OPENING), -v.y * cos(OPENING) + v.z * sin(OPENING)); }

struct Hit {
    float t = FAR;
    uint kind = NOTHING;
    float3 n = 0;
    uint card = 0;
    float2 uv = 0;
};

/// Rings of water, each one spreading from where something touched it.
static float2 waves(constant Scene& s, float2 p) {
    float2 slope = 0;
    for (int i = 0; i < 6; i++) {
        float4 r = s.ripples[i];
        if (r.w == 0 || r.z <= 0) { continue; }
        float2 q = p - r.xy;
        float distance = max(length(q), 0.001f), front = r.z * 300, length_ = 58 + r.z * 9;
        float x = distance - front, envelope = exp(-x * x / (2 * pow(66 + r.z * 58, 2))) * exp(-r.z * 0.85f) * smoothstep(0, 22, distance);
        slope += q / distance * cos(x * 2 * PI / length_) * envelope * r.w;
    }
    return slope * s.floor.w;
}

static Hit intersect(constant Scene& s, float3 o, float3 d, float instant, texture2d<float> lettering, thread Dice& dice) {
    Hit hit;
    uint objects = s.pass.z;
    if (objects & LID) {
        float3 n;
        Slab lid = LID_SLAB;
        if (lid.hit(o - LID_CENTER, d, hit.t, n)) {
            float2 p = (o + d * hit.t).xy - LID_CENTER.xy;
            hit.n = n;
            hit.kind = n.z > 0.999f && roundedBox(p, LID_SLAB.half_, LID_SLAB.corner) < -RIM ? GLASS : METAL;
        }
    }
    if (objects & (BASE | FLOOR)) {
        float3 q = toBase(o - HINGE), e = toBase(d);
        if (objects & BASE) {
            float3 n;
            Slab base = BASE_SLAB;
            // The slab lies flat: its thickness runs along the height.
            if (base.hit(float3(q.x, q.z - 539, q.y + 28), float3(e.x, e.z, e.y), hit.t, n)) {
                hit.kind = n.z > 0.999f ? DECK : METAL;
                hit.n = fromBase(float3(n.x, n.z, n.y));
            }
        }
        if (objects & FLOOR && e.y < 0) {
            float t = (GROUND_LEVEL - q.y) / e.y;
            if (t > 0 && t < hit.t) {
                hit.t = t;
                hit.kind = GROUND;
                hit.n = fromBase(float3(0, 1, 0));
            }
        }
    }
    if (objects & WATER && d.y < 0) {
        float t = -o.y / d.y;
        if (t > 0 && t < hit.t) {
            hit.t = t;
            hit.kind = GROUND;
            float2 slope = waves(s, (o + d * t).xz);
            hit.n = normalize(float3(-slope.x, 1, -slope.y));
        }
    }
    if (objects & PILL) {
        Slab pill = {s.pill.zw, s.pill.w, s.pillLook.y, s.pillLook.y};
        float3 n;
        if (pill.hit(o - float3(s.pill.xy, s.pillLook.x), d, hit.t, n)) {
            hit.kind = CAPSULE;
            hit.n = n;
        }
    }
    if (objects & WORD && d.z != 0) {
        float t = -o.z / d.z;
        float2 uv = ((o + d * t).xy - s.word.xy) / s.word.zw;
        uv.y = -uv.y;
        if (t > 0.05f && t < hit.t && all(uv > 0) && all(uv < 1)) {
            constexpr sampler smooth(filter::linear, address::clamp_to_zero);
            if (dice.roll().x < lettering.sample(smooth, uv, level(0)).r) {
                hit.t = t;
                hit.kind = LETTERS;
                hit.n = float3(0, 0, d.z < 0 ? 1 : -1);
                hit.uv = uv;
            }
        }
    }
    for (uint i = 0; i < s.counts.y; i++) {
        constant Card& card = s.cards[i];
        float3 n = cross(card.u.xyz, card.v.xyz), center = card.center.xyz + card.drift.xyz * (instant - 0.5f);
        float t = dot(center - o, n) / dot(d, n);
        if (t <= 0.05f || t >= hit.t) { continue; }
        float3 q = o + d * t - center;
        float2 size = float2(length(card.u.xyz), length(card.v.xyz)), p = float2(dot(q, card.u.xyz), dot(q, card.v.xyz)) / size;
        if (roundedBox(p, size, card.v.w) > 0 || (card.u.w < 1 && dice.roll().x > card.u.w)) { continue; }
        hit.t = t;
        hit.kind = PICTURE;
        hit.n = normalize(dot(d, n) < 0 ? n : -n);
        hit.card = i;
        hit.uv = float2(0.5f + p.x / size.x / 2, 0.5f - p.y / size.y / 2);
    }
    return hit;
}

// MARK: - Light

static float3 shine(constant Light& light, float3 o, float3 d, thread float& t) {
    float3 n = cross(light.u.xyz, light.v.xyz);
    float facing = dot(d, n);
    if (facing >= 0) { return 0; }
    t = dot(light.center.xyz - o, n) / facing;
    if (t <= 0) { return 0; }
    float3 q = o + d * t - light.center.xyz;
    float2 p = abs(float2(dot(q, light.u.xyz) / length_squared(light.u.xyz), dot(q, light.v.xyz) / length_squared(light.v.xyz)));
    if (any(p > 1)) { return 0; }
    float2 fade = smoothstep(1, 1 - light.center.w, p);
    return light.color.rgb * fade.x * fade.y;
}

static float3 surroundings(constant Scene& s, float3 d) {
    return s.ambient.rgb * (0.35f + 0.65f * smoothstep(-0.2f, 0.9f, d.y));
}

static float fresnel(float c, float ior) {
    float g = sqrt(ior * ior - 1 + c * c), a = (g - c) / (g + c), b = (c * (g + c) - 1) / (c * (g - c) + 1);
    return 0.5f * a * a * (1 + b * b);
}

struct Surface {
    float3 emission = 0;
    float3 diffuse = 0;
    float3 specular = 0;  // reflectance head on
    float roughness = 0;
    float3 n = 0;
    bool isMirror = false;
};

// MARK: - The display

struct Pictures {
    texture2d<float> wallpaper;
    texture2d_array<float> interface;
    texture2d<float> deck;
    texture2d<float> lettering;
    texture2d_array<float> cards;
};

constexpr sampler linear_(filter::linear, address::clamp_to_edge);
constexpr sampler bordered(filter::linear, address::clamp_to_zero);

static float3 decode(float3 c) { return select(pow((c + 0.055f) / 1.055f, 2.4f), c / 12.92f, c <= 0.04045f); }

/// Inside the display and outside the notch, in points: positive where pixels shine.
static float lit(float2 p) {
    float glass = roundedBox(p - float2(0, 491), float2(756, 491), 12), notch = roundedBox(p - float2(0, 6), float2(92.5f, 26), 11);
    return max(glass, -notch);
}

/// What the display shows at a point (y down), at an instant of the shutter.
static float3 screen(constant Scene& s, thread const Pictures& pictures, float2 p, float instant, bool isDetailed) {
    if (roundedBox(p - float2(0, 491), float2(756, 491), 12) > 0) { return 0; }
    float3 color = lit(p) > 0 ? 0 : pictures.wallpaper.sample(linear_, float2(p.x / 1512 + 0.5f, p.y / 982), level(0)).rgb * s.display.x;
    float2 uv = (p - s.interface.xy) / s.interface.zw;
    if (isDetailed && s.counts.x > 0 && all(uv > 0) && all(uv < 1)) {
        float4 ui = pictures.interface.sample(bordered, uv, min(uint(instant * s.counts.x), s.counts.x - 1), level(0));
        if (ui.a > 0) { color = color * pow(1 - ui.a, 2.2f) + decode(ui.rgb / ui.a) * ui.a * s.display.y; }
    }
    return color;
}

// MARK: - Reflection

static float3x3 frame(float3 n) {
    float s = n.z < 0 ? -1 : 1, a = -1 / (s + n.z), b = n.x * n.y * a;
    return float3x3(float3(1 + s * n.x * n.x * a, s * b, -s * n.x), float3(b, s + n.y * n.y * a, -n.y), n);
}

static float3 visibleNormal(float3 v, float a, float2 u) {
    float3 h = normalize(float3(a * v.xy, v.z));
    float flat = length_squared(h.xy);
    float3 x = flat > 0 ? float3(-h.y, h.x, 0) / sqrt(flat) : float3(1, 0, 0), y = cross(h, x);
    float r = sqrt(u.x), angle = 2 * PI * u.y, p = r * cos(angle), q = r * sin(angle), s = 0.5f * (1 + h.z);
    q = (1 - s) * sqrt(1 - p * p) + s * q;
    float3 m = p * x + q * y + sqrt(max(0.0f, 1 - p * p - q * q)) * h;
    return normalize(float3(a * m.xy, max(1e-5f, m.z)));
}

static float distribution(float nh, float a) { float a2 = a * a, x = nh * nh * (a2 - 1) + 1; return a2 / (PI * x * x); }
static float maskingOne(float nv, float a) { float a2 = a * a; return 2 * nv / (nv + sqrt(a2 + (1 - a2) * nv * nv)); }
static float maskingTwo(float nl, float nv, float a) {
    float a2 = a * a;
    return 2 * nl * nv / (nv * sqrt(a2 + (1 - a2) * nl * nl) + nl * sqrt(a2 + (1 - a2) * nv * nv));
}
static float3 schlick(float3 f0, float c) { return f0 + (1 - f0) * pow(1 - saturate(c), 5.0f); }

// MARK: - What things are made of

static Surface surface(constant Scene& s, thread const Pictures& pictures, Hit hit, float3 p, float3 d, float instant) {
    Surface m;
    m.n = hit.n;
    switch (hit.kind) {
        case GLASS: {
            float2 q = float2(p.x, -p.y);
            float edge = lit(q);
            float through = 1 - fresnel(abs(d.z), 1.5f);
            m.isMirror = true;
            m.emission = screen(s, pictures, q, instant, true) * through;
            // An unlit display is a shade lighter than its black frame.
            m.diffuse = edge < 0 ? s.display.w : s.display.w * 0.25f;
            // The camera, behind the same glass.
            float2 c = q - float2(0, 15.5f);
            float r = length(c);
            if (r < 9 && s.display.z > 0) {
                float3 coat = r < 3.4f ? float3(0.30f, 0.34f, 1.0f) : float3(0.55f, 0.42f, 0.95f);
                float bowl = r < 3.4f ? 0.23f : r < 5.6f ? -0.10f : 0.045f, strength = r < 3.4f ? 1.0f : r < 5.6f ? 0.16f : r < 6.1f ? 1.4f : 0.05f;
                float3 n = normalize(float3(float2(c.x, -c.y) * bowl, 1)), bounce = reflect(d, n);
                float t;
                float3 seen = 0;
                for (uint i = 0; i < s.pass.w; i++) { seen += shine(s.lights[i], p, bounce, t); }
                m.emission += seen * coat * strength * s.display.z * 0.055f * through;
            }
            break;
        }
        case METAL:
            m.specular = float3(0.200f, 0.200f, 0.212f);
            m.roughness = 0.40f;
            break;
        case DECK: {
            float3 q = toBase(p - HINGE);
            float2 uv = float2(q.x / 1564 + 0.5f, (q.z + 14) / 1106), texel = 1 / float2(pictures.deck.get_width(), pictures.deck.get_height());
            float4 c = pictures.deck.sample(linear_, uv, level(0));
            // Height is in red: its slope bends the light at the edge of every key.
            float dx = pictures.deck.sample(linear_, uv + float2(texel.x, 0), level(0)).r - pictures.deck.sample(linear_, uv - float2(texel.x, 0), level(0)).r;
            float dz = pictures.deck.sample(linear_, uv + float2(0, texel.y), level(0)).r - pictures.deck.sample(linear_, uv - float2(0, texel.y), level(0)).r;
            m.n = fromBase(normalize(float3(-dx * 0.75f, 1, -dz * 0.75f)));
            float key = c.b;
            m.specular = mix(float3(0.200f, 0.200f, 0.212f), float3(0.035f), key);
            m.roughness = mix(0.40f, 0.52f, key);
            m.diffuse = mix(float3(0.004f), float3(0.012f), key);
            m.emission = float3(0.92f, 0.96f, 1.0f) * c.g * s.keyboard.x;
            break;
        }
        case GROUND:
            m.specular = s.floor.y;
            m.roughness = s.floor.x;
            m.diffuse = s.floor.z;
            m.isMirror = s.floor.x < 0.02f;
            break;
        case CAPSULE:
            m.specular = 0.05f;
            m.roughness = 0.10f;
            // It lights up from the middle.
            m.emission = s.pillLook.z * smoothstep(0.0f, 0.35f, hit.n.z) * smoothstep(s.pillLook.w, s.pillLook.w - 0.7f, length((p.xy - s.pill.xy) / s.pill.zw));
            break;
        case LETTERS:
            // The light spreads from the dot of the i to the rest of the word.
            m.emission = s.wordLook.x * smoothstep(s.wordLook.y, s.wordLook.y - 0.22f, abs(hit.uv.x - s.wordLook.z));
            break;
        case PICTURE: {
            float4 c = pictures.cards.sample(linear_, hit.uv, uint(s.cards[hit.card].center.w), level(0));
            float shine = s.cards[hit.card].drift.w;
            m.emission = decode(c.rgb) * mix(0.62f, s.display.y, shine);
            m.diffuse = decode(c.rgb) * 0.30f * (1 - shine);
            m.specular = 0.04f * (1 - shine);
            m.roughness = 0.34f;
            break;
        }
    }
    return m;
}

// MARK: - One path

static float3 trace(constant Scene& s, thread const Pictures& pictures, float3 o, float3 d, float instant, thread Dice& dice) {
    float3 light = 0, carried = 1;
    float chance = 0;  // density of the last bounce; 0 after a mirror
    bool seesLamps = false;  // the camera and the floor never show the lamps, only what they light
    for (uint bounce = 0; bounce < s.counts.z; bounce++) {
        Hit hit = intersect(s, o, d, instant, pictures.lettering, dice);
        if (seesLamps) {
            for (uint i = 0; i < s.pass.w; i++) {
                float t = 0;
                float3 seen = shine(s.lights[i], o, d, t);
                if (t >= hit.t || all(seen <= 0)) { continue; }
                float weight = 1;
                if (chance > 0) {
                    float3 n = cross(s.lights[i].u.xyz, s.lights[i].v.xyz);
                    float direct = t * t / (4 * abs(dot(d, n)));
                    weight = chance * chance / (chance * chance + direct * direct);
                }
                light += carried * seen * weight;
            }
        }
        if (hit.kind == NOTHING) {
            light += carried * surroundings(s, d);
            break;
        }
        float3 p = o + d * hit.t;
        Surface m = surface(s, pictures, hit, p, d, instant);
        light += carried * m.emission;

        float3 v = -d;
        float nv = max(dot(m.n, v), 0.001f), a = m.roughness * m.roughness;
        float3 start = p + hit.n * 0.05f;
        bool isRough = !m.isMirror && m.roughness >= 0.12f && hit.kind != GROUND;
        seesLamps = hit.kind != GROUND;

        // Straight to the lights.
        if (isRough || any(m.diffuse > 0)) {
            for (uint i = 0; i < s.pass.w; i++) {
                float2 u = dice.roll() * 2 - 1;
                constant Light& lamp = s.lights[i];
                if (hit.kind == GROUND && lamp.color.w == 0) { continue; }
                float3 to = lamp.center.xyz + lamp.u.xyz * u.x + lamp.v.xyz * u.y - start;
                float distance = length(to);
                float3 l = to / distance;
                float nl = dot(m.n, l);
                float t;
                float3 seen = shine(lamp, start, l, t);
                if (nl <= 0 || dot(hit.n, l) <= 0 || all(seen <= 0)) { continue; }
                if (intersect(s, start, l, instant, pictures.lettering, dice).t < distance - 0.1f) { continue; }
                float direct = distance * distance / (4 * abs(dot(l, cross(lamp.u.xyz, lamp.v.xyz))));
                float3 response = m.diffuse / PI * nl;
                if (isRough) {
                    float3 h = normalize(v + l);
                    float density = distribution(max(dot(m.n, h), 0.0f), a), other = maskingOne(nv, a) * density / (4 * nv);
                    response += schlick(m.specular, dot(v, h)) * density * maskingTwo(nl, nv, a) / (4 * nv) * direct * direct / (direct * direct + other * other);
                }
                light += carried * response * seen / direct;
            }
        }
        // The display lights up what's in front of it.
        if (any(m.diffuse > 0) && hit.kind != GLASS && s.display.x > 0 && s.pass.z & LID) {
            float2 u = dice.roll();
            float3 to = float3((u.x - 0.5f) * 1512, -u.y * 982, 0) - start;
            float distance = length(to);
            float3 l = to / distance;
            float nl = dot(m.n, l);
            if (nl > 0 && l.z < 0) {
                float3 seen = screen(s, pictures, float2((u.x - 0.5f) * 1512, u.y * 982), instant, false);
                light += carried * m.diffuse / PI * nl * seen * (1512 * 982 * -l.z / (distance * distance));
            }
        }

        if (m.isMirror) {
            carried *= hit.kind == GLASS ? float3(fresnel(nv, 1.5f)) : schlick(m.specular, nv) * s.keyboard.y;
            d = reflect(d, m.n);
            chance = 0;
        } else {
            if (all(m.specular <= 0)) { break; }
            float3x3 axes = frame(m.n);
            float3 local = v * axes;
            local.z = max(local.z, 0.001f);
            float3 h = visibleNormal(normalize(local), a, dice.roll());
            float3 l = reflect(-local, h);
            if (l.z <= 0) { break; }
            carried *= schlick(m.specular, dot(local, h)) * maskingTwo(l.z, nv, a) / maskingOne(nv, a) * (hit.kind == GROUND ? s.keyboard.y : 1.0f);
            chance = isRough ? maskingOne(nv, a) * distribution(h.z, a) / (4 * nv) : 0;
            d = normalize(axes * l);
            if (dot(d, hit.n) <= 0) { break; }
        }
        o = start;
        if (max3(carried.x, carried.y, carried.z) < 0.0015f) { break; }
    }
    return light;
}

kernel void render(
    constant Scene& s [[buffer(0)]],
    device float4* film [[buffer(1)]],
    texture2d<float> wallpaper [[texture(0)]],
    texture2d_array<float> interface [[texture(1)]],
    texture2d<float> deck [[texture(2)]],
    texture2d<float> lettering [[texture(3)]],
    texture2d_array<float> cards [[texture(4)]],
    uint2 at [[thread_position_in_grid]]
) {
    Pictures pictures = {wallpaper, interface, deck, lettering, cards};
    uint cell = at.y * s.size.x + at.x;
    float3 sum = 0;
    for (uint i = 0; i < s.size.w; i++) {
        Dice dice = {mix32(cell ^ s.pass.y * 0x9e3779b9u), s.pass.x + i, s.size.z - 1, 0};
        float2 jitter = dice.roll(), aperture = onDisk(dice.roll());
        float instant = dice.roll().x;

        constant Camera& a = s.cameras[0];
        constant Camera& b = s.cameras[1];
        float3 eye = mix(a.eye.xyz, b.eye.xyz, instant), target = mix(a.at.xyz, b.at.xyz, instant);
        float3 forward = normalize(target - eye), right = normalize(cross(forward, mix(a.up.xyz, b.up.xyz, instant))), up = cross(right, forward);
        float4 lens = mix(a.lens, b.lens, instant);
        float2 view = ((float2(at) + jitter) / float2(s.size.xy) * 2 - 1) * float2(float(s.size.x) / s.size.y, -1) * lens.x;
        view += float2(a.eye.w, a.at.w) * lens.x;
        float3 d = normalize(forward + right * view.x + up * view.y);
        // The plane of focus can lean towards the display, like a tilt-shift lens does.
        float3 sharp = normalize(mix(-forward, float3(0, 0, 1), a.up.w));
        float reach = dot(forward * lens.z, sharp) / dot(d, sharp);
        float3 focus = eye + d * (reach > 0 ? reach : lens.z), o = eye + (right * aperture.x + up * aperture.y) * lens.y;
        d = normalize(focus - o);
        float3 color = trace(s, pictures, o, d, instant, dice);
        // One stray sample must not leave a white speck.
        float peak = max3(color.r, color.g, color.b);
        sum += isfinite(peak) ? color * min(1.0f, 24 / max(peak, 1e-4f)) : 0;
    }
    film[cell] = (s.pass.x == 0 ? 0 : film[cell]) + float4(sum, s.size.w);
}
