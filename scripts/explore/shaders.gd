class_name ExploreShaders
extends RefCounted
## Small shaders for the planet environments (all work with the Compatibility renderer).

static var _cache := {}

## (the noise lattice uses an integer hash: the usual fract(sin(x) * 43758) hash gave different
## values for the same corner seen from two neighbouring cells on this graphics chip - the cell
## edges showed as hard straight lines: shards in the clouds, little squares on the water)
const NOISE_FUNCS := """
float hash(vec2 p) { uvec2 q = uvec2(ivec2(round(p))); uint h = (q.x * 1597334677u) ^ (q.y * 3812015801u); h = (h ^ (h >> 16u)) * 2246822519u; h = h ^ (h >> 13u); return float(h & 16777215u) / 16777215.0; }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) { v += a * noise(p); p *= 2.03; a *= 0.5; }
	return v;
}
"""

## Ocean: moving waves, fresnel, a bit see-through
const WATER := """
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_always;
uniform vec4 deep : source_color = vec4(0.05, 0.25, 0.45, 1.0);
uniform vec4 shallow : source_color = vec4(0.2, 0.7, 0.8, 1.0);
uniform float wave = 0.35;
uniform float clarity = 0.72;
varying float h;
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float a = w.x * 0.35 + TIME * 1.3;
	float b = w.z * 0.27 + w.x * 0.1 + TIME * 1.1;
	float c = (w.x + w.z) * 0.8 + TIME * 2.3;
	h = sin(a) * 0.5 + sin(b) * 0.5 + sin(c) * 0.15;
	VERTEX.y += h * wave;
	float dx = cos(a) * 0.175 + cos(b) * 0.05 + cos(c) * 0.12;
	float dz = cos(b) * 0.135 + cos(c) * 0.12;
	NORMAL = normalize(vec3(-dx * wave, 1.0, -dz * wave));
}
void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(deep.rgb, shallow.rgb, clamp(h * 0.5 + 0.5, 0.0, 1.0) * 0.5);
	ALPHA = mix(clarity, 1.0, f);
	ROUGHNESS = 0.06;
	METALLIC = 0.15;
	SPECULAR = 0.9;
}
"""

## Lava: glowing, slowly flowing, with dark crust
const LAVA := """
shader_type spatial;
render_mode unshaded;
uniform vec4 hot : source_color = vec4(1.0, 0.45, 0.08, 1.0);
uniform vec4 crust : source_color = vec4(0.18, 0.05, 0.02, 1.0);
varying vec3 wp;
""" + NOISE_FUNCS + """
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(wp.x * 0.4 + TIME) * 0.04;
}
void fragment() {
	vec2 p = wp.xz * 0.12;
	float n = fbm(p + vec2(TIME * 0.04, TIME * 0.025)) * 0.65 + noise(p * 3.1 - vec2(TIME * 0.09, 0.0)) * 0.35;
	float c = smoothstep(0.5, 0.72, n);
	float glow = 1.6 + 0.4 * sin(TIME * 1.7 + wp.x * 0.2);
	ALBEDO = mix(hot.rgb * glow, crust.rgb, c);
}
"""

