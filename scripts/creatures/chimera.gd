class_name Chimera
extends RefCounted
## (Dec 24) The fighting creatures: real chimeras of their parents. The sculpted body of one parent
## animal carries the head of the second and the wings, tail or tentacles of the third - with their
## own skin, fur and movement (the same models as the animals on the planets, see Fauna). Then the
## elements take over: the skin turns to stone, ice, scales, moss, cooled lava ..., a collar and a
## ridge of crystals, coral, fungi or leaves grow out of the body. So you can always read a creature:
## who its parents were (shape) and what it is made of (surface).
## Nothing of the parents' meshes is changed: each part is the parent's own mesh with only the
## triangles it needs, all hung on one common skeleton.

const SKIN := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D detail : repeat_enable, filter_linear_mipmap;
uniform sampler2D cells : repeat_enable, filter_linear_mipmap;
uniform sampler2D cellv : repeat_enable, filter_linear_mipmap;
uniform sampler3D noise3 : repeat_enable, filter_linear;
uniform float tile = 6.0;
uniform float bump = 1.0;
uniform float tone = 0.6;
uniform float rough = 0.85;
uniform float spec = 0.35;
uniform float sheen = 0.35;
uniform int e0 = 0;
uniform int e1 = -1;
uniform int e2 = -1;
uniform int e3 = -1;
uniform int part = 0;            // 0 body, 1 head, 2 tail / wings
uniform vec3 lo = vec3(-0.5);
uniform vec3 hi = vec3(0.5);
uniform vec4 gc : source_color = vec4(0.4, 0.8, 1.0, 1.0);     // the creature's own light
uniform float umbra = 0.0;
uniform float hit = 0.0;
uniform float dim = 1.0;
uniform float boost = 0.0;
uniform vec4 rim : source_color = vec4(0.75, 0.90, 1.0, 1.0);    // the light around the edge: keeps it off the background
uniform float rim_k = 0.55;
varying vec3 rp;
varying vec4 kd;
varying vec3 ke;
varying float par;
varying vec3 mn;
void vertex() {
	rp = CUSTOM0.xyz;
	float k = floor(UV.x + 0.5);
	par = UV.y;
	kd = vec4(k == 1.0 ? 1.0 : 0.0, k == 2.0 ? 1.0 : 0.0, k == 4.0 ? 1.0 : 0.0, k == 7.0 ? 1.0 : 0.0);
	ke = vec3(k == 3.0 ? 1.0 : 0.0, k == 5.0 ? 1.0 : 0.0, k == 6.0 ? 1.0 : 0.0);
	mn = NORMAL;
	if (k == 7.0) { VERTEX += vec3(sin(TIME * 1.7 + rp.z * 9.0), 0.0, cos(TIME * 1.3 + rp.x * 11.0)) * par * par * 0.0035; }
}
float n3(vec3 p) { return texture(noise3, p).r; }
float tri(sampler2D s, vec3 p, vec3 w) { return texture(s, p.yz).r * w.x + texture(s, p.xz).r * w.y + texture(s, p.xy).r * w.z; }
struct Mat { vec3 c; float r; float m; vec3 e; float h; };
void elem(int e, float w, vec3 p, vec3 tw, vec3 n, float fr, float lum, inout Mat q) {
	if (e < 0 || w < 0.004) { return; }
	float a = n3(p * 0.55 + float(e) * 0.13);
	float pul = 0.65 + 0.35 * sin(TIME * 1.7 + a * 12.0);
	if (e == 0) {
		// stone: plates with dark joints and specks of ore
		float c = tri(cells, p * 0.62, tw); float v = tri(cellv, p * 0.62, tw);
		float ed = smoothstep(0.03, 0.22, c);
		vec3 st = mix(vec3(0.27, 0.225, 0.18), vec3(0.58, 0.51, 0.43), v) * (0.55 + 0.75 * lum) * (0.7 + 0.6 * n3(p * 3.0));
		st = mix(st, vec3(0.62, 0.40, 0.16), smoothstep(0.80, 0.84, n3(p * 1.7 + 0.4)) * 0.8);
		q.c = mix(q.c, st * mix(0.18, 1.0, ed), w * 0.88); q.r = mix(q.r, 0.88, w); q.h += ed * w * 0.9;
	} else if (e == 1) {
		// frost on everything that faces up, blue ice below, bright veins
		float up = smoothstep(0.25, 0.85, n.y * 0.5 + 0.5 + (a - 0.5) * 0.7);
		vec3 ice = mix(vec3(0.10, 0.28, 0.46), vec3(0.34, 0.62, 0.80), lum * 0.7 + a * 0.5);
		q.c = mix(q.c, mix(ice, vec3(0.78, 0.88, 0.95), up), w * 0.84);
		float vein = smoothstep(0.035, 0.0, abs(n3(p * 0.9 + 0.2) - 0.5));
		q.e += vec3(0.25, 0.65, 1.0) * (vein * 0.55 * pul + pow(fr, 2.5) * 0.35) * w;
		q.r = mix(q.r, mix(0.16, 0.6, up), w); q.h += up * w * 0.35;
	} else if (e == 2) {
		// fungus: violet skin with glowing pores and fine threads
		q.c = mix(q.c, mix(vec3(0.24, 0.10, 0.30), vec3(0.62, 0.34, 0.66), lum * 0.8 + a * 0.3), w * 0.72);
		float sp = tri(cells, p * 1.05 + 0.33, tw);
		float pick = smoothstep(0.66, 0.70, tri(cellv, p * 1.05 + 0.33, tw));
		float dot1 = smoothstep(0.44, 0.58, sp) * pick;
		float ring = smoothstep(0.30, 0.42, sp) * pick * (1.0 - dot1);
		q.c = mix(q.c, vec3(0.62, 0.52, 0.55), ring * w * 0.55);
		q.e += gc.rgb * dot1 * (0.30 + 0.55 * pul) * w;
		q.c = mix(q.c, vec3(0.75, 0.50, 0.78), smoothstep(0.03, 0.0, abs(n3(p * 2.6) - 0.5)) * 0.30 * w);
		q.r = mix(q.r, 0.62, w); q.h += (dot1 + ring * 0.5) * w * 0.6;
	} else if (e == 3) {
		// wet scales that change their colour with the angle
		float c = tri(cells, p * 1.5, tw); float v = tri(cellv, p * 1.5, tw);
		vec3 sc = mix(vec3(0.03, 0.20, 0.29), vec3(0.09, 0.58, 0.66), smoothstep(0.0, 0.45, c) * 0.8 + v * 0.3);
		vec3 ir = 0.5 + 0.5 * cos(6.283 * (fr * 1.1 + v * 0.25 + vec3(0.55, 0.30, 0.10)));
		sc = mix(sc, vec3(0.70, 0.74, 0.66), smoothstep(0.45, 0.2, n.y * 0.5 + 0.5) * 0.55);
		q.c = mix(q.c, sc * (0.65 + 0.6 * lum), w * 0.80);
		q.e += ir * pow(fr, 1.6) * 0.30 * w + gc.rgb * smoothstep(0.90, 0.95, v) * 0.35 * pul * w;
		q.r = mix(q.r, 0.17, w); q.h += smoothstep(0.0, 0.35, c) * w * 0.55;
	} else if (e == 4) {
		// moss on the back, bark on the legs, green veins
		float ms = smoothstep(0.42, 0.78, n.y * 0.42 + 0.42 + (a - 0.5) * 0.9);
		float bk = n3(p * vec3(2.4, 0.5, 2.4));
		vec3 bark = mix(vec3(0.15, 0.10, 0.055), vec3(0.42, 0.29, 0.17), bk) * (0.8 + 0.5 * lum);
		vec3 moss = mix(vec3(0.09, 0.20, 0.03), vec3(0.34, 0.52, 0.10), n3(p * 4.5) * 0.8 + a * 0.3);
		q.c = mix(q.c, mix(bark, moss, ms), w * 0.82);
		q.e += vec3(0.35, 0.9, 0.18) * smoothstep(0.022, 0.0, abs(n3(p * 0.8 + 0.7) - 0.5)) * 0.35 * pul * w;
		q.r = mix(q.r, 0.93, w); q.h += (ms * 0.6 + n3(p * 5.0) * 0.6 * ms + bk * 0.5 * (1.0 - ms)) * w;
	} else if (e == 5) {
		// a crust of cooled lava, glowing underneath
		float c = tri(cells, p * 0.72 + 0.3, tw);
		float cr = 1.0 - smoothstep(0.0, 0.11 + 0.05 * a, c);
		vec3 cru = mix(vec3(0.075, 0.058, 0.056), vec3(0.24, 0.185, 0.165), n3(p * 2.6)) * (0.8 + 0.6 * lum);
		q.c = mix(q.c, cru, w * 0.92);
		q.e += mix(vec3(1.0, 0.16, 0.01), vec3(1.0, 0.62, 0.14), cr * cr * pul) * cr * (0.7 + 1.7 * pul) * w;
		q.r = mix(q.r, 0.74, w); q.h += (1.0 - cr) * w * 1.1;
	} else if (e == 6) {
		// dark conductive skin, copper plates, light that runs along the lines
		float c = tri(cells, p * 0.55 + 0.6, tw); float v = tri(cellv, p * 0.55 + 0.6, tw);
		float pl = smoothstep(0.72, 0.74, v) * smoothstep(0.05, 0.10, c);
		q.c = mix(q.c, mix(vec3(0.10, 0.10, 0.24), vec3(0.30, 0.29, 0.60), lum), w * 0.80);
		q.c = mix(q.c, vec3(0.70, 0.36, 0.17), pl * w * 0.9);
		q.m = mix(q.m, 0.85, pl * w); q.r = mix(q.r, mix(0.42, 0.26, pl), w);
		float ln = smoothstep(0.020, 0.004, abs(n3(p * 0.75) - 0.5));
		float run = pow(fract(p.z * 0.45 - TIME * 0.55 + a * 1.5), 5.0);
		q.e += mix(vec3(0.30, 0.55, 1.0), vec3(0.85, 0.65, 1.0), a) * ln * (0.45 + 3.2 * run) * w;
		q.h += pl * w * 0.7;
	} else {
		// ivory and gold, light shining through the joints
		float c = tri(cells, p * 0.50 + 0.8, tw); float v = tri(cellv, p * 0.50 + 0.8, tw);
		float ed = 1.0 - smoothstep(0.015, 0.075, c);
		float gold = smoothstep(0.58, 0.60, v);
		q.c = mix(q.c, mix(vec3(0.70, 0.62, 0.48), vec3(0.93, 0.88, 0.76), lum), w * 0.74);
		q.c = mix(q.c, vec3(0.90, 0.58, 0.16), gold * w * 0.95);
		q.m = mix(q.m, 0.9, gold * w); q.r = mix(q.r, mix(0.45, 0.22, gold), w);
		q.e += vec3(1.0, 0.68, 0.22) * (ed * (0.55 + 0.7 * pul) + pow(fr, 3.0) * 0.30) * w;
		q.h += (1.0 - ed) * w * 0.8 + gold * 0.3 * w;
	}
}
vec3 bmp(vec3 n, vec3 v, float h, float k) {
	vec3 dx = dFdx(v); vec3 dy = dFdy(v); float hx = dFdx(h); float hy = dFdy(h);
	vec3 r1 = cross(dy, n); vec3 r2 = cross(n, dx); float det = dot(dx, r1);
	return normalize(abs(det) * n - k * sign(det) * (hx * r1 + hy * r2) + n * 1e-7);
}
void fragment() {
	vec3 base = pow(COLOR.rgb, vec3(1.8));
	base = mix(vec3(dot(base, vec3(0.3, 0.59, 0.11))), base, 0.92);
	float ao = COLOR.a;
	float skin = clamp(1.0 - kd.x * 0.75 - kd.y - kd.z * 0.6 - kd.w - ke.y * 0.4 - ke.z * 0.5, 0.0, 1.0);
	vec3 n = normalize(NORMAL) * (FRONT_FACING ? 1.0 : mix(1.0, -1.0, step(0.5, kd.w + ke.z)));
	vec3 w = pow(abs(normalize(mn)), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec4 a = texture(detail, rp.yz * tile); vec4 b = texture(detail, rp.xz * tile); vec4 c = texture(detail, rp.xy * tile);
	float t = a.b * w.x + b.b * w.y + c.b * w.z;
	vec2 da = (a.xy - 0.5) * w.x, db = (b.xy - 0.5) * w.y, dc = (c.xy - 0.5) * w.z;
	vec3 dn = vec3(db.x + dc.x, da.x + dc.y, da.y + db.y) * 2.0 * bump * skin;
	base *= mix(1.0, 0.35 + 1.3 * t, tone * skin);
	vec3 nn = normalize(n + (VIEW_MATRIX * vec4(MODEL_NORMAL_MATRIX * dn, 0.0)).xyz * 0.8);
	float fr = 1.0 - clamp(dot(nn, VIEW), 0.0, 1.0);
	// the elements share the body: the first has the trunk, the second the front, the third the back
	vec3 sz = max(hi - lo, vec3(0.01));
	vec3 u = (rp - lo) / sz;
	vec3 p = rp / max(sz.z, sz.y) * 3.2;
	float nz = (n3(p * 0.5 + 0.9) - 0.5) * 0.5;
	float w1 = e1 < 0 ? 0.0 : (part == 1 ? 0.62 : (part == 2 ? 0.0 : smoothstep(0.62, 0.84, u.z + nz)));
	float w2 = e2 < 0 ? 0.0 : (part == 2 ? 0.66 : (part == 1 ? 0.10 : smoothstep(0.36, 0.14, u.z + nz)));
	float w3 = e3 < 0 ? 0.0 : (part == 0 ? smoothstep(0.42, 0.20, u.y + nz * 0.5) * 0.9 : 0.0);
	float w0 = clamp(1.0 - w1 - w2 - w3, 0.0, 1.0);
	// horns, claws, beaks and eyes stay what they are, hair and feathers take only the colour
	float take = clamp(1.0 - kd.y - kd.z * 0.5 - kd.x * 0.45, 0.0, 1.0) * mix(1.0, 0.70, kd.w + ke.z * 0.6);
	// head, wings and tail keep more of their animal's own colours: parts are easy to tell apart
	w0 *= part == 1 ? 0.34 : (part == 2 ? 0.40 : 0.86);
	base = part == 0 ? base : min(base * 1.35 + 0.015, vec3(1.0));
	Mat q; q.c = base; q.r = rough; q.m = 0.0; q.e = vec3(0.0); q.h = 0.0;
	float lum = clamp(dot(base, vec3(0.3, 0.59, 0.11)) * 2.2, 0.0, 1.0);
	vec3 wn = normalize(mn);
	elem(e0, w0 * take * 0.92, p, w, wn, fr, lum, q);
	elem(e1, w1 * take * 0.92, p, w, wn, fr, lum, q);
	elem(e2, w2 * take * 0.92, p, w, wn, fr, lum, q);
	elem(e3, w3 * take * 0.92, p, w, wn, fr, lum, q);
	NORMAL = bmp(nn, VERTEX, q.h * 0.010, 1.0 - kd.w);
	q.c *= 1.0 + sheen * fr * fr * fr * skin;
	q.c = mix(q.c, q.c * 0.42 + vec3(0.070, 0.018, 0.045), umbra * 0.85);
	q.e = mix(q.e, q.e.ggg * vec3(1.3, 0.22, 0.12), umbra * 0.8);
	q.c = mix(q.c, vec3(1.0, 0.86, 0.80), hit * 0.6);
	ALBEDO = q.c * mix(0.70 + 0.30 * ao, 1.0, kd.z);
	AO = mix(ao, 1.0, kd.z);
	AO_LIGHT_AFFECT = 0.25;
	float gloss = par * (1.0 - kd.z) * (1.0 - kd.w);
	ROUGHNESS = clamp(mix(q.r, 1.0 - gloss, clamp(kd.x + kd.y + ke.x, 0.0, 1.0) * 0.8), 0.06, 1.0);
	METALLIC = q.m * skin;
	SPECULAR = mix(spec, 0.65, clamp(kd.x * 0.6 + kd.y, 0.0, 1.0)) * (1.0 - kd.w * 0.6);
	EMISSION = q.e * (1.0 - kd.w * 0.5) * dim * (1.0 + boost) + base * kd.z * par * 3.0 * dim + vec3(hit * 0.35);
	float edge = pow(1.0 - clamp(abs(dot(normalize(NORMAL), VIEW)), 0.0, 1.0), 2.6);
	EMISSION += rim.rgb * edge * rim_k * (0.35 + 0.65 * ao) * mix(1.0, 0.45, kd.w) * dim;
	EMISSION += mix(gc.rgb * 0.10, vec3(1.0, 0.05, 0.10) * 1.6, umbra) * kd.y * step(0.6, par) * dim * (1.0 + boost);
}
"""


const ELS := ["pebble", "glacia", "mycelia", "aquora", "verdis", "ferrum", "voltara", "solara"]
## what grows out of the body: [[kind, colours, size, glow, pulse], ...]; collar metal; light colour
const GROW := {
	"pebble": [[["stone", [Color("#a08e78"), Color("#b8a288"), Color("#8a7a66")], 0.85, 1.0, 0.0], ["quartz", [Color("#3fc4c0"), Color("#d8a040")], 0.75, 4.0, 0.0]], Color("#7a6a58"), Color("#7fe8dc")],
	"glacia": [[["quartz", [Color("#a8dcf8"), Color("#7fc0f0")], 1.25, 2.0, 0.0], ["rimefan", [Color("#e6f4fc")], 0.95, 1.5, 0.0]], Color("#9fc8e0"), Color("#7fd8ff")],
	"mycelia": [[["fungus", [Color("#b04a90"), Color("#8a4ac0"), Color("#d8703a")], 1.0, 1.0, 0.0], ["fungus", [Color("#3fb8a8"), Color("#c86aa8")], 0.7, 1.0, 0.0]], Color("#5a3a52"), Color("#5fffd8")],
	"aquora": [[["coral", [Color("#f0684a"), Color("#f49a5a"), Color("#e0508a")], 0.85, 2.0, 0.0], ["coral", [Color("#f0d8b0"), Color("#58c8c0")], 0.8, 2.0, 0.0]], Color("#c8a86a"), Color("#5ff0f0")],
	"verdis": [[["agave", [Color("#6b8f3c"), Color("#7fa048"), Color("#557f36")], 0.40, 1.0, 0.0], ["lotus", [Color("#e8608f"), Color("#e09a38"), Color("#c85ab0")], 0.36, 1.2, 0.0]], Color("#5a3f24"), Color("#a8ff6a")],
	"ferrum": [[["ember", [Color("#ff5a14"), Color("#ff8a2a")], 0.85, 2.2, 0.5], ["obsidian1", [Color("#8a7672"), Color("#a08470")], 0.8, 1.0, 0.0]], Color("#4a4448"), Color("#ff7a2a")],
	"voltara": [[["bismuth", [Color("#dccff8")], 0.42, 2.4, 0.0], ["quartz", [Color("#8f7bff"), Color("#6fc8ff")], 1.1, 9.0, 1.0]], Color("#b8703a"), Color("#8fb0ff")],
	"solara": [[["quartz", [Color("#d89a34"), Color("#e8c070"), Color("#c87a28")], 1.15, 2.2, 0.3], ["selenite", [Color("#e8dcc0")], 0.95, 1.2, 0.0]], Color("#e8b040"), Color("#ffd27a")],
}

## (Dec 24) A thin line around the whole creature, the same width on the screen near and far: in a
## crowd on the battlefield you see where one ends and the next begins - and whose side it is on
const LINE := "shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;
uniform vec4 col : source_color = vec4(0.7, 0.95, 1.0, 1.0);
uniform float px = 1.6;
void vertex() {
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec4 c = PROJECTION_MATRIX * v;
	vec2 n = (PROJECTION_MATRIX * vec4(normalize(MODELVIEW_NORMAL_MATRIX * NORMAL), 0.0)).xy;
	float l = max(length(n), 0.0001);
	c.xy += n / l * px * (VIEWPORT_SIZE.y / 1080.0) * 2.0 / VIEWPORT_SIZE * c.w;
	POSITION = c;
}
void fragment() { ALBEDO = col.rgb; }
"
static var _lines := {}


static func outline(model: Node3D, c: Color, px := 1.6) -> void:
	if c.a <= 0.0:                       # (none)
		for n in model.find_children("*", "MeshInstance3D", true, false):
			(n as MeshInstance3D).material_overlay = null
		return
	var key := "%s|%.1f" % [c.to_html(), px]
	if not _lines.has(key):
		var m := ShaderMaterial.new()
		m.shader = ShaderStore.of(LINE)
		m.set_shader_parameter("col", c)
		m.set_shader_parameter("px", px)
		_lines[key] = m
	for n in model.find_children("*", "MeshInstance3D", true, false):
		if n.has_meta("solid"):
			(n as MeshInstance3D).material_overlay = _lines[key]


static var _sh: Shader
static var _cells: Texture2D
static var _cellv: Texture2D
static var _cut := {}             # "species|variant|set" -> [solid, fur, clear]
static var _geo := {}             # species model -> measurements


# ================================================================== the parents
static func _under(m: FaunaModel, starts: Array) -> PackedInt32Array:
	var o := PackedInt32Array()
	for i in m.bone_names.size():
		if starts.has(i) or (m.bone_parents[i] >= 0 and o.has(m.bone_parents[i])):
			o.append(i)
	return o


static func _find(m: FaunaModel, what: String) -> Array:
	var o := []
	for i in m.bone_names.size():
		var n := m.bone_names[i]
		match what:
			"head":
				if n == "head":
					return [i]
			"wings":
				if n in ["w0L", "w0R", "wLa", "wRa"]:
					o.append(i)
			"tail":
				if n in ["tail", "tl0"]:
					return [i]
				if n == "t0" and m.bone_names.has("hips"):
					return [i]
			"arms":
				if n.begins_with("jt") and n.ends_with("0") and n.length() == 4:
					o.append(i)
	return o


## Finished creature, or null when there is no model for any of its parents
static func build(els_in: Array, seed_value: int, umbra: bool, tier: int, dna: Array, role: String) -> CreatureModel:
	var els: Array = []
	for e: String in els_in:
		els.append(e if ELS.has(e) else "solara")
	if els.is_empty():
		els = ["pebble"]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 104729 + hash(str(els)) + 17
	# one look per planet species: it always grows the same way
	if els.size() == 1:
		seed_value = 7
		rng.seed = hash(str(els)) + 17
	var don: Array = []                    # [species id, model]
	var slots := {}                        # "body" ... -> [number in don, size]  (CreatureSpecies)
	for entry: String in dna:
		var id := entry
		var slot := ""
		var sz := 1.0
		if entry.contains(":"):
			slot = entry.get_slice(":", 0)
			id = entry.get_slice(":", 1)
			if id.contains("*"):
				sz = float(id.get_slice("*", 1))
				id = id.get_slice("*", 0)
		if id.contains("_gen_") and not Biomes.generated.has(id):
			Biomes.planet_species(id.get_slice("_gen_", 0))
		var va := maxi(1, int(Biomes.species(id).get("variants", 1)))
		var fm := Fauna.model(id, seed_value % va)
		if fm != null and fm.solid != null:
			if slot != "":
				slots[slot] = [don.size(), sz]
			don.append([id, fm])
	if don.is_empty():
		return null
	# who gives the body: the first animal (if it has a head)
	var body_i := 0
	var bs := -1.0
	for i in don.size():
		var fm: FaunaModel = don[i][1]
		var s := (1.4 if not _find(fm, "head").is_empty() else 0.0) + (1.5 if i == 0 else 0.0)
		if s > bs:
			bs = s
			body_i = i
	var ch := Chimera.new()
	ch.rng = rng
	ch.els = els
	ch.umbra = umbra
	ch.tier = tier
	ch.slots = slots
	if slots.has("body"):
		body_i = int(slots["body"][0])
	return ch._make(don, body_i, seed_value, role)


var rng: RandomNumberGenerator
var els: Array = []
var umbra := false
var tier := 0
var m: ChimeraModel
var sk: Skeleton3D
var a: FaunaModel
var g: Dictionary                # measurements of the body
var k := 1.0                     # model units -> creature units
var mats: Array = []
var holders := {}                # bone -> BoneAttachment3D
var slots := {}


func _make(don: Array, body_i: int, seed_value: int, role: String) -> CreatureModel:
	a = don[body_i][1]
	g = _measure(a)
	m = ChimeraModel.new()
	m.elements = els
	m.name = "Creature%d" % seed_value
	var head_i := -1
	var wing_i := -1
	var tail_i := -1
	for i in don.size():
		if not slots.is_empty() or i == body_i or str(don[i][0]) == str(don[body_i][0]):
			continue
		var fm: FaunaModel = don[i][1]
		if head_i < 0 and not _find(fm, "head").is_empty() and not _find(a, "head").is_empty():
			head_i = i
		elif wing_i < 0 and not _find(fm, "wings").is_empty() and _find(a, "wings").is_empty():
			wing_i = i
		elif tail_i < 0 and (not _find(fm, "tail").is_empty() or not _find(fm, "arms").is_empty()):
			tail_i = i
	if not slots.is_empty():
		# (Dec 24) the plan says who gives what
		var hi := int((slots.get("head", [-1]) as Array)[0])
		if hi >= 0 and str(don[hi][0]) != str(don[body_i][0]) and not _find(don[hi][1], "head").is_empty() and not _find(a, "head").is_empty():
			head_i = hi
		var wi := int((slots.get("wings", [-1]) as Array)[0])
		if wi >= 0 and not _find(don[wi][1], "wings").is_empty() and _find(a, "wings").is_empty():
			wing_i = wi
		var ti := int((slots.get("tail", [-1]) as Array)[0])
		if ti >= 0 and str(don[ti][0]) != str(don[body_i][0]) and (not _find(don[ti][1], "tail").is_empty() or not _find(don[ti][1], "arms").is_empty()):
			tail_i = ti
	# (a winged head donor lends its wings as well when nobody else has any)
	if slots.is_empty() and wing_i < 0 and head_i >= 0 and _find(a, "wings").is_empty() and not _find(don[head_i][1], "wings").is_empty():
		wing_i = head_i
	# (who gave what - for the creature's card)
	var roles := [["Body", str(don[body_i][0])]]
	if head_i >= 0:
		roles.append(["Head", str(don[head_i][0])])
	if wing_i >= 0 and wing_i != head_i:
		roles.append(["Wings", str(don[wing_i][0])])
	if tail_i >= 0:
		roles.append(["Tail" if not _find(don[tail_i][1], "tail").is_empty() else "Tentacles", str(don[tail_i][0])])
	for i in don.size():
		var used := false
		for q: Array in roles:
			used = used or str(q[1]) == str(don[i][0])
		if not used and roles.size() < 4 and slots.is_empty():
			roles.append(["Temper", str(don[i][0])])
	m.set_meta("roles", roles)
	# --- skeleton: the body's bones first
	sk = Skeleton3D.new()
	var n := a.bone_names.size()
	for i in n:
		sk.add_bone("a%d" % i)
	for i in n:
		var p := a.bone_parents[i]
		if p >= 0:
			sk.set_bone_parent(i, p)
		_rest(i, Transform3D(Basis.IDENTITY, a.bone_pos[i] - (a.bone_pos[p] if p >= 0 else Vector3.ZERO)))
	var gone := PackedInt32Array()
	var head_a := _find(a, "head")
	var tail_a := _find(a, "tail")
	var cutk := ""
	if head_i >= 0:
		gone.append_array(_under(a, head_a))
		cutk += "h"
	var tail_set := []
	var tail_bones := []
	if tail_i >= 0:
		tail_set = _find(don[tail_i][1], "tail")
		if not tail_set.is_empty() and not tail_a.is_empty():
			gone.append_array(_under(a, tail_a))
			cutk += "t"
	var body := Node3D.new()
	m.add_child(body)
	m.body = body
	var rig := Node3D.new()
	body.add_child(rig)
	rig.add_child(sk)
	m.skel = sk
	# --- the body
	var map := PackedInt32Array()
	for i in n:
		map.append(i)
	_part(a, _cut_mesh(a, str(don[body_i][0]) + cutk, gone, false), map, 0)
	m.parts.append([a, map, gone, false])
	# --- the head of the second parent
	var hb := int(head_a[0]) if not head_a.is_empty() else -1
	var seam := {}
	if head_i >= 0:
		var b: FaunaModel = don[head_i][1]
		var gb := _measure(b)
		var s := clampf(float(g["head_s"]) / maxf(float(gb["head_s"]), 0.02) * (rng.randf_range(1.12, 1.30) if slots.is_empty() else 1.2 * float(slots["head"][1])), 0.25, 5.0)
		var root_b := int(_find(b, "head")[0])
		# (a head never bigger than what this body can carry)
		s = minf(s, maxf(float(g["h"]), float(g["len"]) * 0.62) * 0.60 / maxf(float(gb["head_s"]), 0.02))
		var set_b := _under(b, [root_b])
		var pa := a.bone_parents[hb]
		var mp := _graft(b, set_b, root_b, pa, a.bone_pos[hb] - a.bone_pos[pa], s)
		_part(b, _cut_mesh(b, str(don[head_i][0]) + "H", set_b, true), mp, 1)
		m.parts.append([b, mp, set_b, true])
		m.head_bone = mp[root_b]
		seam = {"p": a.bone_pos[hb], "r": _neck(maxf(minf(float(g["neck_r"]), float(g["head_s"]) * 0.55), minf(float(gb["neck_r"]), float(gb["head_s"]) * 0.55) * s) * 1.04), "d": (g["head_c"] as Vector3) - a.bone_pos[hb], "bone": pa}
		m.set_meta("head_s", float(gb["head_s"]) * s)
	else:
		m.head_bone = hb
		if hb >= 0:
			seam = {"p": a.bone_pos[hb], "r": _neck(float(g["neck_r"]) * 1.06), "d": (g["head_c"] as Vector3) - a.bone_pos[hb], "bone": a.bone_parents[hb]}
	var chest := _bone_like(["chest", "body", "core", "root"])
	var hips := _bone_like(["hips", "rear2", "rear", "body", "core", "root"])
	# --- wings
	if wing_i >= 0:
		var c: FaunaModel = don[wing_i][1]
		var gc := _measure(c)
		var roots := _find(c, "wings")
		var set_c := _under(c, roots)
		var s2 := clampf(float(g["len"]) / maxf(float(gc["len"]), 0.05) * 1.25 * (float(slots["wings"][1]) if slots.has("wings") else 1.0), 0.2, 6.0)
		var mid := Vector3.ZERO
		for r0: int in roots:
			mid += c.bone_pos[r0] / roots.size()
		var top := _top_at(0.66)
		var root_n := sk.get_bone_count()
		sk.add_bone("w")
		sk.set_bone_parent(root_n, chest)
		_rest(root_n, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * s2), Vector3(0, top.y - float(g["h"]) * 0.05, top.z) - a.bone_pos[chest]))
		var mp2 := PackedInt32Array()
		mp2.resize(c.bone_names.size())
		mp2.fill(root_n)
		for i in set_c:
			var id := sk.get_bone_count()
			sk.add_bone("w%d" % i)
			var p2 := c.bone_parents[i]
			var inp := set_c.has(p2)
			sk.set_bone_parent(id, mp2[p2] if inp else root_n)
			_rest(id, Transform3D(Basis.IDENTITY, c.bone_pos[i] - (c.bone_pos[p2] if inp else mid)))
			mp2[i] = id
		_part(c, _cut_mesh(c, str(don[wing_i][0]) + "W", set_c, true), mp2, 2, mid)
		m.parts.append([c, mp2, set_c, true])
	# --- tail (or a skirt of tentacles)
	if tail_i >= 0:
		var c2: FaunaModel = don[tail_i][1]
		var gc2 := _measure(c2)
		var arms := tail_set.is_empty()
		var roots2 := _find(c2, "arms") if arms else tail_set
		var set_t := _under(c2, roots2)
		var s3 := clampf(float(g["len"]) / maxf(float(gc2["len"]), 0.05) * (0.42 if arms else 1.10) * (float(slots["tail"][1]) if slots.has("tail") else 1.0), 0.2, 6.0)
		var at := a.bone_pos[int(tail_a[0])] if not tail_a.is_empty() else Vector3(0, float(g["h"]) * 0.55, float((g["lo"] as Vector3).z) + float(g["len"]) * 0.06)
		var mid2 := Vector3.ZERO
		for r1: int in roots2:
			mid2 += c2.bone_pos[r1] / roots2.size()
		var root_t := sk.get_bone_count()
		sk.add_bone("t")
		sk.set_bone_parent(root_t, hips)
		_rest(root_t, Transform3D((Basis(Vector3.RIGHT, 0.9) if arms else Basis.IDENTITY).scaled(Vector3.ONE * s3), at - a.bone_pos[hips]))
		var mp3 := PackedInt32Array()
		mp3.resize(c2.bone_names.size())
		mp3.fill(root_t)
		for i in set_t:
			var id2 := sk.get_bone_count()
			sk.add_bone("t%d" % i)
			var p3 := c2.bone_parents[i]
			var inp2 := set_t.has(p3)
			sk.set_bone_parent(id2, mp3[p3] if inp2 else root_t)
			_rest(id2, Transform3D(Basis.IDENTITY, c2.bone_pos[i] - (c2.bone_pos[p3] if inp2 else mid2)))
			mp3[i] = id2
			if c2.bone_names[i] in ["t0", "t1", "t2", "tl0", "tl1", "tl2", "tail"]:
				tail_bones.append(id2)
		_part(c2, _cut_mesh(c2, str(don[tail_i][0]) + "T", set_t, true), mp3, 2, mid2)
		m.parts.append([c2, mp3, set_t, true])
	# --- size: every creature about the same, higher ranks a little more
	k = (1.42 + 0.10 * tier) / maxf(float(g["h"]), float(g["len"]) * 0.72)
	var lo: Vector3 = g["lo"]
	# (Dec 24: the old question asked a list that is never filled, so every creature floated 35 cm
	# over the ground) - an animal with legs stands on them
	var stand := a.meta.has("leg")
	var hc := float(g["h"]) * 0.45 * k
	# (Dec 27: never exactly the same in all three directions. For a body that is, the engine takes a short cut for
	# the directions of its surface, and the relief of the skin came out a hundred times too strong: in every breath,
	# each 1.85 seconds, the creature passed through that point and glittered white for a few pictures)
	rig.scale = Vector3(1.0015, 1.0, 0.9985) * k
	rig.position = Vector3(-(lo.x + (g["hi"] as Vector3).x) * 0.5 * k, -lo.y * k - hc, -(lo.z + (g["hi"] as Vector3).z) * 0.5 * k)
	m.body_rest = Vector3(0, hc + (0.0 if stand else 0.34), 0)
	m.hover = 0.0 if stand else 0.05
	m.size = 1.35
	m.wide = ((g["hi"] as Vector3).x - lo.x) * 0.42 * k
	m.stride_len = maxf(float(a.meta.get("stride", 0.4)), 0.05) * k
	# --- what the elements let grow
	if not seam.is_empty():
		_collar(seam)
	_ridge(chest, hips)
	_limbs(tail_bones)
	if role == "ranged":
		_maw()
	elif role == "melee":
		_crest(chest)
		m.weapon = {"melee": true, "arms": true, "el": els[mini(1, els.size() - 1)]}
	_finish_growth()
	_aura()
	m.skin_mats.append_array(mats)
	body.position = m.body_rest
	return m


func _neck(r: float) -> float:
	return clampf(r, float(g["head_s"]) * 0.22, minf(float(g["head_s"]) * 0.62, float(g["h"]) * 0.27))


func _rest(i: int, t: Transform3D) -> void:
	sk.set_bone_rest(i, t)
	sk.set_bone_pose_position(i, t.origin)
	sk.set_bone_pose_scale(i, t.basis.get_scale())
	sk.set_bone_pose_rotation(i, t.basis.get_rotation_quaternion())


func _bone_like(names: Array) -> int:
	for nm: String in names:
		var i := a.bone_names.find(nm)
		if i >= 0:
			return i
	return 0


## Hangs part of another animal's bones on this skeleton; returns its bones -> new bones
func _graft(b: FaunaModel, set_b: PackedInt32Array, root_b: int, parent: int, offs: Vector3, s: float) -> PackedInt32Array:
	var mp := PackedInt32Array()
	mp.resize(b.bone_names.size())
	for i in set_b:
		var id := sk.get_bone_count()
		sk.add_bone("h%d" % i)
		if i == root_b:
			sk.set_bone_parent(id, parent)
			_rest(id, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * s), offs))
		else:
			sk.set_bone_parent(id, mp[b.bone_parents[i]])
			_rest(id, Transform3D(Basis.IDENTITY, b.bone_pos[i] - b.bone_pos[b.bone_parents[i]]))
		mp[i] = id
	for i in mp.size():
		if not set_b.has(i):
			mp[i] = mp[root_b]
	return mp


## One parent's meshes on the common skeleton
func _part(fm: FaunaModel, meshes: Array, mp: PackedInt32Array, part: int, other_root := Vector3.INF) -> void:
	var skin := Skin.new()
	var root := -1
	for i in mp.size():
		var at := fm.bone_pos[i]
		# (bones that don't belong to the part follow its root: bind them there)
		if part > 0:
			var first := mp.find(mp[i])
			if first != i or (root < 0 and _is_filler(mp, i)):
				at = other_root if other_root != Vector3.INF else fm.bone_pos[_owner(mp, i, fm)]
		skin.add_bind(mp[i], Transform3D(Basis.IDENTITY, -at))
	var gm := _measure(fm)
	var mt := _skin_mat(fm, part, gm)
	for q in 3:
		var mesh: ArrayMesh = meshes[q]
		if mesh == null:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.skin = skin
		mi.material_override = mt if q < 2 else Fauna._materials(fm)[1]
		if q > 0:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sk.add_child(mi)
		mi.skeleton = NodePath("..")
		if q == 0:
			mi.set_meta("solid", true)
		if part > 0:
			mi.set_meta("no_box", true)


static func _is_filler(mp: PackedInt32Array, i: int) -> bool:
	return mp.count(mp[i]) > 1


static func _owner(mp: PackedInt32Array, i: int, fm: FaunaModel) -> int:
	var h := fm.bone_names.find("head")
	if h >= 0 and mp[h] == mp[i]:
		return h
	return i


static func _index(e: String) -> int:
	return ELS.find(e)


func _skin_mat(fm: FaunaModel, part: int, gm: Dictionary) -> ShaderMaterial:
	if _sh == null:
		_sh = ShaderStore.of(SKIN)
		var fn := FastNoiseLite.new()
		fn.noise_type = FastNoiseLite.TYPE_CELLULAR
		fn.frequency = 0.045
		fn.fractal_type = FastNoiseLite.FRACTAL_NONE
		fn.cellular_jitter = 0.95
		fn.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		var im := fn.get_seamless_image(256, 256, false, false, 0.12)
		im.generate_mipmaps()
		_cells = ImageTexture.create_from_image(im)
		fn.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
		var im2 := fn.get_seamless_image(256, 256, false, false, 0.12)
		im2.generate_mipmaps()
		_cellv = ImageTexture.create_from_image(im2)
	var c: Array = Fauna.COVERS.get(fm.cover, Fauna.COVERS["fur"])
	var s := ShaderMaterial.new()
	s.shader = _sh
	s.set_shader_parameter("detail", load(Fauna.DIR + fm.cover + ".png"))
	s.set_shader_parameter("cells", _cells)
	s.set_shader_parameter("cellv", _cellv)
	s.set_shader_parameter("noise3", Looks.noise3())
	s.set_shader_parameter("bump", c[0])
	s.set_shader_parameter("tone", c[1])
	s.set_shader_parameter("rough", c[2])
	s.set_shader_parameter("spec", c[3])
	s.set_shader_parameter("sheen", c[4])
	s.set_shader_parameter("tile", float(c[5]) * fm.tile)
	s.set_shader_parameter("e0", _index(els[0]))
	s.set_shader_parameter("e1", _index(els[1]) if els.size() > 1 else -1)
	s.set_shader_parameter("e2", _index(els[2]) if els.size() > 2 else -1)
	s.set_shader_parameter("e3", _index(els[3]) if els.size() > 3 else -1)
	s.set_shader_parameter("part", part)
	s.set_shader_parameter("lo", gm["lo"])
	s.set_shader_parameter("hi", gm["hi"])
	s.set_shader_parameter("gc", light_col())
	s.set_shader_parameter("umbra", 1.0 if umbra else 0.0)
	s.set_shader_parameter("rim", Color("#ff5236") if umbra else Color(GROW[els[0]][2]).lerp(Color.WHITE, 0.45))
	s.set_shader_parameter("rim_k", 0.75 if umbra else 0.50)
	mats.append(s)
	return s


func light_col() -> Color:
	if umbra:
		return Color("#ff4524")
	return Color(GROW[els[mini(1, els.size() - 1)]][2])


# ================================================================== cutting and measuring
## The parent's three meshes with only the triangles inside (keep) or outside a set of bones
## (Dec 26) They lie ready in art/fauna/parts (tools/crew_parts.gd): only the points that are needed, and
## simpler versions of the solid one - the engine takes the simplest that looks the same on the screen.
## Cutting them here is only for parts that nobody thought of
static var baking := false


static func _cut_mesh(fm: FaunaModel, key: String, bones: PackedInt32Array, keep: bool) -> Array:
	if _cut.has(key):
		return _cut[key]
	var file := part_file(key)
	if not baking and ResourceLoader.exists(file):
		var got: Variant = ResourceLoader.load_threaded_get(file) if _asked.has(file) else load(file)
		_asked.erase(file)
		if got is Resource and (got as Resource).has_meta("parts"):
			_cut[key] = (got as Resource).get_meta("parts")
			return _cut[key]
	if bones.is_empty():
		_cut[key] = [fm.solid, fm.fur, fm.clear]
		return _cut[key]
	var o := []
	var flag := PackedFloat32Array()
	flag.resize(fm.bone_names.size())
	for b in bones:
		flag[b] = 1.0
	for q in 3:
		var mesh: ArrayMesh = [fm.solid, fm.fur, fm.clear][q]
		if mesh == null:
			o.append(null)
			continue
		var arr := Geo.arrays(mesh, 0)
		var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var nv := (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var st := bo.size() / maxi(nv, 1)
		var inn := PackedByteArray()
		inn.resize(nv)
		for i in nv:
			var s := 0.0
			for j in st:
				s += flag[bo[i * st + j]] * we[i * st + j]
			inn[i] = 1 if s >= (0.30 if keep else 0.62) else 0
		var id := PackedInt32Array()
		if arr[Mesh.ARRAY_INDEX] != null:
			id = arr[Mesh.ARRAY_INDEX]
		if id.is_empty():
			id.resize(nv)
			for i in nv:
				id[i] = i
		var want := 1 if keep else 0
		var out := _inside(id, inn, want)
		if out.is_empty():
			o.append(null)
			continue
		arr[Mesh.ARRAY_INDEX] = out
		o.append(_with(arr, {}, mesh))
	if _cut.size() > 120:
		_cut.clear()
	_cut[key] = o
	return o


static var _asked := {}
static var _known := {}             # measurements and boxes, baked (art/fauna/parts/_known.res)


static func part_file(key: String) -> String:
	# (small letters only: for Windows drift_hulkH and drift_hulkh would be the same file)
	return Fauna.DIR + "parts/" + key.replace("H", "-head").replace("W", "-wings").replace("T", "-tail") + ".res"


## Reads the parts of these animals in the background
static func fetch() -> void:
	known("")
	for id: String in _known.get("first", []):
		var f := part_file(id)
		if not _cut.has(id) and not _asked.has(f) and ResourceLoader.exists(f):
			if ResourceLoader.load_threaded_request(f) == OK:
				_asked[f] = true


static func fetched() -> bool:
	for f: String in _asked:
		if ResourceLoader.load_threaded_get_status(f) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
	return true


static func known(what: String) -> Dictionary:
	if _known.is_empty():
		var f := Fauna.DIR + "parts/_known.res"
		_known = load(f).get_meta("known") if not baking and ResourceLoader.exists(f) else {"geo": {}, "box": {}, "first": []}
	return _known.get(what, {}) if what != "" else {}


static func _inside(id: PackedInt32Array, inn: PackedByteArray, want: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in range(0, id.size(), 3):
		var x := id[i]
		var y := id[i + 1]
		var z := id[i + 2]
		if inn[x] == want and inn[y] == want and inn[z] == want:
			out.append(x)
			out.append(y)
			out.append(z)
	return out


static func _with(arr: Array, simple: Dictionary, was: ArrayMesh) -> ArrayMesh:
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], simple, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	am.custom_aabb = was.custom_aabb if was.custom_aabb.size != Vector3.ZERO else was.get_aabb()
	return am


## Box, length, head and neck size, and points along the back of an animal
static func _measure(fm: FaunaModel) -> Dictionary:
	if _geo.has(fm):
		return _geo[fm]
	var kn := known("geo")
	if kn.has(fm.resource_path.get_file()):
		_geo[fm] = kn[fm.resource_path.get_file()]
		return _geo[fm]
	var arr := Geo.arrays(fm.solid, 0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var st := bo.size() / maxi(v.size(), 1)
	var hd := _find(fm, "head")
	var flag := PackedFloat32Array()
	flag.resize(fm.bone_names.size())
	if not hd.is_empty():
		for b in _under(fm, hd):
			flag[b] = 1.0
	var lo := Vector3.ONE * 99.0
	var hi := -lo
	var hlo := lo
	var hhi := hi
	var ns := 0.0
	var nc := 0
	var hp: Vector3 = fm.bone_pos[int(hd[0])] if not hd.is_empty() else Vector3.ZERO
	for i in range(0, v.size(), 2):
		var p := v[i]
		var s := 0.0
		for j in st:
			s += flag[bo[i * st + j]] * we[i * st + j]
		if s < 0.5:
			lo = lo.min(p)
			hi = hi.max(p)
		else:
			hlo = hlo.min(p)
			hhi = hhi.max(p)
		if s > 0.25 and s < 0.75:
			ns += p.distance_to(hp)
			nc += 1
	if lo.x > hi.x:
		lo = fm.solid.get_aabb().position
		hi = fm.solid.get_aabb().end
	var ln := maxf(hi.z - lo.z, 0.05)
	var hh := maxf(hi.y - lo.y, 0.05)
	if hlo.x > hhi.x:
		hlo = Vector3(-0.1, hi.y - 0.2, hi.z - 0.2) * 1.0
		hhi = Vector3(0.1, hi.y, hi.z)
	# the back: the highest point of 24 slices, near the middle
	var ridge: Array = []
	var rn: Array = []
	var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	for q in 24:
		ridge.append(Vector3(0, -99, lerpf(lo.z, hi.z, (q + 0.5) / 24.0)))
		rn.append(Vector3.UP)
	var wx := (hi.x - lo.x) * 0.10
	for i in range(0, v.size(), 2):
		var p := v[i]
		if absf(p.x - (lo.x + hi.x) * 0.5) > wx or nrm[i].y < 0.25:
			continue
		var q2 := int((p.z - lo.z) / ln * 24.0)
		if q2 >= 0 and q2 < 24 and p.y > (ridge[q2] as Vector3).y:
			ridge[q2] = p
			rn[q2] = nrm[i]
	var hs := (hhi - hlo)
	var d := {"lo": lo, "hi": hi, "len": ln, "h": hh, "head_s": (hs.y + hs.z) * 0.5, "head_c": (hlo + hhi) * 0.5, "neck_r": ns / nc if nc > 0 else hs.y * 0.4, "ridge": ridge, "rn": rn}
	_geo[fm] = d
	return d


func _top_at(t: float) -> Vector3:
	var r: Array = g["ridge"]
	var i := clampi(int(t * 24.0), 0, 23)
	for q in 24:
		for s: int in [i + q, i - q]:
			if s >= 0 and s < 24 and (r[s] as Vector3).y > -50.0:
				return r[s]
	return Vector3(0, (g["hi"] as Vector3).y, lerpf((g["lo"] as Vector3).z, (g["hi"] as Vector3).z, t))


func _holder(bone: int) -> Node3D:
	if not holders.has(bone):
		var h := BoneAttachment3D.new()
		sk.add_child(h)
		h.bone_idx = bone
		holders[bone] = h
	return holders[bone]


# ================================================================== what grows
static var _pool := {}
var batch := {}                  # [holder, material] -> [material, SurfaceTool, holder]


## One crystal, coral, fungus ... of an element, about 1 high: [mesh, material, scale]
func _growth(e: String, second: bool) -> Array:
	var o: Array = (GROW[e][0] as Array)[1 if second else 0]
	var kind := str(o[0])
	var cs: Array = o[1]
	var c: Color = cs[rng.randi() % cs.size()]
	if umbra:
		c = c.lerp(Color("#2a0a30"), 0.6)
	var key := "%s|%d|%s" % [kind, rng.randi() % 4, c.to_html()]
	if not _pool.has(key):
		var r2 := RandomNumberGenerator.new()
		r2.seed = hash(key.get_slice("|", 0) + key.get_slice("|", 1))
		if kind == "fungus":
			var f := Fungi.mushroom(r2, 1.0, c, Color(GROW[e][2]), 0)
			var mi0 := Fungi.node(f, Color(GROW[e][2]), 1.2)
			mi0.mesh.set_meta("few", Simplify.fewer(Geo.arrays(mi0.mesh, 0)))
			_pool[key] = [mi0.mesh, mi0.material_override if mi0.material_override else mi0.mesh.surface_get_material(0), 0.8 / maxf(mi0.mesh.get_aabb().size.y, 0.05)]
			mi0.free()
		else:
			var kd := "obsidian" if kind == "obsidian1" else kind
			var ms := Minerals.make(r2, kd, false, 1.0)
			# (the colour goes into the corners: then all of a kind are drawn in one go)
			var arr := Geo.arrays(ms, 0)
			var co: PackedColorArray = arr[Mesh.ARRAY_COLOR]
			var tl := c.srgb_to_linear()
			for i in co.size():
				var q := co[i]
				if q.a > 0.5:
					co[i] = Color(q.r * tl.r, q.g * tl.g, q.b * tl.b, 1.0)
			arr[Mesh.ARRAY_COLOR] = co
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			Geo.keep(am, arr)
			am.set_meta("few", Simplify.fewer(arr))
			_pool[key] = [am, Minerals.material(kd, 400.0, Color.WHITE, true, float(o[3]), float(o[4])), 1.0]
	var e2: Array = _pool[key]
	return [e2[0], e2[1], float(e2[2]) * float(o[2])]


func _put(gr: Array, holder: Node3D, xf: Transform3D) -> void:
	var mt: Material = gr[1]
	var key := "%d|%d" % [holder.get_instance_id(), mt.get_instance_id() if mt else 0]
	if not batch.has(key):
		batch[key] = [mt, [], holder]
	# (Dec 27: from the points that are still known here. The engine's own way of joining meshes reads every
	# piece back from the graphics chip, which has to finish everything else first - for each of some 30 pieces
	# of every creature, and that was most of the half second one of them took)
	(batch[key][1] as Array).append([gr[0], xf * Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3.ONE * float(gr[2])), Vector3.ZERO)])


## Everything that grows on a bone becomes one mesh per material
func _finish_growth() -> void:
	for key: String in batch:
		var b: Array = batch[key]
		var mi := MeshInstance3D.new()
		var am := ArrayMesh.new()
		# (Jan 2) and a simpler version for the battles: there a whole creature is a hundred points high, and all
		# these crystals and leaves were two thirds of what the graphics chip had to draw
		var all := Geo.merge(b[1])
		var few := _few(b[1])
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, all, [], {0.02: few} if few.size() < (all[Mesh.ARRAY_INDEX] as PackedInt32Array).size() * 0.8 else {})
		mi.mesh = am
		mi.material_override = b[0]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(b[2] as Node3D).add_child(mi)
	batch.clear()


static func _few(parts: Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	var base := 0
	for p: Array in parts:
		var a := Geo.arrays(p[0])
		var nv := (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var ids: PackedInt32Array = (p[0] as Mesh).get_meta("few", PackedInt32Array())
		if ids.is_empty():
			ids = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			if ids.is_empty():
				ids = PackedInt32Array(range(nv))
		var at := out.size()
		out.append_array(ids)
		if base > 0:
			for i in range(at, out.size()):
				out[i] += base
		base += nv
	return out


static func _aim(d: Vector3, roll: float) -> Basis:
	var y := d.normalized()
	var x := y.cross(Vector3(0.21, 0.13, 0.97)).normalized()
	return Basis(x, y, x.cross(y)) * Basis(Vector3.UP, roll)


func _place(gr: Array, bone: int, p: Vector3, d: Vector3, s: float) -> void:
	var h := _holder(bone)
	var xf := Transform3D(_aim(d, rng.randf() * TAU) * Basis.from_scale(Vector3.ONE * s), p - a.bone_pos[bone])
	_put(gr, h, xf)
	if (els.has("voltara") or umbra) and m.arc_points.size() < 14 and s > float(g["h"]) * 0.08:
		var mk := Node3D.new()
		h.add_child(mk)
		mk.position = xf * Vector3(0, 0.9, 0)
		m.arc_points.append(mk)


## Around the neck, where the parents meet: a ring of the element's metal and two rows of growth
func _collar(sm: Dictionary) -> void:
	var e := str(els[mini(1, els.size() - 1)])
	var d := (sm["d"] as Vector3).normalized()
	if d.length() < 0.5:
		d = Vector3(0, 0.4, 1).normalized()
	var r := float(sm["r"])
	var p: Vector3 = sm["p"]
	var x := d.cross(Vector3.UP)
	x = x.normalized() if x.length() > 0.05 else Vector3.RIGHT
	var y := x.cross(d).normalized()
	var bone := int(sm["bone"])
	# the ring
	var kt := Suit.Kit.new()
	for q in 2:
		var path := []
		for i in 30:
			var g2 := TAU * i / 30.0
			path.append(p - d * r * (0.10 + 0.26 * q) + (x * cos(g2) + y * sin(g2)) * r * (1.02 + 0.06 * q) - a.bone_pos[bone])
		kt.add(Suit.hose(path, r * (0.17 if q == 0 else 0.11), 10, 1.0, true), Color(GROW[e][1]).darkened(0.1 + 0.25 * q) if not umbra else Color("#241a2c"), Suit.METAL if e in ["ferrum", "voltara", "solara", "aquora"] else Suit.SHELL)
	if tier > 0:
		for i in 9:
			var g3 := TAU * i / 9.0
			kt.add(Suit.ball(r * 0.075, 10, 7), Color(GROW[els[0]][2]).darkened(0.45), Suit.GLOW, Suit.at(p + d * r * 0.02 + (x * cos(g3) + y * sin(g3)) * r * 1.17 - a.bone_pos[bone]))
	var mi := MeshInstance3D.new()
	mi.mesh = kt.mesh()
	mi.material_override = Suit.make_mat()
	_holder(bone).add_child(mi)
	var cnt := 13
	for row in 2:
		for i in cnt:
			var g4 := TAU * (i + row * 0.5) / cnt + rng.randf_range(-0.08, 0.08)
			var rd := x * cos(g4) + y * sin(g4)
			# (short under the chin, long on top)
			var len_k := lerpf(0.45, 1.0, smoothstep(-0.8, 0.9, sin(g4))) * (1.0 if row == 0 else 0.72)
			var gr := _growth(e if row == 0 or els.size() < 2 else str(els[0]), row == 1)
			_place(gr, bone, p - d * r * (0.32 - 0.20 * row) + rd * r * 0.92, rd * 0.80 - d * (0.95 - row * 0.35), r * len_k * 0.62)


## Along the back: big in the middle, smaller towards the tail
func _ridge(chest: int, hips: int) -> void:
	var cnt := 6 + tier
	var h := float(g["h"])
	for i in cnt:
		var t := lerpf(0.16, 0.80, float(i) / (cnt - 1))
		var p := _top_at(t)
		var e := str(els[0])
		if els.size() > 2 and t < 0.36:
			e = str(els[2])
		elif els.size() > 1 and t > 0.66:
			e = str(els[1])
		var s := h * (0.11 + 0.11 * sin(PI * clampf(t * 1.05, 0.0, 1.0))) * rng.randf_range(0.85, 1.15) * (1.0 + 0.10 * tier)
		var bone := chest if t > 0.45 else hips
		_place(_growth(e, i % 3 == 2), bone, p - Vector3.UP * s * 0.12, Vector3(rng.randf_range(-0.12, 0.12), 1.0, -0.45), s)
		for sx: float in [-1.0, 1.0]:
			if rng.randf() < 0.75:
				var wd := ((g["hi"] as Vector3).x - (g["lo"] as Vector3).x) * 0.5
				_place(_growth(e, rng.randf() < 0.5), bone, p + Vector3(sx * wd * 0.30, -h * 0.045, rng.randf_range(-0.04, 0.04) * float(g["len"])), Vector3(sx * 0.85, 0.9, -0.35), s * rng.randf_range(0.42, 0.66))
	# the fourth element grows on the flanks
	if els.size() > 3:
		for sx: float in [-1.0, 1.0]:
			for i in 2:
				var p2 := _top_at(0.35 + 0.25 * i)
				var wd2 := ((g["hi"] as Vector3).x - (g["lo"] as Vector3).x) * 0.5
				_place(_growth(str(els[3]), i == 1), chest if i == 1 else hips, Vector3(sx * wd2 * 0.62, p2.y - h * 0.16, p2.z), Vector3(sx, 0.55, -0.3), h * 0.15)


## (Dec 26) Long-range fighters spit their element (there used to be a little globe floating over their
## shoulders): the shot leaves from in front of the mouth
func _maw() -> void:
	var mz := Node3D.new()
	var hb := m.head_bone
	var out := float(g["head_s"]) * 0.75
	if hb >= 0:
		_holder(hb).add_child(mz)
		var own := hb < a.bone_names.size()
		mz.position = Vector3(0, 0, out) + ((g["head_c"] as Vector3) - a.bone_pos[hb] if own else Vector3(0, 0, out * 0.4))
	else:
		m.body.add_child(mz)
		mz.position = Vector3(0, 0.1, 0.6)
	m.weapon = {"muzzle": mz, "melee": false, "el": str(els[mini(1, els.size() - 1)])}


## Its limbs by name, for the movements of a fight (ChimeraModel)
func _limbs(tail: Array) -> void:
	var by := func(names: Array) -> Array:
		var o := []
		for nm: String in names:
			var i := a.bone_names.find(nm)
			if i >= 0:
				o.append(i)
		return o
	var six := a.bone_names.has("l0La")
	m.rig = {"fu": by.call(["l0La", "l0Ra"] if six else ["fuL", "fuR"]), "fl": by.call(["l0Lb", "l0Rb"] if six else ["flL", "flR"]),
		"hu": by.call(["l2La", "l2Ra"] if six else ["huL", "huR", "m0uL", "m0uR"]), "hl": by.call(["l2Lb", "l2Rb"] if six else ["hlL", "hlR"]),
		"neck": by.call(["neck", "neck2"]), "tail": tail if not tail.is_empty() else by.call(["t0", "t1", "t2"])}
	for q: int in (m.rig["fl"] as Array) + (m.rig["hl"] as Array):
		m.soles.append([q, Vector3(0, (g["lo"] as Vector3).y - a.bone_pos[q].y, 0)])
	var mz := ((g["lo"] as Vector3).z + (g["hi"] as Vector3).z) * 0.5
	var f: Array = m.rig["fl"]
	var h: Array = m.rig["hl"]
	if not f.is_empty() and not h.is_empty():
		m.feet_z = Vector2((a.bone_pos[f[0]].z - mz) * k, (a.bone_pos[h[0]].z - mz) * k)


## Close fighters: spikes on the shoulders and a crest on the head
func _crest(chest: int) -> void:
	var e := str(els[mini(1, els.size() - 1)])
	var h := float(g["h"])
	var top := _top_at(0.70)
	var wd := ((g["hi"] as Vector3).x - (g["lo"] as Vector3).x) * 0.5
	for sx: float in [-1.0, 1.0]:
		for i in 3:
			_place(_growth(e, i == 1), chest, Vector3(sx * wd * (0.45 + 0.12 * i), top.y - h * (0.06 + 0.05 * i), top.z + (0.04 - i * 0.05) * float(g["len"])), Vector3(sx * (0.7 + i * 0.3), 1.0, 0.75 - i * 0.4), h * (0.24 - i * 0.05))
	m.fierce = 1.0


## A little of the element in the air around it; lightning between the crystals of Voltara
func _aura() -> void:
	for e: String in els:
		var o: Array = {"pebble": [Color(0.75, 0.68, 0.58, 0.5), Vector3(0, -0.25, 0), 0.035, false], "glacia": [Color(0.90, 0.97, 1.0, 0.85), Vector3(0, -0.22, 0), 0.030, false], "mycelia": [Color(0.55, 1.0, 0.88, 0.8), Vector3(0, 0.10, 0), 0.034, true],
			"aquora": [Color(0.65, 0.95, 1.0, 0.7), Vector3(0, 0.30, 0), 0.034, false], "verdis": [Color(0.75, 0.95, 0.35, 0.8), Vector3(0.05, -0.10, 0), 0.034, false], "ferrum": [Color(1.0, 0.50, 0.12, 1.0), Vector3(0, 0.55, 0), 0.030, true],
			"voltara": [Color(0.65, 0.78, 1.0, 1.0), Vector3(0, 0.05, 0), 0.026, true], "solara": [Color(1.0, 0.82, 0.40, 0.95), Vector3(0, 0.22, 0), 0.032, true]}[e]
		if m.fx.has(e):
			continue
		var p := CPUParticles3D.new()
		p.amount = 14
		p.lifetime = 2.4
		p.preprocess = 2.0
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(0.45, 0.45, 0.6)
		p.position = Vector3(0, 0.1, 0)
		p.direction = Vector3.UP
		p.spread = 180.0
		p.initial_velocity_min = 0.02
		p.initial_velocity_max = 0.14
		p.gravity = o[1]
		p.scale_amount_min = 0.5
		p.scale_amount_max = 1.4
		p.mesh = Particles.soft_quad(float(o[2]) * 2.0)
		p.material_override = Particles.material(o[0], bool(o[3]))
		var gr := Gradient.new()
		gr.set_color(0, Color(1, 1, 1, 0))
		gr.add_point(0.3, Color(1, 1, 1, 1))
		gr.set_color(gr.get_point_count() - 1, Color(1, 1, 1, 0))
		p.color_ramp = gr
		m.body.add_child(p)
		m.fx[e] = p
	if els.has("voltara") or umbra:
		var am := MeshInstance3D.new()
		am.mesh = ImmediateMesh.new()
		var lm := StandardMaterial3D.new()
		lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lm.albedo_color = Color(0.80, 0.90, 1.0) if not umbra else Color(1.0, 0.34, 0.20)
		am.material_override = lm
		am.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.add_child(am)
		m.arc_mesh = am
