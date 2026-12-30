class_name Hangar
extends Node3D
## (Dec 24) The deck of the ship where your creatures live, as a real place: arched hull ribs, a
## panorama window onto space (what is behind it is painted by the screen that shows the hangar),
## landing pads with the light of each creature's element, banners with the patch of every freed
## planet, crates and pipes, a wall of screens - and Dusty, the cleaning robot, who has given up on
## the hair of the Moss Bears but not on the job.
## The camera stands at the front looking to -z.

const HALF := 8.4                # half width
const LEN := 19.0
const WALLP := "shader_type spatial;
uniform sampler3D noise3 : repeat_enable, filter_linear;
uniform sampler2D wear_t : repeat_enable, filter_linear_mipmap;
uniform float floor_k = 0.0;
varying vec2 u;
varying vec3 wp;
varying vec3 wn;
void vertex() { u = UV; wp = VERTEX; wn = NORMAL; }
float n3(vec3 p) { return texture(noise3, p).r; }
vec3 bmp(vec3 n, vec3 v, float h) { vec3 dx = dFdx(v); vec3 dy = dFdy(v); float hx = dFdx(h); float hy = dFdy(h); vec3 r1 = cross(dy, n); vec3 r2 = cross(n, dx); float det = dot(dx, r1); return normalize(abs(det) * n - sign(det) * (hx * r1 + hy * r2) + n * 1e-7); }
float hs(vec2 p) { return fract(sin(dot(p, vec2(12.9, 78.2))) * 43758.5); }
void fragment() {
	float n = n3(wp * 0.22); float g = n3(wp * 1.7);
	vec3 em = vec3(0.0); vec3 c; float hgt = 0.0; float r; float m = 0.0;
	float fw = length(fwidth(wp));
	if (floor_k > 0.5) {
		// TERRAZZO: polished stone chips in cream cement, brass strips, and a brass and red sun
		// in the middle of the hall; dull where everybody walks
		vec3 w = texture(wear_t, u * 0.9).rgb; vec3 w2 = texture(wear_t, u.yx * 0.33 + 0.4).rgb;
		vec2 cell = vec2(1.6, 1.6);
		vec2 q = u / cell; vec2 id = floor(q); vec2 f = (fract(q) - 0.5) * cell;
		float e = min(cell.x * 0.5 - abs(f.x), cell.y * 0.5 - abs(f.y));
		float h1 = hs(id);
		vec3 stone = mix(vec3(0.40, 0.385, 0.335), vec3(0.47, 0.45, 0.39), h1);
		vec3 red = vec3(0.30, 0.095, 0.055); vec3 dark = vec3(0.115, 0.110, 0.100);
		// the sun: a disc, two rings, thirty-two rays
		vec2 sc = u - vec2(0.0, -7.6); float sr = length(sc); float sa = atan(sc.x, sc.y) / 6.28318 * 24.0;
		float ray = abs(fract(sa) - 0.5) * 2.0;
		float len = mod(floor(sa), 2.0) < 0.5 ? 4.6 : 3.7;
		float inr = step(ray, 1.0 - smoothstep(1.55, len, sr) * 1.0) * step(1.55, sr) * step(sr, len);
		c = mix(stone, red, inr);
		c = mix(c, mix(vec3(0.44, 0.27, 0.085), vec3(0.36, 0.20, 0.06), step(0.72, sr)), step(sr, 1.25));
		c = mix(c, dark, step(1.25, sr) * step(sr, 1.55));
		c = mix(c, dark, step(5.0, sr) * step(sr, 5.25));
		float line = min(min(abs(sr - 1.25), abs(sr - 1.55)), min(min(abs(sr - 5.0), abs(sr - 5.25)), abs(sr - 0.72)));
		float ed2 = abs(ray - (1.0 - smoothstep(1.55, len, sr))) * sr * 0.13; if (sr < 1.55 || sr > len) { ed2 = 9.0; }
		float brass = max(smoothstep(0.022, 0.012, min(line, ed2)), smoothstep(0.016, 0.008, e) * step(5.25, sr));
		// dark border along the walls
		c = mix(c, dark, smoothstep(6.28, 6.30, abs(u.x)) * step(5.25, sr));
		brass = max(brass, smoothstep(0.03, 0.02, abs(abs(u.x) - 6.29)));
		// the chips of stone: every cell its own splinter, light, dark or red
		float near = clamp(1.25 - fw * 26.0, 0.0, 1.0);
		if (near > 0.01) {
			vec2 g0 = u * 21.0; vec2 gi = floor(g0); float best = 9.0; vec2 who = vec2(0.0);
			for (int j = -1; j < 2; j++) { for (int i = -1; i < 2; i++) {
				vec2 o = gi + vec2(float(i), float(j)); vec2 pp = o + 0.15 + 0.7 * vec2(hs(o), hs(o + 17.3));
				vec2 dd = g0 - pp; float an2 = hs(o + 5.1) * 3.14; dd = vec2(dd.x * cos(an2) - dd.y * sin(an2), (dd.x * sin(an2) + dd.y * cos(an2)) * (1.2 + hs(o + 9.7)));
				float l2 = (abs(dd.x) + abs(dd.y) * 0.8) / (0.25 + 0.55 * hs(o + 3.3)); if (l2 < best) { best = l2; who = o; } } }
			float kd2 = hs(who + 31.0); float in2 = smoothstep(0.78, 0.66, best) * near;
			c = mix(c, c * (kd2 < 0.40 ? 0.52 : (kd2 < 0.86 ? 1.42 : 0.80)) * (kd2 > 0.86 ? vec3(1.25, 0.72, 0.58) : vec3(1.0)), in2 * 0.85);
		}
		c = mix(c, vec3(0.42, 0.29, 0.12), brass);
		float path = smoothstep(0.44, 0.66, n + 0.10 * smoothstep(3.0, 0.0, abs(u.x)));
		r = mix(0.24, 0.52, path) + w.r * 0.12; m = brass * 0.6;
		c *= 1.0 - path * 0.16;
		c = mix(c, c * vec3(0.60, 0.53, 0.43), smoothstep(0.55, 1.0, w2.r) * 0.55);
		c = mix(c, c * 0.72, w.b * 0.35);
		// a few cracks
		float ck = abs(n3(vec3(u * 0.55, 0.9)) - 0.5); c = mix(c, vec3(0.06), smoothstep(0.004, 0.0, ck) * smoothstep(0.52, 0.66, g) * 0.8);
		c *= mix(0.55, 1.0, smoothstep(8.2, 6.9, abs(u.x)));
	} else {
		// ENAMELLED STEEL above, a red-brown wainscot below, an orange line between them
		vec3 w = texture(wear_t, vec2(wp.z, wp.y) * 0.31 + wn.y * 0.3).rgb; vec3 w2 = texture(wear_t, vec2(wp.y, wp.z) * 0.95 + 0.3).rgb;
		vec2 cell = vec2(1.55, 1.05);
		vec2 q = u / cell; vec2 id = floor(q); vec2 f = (fract(q) - 0.5) * cell;
		float e = min(cell.x * 0.5 - abs(f.x), cell.y * 0.5 - abs(f.y));
		float h1 = hs(id);
		float seam = smoothstep(0.010, 0.030, e);
		hgt = seam * 0.012;
		// (the ceiling is coffered: a frame inside every plate)
		float roof = smoothstep(4.2, 4.6, wp.y);
		float ins = smoothstep(0.16, 0.20, e);
		hgt -= roof * ins * 0.05;
		vec3 cream = mix(vec3(0.44, 0.43, 0.38), vec3(0.51, 0.495, 0.435), h1);
		c = mix(cream, cream * mix(1.0, 0.78, ins), roof);
		float low = smoothstep(1.62, 1.60, wp.y);
		c = mix(c, vec3(0.215, 0.085, 0.055) * (0.85 + 0.3 * h1), low);
		float belt = smoothstep(0.012, 0.0, abs(wp.y - 1.72) - 0.085); c = mix(c, vec3(0.50, 0.150, 0.038), belt);
		float belt2 = smoothstep(0.010, 0.0, abs(wp.y - 1.90) - 0.022); c = mix(c, vec3(0.50, 0.150, 0.038), belt2);
		// rivets, louvres
		vec2 cr = abs(f) - cell * 0.5 + 0.08; float rv = smoothstep(0.026, 0.014, length(cr));
		hgt += rv * 0.010; c *= 1.0 - 0.45 * smoothstep(0.045, 0.026, length(cr)) * (1.0 - rv);
		if (h1 < 0.09 && wp.y < 3.6) { float gl = step(0.5, fract(f.x * 14.0)) * step(abs(f.y), 0.30) * step(abs(f.x), 0.55); c *= 1.0 - gl * 0.78; hgt -= gl * 0.008; }
		// thirty years: yellow stains, streaks under the seams, chips
		c = mix(c, c * vec3(0.74, 0.66, 0.52), smoothstep(0.45, 1.0, w.r) * 0.60);
		float run = n3(vec3(wp.x * 2.3, wp.y * 0.16, wp.z * 2.3)); float top = smoothstep(-0.55, 0.5, f.y);
		c = mix(c, c * vec3(0.52, 0.40, 0.29), smoothstep(0.55, 0.76, run) * (0.35 + 0.65 * top) * 0.62 * (1.0 - roof * 0.7));
		float cv = w.g * 0.55 + w2.g * 0.45 + smoothstep(0.06, 0.0, e) * 0.13 + belt * 0.05;
		float chip = smoothstep(0.0, 0.025, cv - 0.90); float bare = smoothstep(0.0, 0.025, cv - 0.965);
		c = mix(c, vec3(0.060, 0.046, 0.037), chip * 0.9); c = mix(c, vec3(0.20, 0.19, 0.175), bare);
		c = mix(c, c * 0.75, w2.b * 0.35);
		c *= mix(0.42, 1.0, seam);
		c *= mix(0.55, 1.0, smoothstep(0.0, 1.2, wp.y));
		r = 0.44 + 0.22 * g; m = bare * 0.5;
	}
	NORMAL = bmp(normalize(NORMAL), VERTEX, hgt);
	ALBEDO = c; ROUGHNESS = r; METALLIC = m; SPECULAR = 0.45; EMISSION = em;
}
"
const BANNER := "shader_type spatial;
render_mode cull_disabled;
uniform sampler2D pic : source_color;
uniform vec4 col : source_color = vec4(0.5, 0.2, 0.1, 1.0);
uniform vec4 rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform float got = 1.0;
varying float sh;
void vertex() { float k = UV.y; float w = sin(UV.y * 5.0 - TIME * 1.1 + VERTEX.x * 3.0 + MODEL_MATRIX[3].z * 2.0); VERTEX.z += w * 0.05 * k; sh = cos(UV.y * 5.0 - TIME * 1.1 + VERTEX.x * 3.0 + MODEL_MATRIX[3].z * 2.0) * k; }
void fragment() {
	vec2 u = UV; float tail = 1.0 - 0.13 * (1.0 - abs(u.x - 0.5) * 2.0);
	if (u.y > tail) { discard; }
	float ed = min(min(u.x, 1.0 - u.x), min(u.y * 2.0, tail - u.y));
	vec3 c = mix(col.rgb * 0.55, col.rgb, smoothstep(0.0, 0.7, u.y));
	c = mix(vec3(0.85, 0.72, 0.42), c, smoothstep(0.035, 0.045, ed));
	c = mix(c, vec3(0.85, 0.72, 0.42), smoothstep(0.004, 0.0, abs(ed - 0.075)) * 0.7);
	vec2 p = (u - vec2(0.5, 0.36)) * vec2(1.0, 2.15) / 0.78 + 0.5;
	if (p.x > 0.0 && p.x < 1.0 && p.y > 0.0 && p.y < 1.0) { vec4 t = texture(pic, rect.xy + p * rect.zw); c = mix(c, t.rgb, t.a); }
	float weave = 0.93 + 0.07 * sin(u.x * 420.0) * sin(u.y * 900.0);
	c = mix(vec3(dot(c, vec3(0.33))) * 0.35, c, got);
	ALBEDO = c * weave * (0.85 + 0.25 * sh); ROUGHNESS = 0.92; BACKLIGHT = c * 0.25;
}
"
## Window glass: a faint reflection of the deck lights
const GLASS := "shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
varying vec2 u; void vertex() { u = UV; }
void fragment() { float s = smoothstep(0.02, 0.0, abs(fract(u.x * 1.7 + u.y * 0.6) - 0.5) - 0.12) * 0.035; ALBEDO = vec3(0.6, 0.8, 1.0); ALPHA = s + 0.02 + 0.06 * smoothstep(0.35, 0.0, u.y); }
"