## Plants, mushrooms, crystals: optional swaying in the wind and pulsing glow
const NATURE := """
shader_type spatial;
render_mode cull_disabled;
uniform vec4 albedo : source_color = vec4(1.0);
uniform vec4 emission : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 1.0;
uniform float pulse = 0.0;
uniform float sway = 0.0;
uniform float roughness = 0.8;
uniform float metallic = 0.0;
uniform sampler3D noise3 : filter_linear, repeat_enable;
varying vec3 lp;
global uniform float sw_wind;
global uniform float sw_wind_t;
global uniform float sw_wet;
global uniform float sw_snow;
varying float phase;
varying float top;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	lp = VERTEX * length(MODEL_MATRIX[1].xyz);
	top = dot(normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz), normalize(o));
	phase = o.x * 0.37 + o.z * 0.23;
	float k = sway * (1.0 + VERTEX.y * 0.15) * (0.5 + sw_wind * 0.6);
	VERTEX.x += sin(sw_wind_t * 1.6 + phase) * k + sw_wind * sway * 0.6;
	VERTEX.z += cos(sw_wind_t * 1.25 + phase * 1.3) * k * 0.6;
}
// naturalistic greens: a green colour is pulled towards a palette of deep forest, leaf,
// emerald and olive greens (picked per plant, keeping its light / dark detail); colours that
// are not green (fungi, ice, crystals, flowers) are left alone
vec3 rich_green(vec3 c, vec3 org) {
	float g_k = clamp((c.g - max(c.r, c.b)) * 5.0, 0.0, 1.0);
	if (g_k <= 0.0) { return c; }
	float pick = fract(sin(dot(floor(org * 1.7), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	vec3 forest = vec3(0.055, 0.18, 0.065);
	vec3 leafg = vec3(0.13, 0.32, 0.08);
	vec3 emerald = vec3(0.04, 0.29, 0.15);
	vec3 olive = vec3(0.24, 0.29, 0.07);
	vec3 pal = pick < 0.3 ? forest : (pick < 0.6 ? leafg : (pick < 0.82 ? emerald : olive));
	float lum = dot(c, vec3(0.3, 0.59, 0.11));
	vec3 target = pal * (0.45 + lum * 1.35);
	return mix(c, target, g_k * 0.8);
}
void fragment() {
	float sn = smoothstep(0.35, 0.8, top) * sw_snow;
	// (Dec 23) no flat plastic: soft mottling on every surface, a thin light edge
	vec3 mo = texture(noise3, lp * 0.9 + phase).rgb;
	float mot = 0.72 + 0.34 * mo.b + 0.26 * mo.g;
	ALBEDO = mix(rich_green(albedo.rgb, MODEL_MATRIX[3].xyz) * mot * (1.0 - sw_wet * 0.25), vec3(0.93, 0.96, 1.0), sn);
	ROUGHNESS = mix(roughness * (1.0 - sw_wet * 0.6), 0.85, sn);
	METALLIC = metallic;
	float p = 1.0 + pulse * sin(TIME * 2.2 + phase * 3.0);
	EMISSION = emission.rgb * emission_energy * p * (0.7 + 0.6 * mo.b);
	RIM = 0.2;
	RIM_TINT = 0.5;
}
"""

## Drifting cloud layer high in the sky (flash = lightning)
const CLOUDS := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
uniform vec4 color : source_color = vec4(0.2, 0.2, 0.3, 0.9);
uniform float speed = 0.012;
uniform float cover = 0.42;
uniform float flash = 0.0;
varying vec3 wp;
""" + NOISE_FUNCS + """
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = wp.xz * 0.006 + vec2(TIME * speed, TIME * speed * 0.6);
	float n = fbm(p);
	float a = smoothstep(cover, cover + 0.28, n);
	float edge = 1.0 - smoothstep(500.0, 1100.0, length(wp.xz));
	ALBEDO = color.rgb * (0.7 + 0.6 * n) + vec3(0.75, 0.75, 1.0) * flash * a;
	ALPHA = a * edge * color.a;
}
"""

## Holographic parts of constructions and the beam of the landing pod
const HOLO := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform vec4 color : source_color = vec4(0.2, 0.85, 1.0, 0.6);
uniform float stripes = 30.0;
uniform float fade_top = 1.0;
void fragment() {
	float s = 0.65 + 0.35 * sin(UV.y * stripes - TIME * 4.0);
	ALBEDO = color.rgb * s;
	ALPHA = color.a * s * mix(1.0, UV.y, fade_top);
}
"""

