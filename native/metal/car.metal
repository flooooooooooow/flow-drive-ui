// The car pass of carvis.cv_render on the GPU, as an overlay of the world renderer's Metal backend.
// Three functions that the backend looks up by name:
//   overlayVertex  pulls one corner of one triangle from the buffers of the car pass
//   overlayOpaque  the opaque pass: shades the pixel and writes colour and depth
//   overlayBlend   the two glass passes: adds the glass to the colour behind it
// The shading follows cvShade, cvEnvRad, cvWindowCover, cvProcDetail and cvDrawTri term for term.
//
// Buffers: 0 screen positions (x, y, 1/z, valid)   1 vertex attributes over z (12 floats, see cvAddMesh)
//          2 triangles (a, b, c, material word)    3 triangle ids: the opaque list, then glass seen from
//          behind, then glass seen from the front   8 the parameters P
// P (floats): 0 width  1 height  2, 3 focal lengths in pixels  4..6 right  7..9 up  10..12 forward
//   13..15 direction to the light  16..18 sun  19..21 ambient  22..24 zenith  25..27 horizon  28 sun glow
//   29 near plane  30..32 paint (linear)  33 flake  34 clear coat  35 head lamps (0, 1, 2)  36 brake
//   37 reverse  38 left signal lit  39 right signal lit  40 tyre radius  41 generated body
//   42 body length  43 window count  44 exposure  48..111 window quads (four corners (u, v) each)
#include <metal_stdlib>
using namespace metal;

#define CV_BODY 0
#define CV_UNDER 1
#define CV_INTERIOR 2
#define CV_MIRRORGLASS 3
#define CV_TYRE 4
#define CV_RIM 5
#define CV_DISC 6
#define CV_CALIPER 7
#define CV_HUB 8
#define CV_PLATE 9
#define CV_SUSP 10
#define CV_BLUR 11
#define CV_LAMP 12
#define CV_GLASS 13
#define CV_PAINT2 14
#define CV_TRIM 15
#define CV_METAL 16
#define CV_BRAKELAMP 17
#define CV_SIGNAL 18
#define CV_WHEEL_MARK 19

struct CarV {
    float4 p [[position]];
    float3 n [[center_no_perspective]];
    float3 o [[center_no_perspective]];
    float3 col [[center_no_perspective]];
    float3 aop [[center_no_perspective]];   // ao and the two vertex parameters
    float iz [[center_no_perspective]];
    uint mat [[flat]];
    uint back [[flat]];
};

vertex CarV overlayVertex(uint id [[vertex_id]],
                          device const float *sc [[buffer(0)]],
                          device const float *va [[buffer(1)]],
                          device const int *tri [[buffer(2)]],
                          device const int *list [[buffer(3)]],
                          device const float *P [[buffer(8)]]) {
    int t = list[id / 3];
    int ia = tri[t * 4], ib = tri[t * 4 + 1], ic = tri[t * 4 + 2];
    int i = tri[t * 4 + int(id % 3)];
    float2 a = float2(sc[ia * 4], sc[ia * 4 + 1]), b = float2(sc[ib * 4], sc[ib * 4 + 1]), c = float2(sc[ic * 4], sc[ic * 4 + 1]);
    float area = (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x);
    CarV v;
    float iz = sc[i * 4 + 2];
    v.p = float4(sc[i * 4] / P[0] * 2.0f - 1.0f, 1.0f - sc[i * 4 + 1] / P[1] * 2.0f, iz * P[29], 1.0f);
    int o = i * 12;
    v.n = float3(va[o], va[o + 1], va[o + 2]);
    v.o = float3(va[o + 3], va[o + 4], va[o + 5]);
    v.aop = float3(va[o + 6], va[o + 10], va[o + 11]);
    v.col = float3(va[o + 7], va[o + 8], va[o + 9]);
    v.iz = iz;
    v.mat = uint(tri[t * 4 + 3] & 255);
    v.back = area > 0.0f ? 1u : 0u;
    return v;
}