static var _static: Array = []       # [hull mesh, wall mesh, floor mesh]
static var _codes := {}
var dusty: Node3D
var dusty_p := Vector3(2.0, 0, -4.2)
var dusty_a := 0.0
var dusty_stop := 0.0
var t := 0.0
var screens: Array = []
var hud: CockpitHud
var hud_vp: SubViewport
var hud_t := 0.0
var fans: Array = []
var avoid: Array = []                # places Dusty drives around


static func _m(code: String) -> ShaderMaterial:
	if not _codes.has(code):
		var s := ShaderStore.of(code)
		_codes[code] = s
	var m := ShaderMaterial.new()
	m.shader = _codes[code]
	m.set_shader_parameter("noise3", Looks.noise3())
	if code == WALLP:
		m.set_shader_parameter("wear_t", load("res://art/ui/wear.png"))
	return m


## The cross section of the hull from the floor on the right over the top to the left
static func _profile(k: float) -> Vector2:
	var a := lerpf(-0.18, PI + 0.18, k)
	var x := cos(a)
	var y := sin(a)
	var e := 1.0 / pow(pow(absf(x), 2.7) + pow(absf(y), 2.7), 1.0 / 2.7)
	return Vector2(x * e * HALF, maxf(0.0, 1.1 + y * e * 5.3))