## Heat haze over the whole screen (Ferrum, Solara)
const HAZE := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float strength = 0.003;
void fragment() {
	vec2 uv = SCREEN_UV;
	float k = smoothstep(0.25, 0.75, uv.y);
	vec2 off = vec2(sin(uv.y * 85.0 + TIME * 4.0), cos(uv.x * 60.0 + TIME * 3.3)) * strength * k;
	COLOR = texture(screen_tex, uv + off);
}
"""

const NOISE3 := """
float hash3(vec3 p) { uvec3 q = uvec3(ivec3(round(p))); uint h = (q.x * 1597334677u) ^ (q.y * 3812015801u) ^ (q.z * 2798796415u); h = (h ^ (h >> 16u)) * 2246822519u; h = h ^ (h >> 13u); return float(h & 16777215u) / 16777215.0; }
float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash3(i), hash3(i + vec3(1.0, 0.0, 0.0)), f.x), mix(hash3(i + vec3(0.0, 1.0, 0.0)), hash3(i + vec3(1.0, 1.0, 0.0)), f.x), f.y);
	float b = mix(mix(hash3(i + vec3(0.0, 0.0, 1.0)), hash3(i + vec3(1.0, 0.0, 1.0)), f.x), mix(hash3(i + vec3(0.0, 1.0, 1.0)), hash3(i + vec3(1.0, 1.0, 1.0)), f.x), f.y);
	return mix(a, b, f.z);
}
float fbm3(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) { v += a * noise3(p); p *= 2.03; a *= 0.5; }
	return v;
}
"""

## Ocean around a round planet. Waves get bigger with wind and storms (wave, chop), rain makes
## small rings, and up to 8 "ripples" (splashes, the capsule's wake, leaping animals) send rings
## outwards that fade away. ripples[i] = (position, start time), ripple_str[i] = strength.
## Sky reflection follows the time of day (day), sun glints come from the real sun light.
const WATER_SPHERE := """
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_always;
uniform vec4 deep : source_color = vec4(0.05, 0.25, 0.45, 1.0);
uniform vec4 shallow : source_color = vec4(0.2, 0.7, 0.8, 1.0);
uniform vec4 sky_col : source_color = vec4(0.4, 0.6, 0.9, 1.0);
uniform vec4 horizon_col : source_color = vec4(0.8, 0.9, 1.0, 1.0);
uniform float wave = 0.3;
uniform float chop = 0.0;
uniform float rain = 0.0;
uniform float clarity = 0.7;
uniform float day = 1.0;
uniform float now = 0.0;
uniform vec4 ripples[8];
uniform float ripple_str[8];
varying float h;
varying vec3 wp;
float rings(vec3 p) {
	float sum = 0.0;
	for (int i = 0; i < 8; i++) {
		float age = now - ripples[i].w;
		if (ripple_str[i] <= 0.0 || age < 0.0 || age > 7.0) { continue; }
		float d = distance(p, ripples[i].xyz);
		float front = age * 5.5;
		float k = d - front;
		sum += sin(k * 1.7) * exp(-abs(k) * 0.55) * ripple_str[i] * exp(-age * 0.55) / (1.0 + d * 0.12);
	}
	return sum;
}
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = now;
	h = sin(w.x * 0.35 + t * 1.3) * 0.5 + sin(w.z * 0.27 + w.y * 0.2 + t * 1.1) * 0.5 + sin((w.x + w.y + w.z) * 0.6 + t * 2.0) * 0.15;
	h += chop * (sin(w.x * 0.9 - t * 2.7 + w.y * 0.4) * 0.6 + sin(w.z * 1.3 + t * 3.1) * 0.4);
	float r = rings(w);
	VERTEX += NORMAL * (h * wave + r * 0.45);
	h += r;
	wp = w;
}
void fragment() {
	vec3 up = normalize(wp);
	float t = now;
	vec3 rip = vec3(sin(wp.x * 1.7 + t * 2.1) + sin(wp.z * 2.3 - t * 1.7),
		sin(wp.y * 1.9 + t * 1.5) + sin(wp.x * 0.9 + wp.z * 1.1 + t * 1.2),
		cos(wp.x * 2.1 - t * 1.9) + sin(wp.y * 1.3 + t * 2.4));
	// rain drops: small expanding rings in a grid of cells
	vec2 rc = vec2(wp.x + wp.y * 0.5, wp.z - wp.y * 0.5) * 1.6;
	vec2 cell = floor(rc);
	float phase = fract(t * 1.3 + fract(sin(dot(cell, vec2(12.9, 78.2))) * 437.5));
	float dist = length(fract(rc) - 0.5);
	float drop = rain * (1.0 - smoothstep(0.0, 0.05, abs(dist - phase * 0.45))) * (1.0 - phase);
	float r = rings(wp);
	vec3 n = normalize(up + rip * (0.03 + chop * 0.04) + vec3(drop * 0.5, 0.0, drop * 0.5) + vec3(r * 0.25, r * 0.15, -r * 0.2));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	vec3 water = mix(deep.rgb, shallow.rgb, clamp(h * 0.5 + 0.5, 0.0, 1.0) * 0.45);
	float foam = clamp(abs(r) * 1.4 - 0.25, 0.0, 1.0) + clamp((h - 0.9) * chop * 1.5, 0.0, 1.0) + drop * 0.6;
	water = mix(water, vec3(0.92, 0.96, 1.0), clamp(foam, 0.0, 0.9));
	vec3 refl = mix(sky_col.rgb, horizon_col.rgb, f);
	ALBEDO = water;
	EMISSION = refl * f * (0.05 + 0.6 * day);
	ALPHA = mix(clarity, 1.0, max(f, foam));
	ROUGHNESS = 0.03 + chop * 0.08 + foam * 0.5;
	METALLIC = 0.1;
	SPECULAR = 1.0;
	if (!FRONT_FACING) {
		// seen from under the water: a bright, rippling window straight up, darker at an angle
		// (total reflection), with moving light patterns
		vec3 nb = -NORMAL;
		float straight = clamp(dot(nb, VIEW), 0.0, 1.0);
		float window = smoothstep(0.55, 0.85, straight);
		float caust = 0.5 + 0.5 * sin(wp.x * 2.3 + t * 1.6 + sin(wp.z * 1.7 + t)) * sin(wp.z * 2.1 - t * 1.3);
		vec3 under = mix(deep.rgb * 0.35, mix(shallow.rgb, sky_col.rgb, 0.5) * (0.6 + 0.4 * caust), window);
		NORMAL = nb;
		ALBEDO = under * 0.4;
		EMISSION = under * (0.15 + 0.85 * day) * (0.5 + window);
		ALPHA = 0.92;
		SPECULAR = 0.2;
	}
}
"""

## Lava around a round planet
const LAVA_SPHERE := """
shader_type spatial;
render_mode unshaded;
uniform vec4 hot : source_color = vec4(1.0, 0.45, 0.08, 1.0);
uniform vec4 crust : source_color = vec4(0.18, 0.05, 0.02, 1.0);
varying vec3 wp;
""" + NOISE3 + """
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 p = wp * 0.12;
	float n = fbm3(p + vec3(TIME * 0.04, TIME * 0.025, 0.0)) * 0.65 + noise3(p * 3.1 - vec3(TIME * 0.09, 0.0, 0.0)) * 0.35;
	float c = smoothstep(0.5, 0.72, n);
	float glow = 1.6 + 0.4 * sin(TIME * 1.7 + wp.x * 0.2);
	ALBEDO = mix(hot.rgb * glow, crust.rgb, c);
}
"""

## Soft light shafts under the trees (strength follows the daylight)
const SHAFT := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 color : source_color = vec4(1.0, 0.95, 0.7, 1.0);
uniform float strength = 0.15;
void fragment() {
	float x = 1.0 - abs(UV.x - 0.5) * 2.0;
	float fade = smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.6, UV.y);
	float flicker = 0.85 + 0.15 * sin(TIME * 0.7 + UV.x * 3.0);
	ALBEDO = color.rgb;
	ALPHA = strength * x * x * fade * flicker;
}
"""