static inline float sat(float x) { return clamp(x, 0.0f, 1.0f); }
static inline float smoothF(float a, float b, float x) { float t = sat((x - a) / (b - a)); return t * t * (3.0f - 2.0f * t); }
static inline float hashF(float x, float y, float z) {
    uint a = uint(int(floor(x))), b = uint(int(floor(y))), c = uint(int(floor(z)));
    uint h = a * 374761393u + b * 668265263u + c * 2147483647u;
    h = (h ^ (h >> 13)) * 1274126177u;
    h = h ^ (h >> 16);
    return float(h & 65535u) / 65536.0f;
}
static inline float pow2(float x, int k) { float y = x; for (int i = 0; i < k; i++) y = y * y; return y; }
static inline float3 P3(device const float *P, int i) { return float3(P[i], P[i + 1], P[i + 2]); }

// Linear radiance of the sky and the ground in the unit direction d.
static float3 envRad(device const float *P, float3 d, float rough) {
    float3 L = P3(P, 13), sun = P3(P, 16), amb = P3(P, 19), zen = P3(P, 22), hor = P3(P, 25);
    float glow = P[28];
    float3 h2 = hor * hor;
    float sd = d.x * L.x + d.y * L.y + d.z * L.z;
    float3 r;
    if (d.y >= 0.0f) {
        float t = sqrt(sqrt(d.y));
        float3 z2 = zen * zen;
        float occ = 0.42f + 0.58f * smoothF(0.0f, 0.12f, d.y);
        r = (h2 + (z2 - h2) * t) * occ;
        if (sd > 0.0f) {
            float s2 = sd * sd, s4 = s2 * s2, s8 = s4 * s4, s16 = s8 * s8;
            float gl = (s16 * s16 * 0.35f + s8 * 0.12f * (1.0f - t)) * glow;
            if (sd > 0.99985f && rough < 0.2f) gl = gl + 3.0f * glow;
            r += gl * sun;
        }
    } else {
        float lit = max(L.y, 0.0f);
        float3 g = float3(0.075f, 0.075f, 0.08f) * (amb + sun * lit * 0.8f);
        float k = smoothF(0.0f, 0.30f, 0.0f - d.y);
        r = h2 * 0.42f * (1.0f - k) + g * k;
    }
    if (rough > 0.0f) {
        float3 a = (h2 + zen * zen) * 0.4f;
        r = r + (a - r) * (rough * 0.7f);
    }
    return r;
}

// Coverage 0 to 1 of the window quads at the surface parameters (u, v).
static float windowCover(device const float *P, float u, float v) {
    float best = 0.0f;
    int n = int(P[43]);
    for (int k = 0; k < n; k++) {
        int o = 48 + k * 8;
        float dmin = 1.0e9f;
        for (int e = 0; e < 4; e++) {
            int e1 = (e + 1) % 4;
            float ax = P[o + e * 2], ay = P[o + e * 2 + 1] * 3.0f, bx = P[o + e1 * 2], by = P[o + e1 * 2 + 1] * 3.0f;
            float ex = bx - ax, ey = by - ay;
            float d = (ex * (v * 3.0f - ay) - ey * (u - ax)) / sqrt(ex * ex + ey * ey);
            dmin = min(dmin, d);
        }
        best = max(best, smoothF(-0.004f, 0.004f, dmin));
    }
    return best;
}

struct Surf { float3 n; float3 o; float ao; float3 col; float p0; float p1; float3 eye; float z; };