static func build_static(step: int) -> bool:
	if _static.size() > step:
		return _static.size() >= 3
	match step:
		0: _static.append(_hull())
		1: _static.append(_walls())
		2: _static.append(_floor())
	return _static.size() >= 3


static func _walls() -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var id := PackedInt32Array()
	var nx := 40
	var nz := 10
	var s := 0.0
	var last := _profile(0.0)
	for i in nx + 1:
		var p := _profile(float(i) / nx)
		s += p.distance_to(last)
		last = p
		var q := _profile(minf(1.0, float(i) / nx + 0.01)) - _profile(maxf(0.0, float(i) / nx - 0.01))
		var nn := Vector3(-q.y, q.x, 0).normalized()
		if nn.dot(Vector3(-p.x, 2.0 - p.y, 0)) < 0.0:
			nn = -nn
		for j in nz + 1:
			v.append(Vector3(p.x, p.y, 3.0 - (LEN + 3.0) * j / nz))
			n.append(nn)
			uv.append(Vector2((LEN + 3.0) * j / nz, s))
	for i in nx:
		for j in nz:
			var o := i * (nz + 1) + j
			for tri: Array in [[o, o + 1, o + nz + 1], [o + 1, o + nz + 2, o + nz + 1]]:
				var a: Vector3 = v[tri[0]]
				if (v[tri[1]] - a).cross(v[tri[2]] - a).dot(n[tri[0]]) > 0.0:
					id.append_array(PackedInt32Array([tri[0], tri[2], tri[1]]))
				else:
					id.append_array(PackedInt32Array([tri[0], tri[1], tri[2]]))
	# the back wall around the window
	var pts := 48
	var base := v.size()
	for i in pts + 1:
		var p2 := _profile(float(i) / pts)
		var w := _win(float(i) / pts)
		for q3: Vector2 in [p2, w]:
			v.append(Vector3(q3.x, q3.y, -LEN))
			n.append(Vector3.BACK)
			uv.append(q3)
	for i in pts:
		var o2 := base + i * 2
		id.append_array(PackedInt32Array([o2, o2 + 1, o2 + 2, o2 + 1, o2 + 3, o2 + 2]))
	var b2 := v.size()
	for q4: Vector2 in [Vector2(-HALF, 0), Vector2(HALF, 0), Vector2(HALF, 1.25), Vector2(-HALF, 1.25)]:
		v.append(Vector3(q4.x, q4.y, -LEN + 0.02))
		n.append(Vector3.BACK)
		uv.append(q4)
	id.append_array(PackedInt32Array([b2, b2 + 2, b2 + 1, b2, b2 + 3, b2 + 2]))
	return Meadow._mesh(v, n, uv, PackedVector2Array(), _white(v.size()), id)


static func _white(k: int) -> PackedColorArray:
	var c := PackedColorArray()
	c.resize(k)
	c.fill(Color.WHITE)
	return c


## Edge of the panorama window
static func _win(k: float) -> Vector2:
	var a := lerpf(-0.18, PI + 0.18, k)
	var x := cos(a)
	var y := sin(a)
	var e := 1.0 / pow(pow(absf(x), 3.4) + pow(absf(y), 3.4), 1.0 / 3.4)
	return Vector2(x * e * 7.0, clampf(1.55 + y * e * 3.9, 1.25, 9.0))


static func _floor() -> ArrayMesh:
	var v := PackedVector3Array([Vector3(-9, 0, 3), Vector3(9, 0, 3), Vector3(9, 0, -LEN), Vector3(-9, 0, -LEN)])
	var uv := PackedVector2Array()
	for p in v:
		uv.append(Vector2(p.x, p.z))
	return Meadow._mesh(v, PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP]), uv, PackedVector2Array(), _white(4), PackedInt32Array([0, 2, 1, 0, 3, 2]))