## Low mist: big soft camera-facing patches near the ground (brightness follows the daylight)
const MIST := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D tex : filter_linear;
uniform vec4 color : source_color = vec4(0.8, 0.9, 0.8, 0.18);
uniform float light = 1.0;
varying float fade;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	vec4 vp = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	fade = smoothstep(2.0, 9.0, -vp.z) * (1.0 - smoothstep(60.0, 110.0, -vp.z));
}
void fragment() {
	float a = texture(tex, UV).a;
	ALBEDO = color.rgb * (0.12 + 0.88 * light);
	ALPHA = a * color.a * fade * (0.5 + 0.5 * sin(TIME * 0.3 + UV.x * 2.0));
}
"""

## Alien skin: colour from back to belly, patterns (1 stripes, 2 spots, 3 rings, 4 mottled,
## 5 veins, 6 eye-spots), markings that can glow (brighter at night through `glow`), small bumps,
## a rim of light. CREATURE_CLEAR is the same, but see-through (organs inside stay visible).
const CREATURE_BODY := """
uniform vec4 base : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform vec4 belly : source_color = vec4(0.7, 0.7, 0.7, 1.0);
uniform vec4 mark : source_color = vec4(0.1, 0.1, 0.1, 1.0);
uniform int pattern = 0;
uniform float pattern_scale = 5.0;
uniform float mark_glow = 0.0;
uniform float alpha = 1.0;
uniform float rough = 0.55;
uniform float metal = 0.0;
uniform float rim_amount = 0.35;
uniform float bumps = 0.3;
varying vec3 lp;
varying vec3 ln;
""" + NOISE3 + """
void vertex() {
	lp = VERTEX;
	ln = NORMAL;
}
float pat(vec3 p) {
	float n = noise3(p * 2.3);
	if (pattern == 1) { return step(0.55, fract(p.z * pattern_scale + n * 0.8)); }
	if (pattern == 2) { return step(0.72, noise3(p * pattern_scale)); }
	if (pattern == 3) { return step(0.6, fract(length(p.xz) * pattern_scale + n * 0.3)); }
	if (pattern == 4) { return smoothstep(0.45, 0.65, fbm3(p * pattern_scale * 0.5)); }
	if (pattern == 5) { return 1.0 - smoothstep(0.0, 0.06, abs(noise3(p * pattern_scale) - 0.5)); }
	if (pattern == 6) { float d = length(fract(p.xz * pattern_scale * 0.5) - 0.5); return step(d, 0.18) - step(d, 0.08) * 0.5; }
	return 0.0;
}
void fragment() {
	float b = smoothstep(-0.7, 0.7, ln.y);
	vec3 col = mix(belly.rgb, base.rgb, b) * (0.85 + 0.3 * noise3(lp * 7.0));
	float m = pat(lp);
	col = mix(col, mark.rgb, m * 0.9);
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	vec3 g = vec3(noise3(lp * 18.0) - 0.5, noise3(lp * 18.0 + 3.1) - 0.5, noise3(lp * 18.0 + 7.3) - 0.5);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(g * bumps, 0.0)).xyz);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = mark.rgb * m * mark_glow + mix(base.rgb, mark.rgb, 0.5) * rim * rim_amount * 0.4;
	ALPHA_PLACEHOLDER
}
"""
const CREATURE := "shader_type spatial;\nrender_mode cull_back;\n" + CREATURE_BODY
const CREATURE_CLEAR := "shader_type spatial;\nrender_mode blend_mix, cull_back, depth_draw_always;\n" + CREATURE_BODY

## Aurora: glowing curtains of light high in the sky (strength follows the night)
const AURORA := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 col_a : source_color = vec4(0.2, 1.0, 0.6, 1.0);
uniform vec4 col_b : source_color = vec4(0.7, 0.3, 1.0, 1.0);
uniform float strength = 1.0;
""" + NOISE_FUNCS + """
void fragment() {
	float x = UV.x * 9.0;
	float wave = noise(vec2(x * 0.7 + TIME * 0.05, TIME * 0.03)) * 0.8 + noise(vec2(x * 2.3 - TIME * 0.11, 3.0)) * 0.4;
	float band = smoothstep(0.0, 0.25, UV.y) * (1.0 - smoothstep(0.35, 1.0, UV.y));
	float rays = 0.5 + 0.5 * sin(x * 14.0 + wave * 6.0 + TIME * 0.4);
	vec3 c = mix(col_a.rgb, col_b.rgb, smoothstep(0.3, 0.9, UV.y) + wave * 0.3);
	ALBEDO = c * band * (0.5 + rays * 0.8) * wave * strength * 1.4;
}
"""