// Linear colour in xyz. w is 1 for an opaque surface, and for glass the fraction of the colour behind it
// that comes through.
static float4 shade(device const float *P, int g, Surf s, bool back) {
    float3 L = P3(P, 13), sun = P3(P, 16), amb = P3(P, 19);
    bool proc = P[41] > 0.5f;
    int head = int(P[35]);
    float3 n = s.n / (sqrt(s.n.x * s.n.x + s.n.y * s.n.y + s.n.z * s.n.z) + 1.0e-12f);
    float3 v = -s.eye / (sqrt(s.eye.x * s.eye.x + s.eye.y * s.eye.y + s.eye.z * s.eye.z) + 1.0e-12f);
    float ndv = n.x * v.x + n.y * v.y + n.z * v.z;
    if (ndv < 0.0f) { n = -n; ndv = -ndv; }
    if (ndv < 0.03f) ndv = 0.03f;
    float ao = s.ao;
    float ndl = max(n.x * L.x + n.y * L.y + n.z * L.z, 0.0f);
    float ambk = (0.35f + 0.65f * (0.5f + 0.5f * n.y)) * ao;
    float3 I = sun * (ndl * (0.55f + 0.45f * ao)) + amb * ambk;
    float3 R = 2.0f * ndv * n - v;
    float one = 1.0f - ndv, o2 = one * one;
    float fr5 = o2 * o2 * one;
    float3 h0 = L + v;
    float hl = sqrt(h0.x * h0.x + h0.y * h0.y + h0.z * h0.z) + 1.0e-12f;
    float ndh = max((n.x * h0.x + n.y * h0.y + n.z * h0.z) / hl, 0.0f);
    float3 q = float3(0.0f);
    float oa = 1.0f;
    float3 c = s.col;
    if (g == CV_WHEEL_MARK) {
        q = float3(0.95f, 0.62f, 0.055f);
    } else if (g == CV_BODY || g == CV_PAINT2) {
        if (back && proc) {
            q = float3(0.02f, 0.02f, 0.022f) * I;
        } else {
            float3 al = P3(P, 30);
            float fl = P[33], cc = P[34];
            if (g == CV_PAINT2) { al = c * c; fl = 0.0f; cc = 0.9f; }
            float fsp = 0.0f;
            if (fl > 0.0f) {
                float fade = 1.0f - smoothF(5.0f, 12.0f, s.z);
                if (fade > 0.0f) {
                    float k = 330.0f;
                    float h1 = hashF(s.o.x * k, s.o.y * k, s.o.z * k);
                    float h2 = hashF(s.o.x * k + 17.0f, s.o.y * k + 3.0f, s.o.z * k + 11.0f);
                    float h3 = hashF(s.o.x * k + 5.0f, s.o.y * k + 29.0f, s.o.z * k + 7.0f);
                    float amt = 0.30f * fl * fade;
                    float3 fn = n + (float3(h1, h2, h3) - 0.5f) * amt;
                    fn = fn / sqrt(fn.x * fn.x + fn.y * fn.y + fn.z * fn.z);
                    float fh = max((fn.x * h0.x + fn.y * h0.y + fn.z * h0.z) / hl, 0.0f);
                    fsp = pow2(fh, 6) * 0.9f * fl * fade;
                }
            }
            float fres = 0.04f + 0.96f * fr5;
            float3 env = envRad(P, R, 0.0f);
            float ek = fres * cc * (0.30f + 0.70f * ao);
            float sp = pow2(ndh, 9) * 66.0f * fres * cc * ndl;
            q = al * I * (1.0f - fres * cc) + env * ek + sp * sun + fsp * al * sun * ndl;
            if (cc < 0.99f) q += (pow2(ndh, 5) * 0.5f * (1.0f - cc) * ndl) * sun;
        }
    } else if (g == CV_GLASS) {
        float fres = 0.06f + 0.94f * fr5;
        float3 env = envRad(P, R, 0.0f);
        float sp = pow2(ndh, 9) * 90.0f * fres * ndl;
        q = env * (fres * (0.4f + 0.6f * ao)) + sp * sun + float3(0.004f, 0.005f, 0.006f);
        oa = 0.50f * (1.0f - fres);
    } else if (g == CV_MIRRORGLASS) {
        q = envRad(P, R, 0.05f) * float3(0.75f, 0.75f, 0.78f);
    } else if (g == CV_TYRE) {
        float rr = sqrt(s.o.x * s.o.x + s.o.y * s.o.y);
        float azz = abs(s.o.z);
        float alb = c.x * c.x;
        float rim = P[40];
        float sw = smoothF(rim - 0.045f, rim - 0.075f, rr);
        if (rr > rim - 0.055f) {
            float gv = azz / 0.034f;
            if (gv - floor(gv) < 0.16f) alb = alb * 0.45f;
            alb = alb * 0.7f;
        } else {
            alb = alb * (1.0f + 1.1f * sw);
            if (rr < rim - 0.075f && rr > rim - 0.105f) {
                float ang = s.o.x / (rr + 1.0e-6f);
                float ch = hashF(floor(ang * 70.0f), 3.0f, 0.0f);
                if (ch > 0.55f && rr > rim - 0.098f && rr < rim - 0.082f) alb = alb * 2.4f;
            }
        }
        float ndh2 = pow2(ndh, 4) * 0.06f * ndl;
        q = alb * I + ndh2 * sun + 0.02f * I * fr5;
    } else if (g == CV_RIM || g == CV_METAL || g == CV_HUB || g == CV_UNDER) {
        float3 f0 = c;
        float rough = 0.25f;
        if (g == CV_METAL || g == CV_HUB) rough = 0.45f;
        if (g == CV_UNDER) { f0 = float3(0.03f); rough = 0.9f; }
        if (g == CV_RIM) { f0 = f0 * 0.62f; rough = 0.38f; }
        f0 = max(f0, float3(0.05f));
        float3 env = envRad(P, R, rough);
        float3 refl = f0 + (1.0f - f0) * fr5;
        float spl = pow2(ndh, 6) * 0.8f * ndl * (1.0f - rough);
        q = env * refl * (0.35f + 0.65f * ao) + spl * sun * f0 + f0 * 0.12f * I;
        if (g == CV_UNDER) q = 0.03f * I;
    } else if (g == CV_DISC) {
        float rr = sqrt(s.o.x * s.o.x + s.o.y * s.o.y);
        float alb = c.x * c.x * 1.6f;
        float st = rr / 0.004f;
        if (st - floor(st) < 0.3f) alb = alb * 0.8f;
        float3 env = envRad(P, R, 0.5f);
        float gl = sat(s.p0), g2 = gl * gl;
        q = alb * (I * 0.7f + 0.1f) + env * (0.08f * (0.4f + 0.6f * ao)) + float3(gl * 1.5f, g2 * g2 * 0.45f, g2 * g2 * g2 * 0.04f);
    } else if (g == CV_CALIPER) {
        float fres = 0.04f + 0.96f * fr5;
        float3 env = envRad(P, R, 0.0f);
        float sp = pow2(ndh, 8) * 20.0f * fres * ndl;
        // the CPU shader lights all three channels of the caliper with the red of the light
        q = (c * c) * I.x + env * (fres * (0.3f + 0.7f * ao)) + sp * sun;
    } else if (g == CV_LAMP || g == CV_BRAKELAMP || g == CV_SIGNAL) {
        float fres = 0.05f + 0.95f * fr5;
        q = envRad(P, R, 0.0f) * (fres * (0.4f + 0.6f * ao)) + 0.012f;
        if (g == CV_LAMP && head > 0) q += float3(1.0f, 0.94f, 0.82f) * (3.0f + 1.5f * float(head - 1));
        if (g == CV_BRAKELAMP) {
            q.x += 0.05f;
            float k = head > 0 ? 0.45f : 0.0f;
            if (P[36] > 0.5f) k = 3.2f;
            q += float3(1.0f, 0.03f, 0.02f) * k;
            if (P[37] > 0.5f && c.x > 0.5f) q += 1.4f;
        }
        if (g == CV_SIGNAL) {
            q.x += 0.04f;
            q.y += 0.015f;
            bool on = s.o.z > 0.0f ? P[39] > 0.5f : P[38] > 0.5f;
            if (on) { q.x += 3.0f; q.y += 1.3f; }
        }
    } else if (g == CV_TRIM || g == CV_SUSP) {
        float3 al = c * c;
        if (g == CV_SUSP) al = float3(0.12f, 0.12f, 0.13f);
        al = max(al, float3(0.0006f));
        float fres = 0.04f + 0.96f * fr5;
        float3 env = envRad(P, R, 0.55f);
        float sp = pow2(ndh, 5) * 0.3f * ndl;
        q = al * I + env * (fres * 0.5f * ao) + sp * sun * 0.3f;
    } else if (g == CV_INTERIOR) {
        q = (c * c + 0.002f) * (I * (0.5f * 0.55f) + 0.01f);
    } else if (g == CV_PLATE) {
        float alb = 0.7f;
        float hx = floor(s.o.z * 12.0f), hy = floor(s.o.y * 24.0f);
        float band = s.o.y * 24.0f - hy;
        if (hashF(hx, hy, 1.0f) > 0.45f && band > 0.1f && band < 0.9f) alb = 0.05f;
        q = alb * I * float3(1.0f, 1.0f, 0.92f);
    } else if (g == CV_BLUR) {
        q = float3(0.30f, 0.30f, 0.32f) * I * s.p1;
        oa = 1.0f - 0.62f * s.p1;
    } else {
        q = 0.1f * I;
    }
    return float4(q, oa);
}