static func _hull() -> ArrayMesh:
	var k := Suit.Kit.new()
	var G := Color("#b3ae9f")            # cream-grey enamel
	var D := Color("#3c3a37")
	# ribs with a strip of light inside
	for i in 7:
		var z := 0.6 - i * 3.1
		var a := []
		var b := []
		for j in 33:
			var p := _profile(j / 32.0)
			a.append(Vector3(p.x * 0.985, p.y * 0.985, z))
			b.append(Vector3(p.x * 0.952, p.y * 0.952, z + 0.10))
		k.add(Suit.hose(a, 0.20, 8), G, Suit.SHELL)
		k.add(Suit.hose(b.slice(3, 30), 0.022, 6), Color("#a88a5e"), Suit.GLOW)
		for sx: float in [-1.0, 1.0]:
			k.add(Suit.rbox(Vector3(0.30, 0.42, 0.30), 0.06, 3), D, Suit.SHELL, Suit.at(Vector3(sx * 8.05, 0.40, z)))
			k.add(Suit.rbox(Vector3(0.31, 0.05, 0.31), 0.02, 2), Suit.ORANGE, Suit.SHELL, Suit.at(Vector3(sx * 8.05, 0.72, z)))
	# window frame and bars
	var fr := []
	for i in 49:
		var w := _win(i / 48.0)
		fr.append(Vector3(w.x, w.y, -LEN + 0.05))
	fr.append(Vector3(-7.0, 1.25, -LEN + 0.05))
	k.add(Suit.hose(fr, 0.16, 10, 1.0, true), D, Suit.SHELL)
	for x: float in [-4.6, -1.6, 1.6, 4.6]:
		var top := 1.55 + 3.9 * pow(maxf(0.0, 1.0 - pow(absf(x) / 7.0, 3.4)), 1.0 / 3.4)
		k.add(Suit.hose([Vector3(x, 1.2, -LEN + 0.05), Vector3(x * 0.985, top, -LEN + 0.05)], 0.085, 8), G, Suit.SHELL)
		for q in 5:
			k.add(Suit.ball(0.028, 8, 5), Suit.GOLD, Suit.METAL, Suit.at(Vector3(x, 1.7 + q * 0.75, -LEN + 0.14)))
	# the bridge under the window: desks with lit keys
	for i in 7:
		var x2 := (i - 3) * 1.9
		var tr := Suit.at(Vector3(x2, 0.0, -LEN + 1.5 + absf(x2) * 0.10), Vector3(0, -x2 * 0.05, 0))
		k.add(Suit.rbox(Vector3(0.86, 0.42, 0.34), 0.08, 3), Color("#c0bbac"), Suit.SHELL, tr * Suit.at(Vector3(0, 0.42, 0)))
		k.add(Suit.rbox(Vector3(0.865, 0.05, 0.345), 0.02, 2), Retro.RED, Suit.SHELL, tr * Suit.at(Vector3(0, 0.10, 0)))
		k.add(Suit.rbox(Vector3(0.82, 0.03, 0.30), 0.02, 2), D, Suit.RUBBER, tr * Suit.at(Vector3(0, 0.88, 0.05), Vector3(0.35, 0, 0)))
		for q in 16:
			k.add(Suit.rbox(Vector3(0.028, 0.012, 0.022), 0.006, 1), [Color("#c2923a"), Color("#64884e"), Color("#3f8a84"), Color("#b03a2c"), Retro.KEY][(q * 7 + i * 3) % 5], Suit.PLASTIC, tr * Suit.at(Vector3(-0.66 + (q % 8) * 0.19, 0.93 - (q / 8) * 0.075, 0.03 + (q / 8) * 0.19), Vector3(0.35, 0, 0)))
		k.add(Suit.rbox(Vector3(0.56, 0.28, 0.03), 0.05, 3), Color("#c0bbac"), Suit.SHELL, tr * Suit.at(Vector3(0, 1.22, -0.26), Vector3(-0.12, 0, 0)))
		k.add(Suit.rbox(Vector3(0.48, 0.20, 0.012), 0.012, 2), Color("#33482a") if i % 2 == 0 else Color("#5c4220"), Suit.GLOW, tr * Suit.at(Vector3(0, 1.22, -0.245), Vector3(-0.12, 0, 0)))
	# crates, barrels, gas bottles along the walls
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	for sx: float in [-1.0, 1.0]:
		for i in 9:
			var z2 := -1.2 - i * 1.95 + rng.randf_range(-0.3, 0.3)
			var x3 := sx * rng.randf_range(6.95, 7.35)
			match (i + (0 if sx > 0.0 else 4)) % 4:
				0, 2:
					for q in rng.randi_range(1, 3):
						var h := rng.randf_range(0.28, 0.42)
						var c: Color = [Color("#8c7440"), Color("#5f6a50"), Color("#a7a497"), Color("#a2452a")][rng.randi() % 4]
						var tr2 := Suit.at(Vector3(x3 + rng.randf_range(-0.1, 0.1), h + q * 0.72, z2 + rng.randf_range(-0.1, 0.1)), Vector3(0, rng.randf_range(-0.3, 0.3), 0))
						k.add(Suit.rbox(Vector3(0.46, h, 0.40), 0.05, 3), c, Suit.SHELL, tr2)
						for s2: float in [-0.28, 0.28]:
							k.add(Suit.rbox(Vector3(0.035, h + 0.012, 0.412), 0.02, 2), D, Suit.RUBBER, tr2 * Suit.at(Vector3(s2, 0, 0)))
						k.add(Suit.rbox(Vector3(0.10, 0.03, 0.415), 0.02, 2), Suit.GOLD, Suit.METAL, tr2)
				1:
					for q in 3:
						k.add(Suit.turned([Vector2(0.001, 1.02), Vector2(0.24, 1.0), Vector2(0.28, 0.96), Vector2(0.28, 0.70), Vector2(0.30, 0.68), Vector2(0.30, 0.64), Vector2(0.28, 0.62), Vector2(0.28, 0.34), Vector2(0.30, 0.32), Vector2(0.30, 0.28), Vector2(0.28, 0.26), Vector2(0.28, 0.02), Vector2(0.001, 0.0)], 20), [Retro.SLATE, Retro.ORANGE, Color("#a7a497")][q], Suit.SHELL, Suit.at(Vector3(x3 + (q % 2) * 0.3 * -sx, 0, z2 - 0.5 + q * 0.55)))
				3:
					for q in 4:
						k.add(Suit.turned([Vector2(0.001, 1.52), Vector2(0.04, 1.50), Vector2(0.05, 1.40), Vector2(0.10, 1.34), Vector2(0.13, 1.22), Vector2(0.13, 0.02), Vector2(0.001, 0.0)], 16), [Retro.RED, Retro.ENAMEL, Color("#5f7346"), Retro.ENAMEL][q], Suit.SHELL, Suit.at(Vector3(sx * 7.55, 0, z2 - 0.5 + q * 0.3)))
					k.add(Suit.hose([Vector3(sx * 7.42, 1.0, z2 - 0.7), Vector3(sx * 7.42, 1.0, z2 + 0.6)], 0.03, 6), D, Suit.RUBBER)
		# pipes and cables
		for q in 4:
			var pa := []
			for i in 12:
				var pr := _profile(0.115 + q * 0.018)
				pa.append(Vector3(sx * pr.x * 0.965, pr.y + sin(i * 1.3 + q) * 0.02, 2.0 - i * 1.9))
			k.add(Suit.hose(pa, [0.075, 0.05, 0.05, 0.035][q], 8), [Retro.RED, Color("#a7a497"), Color("#a37f30"), D][q], Suit.SHELL if q != 3 else Suit.RUBBER)
	# lamps from the ceiling
	for i in 4:
		for sx2: float in [-1.0, 1.0]:
			var lp := Vector3(sx2 * 2.9, 5.25, -2.2 - i * 4.4)
			k.add(Suit.hose([lp + Vector3(0, 0.9, 0), lp + Vector3(0, 0.12, 0)], 0.02, 5), D, Suit.RUBBER)
			k.add(Suit.turned([Vector2(0.05, 0.16), Vector2(0.10, 0.12), Vector2(0.42, -0.05), Vector2(0.44, -0.10), Vector2(0.38, -0.09)], 26), Retro.ORANGE, Suit.SHELL, Suit.at(lp))
			k.add(Suit.ball(0.30, 16, 10), Color("#d8b888"), Suit.GLOW, Suit.at(lp + Vector3(0, -0.07, 0), Vector3.ZERO, Vector3(1, 0.25, 1)))
	# the great lamp: three rings of brass with globes of milk glass
	var lc := Vector3(0, 4.60, -10.6)
	k.add(Suit.hose([lc + Vector3(0, 1.9, 0), lc + Vector3(0, 0.1, 0)], 0.035, 8), Suit.GOLD, Suit.METAL)
	k.add(Suit.turned([Vector2(0.001, 0.30), Vector2(0.10, 0.28), Vector2(0.20, 0.12), Vector2(0.24, 0.0), Vector2(0.16, -0.12), Vector2(0.001, -0.16)], 22), Suit.GOLD, Suit.METAL, Suit.at(lc))
	for q: Array in [[0.85, -0.12, 8], [1.55, 0.10, 14], [2.25, 0.34, 20]]:
		var rp := []
		for i in 48:
			var a := TAU * i / 48.0
			rp.append(lc + Vector3(cos(a) * float(q[0]), float(q[1]), sin(a) * float(q[0])))
		k.add(Suit.hose(rp, 0.030, 8, 1.0, true), Suit.GOLD, Suit.METAL)
		for i in int(q[2]):
			var a := TAU * i / float(q[2])
			var gp := lc + Vector3(cos(a) * float(q[0]), float(q[1]) - 0.13, sin(a) * float(q[0]))
			k.add(Suit.turned([Vector2(0.03, 0.10), Vector2(0.055, 0.06), Vector2(0.06, 0.03)], 10), Suit.GOLD, Suit.METAL, Suit.at(gp))
			k.add(Suit.ball(0.095, 12, 8), Color("#d6b27c"), Suit.GLOW, Suit.at(gp))
	for i in 6:
		var a := TAU * i / 6.0
		k.add(Suit.hose([lc, lc + Vector3(cos(a) * 0.85, -0.12, sin(a) * 0.85), lc + Vector3(cos(a) * 1.55, 0.10, sin(a) * 1.55), lc + Vector3(cos(a) * 2.25, 0.34, sin(a) * 2.25)], 0.018, 6), Suit.GOLD, Suit.METAL)
	# Big Kevin: what a cactus becomes with a lamp of its own
	var kp := Vector3(-6.2, 0, -2.6)
	k.add(Suit.turned([Vector2(0.36, 0.52), Vector2(0.42, 0.52), Vector2(0.40, 0.40), Vector2(0.32, 0.0), Vector2(0.001, 0.0)], 24), Color("#b5482a"), Suit.SHELL, Suit.at(kp))
	k.add(Suit.ball(0.36, 18, 8), Color("#3a2c20"), Suit.FABRIC, Suit.at(kp + Vector3(0, 0.46, 0), Vector3.ZERO, Vector3(1, 0.2, 1)))
	for c: Array in [[Vector3(0, 0.5, 0), 0.22, 1.35], [Vector3(0.36, 1.05, 0), 0.13, 0.62], [Vector3(-0.33, 0.85, 0.05), 0.12, 0.70]]:
		var o: Vector3 = kp + (c[0] as Vector3)
		var r: float = c[1]
		var hh: float = c[2]
		k.add(Suit.turned([Vector2(0.001, hh), Vector2(r * 0.6, hh * 0.97), Vector2(r * 0.95, hh * 0.85), Vector2(r, hh * 0.5), Vector2(r * 0.85, 0.0)], 16), Color("#3f7a3a"), Suit.FABRIC, Suit.at(o))
		for i in 10:
			var g := TAU * i / 10.0
			k.add(Suit.hose([o + Vector3(cos(g) * r * 0.86, 0.02, sin(g) * r * 0.86), o + Vector3(cos(g) * r * 1.03, hh * 0.5, sin(g) * r * 1.03), o + Vector3(cos(g) * r * 0.9, hh * 0.88, sin(g) * r * 0.9)], 0.018, 5), Color("#6aa85a"), Suit.FABRIC)
	k.add(Suit.hose([kp + Vector3(0.15, 1.05, 0), kp + Vector3(0.36, 1.05, 0)], 0.10, 8), Color("#3f7a3a"), Suit.FABRIC)
	k.add(Suit.hose([kp + Vector3(-0.15, 0.86, 0.02), kp + Vector3(-0.33, 0.88, 0.05)], 0.09, 8), Color("#3f7a3a"), Suit.FABRIC)
	k.add(Suit.ball(0.07, 10, 8), Color("#c9788a"), Suit.SHELL, Suit.at(kp + Vector3(0.02, 1.90, 0)))
	return k.mesh()