static var _globals_ready := false


## Wind strength shared by all plants and the water (set by the weather)
static func ensure_globals() -> void:
	if _globals_ready:
		return
	_globals_ready = true
	RenderingServer.global_shader_parameter_add("sw_wind", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.5)
	RenderingServer.global_shader_parameter_add("sw_wind_t", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0)
	RenderingServer.global_shader_parameter_add("sw_wind_d", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3(0.8, 0.0, 0.6))
	RenderingServer.global_shader_parameter_add("sw_wet", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0)
	RenderingServer.global_shader_parameter_add("sw_snow", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0)
	RenderingServer.global_shader_parameter_add("sw_player", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3(0, -9999, 0))
	RenderingServer.global_shader_parameter_add("sw_capsule", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3(0, -9999, 0))
	for i in BEASTS:
		RenderingServer.global_shader_parameter_add("sw_beast%d" % i, RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(0, -9999, 0, 0))
	RenderingServer.global_shader_parameter_add("sw_cloud", RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(0.0, 2.0, 0.0, 150.0))
	RenderingServer.global_shader_parameter_add("sw_sun", RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(0.0, 1.0, 0.0, 1.0))
	RenderingServer.global_shader_parameter_add("sw_sky", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3(0.45, 0.5, 0.55))
	RenderingServer.global_shader_parameter_add("sw_land", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3(0.2, 0.2, 0.18))
	var blank := Image.create(2, 2, false, Image.FORMAT_RGBAF)
	blank.fill(Color(0, -2.0, 0, 0))
	RenderingServer.global_shader_parameter_add("sw_flood", RenderingServer.GLOBAL_VAR_TYPE_SAMPLER2D, ImageTexture.create_from_image(blank))
	RenderingServer.global_shader_parameter_add("sw_flood_prev", RenderingServer.GLOBAL_VAR_TYPE_SAMPLER2D, ImageTexture.create_from_image(blank))
	RenderingServer.global_shader_parameter_add("sw_flood_c", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3.ZERO)
	RenderingServer.global_shader_parameter_add("sw_flood_t1", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3.RIGHT)
	RenderingServer.global_shader_parameter_add("sw_flood_t2", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3.FORWARD)
	RenderingServer.global_shader_parameter_add("sw_flood_k", RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(100.0, 0.0, 100.0, 0.0))