// The masks on the generated body: lower trim, lamps, grille and door lines.
static float3 procDetail(device const float *P, float3 q, float u, float v) {
    float len = P[42];
    int head = int(P[35]);
    float trim = 1.0f - smoothF(0.40f, 0.44f, v);
    q = q + (float3(0.012f, 0.012f, 0.013f) - q) * (trim * 0.9f);
    float hd = smoothF(len - 0.46f, len - 0.44f, u) * smoothF(0.50f, 0.52f, v) * (1.0f - smoothF(0.66f, 0.68f, v));
    float tail = (1.0f - smoothF(0.40f, 0.42f, u)) * smoothF(0.58f, 0.60f, v) * (1.0f - smoothF(0.72f, 0.74f, v));
    if (hd > 0.0f) {
        float on = max(0.0f, min(1.0f, float(head)));
        q = q + (float3(0.05f + 3.0f * on, 0.05f + 2.8f * on, 0.06f + 2.5f * on) - q) * hd;
    }
    if (tail > 0.0f) {
        float k = head > 0 ? 0.4f : 0.05f;
        if (P[36] > 0.5f) k = 3.0f;
        q = q + (float3(0.08f + k, 0.004f + 0.03f * k, 0.004f + 0.02f * k) - q) * tail;
    }
    float gr = smoothF(len - 0.16f, len - 0.15f, u) * smoothF(0.38f, 0.40f, v) * (1.0f - smoothF(0.50f, 0.52f, v));
    if (gr > 0.0f) {
        float st = v * 90.0f;
        float dk = 0.01f + 0.03f * smoothF(0.4f, 0.6f, st - floor(st));
        q = q + (dk - q) * gr;
    }
    float line = 0.0f;
    int n = int(P[43]);
    for (int k = 0; k < n; k++) {
        int o = 48 + k * 8;
        if (P[o + 1] < 0.8f) {
            float d = u - P[o];
            float ad = d * d;
            if (v > 0.40f && v < 0.74f && ad < 0.00004f) line = 1.0f - ad / 0.00004f;
        }
    }
    return q * (1.0f - 0.7f * line);
}