func _ready() -> void:
	var t0 := Time.get_ticks_usec()
	_furnish()
	Prof.took("hall", t0)


func _furnish() -> void:
	for i in 3:
		build_static(i)
	var mat := Suit.make_mat()
	mat.set_shader_parameter("indoor", 0.45)
	mat.set_shader_parameter("wsize", 2.6)
	_mi(_static[0], mat)
	var w := _mi(_static[1], _m(WALLP))
	w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	var fm := _m(WALLP)
	fm.set_shader_parameter("floor_k", 1.0)
	_mi(_static[2], fm)
	var gq := PlaneMesh.new()
	gq.orientation = PlaneMesh.FACE_Z
	gq.size = Vector2(14.0, 4.6)
	var gl := _mi(gq, _m(GLASS))
	gl.position = Vector3(0, 3.4, -LEN - 0.02)
	gl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_banners()
	_screens()
	_dusty()
	_photo_board()
	_mosaic()
	# light: the Sun through the window, warm lamps, a cool sky light
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("#ffdcae")
	sun.light_energy = 1.10
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 34.0
	sun.basis = Basis.looking_at(Vector3(-0.32, -0.46, 0.83).normalized(), Vector3.UP)
	add_child(sun)
	var key := DirectionalLight3D.new()
	key.light_color = Color("#fff0dc")
	key.light_energy = 1.5
	key.basis = Basis.looking_at(Vector3(0.35, -0.75, -0.55).normalized(), Vector3.UP)
	add_child(key)
	for i in 3:
		var o := OmniLight3D.new()
		o.position = Vector3([-2.9, 2.9, 0.0][i], 4.2, [-3.0, -8.0, -13.5][i])
		o.light_color = Color("#ffdcae")
		o.light_energy = 1.3
		o.omni_range = 9.0
		add_child(o)


