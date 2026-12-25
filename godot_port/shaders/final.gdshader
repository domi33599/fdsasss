shader_type canvas_item;
render_mode unshaded;
// Pixel lighting composite: pseudo-normals from albedo luminance, ambient by time of day,
// point lights, emissive + bloom + wide light spill, Bayer-dithered light quantization,
// split toning, saturation unification, raid alert pulse, vignette, posterize.
// Math is kept in the web version's GL convention (origin bottom-left); F() flips into Godot UVs.
uniform sampler2D uA : filter_nearest, repeat_disable;
uniform sampler2D uE : filter_linear, repeat_disable;
uniform sampler2D uB : filter_linear, repeat_disable;
uniform sampler2D uS : filter_linear, repeat_disable;
uniform vec2 uR = vec2(640.0, 360.0);
uniform vec3 uAmb = vec3(1.0);
uniform int uN = 0;
uniform vec4 uL[24];
uniform vec3 uC[24];
uniform float uFlash = 0.0;
uniform float uTime = 0.0;
uniform float uAlert = 0.0;

vec2 F(vec2 g) { return vec2(g.x, 1.0 - g.y); }
float b2(vec2 a) { a = floor(a); return fract(dot(a, vec2(0.5, a.y * 0.75))); }
float bayer(vec2 a) { return b2(0.5 * a) * 0.25 + b2(a); }
float lum(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }

void fragment() {
    vec2 v = F(UV);
    vec2 px = floor(v * uR);
    vec2 uv = (px + 0.5) / uR;
    vec2 o = 1.0 / uR;
    vec3 a = texture(uA, F(uv)).rgb;
    float hl = lum(texture(uA, F(uv - vec2(o.x, 0.0))).rgb), hr = lum(texture(uA, F(uv + vec2(o.x, 0.0))).rgb);
    float hu = lum(texture(uA, F(uv + vec2(0.0, o.y))).rgb), hd = lum(texture(uA, F(uv - vec2(0.0, o.y))).rgb);
    vec3 n = normalize(vec3((hl - hr) * 2.4, (hd - hu) * 2.4, 1.0));
    vec3 sun = normalize(vec3(-0.45, 0.55, 0.75));
    float sd = max(dot(n, sun), 0.0);
    vec3 light = uAmb * (0.74 + 0.36 * sd) + uAmb * vec3(0.06, 0.03, -0.04) * sd;
    for (int i = 0; i < 24; i++) {
        if (i >= uN) break;
        vec2 d = uL[i].xy - px;
        float dist = length(d);
        float att = clamp(1.0 - dist / uL[i].z, 0.0, 1.0);
        att *= att;
        vec3 L = normalize(vec3(d, 22.0));
        float df = max(dot(n, L), 0.0);
        light += uC[i] * att * (0.3 + 0.9 * df) * uL[i].w;
    }
    vec3 spill = texture(uS, F(uv)).rgb;
    light += spill * 2.2;
    float bd = bayer(px);
    light = floor(light * 7.0 + bd) / 7.0;
    vec3 col = a * light;
    vec3 e = texture(uE, F(uv)).rgb;
    vec3 bl = texture(uB, F(uv)).rgb;
    col += e * 0.8 + bl * 1.25;
    col += uFlash * vec3(0.55, 0.5, 0.95) * a;
    float l = lum(col);
    col *= mix(vec3(0.94, 0.9, 1.06), vec3(1.05, 1.0, 0.92), smoothstep(0.15, 0.75, l)); // split tone: plum shadows, warm highlights
    l = lum(col);
    vec3 ch = col - l;
    float cl = length(ch) + 1e-4;
    ch *= mix(1.0, clamp(0.2 / cl, 0.55, 1.7), 0.5);   // unify saturation
    col = max(l + ch, 0.0);
    vec2 qa = v - 0.5;
    col = mix(col, col * vec3(1.35, 0.55, 0.5), uAlert * (0.25 + 0.75 * smoothstep(0.15, 0.5, length(qa))));
    vec2 q = v - 0.5;
    col *= 1.0 - dot(q, q) * 0.6;
    col = floor(col * 28.0 + bd * 0.95) / 28.0;
    COLOR = vec4(col, 1.0);
}