static inline float tone(float x, float exposure) {
    float y = x * exposure;
    if (y < 0.7f) return y;
    float t = (y - 0.7f) * (1.0f / 0.3f);
    return 0.7f + 0.3f * t / (1.0f + t);
}
static inline float4 packLin(float3 q, float e) {
    float3 t = float3(tone(q.x, e), tone(q.y, e), tone(q.z, e));
    return float4(floor(clamp(sqrt(t), 0.0f, 1.0f) * 255.0f + 0.5f) * (1.0f / 255.0f), 1.0f);
}

static Surf surface(CarV v, device const float *P) {
    Surf s;
    float z = 1.0f / v.iz;
    s.n = v.n * z; s.o = v.o * z; s.col = v.col * z;
    s.ao = v.aop.x * z; s.p0 = v.aop.y * z; s.p1 = v.aop.z * z;
    float sx = (v.p.x - P[0] * 0.5f) / P[2], sy = (P[1] * 0.5f - v.p.y) / P[3];
    s.eye = z * (P3(P, 10) + sx * P3(P, 4) + sy * P3(P, 7));
    s.z = z;
    return s;
}

struct CarOut { float4 color [[color(0)]]; float inverse [[color(1)]]; };

fragment CarOut overlayOpaque(CarV v [[stage_in]], device const float *P [[buffer(8)]]) {
    int g = int(v.mat);
    bool back = v.back != 0;
    bool procBody = P[41] > 0.5f && g == CV_BODY;
    Surf s = surface(v, P);
    if (procBody && windowCover(P, s.p0, s.p1) > 0.5f) discard_fragment();
    float3 q = shade(P, g, s, back).xyz;
    if (procBody && !back) q = procDetail(P, q, s.p0, s.p1);
    CarOut o;
    o.color = packLin(q, P[44]);
    o.inverse = v.iz;
    return o;
}

fragment float4 overlayBlend(CarV v [[stage_in]], float4 behind [[color(0)]], device const float *P [[buffer(8)]]) {
    int g = int(v.mat);
    bool procBody = P[41] > 0.5f && g == CV_BODY;
    Surf s = surface(v, P);
    if (procBody) {
        if (windowCover(P, s.p0, s.p1) > 0.5f) g = CV_GLASS; else discard_fragment();
    }
    if (g == CV_BLUR && s.p1 < 0.03f) discard_fragment();
    float4 q = shade(P, g, s, v.back != 0);
    float3 b = floor(behind.rgb * 255.0f + 0.5f) * (1.0f / 255.0f);
    return packLin(b * b * q.w + q.xyz, P[44]);
}