func _mi(m: Mesh, mt: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = m
	n.material_override = mt
	add_child(n)
	return n


## A pad for one creature: the ring shines in the colour of its element
static var _pads := {}               # colour -> mesh (one for all creatures of an element)


static func pad(col: Color, r: float) -> MeshInstance3D:
	var id := col.to_html(false)
	if not _pads.has(id):
		_pads[id] = [_pad_mesh(col), Suit.make_mat()]
		(_pads[id][1] as ShaderMaterial).set_shader_parameter("indoor", 0.35)
	var n := MeshInstance3D.new()
	n.mesh = _pads[id][0]
	n.material_override = _pads[id][1]
	n.scale = Vector3.ONE * r
	return n


static func _pad_mesh(col: Color) -> ArrayMesh:
	var k := Suit.Kit.new()
	k.add(Suit.turned([Vector2(0.001, 0.10), Vector2(0.80, 0.10), Vector2(0.84, 0.085), Vector2(0.98, 0.06), Vector2(1.04, 0.0)], 40), Color("#b3ae9f"), Suit.SHELL)
	k.add(CMesh.ring(0.86, 0.93, 48), Color(col.r * 0.62, col.g * 0.62, col.b * 0.62), Suit.GLOW, Suit.at(Vector3(0, 0.082, 0), Vector3.ZERO, Vector3(1, 0.35, 1)))
	for i in 6:
		var a := TAU * i / 6.0
		k.add(Suit.rbox(Vector3(0.10, 0.03, 0.05), 0.02, 2), Suit.GOLD, Suit.METAL, Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a) * 1.0, 0.04, sin(a) * 1.0)))
	k.add(CMesh.ring(0.44, 0.47, 40), Retro.RED, Suit.SHELL, Suit.at(Vector3(0, 0.10, 0), Vector3.ZERO, Vector3(1, 0.3, 1)))
	return k.mesh()


## The mosaic on the right wall, in a frame of brass (the title page shows it from close up)
func _mosaic() -> void:
	var q := PlaneMesh.new()
	q.orientation = PlaneMesh.FACE_Z
	q.size = Vector2(6.6, 3.0)
	var n := _mi(q, Mosaic.wall_mat())
	n.position = Vector3(6.95, 3.10, -10.9)
	n.rotation.y = -1.18
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var k := Suit.Kit.new()
	for e: Array in [[Vector3(0, 1.56, 0), Vector3(3.40, 0.07, 0.07)], [Vector3(0, -1.56, 0), Vector3(3.40, 0.07, 0.07)], [Vector3(-3.36, 0, 0), Vector3(0.07, 1.62, 0.07)], [Vector3(3.36, 0, 0), Vector3(0.07, 1.62, 0.07)]]:
		k.add(Suit.rbox(e[1], 0.03, 2), Suit.GOLD, Suit.METAL, Suit.at(e[0]))
	k.add(Suit.rbox(Vector3(3.40, 1.60, 0.03), 0.02, 1), Suit.DARK, Suit.RUBBER, Suit.at(Vector3(0, 0, -0.06)))
	var f := MeshInstance3D.new()
	f.mesh = k.mesh()
	f.material_override = Suit.make_mat()
	(f.material_override as ShaderMaterial).set_shader_parameter("indoor", 0.45)
	f.transform = n.transform
	add_child(f)


func _banners() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(Cockpit.ATLAS)
	vp.disable_3d = true
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	var art := CockpitPanels.new()
	art.only_patches = true
	art.size = Cockpit.ATLAS
	vp.add_child(art)
	for i in 8:
		var q := PlaneMesh.new()
		q.orientation = PlaneMesh.FACE_Z
		q.size = Vector2(1.0, 2.15)
		q.subdivide_depth = 14
		q.subdivide_width = 2
		var m := _m(BANNER)
		m.set_shader_parameter("pic", vp.get_texture())
		m.set_shader_parameter("rect", Vector4(i * 200.0 / Cockpit.ATLAS.x, 1040.0 / Cockpit.ATLAS.y, 200.0 / Cockpit.ATLAS.x, 200.0 / Cockpit.ATLAS.y))
		m.set_shader_parameter("col", Color("#8c2a1f").lerp(Color(Game.planet(i)["color"]).darkened(0.4), 0.14))
		m.set_shader_parameter("got", 1.0 if Game.conquered >= i else 0.0)
		var b := _mi(q, m)
		# (the right wall belongs to the mosaic: only two banners before it)
		var sx := 1.0 if i in [1, 3] else -1.0
		var row: int = {0: 0, 2: 1, 4: 2, 5: 3, 6: 4, 7: 5, 1: 0, 3: 1}[i]
		b.position = Vector3(sx * 6.75, 3.65, (-2.2 - row * 2.35) if sx < 0.0 else (-1.6 - row * 2.35))
		b.rotation.y = -sx * 0.62
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var rod := WorldProps.part(self, WorldProps.cyl(0.03, 0.03, 1.2, 8), WorldProps.std(Retro.BRASS, 0.4, 0.6), b.position + Vector3(0, 1.09, 0), Vector3(0, b.rotation.y, PI * 0.5))
		rod.rotation = Vector3(0, b.rotation.y, PI * 0.5)