## (Dec 18) the plants' clock runs faster in strong wind - as a running sum, so a change in the
## wind changes the speed smoothly (TIME x speed made every plant jump when the wind changed:
## the storm flicker)
static var _wind_t := 0.0
static var _wind_ms := 0
static func set_wind(w: float, dir := Vector3.ZERO) -> void:
	ensure_globals()
	if dir.length() > 0.01:
		RenderingServer.global_shader_parameter_set("sw_wind_d", dir.normalized())
	var now := Time.get_ticks_msec()
	var dt := clampf((now - _wind_ms) / 1000.0, 0.0, 0.1) if _wind_ms > 0 else 0.0
	_wind_ms = now
	_wind_t += dt * (0.8 + w * 0.5)
	RenderingServer.global_shader_parameter_set("sw_wind", w)
	RenderingServer.global_shader_parameter_set("sw_wind_t", _wind_t)


## Where the player is: plants bend away from you
static func set_player(p: Vector3) -> void:
	ensure_globals()
	RenderingServer.global_shader_parameter_set("sw_player", p)


## Animals near you: the grass lies down around them (spot 0..5, radius 0 = nobody there)
const BEASTS := 6
static func set_beast(i: int, p: Vector3, r: float) -> void:
	ensure_globals()
	RenderingServer.global_shader_parameter_set("sw_beast%d" % i, Vector4(p.x, p.y, p.z, r) if r > 0.0 else Vector4(0, -9999, 0, 0))


static func set_capsule(p: Vector3) -> void:
	ensure_globals()
	RenderingServer.global_shader_parameter_set("sw_capsule", p)


