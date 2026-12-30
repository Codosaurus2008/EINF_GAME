class_name Cosmos
extends RefCounted
## (Dec 23) Space as you see it in the menus: a deep sky with nebulae and stars, planets as real
## turning globes (seas, land, clouds with their shadows, lava, aurora and lightning on the night
## side, a glowing rim of air), the Sun with boiling plasma. (Dec 24) The maps of the planets and the
## great sky picture (art/space) were computed for this game; shaders light them live.
## Planets held by the Umbra are wrapped in dark, crawling smoke - freeing one lets it shine.

const SKY := "shader_type canvas_item;
uniform sampler2D pano : filter_linear_mipmap, repeat_enable;
uniform vec2 at = vec2(0.5, 0.5);         // which part of the sky
uniform float zoom = 1.0;
uniform vec2 sun = vec2(0.5, 0.04);
uniform float glow = 1.0;
uniform vec2 shift = vec2(0.0);
uniform float aspect = 1.7778;
uniform float bright = 1.0;
float h(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float near_stars(vec2 p, float t) {
	p *= 13.0; vec2 i = floor(p); vec2 f = fract(p) - 0.5;
	float r = h(i);
	vec2 o = (vec2(h(i + 7.1), h(i + 3.7)) - 0.5) * 0.7;
	float d = length(f - o);
	return step(0.86, r) * (exp(-d * d * 900.0) + exp(-d * 26.0) * 0.16) * (0.7 + 0.3 * sin(t * (0.5 + r * 1.6) + r * 40.0));
}
void fragment() {
	vec2 k = vec2(0.47, 0.94 / aspect) * zoom;
	vec2 q = at + (UV - 0.5) * k + shift * 0.55 + vec2(TIME * 0.00012, 0.0);
	vec3 col = texture(pano, q).rgb;
	// the stars of the picture twinkle: what is sharper than its surroundings
	vec3 soft = textureLod(pano, q, 3.2).rgb;
	float st = max(0.0, dot(col - soft, vec3(0.333)));
	vec2 cell = floor(q * vec2(620.0, 310.0));
	col += (col - soft) * st * 2.2 * sin(TIME * (0.7 + h(cell) * 2.2) + h(cell + 3.0) * 6.28);
	// (Dec 24) a sky as printed in an old atlas: dust in grey, brown and rust instead of neon clouds
	float lu = dot(col, vec3(0.30, 0.52, 0.18));
	float warm = clamp((col.r - col.b) * 3.0 + 0.45, 0.0, 1.0);
	vec3 dust = mix(vec3(0.72, 0.92, 0.98), vec3(1.22, 0.93, 0.70), warm);
	col = mix(lu * dust * 0.86, col, 0.16) + vec3(0.006, 0.007, 0.008);
	col += vec3(0.98, 0.95, 0.88) * near_stars(vec2(UV.x * aspect, UV.y) + shift * 1.6 + 3.3, TIME);
	col *= bright;
	float d = length((UV - sun) * vec2(aspect, 1.0));
	col += vec3(0.95, 0.60, 0.30) * glow * (0.13 * exp(-d * 3.4) + 0.30 * exp(-d * 9.0));
	vec2 v = UV - 0.5;
	col *= 1.0 - dot(v, v) * 0.75;
	COLOR = vec4(col, 1.0);
}
"

const GLOBE := "shader_type canvas_item;
uniform sampler3D noise3 : filter_linear, repeat_enable;
uniform sampler2D map_c : filter_linear_mipmap, repeat_enable;     // colour
uniform sampler2D map_d : filter_linear_mipmap, repeat_enable;     // height, water, glow
uniform sampler2D map_w : filter_linear_mipmap, repeat_enable;     // clouds: weather, veils, storm belts
uniform vec4 air : source_color = vec4(0.5, 0.8, 1.0, 1.0);
uniform vec4 ember : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 sky_mix = vec4(0.0);   // how much of each kind of cloud; w = colour of the air in them
uniform float lump = 0.0;           // an asteroid is no ball
uniform float turn = 0.05;
uniform float relief = 1.0;
uniform float aurora = 0.0;
uniform float bolts = 0.0;
uniform float seed = 0.0;
uniform vec3 light = vec3(-0.4, -0.6, 0.6);
uniform float umbra = 0.0;          // held by the Umbra: dark smoke all over it
uniform float size = 1.5;           // half the picture in planet radii
uniform float dimmed = 0.0;
uniform sampler3D lut : filter_linear;
uniform float film = 0.0;           // through the old film (Retro) already here
varying float tm;
void vertex() { tm = TIME; }
float n(vec3 p) { return texture(noise3, p).r; }
float fbm(vec3 p) { return texture(noise3, p).r * 0.52 + texture(noise3, p * 2.13 + 0.31).g * 0.27 + texture(noise3, p * 4.4 + 0.77).b * 0.14 + texture(noise3, p * 9.1 + 0.13).r * 0.07; }
vec2 ll(vec3 g) { return vec2(atan(g.z, g.x) * 0.1591549 + 0.5, 0.5 - asin(clamp(g.y, -1.0, 1.0)) * 0.3183099); }
void fragment() {
	vec2 p = (UV - 0.5) * 2.0 * size;
	p.y = -p.y;
	float R = 1.0;
	float spin = tm * turn + seed * 6.28;
	float pr = length(p);
	if (lump > 0.0) {
		float ang = atan(p.y, p.x);
		vec3 q = vec3(cos(ang), sin(ang), spin * 0.8) * 0.13 + seed;
		R = 1.0 - lump * (0.95 - 1.5 * n(q));
	}
	float r = pr / R;
	vec3 L = normalize(vec3(light.x, -light.y, light.z));
	float px = max(fwidth(p.x), 0.0005);
	vec4 o = vec4(0.0);
	if (r < 1.0 + px) {
		vec2 s = p / R;
		float z = sqrt(max(0.0, 1.0 - dot(s, s)));
		vec3 N = normalize(vec3(s, z));
		// the globe turns around a slightly tilted axis
		mat2 tilt = mat2(vec2(0.94, 0.34), vec2(-0.34, 0.94));
		float cs = cos(spin); float sn = sin(spin);
		mat2 rot = mat2(vec2(cs, sn), vec2(-sn, cs));
		vec3 g = N; g.xy = tilt * g.xy; g.xz = rot * g.xz;
		vec3 Lg = L; Lg.xy = tilt * Lg.xy; Lg.xz = rot * Lg.xz;
		vec3 Vg = vec3(0.0, 0.0, 1.0); Vg.xy = tilt * Vg.xy; Vg.xz = rot * Vg.xz;
		float lod = max(0.0, log2(326.0 * px / max(z, 0.30)));
		vec2 u = ll(g);
		vec3 c = textureLod(map_c, u, lod).rgb;
		c *= c;
		vec3 d = textureLod(map_d, u, lod).rgb;
		vec3 east = normalize(vec3(-g.z, 0.0, g.x) + vec3(0.0001, 0.0, 0.0));
		vec3 north = cross(g, east);
		if (north.y < 0.0) { north = -north; }
		float e = 0.0035 * exp2(lod);
		float he = textureLod(map_d, ll(normalize(g + east * e)), lod).r - textureLod(map_d, ll(normalize(g - east * e)), lod).r;
		float hn = textureLod(map_d, ll(normalize(g + north * e)), lod).r - textureLod(map_d, ll(normalize(g - north * e)), lod).r;
		float wet = d.g;
		// close by: finer grain than the map holds
		float close = smoothstep(0.006, 0.0015, px);
		if (close > 0.0) {
			float f1 = fbm(g * 3.1 + seed) - 0.5; float f2 = fbm(g * 3.1 + seed + east * 0.006) - fbm(g * 3.1 + seed + north * 0.006);
			c *= 1.0 + f1 * 0.9 * close * (1.0 - wet * 0.8);
			he += f2 * 0.010 * close; hn -= f2 * 0.010 * close;
		}
		vec3 NN = normalize(g - (east * he + north * hn) / (2.0 * e) * 0.16 * relief * (1.0 - wet * 0.9));
		float nl = dot(NN, Lg);
		float gl = dot(g, Lg);
		float day = smoothstep(-0.06, 0.95, nl) * smoothstep(-0.12, 0.10, gl);
		vec3 warm = mix(vec3(1.0, 0.52, 0.28), vec3(1.0), smoothstep(-0.02, 0.34, gl));      // evening light at the edge of night
		vec3 lit = c * (day * 2.0 * warm + vec3(0.010, 0.014, 0.024));
		// the sun mirrored in water and on ice
		vec3 H = normalize(Lg + Vg);
		float sh = max(dot(mix(NN, g, 0.85), H), 0.0);
		lit += vec3(1.0, 0.93, 0.80) * warm * (pow(sh, 220.0) * 1.1 + pow(sh, 34.0) * 0.16) * wet * smoothstep(0.0, 0.2, gl);
		// weather, and its shadow on the ground
		if (sky_mix.x + sky_mix.y + sky_mix.z > 0.0) {
			float da = tm * 0.004;
			vec3 tw = vec3(1.0, 0.72, 1.3);
			vec3 w0 = textureLod(map_w, u + vec2(da * tw.x, 0.0), lod).rgb; float cl = dot(w0, sky_mix.xyz);
			vec2 us = ll(normalize(g + (Lg - g * gl) * 0.016));
			float cs2 = dot(textureLod(map_w, us + vec2(da * tw.x, 0.0), lod + 0.7).rgb, sky_mix.xyz);
			lit *= 1.0 - clamp(cs2, 0.0, 1.0) * 0.55;
			cl = clamp(cl, 0.0, 1.0);
			float thick = clamp(1.0 + (cl - cs2) * 1.6, 0.55, 1.35);
			vec3 cc = mix(vec3(0.96, 0.97, 1.0), air.rgb, sky_mix.w) * (smoothstep(-0.10, 0.85, gl) * 1.05 * warm * thick + vec3(0.012, 0.015, 0.024));
			lit = mix(lit, cc, cl * 0.94);
			if (bolts > 0.0) {
				// lightning inside the clouds: soft flashes at changing places
				float cell = floor(tm * 5.0);
				for (int b = 0; b < 3; b++) {
					vec3 rr = fract(sin(vec3(cell + float(b) * 7.3, cell * 1.7 + float(b), cell * 2.3 + float(b) * 3.1) * 12.9898) * 43758.5453);
					vec3 bp = normalize(rr * 2.0 - 1.0);
					float on = step(0.45, fract(rr.x * 17.0)) * (1.0 - fract(tm * 5.0));
					lit += vec3(0.72, 0.80, 1.0) * bolts * on * exp((dot(g, bp) - 1.0) * 60.0) * (0.35 + cl) * 2.2 * (1.0 - day * 0.6);
				}
			}
		}
		// glowing cracks, spores, lava: strongest at night
		lit += ember.rgb * d.b * mix(2.4, 0.45, smoothstep(0.0, 0.5, day)) * (0.82 + 0.18 * sin(tm * 1.3 + d.r * 40.0));
		if (aurora > 0.0) {
			float lat = abs(g.y) + (n(vec3(u.x * 6.28 * 0.5, tm * 0.02, seed)) - 0.5) * 0.16;
			float cur = exp(-pow((lat - 0.80) * 17.0, 2.0)) * (0.35 + 0.9 * n(vec3(cos(u.x * 6.28) * 2.2, sin(u.x * 6.28) * 2.2, tm * 0.05)));
			lit += mix(vec3(0.10, 0.95, 0.55), vec3(0.45, 0.30, 1.0), smoothstep(0.78, 0.86, lat)) * cur * aurora * (1.0 - smoothstep(-0.1, 0.25, gl));
		}
		lit = lit * (1.0 + lit * 0.12) / (1.0 + lit * 0.34);
		lit = max(vec3(0.0), mix(vec3(dot(lit, vec3(0.3, 0.55, 0.15))), lit, 1.14));
		lit = pow(max(lit, 0.0), vec3(0.4545));
		// air: thick at the rim, only where the sun shines
		float rim = pow(1.0 - z, 2.2);
		float lite = smoothstep(-0.30, 0.65, gl);
		vec3 airc = mix(vec3(1.0, 0.45, 0.22), air.rgb * 1.15, smoothstep(-0.10, 0.30, gl));
		lit = mix(lit, airc * lite * 1.1, clamp(rim * 0.92 + 0.07, 0.0, 1.0) * air.a * smoothstep(-0.25, 0.1, gl));
		o = vec4(lit, 1.0 - smoothstep(1.0 - px, 1.0 + px, r));
	}
	// the glow of the air outside the disc
	float out_d = max(r - 1.0, 0.0);
	float sunny = smoothstep(-0.55, 0.85, dot(normalize(vec3(p, 0.25)), L));
	float halo = (exp(-out_d * 34.0) * 0.75 + exp(-out_d * 8.0) * 0.30) * air.a * sunny * step(1.0 - px, r) * smoothstep(size, size * 0.75, pr);
	o.rgb = mix(air.rgb * 1.1, o.rgb, o.a);
	o.a = max(o.a, halo * (1.0 - o.a) + o.a);
	if (umbra > 0.0) {
		// the Umbra: smoke that crawls over the globe and trails off it
		vec3 uq = vec3(p.x * 0.16, -p.y * 0.16, tm * 0.012 + seed);
		float u1 = n(uq * 1.6 + 0.2);
		float u2 = fbm(uq * 2.2 + vec3(u1 * 0.35, -u1 * 0.25, 0.0));
		float smoke = smoothstep(0.40, 0.66, u2 + (1.0 - smoothstep(0.75, 1.35, r)) * 0.16);
		float reach = 1.0 - smoothstep(0.95, 1.42, r + (u1 - 0.5) * 0.35);
		vec3 dark = mix(vec3(0.020, 0.010, 0.040), vec3(0.17, 0.05, 0.27), smoothstep(0.50, 0.75, u2));
		dark += vec3(0.20, 0.12, 0.30) * smoothstep(0.0, 0.12, fbm(uq * 2.2 + vec3(u1 * 0.35 + L.x * 0.02, -u1 * 0.25 - L.y * 0.02, 0.0)) - u2 + 0.03) * 0.5;
		float vein = 1.0 - smoothstep(0.0, 0.035, abs(u2 - 0.56));
		dark += vec3(0.55, 0.14, 0.75) * vein * 0.55 * (0.6 + 0.4 * sin(tm * 1.2 + u1 * 20.0));
		float a = smoke * reach * umbra;
		o.rgb = mix(o.rgb * mix(1.0, 0.55, umbra), dark, a * 0.90);
		o.a = max(o.a, a * 0.92);
	}
	o.rgb *= 1.0 - dimmed;
	if (film > 0.5) { o.rgb = texture(lut, clamp(o.rgb, 0.0, 1.0) * (23.0 / 24.0) + 0.5 / 24.0).rgb; }
	COLOR = o;
}
"

const STAR := "shader_type canvas_item;
uniform sampler3D noise3 : filter_linear, repeat_enable;
uniform float size = 2.6;
uniform float umbra = 0.0;
float fbm(vec3 p) { return texture(noise3, p).r * 0.55 + texture(noise3, p * 2.3 + 0.3).g * 0.28 + texture(noise3, p * 5.1 + 0.6).b * 0.17; }
void fragment() {
	vec2 p = (UV - 0.5) * 2.0 * size;
	float r = length(p);
	float a = atan(p.y, p.x);
	float t = TIME;
	vec3 col = vec3(0.0);
	float al = 0.0;
	if (r < 1.0) {
		float z = sqrt(1.0 - r * r);
		vec3 q = vec3(p, z) * 0.24 + vec3(t * 0.004, 0.0, t * 0.006);
		float w = fbm(q * 1.2);
		float g = fbm(q * 2.1 + vec3(w * 0.5, -w * 0.4, t * 0.01));
		float f = 1.0 - abs(2.0 * fbm(q * 3.7 + vec3(g * 0.4)) - 1.0);
		float heat = g * 0.6 + f * 0.5;
		col = mix(vec3(0.75, 0.17, 0.02), vec3(1.0, 0.55, 0.10), smoothstep(0.40, 0.65, heat));
		col = mix(col, vec3(1.0, 0.92, 0.62), smoothstep(0.62, 0.88, heat));
		col *= 0.75 + 0.55 * z;
		col += vec3(1.0, 0.45, 0.10) * pow(1.0 - z, 3.0) * 0.9;
		al = 1.0;
	}
	float d = max(r - 1.0, 0.0);
	float ray = texture(noise3, vec3(cos(a) * 0.35, sin(a) * 0.35, t * 0.012)).r * 0.6 + texture(noise3, vec3(cos(a) * 0.9, sin(a) * 0.9, t * 0.02 - r * 0.12)).g * 0.4;
	float cor = exp(-d * mix(6.5, 2.0, smoothstep(0.35, 0.75, ray))) * smoothstep(size, size * 0.55, r);
	vec3 cc = mix(vec3(1.0, 0.42, 0.08), vec3(1.0, 0.80, 0.45), exp(-d * 5.0));
	col = mix(cc, col, smoothstep(1.012, 0.988, r) * al);
	al = max(al * smoothstep(1.012, 0.988, r), cor * 0.85);
	COLOR = vec4(col, al);
}
"

## air (alpha = how thick), glow, clouds (weather, veils, belts, how much of the air's colour), lump, turn, relief, aurora, lightning, start
const LOOK := {
	"pebble": [Color(0.5, 0.5, 0.5, 0.0), Color.BLACK, Vector4.ZERO, 0.22, 0.10, 1.7, 0.0, 0.0, 0.1],
	"glacia": [Color(0.62, 0.86, 1.0, 0.9), Color("#0a3a5c"), Vector4(0.10, 0.55, 0.0, 0.10), 0.0, 0.05, 1.0, 1.0, 0.0, 0.3],
	"mycelia": [Color(0.75, 0.5, 0.95, 0.9), Color("#28f0d8"), Vector4(0.0, 0.42, 0.0, 0.55), 0.0, 0.05, 1.0, 0.0, 0.0, 0.2],
	"aquora": [Color(0.42, 0.74, 1.0, 1.0), Color.BLACK, Vector4(1.0, 0.30, 0.0, 0.04), 0.0, 0.05, 0.7, 0.0, 0.0, 0.62],
	"verdis": [Color(0.55, 0.90, 0.85, 0.9), Color.BLACK, Vector4(0.80, 0.25, 0.0, 0.06), 0.0, 0.05, 0.85, 0.0, 0.0, 0.05],
	"ferrum": [Color(1.0, 0.45, 0.2, 0.55), Color("#ff5a14"), Vector4(0.0, 0.32, 0.0, 0.45), 0.0, 0.05, 1.5, 0.0, 0.0, 0.4],
	"voltara": [Color(0.52, 0.62, 1.0, 1.0), Color("#5fa8ff"), Vector4(0.35, 0.20, 0.75, 0.28), 0.0, 0.08, 1.1, 0.7, 1.0, 0.7],
	"solara": [Color(1.0, 0.82, 0.52, 0.9), Color.BLACK, Vector4(0.0, 0.40, 0.0, 0.45), 0.0, 0.06, 1.3, 0.0, 0.0, 0.5],
}

const PATH := "res://art/space/"
static var _tex := {}


static func tex(f: String) -> Texture2D:
	if not _tex.has(f):
		_tex[f] = load(PATH + f + (".jpg" if f.ends_with("_d") else ".webp"))
	return _tex[f]


static var _sh := {}


static func _shader(key: String, code: String) -> Shader:
	if not _sh.has(key):
		var s := ShaderStore.of(code)
		_sh[key] = s
	return _sh[key]


static func _rect(code_key: String, code: String) -> ColorRect:
	var r := ColorRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = _shader(code_key, code)
	m.set_shader_parameter("noise3", Looks.noise3())
	r.material = m
	return r


## The same globe as a thing in a 3D world: a pane that always looks at the camera (Pilot, on the way up)
static func globe3d(id: String) -> MeshInstance3D:
	var id2 := id if LOOK.has(id) else "pebble"
	var code := GLOBE.replace("shader_type canvas_item;", "shader_type spatial;\nrender_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;\nuniform float fade = 0.0;") \
		.replace("	COLOR = o;", "	ALBEDO = pow(max(o.rgb, vec3(0.0)), vec3(2.2)); ALPHA = o.a * fade;")
	var m := ShaderMaterial.new()
	m.shader = _shader("globe3d", code)
	m.set_shader_parameter("noise3", Looks.noise3())
	_dress(m, id2)
	var n := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(3.0, 3.0)
	n.mesh = q
	n.material_override = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n


static func _dress(m: ShaderMaterial, id2: String) -> void:
	var k: Array = LOOK[id2]
	var names := ["air", "ember", "sky_mix", "lump", "turn", "relief", "aurora", "bolts", "seed"]
	for i in names.size():
		m.set_shader_parameter(names[i], k[i])
	m.set_shader_parameter("map_c", tex(id2 + "_c"))
	m.set_shader_parameter("map_d", tex(id2 + "_d"))
	m.set_shader_parameter("map_w", tex("clouds"))


## The whole-screen sky; sun = where the light comes from (0..1), glow 0 = no sun near; at = the part of the
## great sky picture that you see (every screen looks in its own direction)
static func sky(sun := Vector2(0.5, 0.04), glow := 1.0, at := Vector2(0.58, 0.47), zoom := 1.0) -> ColorRect:
	var r := _rect("sky", SKY)
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := r.material as ShaderMaterial
	m.set_shader_parameter("pano", tex("sky"))
	m.set_shader_parameter("at", at)
	m.set_shader_parameter("zoom", zoom)
	m.set_shader_parameter("sun", sun)
	m.set_shader_parameter("glow", glow)
	return r


## A globe of radius r (pixels) with its middle at the node's (0, 0). light: direction to the sun
static func globe(id: String, r: float, light := Vector3(-0.5, -0.5, 0.6)) -> Control:
	var h := Control.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var half := 1.5
	var g: ColorRect
	if id == "sun":
		half = 2.6
		g = _rect("star", STAR)
	else:
		g = _rect("globe", GLOBE)
		var m := g.material as ShaderMaterial
		var id2 := id if LOOK.has(id) else "pebble"
		_dress(m, id2)
		m.set_shader_parameter("light", light)
	g.size = Vector2.ONE * r * half * 2.0
	g.position = -g.size * 0.5
	(g.material as ShaderMaterial).set_shader_parameter("size", half)
	h.add_child(g)
	h.set_meta("mat", g.material)
	return h


static func set_param(h: Control, key: String, v: Variant) -> void:
	if key == "film":
		(h.get_meta("mat") as ShaderMaterial).set_shader_parameter("lut", Retro.lut())
	(h.get_meta("mat") as ShaderMaterial).set_shader_parameter(key, v)