## Two big screens on the side walls: what flies around, where it goes next
func _screens() -> void:
	hud_vp = SubViewport.new()
	hud_vp.size = Vector2i(1640, 516)
	hud_vp.disable_3d = true
	hud_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(hud_vp)
	hud = CockpitHud.new()
	hud.size = Vector2(hud_vp.size)
	hud_vp.add_child(hud)
	var nx := clampi(Game.conquered + 1, 1, Game.SUN)
	var np := Game.planet(nx)
	hud.d = {"phase": "ground", "planet": "", "range": 900, "near": Game.units.size(), "blips": [[Vector2(0.4, -0.5), Color("#5fd4f4"), "site"], [Vector2(-0.6, 0.1), Color("#ffb14a"), "a"], [Vector2(0.2, 0.65), Color("#62e08f"), "a"]],
		"dest_name": str(np["name"]), "dest_kind": str(np.get("kind", "")), "dest_nr": "NEXT"}
	hud.show_planet(str(np["id"]))
	for i in 2:
		var sm := Cockpit._sm(Cockpit.SCREEN)
		sm.set_shader_parameter("pic", hud_vp.get_texture())
		sm.set_shader_parameter("rect", Vector4((800.0 + i * 420.0) / 1640.0, 0, 420.0 / 1640.0, 420.0 / 516.0))
		sm.set_shader_parameter("px", Vector2(420, 420))
		sm.set_shader_parameter("round_", 1.0 - i)
		var q := PlaneMesh.new()
		q.orientation = PlaneMesh.FACE_Z
		q.size = Vector2(1.9, 1.9)
		var n := _mi(q, sm)
		var sx := -1.0 if i == 0 else 1.0
		n.position = Vector3(sx * 7.2, 2.55, -17.0)
		n.rotation.y = -sx * 0.75
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _dusty() -> void:
	dusty = Node3D.new()
	add_child(dusty)
	var k := Suit.Kit.new()
	k.add(Suit.turned([Vector2(0.001, 0.17), Vector2(0.14, 0.165), Vector2(0.23, 0.13), Vector2(0.27, 0.07), Vector2(0.27, 0.03), Vector2(0.22, 0.02)], 28), Suit.HARD, Suit.SHELL)
	k.add(Suit.turned([Vector2(0.272, 0.075), Vector2(0.282, 0.07), Vector2(0.282, 0.035), Vector2(0.272, 0.03)], 28), Suit.ORANGE, Suit.SHELL)
	k.add(Suit.ball(0.07, 16, 10), Color("#262422"), Suit.SHELL, Suit.at(Vector3(0, 0.17, 0.10)))
	k.add(Suit.ball(0.030, 12, 8), Color("#d98a3a"), Suit.GLOW, Suit.at(Vector3(0, 0.185, 0.155)))
	k.add(Suit.hose([Vector3(-0.1, 0.15, -0.12), Vector3(-0.12, 0.40, -0.15)], 0.007, 5), Suit.GREY, Suit.METAL)
	k.add(Suit.ball(0.016, 8, 6), Color("#c03a26"), Suit.GLOW, Suit.at(Vector3(-0.12, 0.41, -0.15)))
	k.add(Suit.turned([Vector2(0.001, 0.20), Vector2(0.01, 0.17), Vector2(0.055, 0.0)], 16), Color("#a83a2e"), Suit.SHELL, Suit.at(Vector3(0.04, 0.165, -0.06), Vector3(-0.15, 0, -0.2)))
	k.add(Suit.ball(0.02, 8, 6), Color("#dcc57e"), Suit.FABRIC, Suit.at(Vector3(0.078, 0.36, -0.09)))
	var m := Suit.make_mat()
	m.set_shader_parameter("indoor", 0.4)
	var n := MeshInstance3D.new()
	n.mesh = k.mesh()
	n.material_override = m
	dusty.add_child(n)
	for sx: float in [-1.0, 1.0]:
		var br := WorldProps.part(dusty, WorldProps.cyl(0.10, 0.12, 0.03, 12), WorldProps.std(Color("#b98a2c"), 0.9), Vector3(sx * 0.2, 0.03, 0.18))
		fans.append(br)


var shoot: Array = []            # photos still to be taken: [picture on the board, species]
var camera: AnimalPhoto