## Flood water on the land (FloodSim): the picture and where it lies; on = 0 switches it off
## prev: the step before (the shaders blend from it to tex by set_flood_blend; null = the same)
static var _flood_k := Vector4(100.0, 0.0, 100.0, 1.0)
static func set_flood(tex: Texture2D, c: Vector3, t1: Vector3, t2: Vector3, size: float, on: float, planet_r: float, prev: Texture2D = null) -> void:
	ensure_globals()
	RenderingServer.global_shader_parameter_set("sw_flood", tex)
	RenderingServer.global_shader_parameter_set("sw_flood_prev", prev if prev != null else tex)
	RenderingServer.global_shader_parameter_set("sw_flood_c", c)
	RenderingServer.global_shader_parameter_set("sw_flood_t1", t1)
	RenderingServer.global_shader_parameter_set("sw_flood_t2", t2)
	_flood_k = Vector4(size, on, planet_r, 0.0 if prev != null else 1.0)
	RenderingServer.global_shader_parameter_set("sw_flood_k", _flood_k)


## How far the flood has blended from the step before to the latest one (0 .. 1)
static func set_flood_blend(k: float) -> void:
	if absf(_flood_k.w - k) < 0.002:
		return
	_flood_k.w = k
	RenderingServer.global_shader_parameter_set("sw_flood_k", _flood_k)


## The clouds and the light of the sky for the ground and the plants (see Looks.CLOUDF)
static func set_sky(cloud: Vector4, sun: Vector4, sky: Vector3, land: Vector3) -> void:
	ensure_globals()
	RenderingServer.global_shader_parameter_set("sw_cloud", cloud)
	RenderingServer.global_shader_parameter_set("sw_sun", sun)
	RenderingServer.global_shader_parameter_set("sw_sky", sky)
	RenderingServer.global_shader_parameter_set("sw_land", land)


## Rain makes ground and plants wet (darker, shiny, puddles); snow settles on top surfaces
static func set_surface(wet: float, snow: float) -> void:
	ensure_globals()
	RenderingServer.global_shader_parameter_set("sw_wet", wet)
	RenderingServer.global_shader_parameter_set("sw_snow", snow)


static func shader(code_name: String) -> Shader:
	ensure_globals()
	if not _cache.has(code_name):
		var code := ""
		match code_name:
			"water": code = WATER
			"lava": code = LAVA
			"nature": code = NATURE
			"clouds": code = CLOUDS
			"holo": code = HOLO
			"haze": code = HAZE
			"water_sphere": code = WATER_SPHERE
			"lava_sphere": code = LAVA_SPHERE
			"cloud_shell": code = Looks.CLOUDS
			"atmosphere": code = Looks.SKY
			"terrain": code = Looks.TERRAIN
			"foliage": code = Looks.FOLIAGE
			"grass": code = Looks.GRASS
			"needle": code = Looks.NEEDLE
			"flower": code = Looks.FLOWER
			"fungus": code = Looks.FUNGUS
			"shaft": code = SHAFT
			"mist": code = MIST
			"creature": code = CREATURE.replace("ALPHA_PLACEHOLDER", "")
			"creature_clear": code = CREATURE_CLEAR.replace("ALPHA_PLACEHOLDER", "ALPHA = clamp(alpha + rim * 0.4, 0.0, 1.0);")
			"aurora": code = AURORA
		_cache[code_name] = ShaderStore.of(code)
	return _cache[code_name]


static func material(code_name: String, params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader(code_name)
	if code_name in ["cloud_shell", "fungus", "nature", "grass", "needle", "flower", "foliage"]:
		m.set_shader_parameter("noise3", Looks.noise3())
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m


## Lit material for plants etc. sway = wind movement, pulse = glow breathing
static func nature(col: Color, glow := Color.BLACK, energy := 1.0, sway := 0.0, pulse := 0.0, rough := 0.8, metal := 0.0) -> ShaderMaterial:
	return material("nature", {"albedo": col, "emission": glow, "emission_energy": energy, "sway": sway,
		"pulse": pulse, "roughness": rough, "metallic": metal})