## A cork board on wheels: polaroids of the last animals you met, a map of thoughts in red string
func _photo_board() -> void:
	var b := Node3D.new()
	b.position = Vector3(-5.2, 0, -12.6)
	b.rotation.y = 0.52
	add_child(b)
	var k := Suit.Kit.new()
	for q: Array in [[Vector3(0, 2.58, 0), Vector3(1.36, 0.05, 0.05)], [Vector3(0, 0.92, 0), Vector3(1.36, 0.05, 0.05)], [Vector3(-1.33, 1.75, 0), Vector3(0.05, 0.86, 0.05)], [Vector3(1.33, 1.75, 0), Vector3(0.05, 0.86, 0.05)]]:
		k.add(Suit.rbox(q[1], 0.02, 2), Color("#7a5232"), Suit.SHELL, Suit.at(q[0]))
	k.add(Suit.rbox(Vector3(1.30, 0.80, 0.02), 0.01, 1), Color("#a97a4a"), Suit.FABRIC, Suit.at(Vector3(0, 1.75, 0)))
	for sx: float in [-1.0, 1.0]:
		k.add(Suit.rbox(Vector3(0.035, 0.48, 0.035), 0.015, 2), Suit.GREY, Suit.METAL, Suit.at(Vector3(sx * 1.33, 0.50, 0)))
		k.add(Suit.rbox(Vector3(0.035, 0.035, 0.36), 0.015, 2), Suit.GREY, Suit.METAL, Suit.at(Vector3(sx * 1.33, 0.12, 0)))
		for z: float in [-0.32, 0.32]:
			k.add(Suit.ball(0.06, 12, 8), Suit.DARK, Suit.RUBBER, Suit.at(Vector3(sx * 1.33, 0.06, z)))
	var last: Array = []
	for i in range(Game.PLANETS.size() - 1, -1, -1):
		var pid := str(Game.PLANETS[i]["id"])
		var f: Array = Game.dev_state(pid)["found"] if Game.can_develop(i) else []
		for q in range(f.size() - 1, -1, -1):
			var key := str(f[q])
			if key.begins_with("animal:") and last.size() < 7 and Biomes.species(key.substr(7)).has("name"):
				last.append([key.substr(7), i])
				if last.size() % 3 == 0:
					break                    # (not all from one planet)
	camera = AnimalPhoto.new()
	add_child(camera)
	var at := [Vector2(-0.92, 2.18), Vector2(-0.34, 2.25), Vector2(0.28, 2.16), Vector2(0.92, 2.24), Vector2(-0.70, 1.42), Vector2(0.02, 1.36), Vector2(0.72, 1.44)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var pins: Array = []
	for i in last.size():
		var card := Node3D.new()
		card.position = Vector3((at[i] as Vector2).x, (at[i] as Vector2).y - 0.12, 0.034 + i * 0.001)
		card.rotation.z = rng.randf_range(-0.12, 0.12)
		b.add_child(card)
		WorldProps.part(card, WorldProps.box(Vector3(0.50, 0.56, 0.006)), WorldProps.std(Color("#efe9da"), 0.8), Vector3.ZERO)
		var col := Color(Game.PLANETS[int(last[i][1])]["color"]).darkened(0.25)
		WorldProps.part(card, WorldProps.box(Vector3(0.44, 0.38, 0.002)), WorldProps.std(col, 0.6), Vector3(0, 0.055, 0.0045))
		var pic := MeshInstance3D.new()
		var pq := QuadMesh.new()
		pq.size = Vector2(0.44, 0.36)
		pic.mesh = pq
		pic.position = Vector3(0, 0.055, 0.0075)
		pic.visible = false
		card.add_child(pic)
		shoot.append([pic, str(last[i][0])])
		var nm := Label3D.new()
		nm.text = str(Biomes.species(str(last[i][0]))["name"])
		nm.font = UI.font()
		nm.font_size = 40
		nm.pixel_size = 0.0011
		nm.modulate = Color("#2b3140")
		nm.outline_size = 0
		nm.position = Vector3(0, -0.205, 0.006)
		card.add_child(nm)
		pins.append(Vector3((at[i] as Vector2).x, (at[i] as Vector2).y + 0.13, 0.06))
	for i in pins.size():
		k.add(Suit.ball(0.022, 10, 8), Color("#d8342a"), Suit.SHELL, Suit.at(pins[i]))
		if i > 0 and i != 4:
			var m := ((pins[i - 1] as Vector3) + (pins[i] as Vector3)) * 0.5 + Vector3(0, -0.05, 0.01)
			k.add(Suit.hose([pins[i - 1], m, pins[i]], 0.0045, 5), Color("#c4281c"), Suit.FABRIC)
	if pins.size() > 5:
		k.add(Suit.hose([pins[2], (pins[2] as Vector3).lerp(pins[5], 0.5) + Vector3(0, 0, 0.012), pins[5]], 0.0045, 5), Color("#c4281c"), Suit.FABRIC)
	k.add(Suit.rbox(Vector3(0.17, 0.12, 0.004), 0.003, 1), Color("#dcc57e"), Suit.FABRIC, Suit.at(Vector3(1.10, 1.12, 0.03), Vector3(0, 0, -0.12)))
	var fm := MeshInstance3D.new()
	fm.mesh = k.mesh()
	var mt := Suit.make_mat()
	mt.set_shader_parameter("indoor", 0.45)
	fm.material_override = mt
	b.add_child(fm)
	for q: Array in [["who I met out there" if not last.is_empty() else "nobody met yet - go and look!", Vector3(-0.55 if not last.is_empty() else 0.0, 1.02, 0.03), 0.0018, Color("#3a2413")], ["feed\nKevin!", Vector3(1.10, 1.12, 0.037), 0.0015, Color("#3a2c10")]]:
		var l := Label3D.new()
		l.text = q[0]
		l.font = UI.bold_font()
		l.font_size = 48
		l.pixel_size = q[2]
		l.modulate = q[3]
		l.outline_size = 0
		l.position = q[1]
		l.rotation.z = -0.12 if str(q[0]).begins_with("feed") else 0.03
		b.add_child(l)


## One photo every few frames
func _develop() -> void:
	if shoot.is_empty() or int(t * 60.0) % 6 != 0:
		return
	var q: Array = shoot.pop_front()
	# (Dec 27: the finished picture. This wall still built every animal anew, with its fur, half a second
	# each - just while you were cracking the pod)
	var tex := AnimalPhoto.kept(q[1])
	if tex == null:
		camera._shoot(q[1])
		tex = (camera.shots[q[1]] as SubViewport).get_texture()
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.4
	(q[0] as MeshInstance3D).material_override = m
	(q[0] as MeshInstance3D).visible = true


func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	_develop()
	t += delta
	hud_t -= delta
	if hud_t <= 0.0:
		hud_t = 0.12
		hud.t = t
		hud.queue_redraw()
		hud_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	# Dusty: straight on, a bend, a stop to look at somebody
	dusty_stop -= delta
	if dusty_stop <= 0.0:
		var f := Vector3(sin(dusty_a), 0, cos(dusty_a))
		var nxt := dusty_p + f * delta * 0.55
		var turn := sin(t * 0.37) * 0.5 + sin(t * 0.91) * 0.3
		if absf(nxt.x) > 5.9 or nxt.z > -1.9 or nxt.z < -15.0:
			turn = 2.2
		for a: Vector3 in avoid:
			if nxt.distance_to(a) < 1.25:
				turn = 2.4
				if randf() < delta * 0.5:
					dusty_stop = randf_range(1.0, 2.4)
				nxt = dusty_p + (dusty_p - a).normalized() * delta * 0.2
		dusty_a += turn * delta
		dusty_p = nxt
	dusty.position = dusty_p
	dusty.rotation.y = dusty_a + (sin(t * 5.0) * 0.12 if dusty_stop > 0.0 else 0.0)
	for i in fans.size():
		(fans[i] as Node3D).rotate_y(delta * (9.0 if i == 0 else -9.0))
