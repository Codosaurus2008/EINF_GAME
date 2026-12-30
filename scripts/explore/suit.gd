class_name Suit
extends Node3D
## The explorer's body: a space suit built from many small parts (quilted fabric, hard shells,
## bellows at the joints, hoses, belt with pouches, life-support backpack with a glowing core,
## helmet with a gold mirror visor and lamps, gloves with five bending fingers).
## Everything that moves together is ONE mesh, so the whole body costs about 20 draw calls.
## Axes: +y up, +z forward, the right side is -x (that is how the explorer's basis is built).
## Also here: the walk cycle (the feet stay on the ground: the hips sink as far as the legs
## need) and the first person arms.

const FABRIC := 1.0
const HULL := 0.88                # enamelled plates with rivets (big things only)
const SHELL := 0.8
const RUBBER := 0.6
const METAL := 0.4
const PLASTIC := 0.28            # a coloured cap, a little light behind it
const GLOW := 0.2
const CORE := 0.1             # the tube on the backpack: shows your health

# (Dec 24: the look of the eighties, see Retro)
const WHITE := Color("#b8b2a0")         # canvas
const HARD := Color("#cbc7b9")          # off-white enamel
const ORANGE := Color("#c4572a")
const DARK := Color("#3a3b3a")
const GREY := Color("#8c8e89")
const GOLD := Color("#b28d4d")          # brass
const TEAL := Color("#9c7440")          # the light of a small bulb (it shines 2.6 times brighter)

const L_THIGH := 0.21
const L_SHIN := 0.20
const L_LEG := 0.44

const SHADER := "shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler3D noise3 : repeat_enable, filter_linear;
uniform float curl = 0.35;
uniform float curl_i = 0.2;
uniform float curl_t = 0.25;
uniform float wet = 0.0;
uniform vec3 stretch = vec3(1.0);
uniform float health = 1.0;
uniform vec4 soil : source_color = vec4(0.25, 0.2, 0.15, 0.0);
uniform float indoor = 0.0;
uniform float wear = 1.0;          // thirty years in service: chips, scratches, stains
uniform float wsize = 1.0;         // how big the thing is that wears (1 = you)
uniform vec4 scorch = vec4(0.0);   // where the heat came from, how much
varying vec3 lp;
varying vec3 ln;
varying float finger;
vec3 lin(vec3 c) { return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c)); }
void vertex() {
	// fingers: CUSTOM0 = knuckle (xyz) + distance along the finger; UV2 = kind, length
	lp = VERTEX * stretch;
	ln = NORMAL;
	finger = 0.0;
	if (UV2.x > 0.5) {
		float s = CUSTOM0.w;
		vec3 k0 = CUSTOM0.xyz;
		float len = UV2.y;
		float side = sign(UV2.x > 10.0 ? -1.0 : 1.0);
		float kind = UV2.x > 10.0 ? UV2.x - 10.0 : UV2.x;
		float c = kind > 1.5 ? (kind > 2.5 ? curl_t : curl_i) : curl;
		vec3 p = VERTEX - k0;
		vec3 n = NORMAL;
		float js[3] = float[3](0.68, 0.38, 0.0);
		for (int i = 0; i < 3; i++) {
			float at = js[i] * len;
			float a = c * (i == 2 ? 1.0 : 1.15) * smoothstep(at - 0.006, at + 0.006, s) * side;
			if (kind > 2.5 && i == 2) { a *= 0.4; }
			float cs = cos(a); float sn = sin(a);
			p.y += at;
			p = vec3(p.x * cs - p.y * sn, p.x * sn + p.y * cs, p.z);
			p.y -= at;
			n = vec3(n.x * cs - n.y * sn, n.x * sn + n.y * cs, n.z);
		}
		VERTEX = p + k0;
		NORMAL = n;
		finger = 1.0;
	}
}
float n3(vec3 p) { return texture(noise3, p).r; }
vec3 bump(vec3 n, vec3 v, float h, float k) {
	vec3 dx = dFdx(v); vec3 dy = dFdy(v);
	float hx = dFdx(h); float hy = dFdy(h);
	vec3 r1 = cross(dy, n); vec3 r2 = cross(n, dx);
	float det = dot(dx, r1);
	vec3 g = sign(det) * (hx * r1 + hy * r2);
	return normalize(abs(det) * n - k * g + n * 1e-7);
}
void fragment() {
	vec3 c = lin(COLOR.rgb);
	float id = COLOR.a;
	float r = 0.7; float m = 0.0; float h = 0.0; float k = 0.0;
	float d = n3(lp * 5.0);
	float fw = length(fwidth(lp)) + 1e-5;
	if (id > 0.94) {
		// quilted fabric: soft folds, a fine weave you only see up close
		float f = n3(lp * vec3(3.0, 11.0, 3.0));
		h = f * 0.006;
		k = 1.0;
		float w = clamp(1.0 - fw * 2200.0, 0.0, 1.0);
		h += (sin(lp.y * 2600.0) * sin((lp.x + lp.z) * 2600.0)) * 0.00016 * w;
		r = 0.88;
		c *= mix(0.78, 1.06, f);
		c *= 0.92 + 0.08 * sin(lp.y * 2600.0) * w;
		// stains: grey from the ground, yellow from the years
		float s1 = n3(lp * 1.7 + 0.31); float s2 = n3(lp * 6.3 + 0.7);
		c = mix(c, c * vec3(0.66, 0.60, 0.50), smoothstep(0.52, 0.74, s1 * 0.65 + s2 * 0.35) * 0.62 * wear);
	} else if (id > 0.7) {
		// ENAMEL ON METAL
		vec3 q = lp / wsize;
		float a = n3(q * 1.15 + 0.17); float b = n3(q * 4.3 + 0.53); float e = n3(q * 15.0 + 0.29);
		// where a hand, a boot or a tool always touches: the edges (the surface turns quickly there)
		vec3 nn = normalize(NORMAL);
		float cur = length(fwidth(nn)) / (fw / wsize);
		float edge = smoothstep(45.0, 150.0, cur) * smoothstep(0.012, 0.003, fw / wsize);
		float seam = 0.0;
		if (id > 0.84) {
			// the hull: plates with rivets, rings across and staggered seams along it
			float zc = lp.z / 0.34 + 0.5;
			float ro = floor(zc);
			float dz = (0.5 - abs(fract(zc) - 0.5)) * 0.34;
			float an = atan(lp.x, lp.y) / 0.7854 + 0.5 * mod(ro, 2.0);
			float ra = max(length(lp.xy), 0.2);
			float da = (0.5 - abs(fract(an) - 0.5)) * 0.7854 * ra;
			float s0 = min(dz, da);
			float hv = fract(sin(ro * 12.9 + floor(an) * 78.2) * 43758.5);
			c *= 0.92 + 0.15 * hv;
			vec2 r1 = vec2(dz - 0.022, (fract(an * 0.7854 * 14.0) - 0.5) / 14.0 * ra);
			vec2 r2 = vec2(da - 0.022, (fract(lp.z * 15.0) - 0.5) / 15.0);
			float rv = min(length(r1), length(r2));
			float near = smoothstep(0.010, 0.004, fw);
			h += (smoothstep(0.0075, 0.003, rv) * 0.003 - smoothstep(0.005, 0.001, s0) * 0.003) * near;
			c *= 1.0 - (0.62 * smoothstep(0.005 + fw, 0.0015, s0) + 0.35 * smoothstep(0.012, 0.0075, rv) * smoothstep(0.004, 0.0075, rv)) * mix(0.4, 1.0, near);
			seam = smoothstep(0.016, 0.002, s0) + 0.7 * smoothstep(0.012, 0.004, rv);
			k = 0.85;
		}
		// the paint itself: faded in patches, greasy, streaks that ran down
		float lum = dot(c, vec3(0.3, 0.59, 0.11));
		c = mix(c, vec3(lum) * vec3(1.10, 1.07, 0.98), (0.05 + 0.20 * smoothstep(0.35, 0.75, a)) * wear);
		c *= mix(0.86, 1.05, d);
		float run = n3(vec3(q.x * 2.7, q.y * 0.42 + 0.2, q.z * 2.7)) * 0.58 + n3(vec3(q.x * 7.3 + 0.4, q.y * 0.65, q.z * 7.3)) * 0.42;
		// (nothing runs down a surface that lies flat)
		run = mix(run, 0.5, smoothstep(0.45, 0.85, abs(normalize(ln).y)));
		c *= 1.0 - smoothstep(0.53, 0.72, run) * 0.32 * wear;
		float grime = smoothstep(0.52, 0.80, a * 0.5 + b * 0.5);
		c = mix(c, c * vec3(0.66, 0.60, 0.51), grime * 0.40 * wear);
		r = mix(0.36, 0.52, d) + grime * 0.18 * wear;
		// hair-fine scratches in two directions
		float s1 = abs(n3(vec3(q.x * 1.1 + q.y * 5.0, q.y * 1.3 - q.z * 6.0, q.z * 0.9 + 0.4)) - 0.5);
		float s2 = abs(n3(vec3(q.x * 6.0 + q.z * 2.0, q.y * 0.8, q.z * 1.2 - q.x * 3.0) + 0.6) - 0.5);
		float fine = clamp(1.0 - fw / wsize * 260.0, 0.0, 1.0);
		float scr = (smoothstep(0.0085, 0.0, s1) * step(0.52, b) + smoothstep(0.0070, 0.0, s2) * step(0.55, a)) * fine * wear;
		c = mix(c, mix(c * 0.55, vec3(0.42, 0.41, 0.39), step(0.35, lum)), clamp(scr, 0.0, 1.0) * 0.55);
		// chips: through the paint to the dark primer, and in the middle down to the metal
		float cv = edge * 0.36 + e * 0.46 + b * 0.28 + seam * 0.10;
		float chip = smoothstep(0.700, 0.720, cv) * wear;
		float bare = smoothstep(0.722, 0.745, cv) * wear;
		c = mix(c, vec3(0.055, 0.042, 0.034), chip * 0.92);
		c = mix(c, vec3(0.200, 0.192, 0.182) * (0.7 + 0.6 * d), bare);
		// a little rust creeps out of them
		float rust = smoothstep(0.655, 0.700, cv + (run - 0.5) * 0.10) * (1.0 - chip) * wear;
		c = mix(c, vec3(0.30, 0.125, 0.045), rust * 0.42);
		m = bare * 0.65; r = mix(r, 0.58, max(chip, rust));
		h -= chip * 0.0011 * wsize; k = 0.85;
		// soot: from the engines and from falling through the air
		if (scorch.a > 0.0) {
			float so = smoothstep(0.22, 1.15, dot(normalize(lp), scorch.xyz) + (n3(vec3(lp.x * 5.0, lp.y * 0.7, lp.z * 5.0)) - 0.5) * 0.62 + (b - 0.5) * 0.12) * scorch.a;
			c = mix(c, c * vec3(0.27, 0.23, 0.20), so);
			r = mix(r, 0.75, so);
		}
	} else if (id > 0.5) {
		r = 0.74;
		h = n3(lp * 24.0) * 0.0009;
		k = 1.0;
		// rubber and bakelite: grey dust, worn shiny
		float s1 = n3(lp / wsize * 2.9 + 0.4);
		c = mix(c, vec3(0.20, 0.185, 0.165), smoothstep(0.50, 0.80, s1) * 0.38 * wear);
		r = mix(r, 0.46, smoothstep(0.55, 0.30, s1) * 0.7 * wear);
	} else if (id > 0.32) {
		// brass, chrome, steel: tarnished
		float s1 = n3(lp / wsize * 3.7 + 0.2);
		r = mix(0.26, 0.44, d); m = mix(0.50, 0.38, indoor);      // (nothing to mirror here: full metal would be black)
		c *= 1.32;
		c = mix(c, c * vec3(0.44, 0.40, 0.34), smoothstep(0.42, 0.72, s1 * 0.6 + d * 0.4) * 0.75 * wear);
		r = mix(r, 0.62, smoothstep(0.42, 0.72, s1) * wear);
	} else if (id > 0.24) {
		// an old plastic cap with a tired bulb behind it: brighter in the middle, scratched dull
		float s1 = n3(lp / wsize * 9.0 + 0.1);
		EMISSION = c * c * (0.55 + 0.5 * s1);
		c *= 0.80 + 0.30 * s1;
		r = 0.34 + 0.24 * s1;
	} else if (id > 0.15) {
		EMISSION = c * 2.6;
		r = 0.3;
	} else {
		// the core on your back is your health: it empties from the top and turns red
		float lvl = clamp((lp.y - 0.155) / 0.10, 0.0, 1.0);
		float on = 1.0 - smoothstep(health - 0.02, health + 0.02, lvl);
		vec3 hc = mix(vec3(1.0, 0.10, 0.03), mix(vec3(1.0, 0.48, 0.06), vec3(0.42, 0.95, 0.40), smoothstep(0.45, 0.8, health)), smoothstep(0.12, 0.45, health));
		EMISSION = hc * (on * 2.6 + 0.06) * (health < 0.35 ? 0.65 + 0.35 * sin(TIME * 7.0) : 1.0);
		c *= 0.1;
		r = 0.25;
	}
	// dust on the boots and in the folds
	float dirt = clamp(soil.a * (0.4 + d), 0.0, 1.0);
	c = mix(c, soil.rgb * (0.7 + d * 0.6), dirt);
	r = mix(r, 0.9, dirt);
	if (k > 0.0) { NORMAL = bump(normalize(NORMAL), VERTEX, h, k); }
	r = mix(r, 0.18, wet * 0.7);
	c *= 1.0 - wet * 0.3;
	ALBEDO = c;
	ROUGHNESS = r;
	METALLIC = m;
	SPECULAR = 0.5;
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 4.0);
	EMISSION += c * rim * 0.18 * step(0.3, id) * (1.0 - indoor);
	AO = 1.0 - indoor * 0.56;
}
"

## Gold mirror visor: reflects a made-up surrounding (ground, horizon, sky and a sun glint)
const VISOR := "shader_type spatial;
render_mode cull_back;
uniform vec4 sky_c : source_color = vec4(0.25, 0.5, 0.9, 1.0);
uniform vec4 hor_c : source_color = vec4(0.85, 0.9, 1.0, 1.0);
uniform vec4 gnd_c : source_color = vec4(0.2, 0.3, 0.1, 1.0);
uniform float day = 1.0;
varying vec3 up_v;
void vertex() { up_v = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz); }
void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 rf = reflect(-VIEW, n);
	float e = dot(rf, up_v);
	vec3 env = e > 0.0 ? mix(hor_c.rgb, sky_c.rgb, pow(clamp(e, 0.0, 1.0), 0.5)) : mix(hor_c.rgb * 0.5, gnd_c.rgb, pow(clamp(-e * 2.0, 0.0, 1.0), 0.5));
	float fr = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);
	vec3 gold = mix(vec3(0.92, 0.62, 0.30), vec3(0.62, 0.72, 0.78), clamp(fr * 1.4 + e * 0.15, 0.0, 1.0));
	ALBEDO = gold * 0.12;
	EMISSION = env * gold * mix(0.55, 1.1, fr) * mix(0.25, 1.0, day);
	METALLIC = 0.4;
	ROUGHNESS = 0.07;
	SPECULAR = 0.9;
}
"

static var _shader: Shader
static var _visor_sh: Shader


static func make_mat() -> ShaderMaterial:
	if _shader == null:
		_shader = ShaderStore.of(SHADER)
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("noise3", Looks.noise3())
	return m


# ================================================================== mesh kit
## Collects many parts into one mesh. Vertex colour = colour + kind of material.
class Kit:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv2 := PackedVector2Array()
	var cu := PackedFloat32Array()
	var ix := PackedInt32Array()

	## (Dec 25: whole lists at a time instead of point by point - five times as fast, and the points come
	## from memory, not back from the graphics chip)
	func add(m: Mesh, col: Color, kind: float, at := Transform3D.IDENTITY, finger := Vector4.ZERO, f_len := 0.0, f_kind := 0.0) -> Kit:
		var a := Geo.arrays(m, 0)
		var mv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var base := v.size()
		var k := mv.size()
		if k == 0:
			return self
		var tv: PackedVector3Array = at * mv
		v.append_array(tv)
		n.append_array(Transform3D(at.basis.inverse().transposed(), Vector3.ZERO) * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array))
		var cc := PackedColorArray()
		cc.resize(k)
		cc.fill(Color(col.r, col.g, col.b, kind))
		c.append_array(cc)
		var uu := PackedVector2Array()
		uu.resize(k)
		uu.fill(Vector2(f_kind, f_len))
		uv2.append_array(uu)
		var q := PackedFloat32Array()
		q.resize(k * 4)
		q.fill(0.0)
		if finger != Vector4.ZERO or f_kind > 0.0:
			for i in k:
				q[i * 4] = finger.x
				q[i * 4 + 1] = finger.y
				q[i * 4 + 2] = finger.z
				q[i * 4 + 3] = finger.y - tv[i].y if f_kind > 0.0 else 0.0
		cu.append_array(q)
		var tri := _facing(mv, a[Mesh.ARRAY_NORMAL], a[Mesh.ARRAY_INDEX], at.basis.determinant() < 0.0)
		var from := ix.size()
		ix.append_array(tri)
		if base > 0:
			for i in range(from, ix.size()):
				ix[i] += base
		return self

	static var _known := {}

	## Every triangle must face the way its normals point (worked out once for every shape)
	static func _facing(mv: PackedVector3Array, mn: PackedVector3Array, mi: PackedInt32Array, mirrored: bool) -> PackedInt32Array:
		var key := [hash(mv), mv.size(), mi.size(), mv[0], mv[mv.size() - 1], mirrored]
		if _known.has(key):
			return _known[key]
		var o := PackedInt32Array()
		o.resize(mi.size())
		var want := -1.0 if mirrored else 1.0
		for i in range(0, mi.size(), 3):
			var a0 := mi[i]
			var b0 := mi[i + 1]
			var c0 := mi[i + 2]
			var turn := (mv[b0] - mv[a0]).cross(mv[c0] - mv[a0]).dot(mn[a0] + mn[b0] + mn[c0]) * want > 0.0
			o[i] = a0
			o[i + 1] = c0 if turn else b0
			o[i + 2] = b0 if turn else c0
		_known[key] = o
		return o

	func mesh() -> ArrayMesh:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_TEX_UV2] = uv2
		a[Mesh.ARRAY_CUSTOM0] = cu
		a[Mesh.ARRAY_INDEX] = ix
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		return Geo.keep(m, a)


static func at(p: Vector3, rot := Vector3.ZERO, s := Vector3.ONE) -> Transform3D:
	return Transform3D(Basis.from_euler(rot) * Basis.from_scale(s), p)


## A box with round edges (half sizes h, edge radius r)
static func rbox(h: Vector3, r: float, seg := 2) -> ArrayMesh:
	r = minf(r, minf(h.x, minf(h.y, h.z)))
	var cr := []
	for ax in 3:
		var l := PackedFloat32Array()
		for i in seg + 1:
			l.append(-h[ax] + r * float(i) / seg)
		for i in seg + 1:
			l.append(h[ax] - r * float(seg - i) / seg)
		cr.append(l)
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var id := PackedInt32Array()
	var inner := h - Vector3.ONE * r
	for f in 6:
		var ax := f / 2
		var sg := 1.0 if f % 2 == 0 else -1.0
		var a1 := (ax + 1) % 3
		var a2 := (ax + 2) % 3
		var g1: PackedFloat32Array = cr[a1]
		var g2: PackedFloat32Array = cr[a2]
		var base := vs.size()
		var w := g1.size()
		for i in w:
			for j in w:
				var p := Vector3.ZERO
				p[ax] = sg * h[ax]
				p[a1] = g1[i]
				p[a2] = g2[j]
				var q := p.clamp(-inner, inner)
				var nn := (p - q).normalized()
				vs.append(q + nn * r)
				ns.append(nn)
		for i in w - 1:
			for j in w - 1:
				var o := base + i * w + j
				if sg > 0.0:
					id.append_array(PackedInt32Array([o, o + 1, o + w, o + 1, o + w + 1, o + w]))
				else:
					id.append_array(PackedInt32Array([o, o + w, o + 1, o + 1, o + w, o + w + 1]))
	return _plain(vs, ns, id)


static func _plain(vs: PackedVector3Array, ns: PackedVector3Array, id: PackedInt32Array) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = vs
	a[Mesh.ARRAY_NORMAL] = ns
	a[Mesh.ARRAY_INDEX] = id
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return Geo.keep(m, a)


## A turned shape around the y axis: points (radius, y); squash makes it oval (z)
static func turned(prof: Array, sides := 20, squash := 1.0) -> ArrayMesh:
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var id := PackedInt32Array()
	var cnt := prof.size()
	for i in cnt:
		var p: Vector2 = prof[i]
		var a: Vector2 = prof[maxi(i - 1, 0)]
		var b: Vector2 = prof[mini(i + 1, cnt - 1)]
		var t := (b - a).normalized()
		var nr := Vector2(-t.y, t.x)      # outwards for a profile that goes from top to bottom
		for k in sides + 1:
			var g := TAU * k / sides
			vs.append(Vector3(cos(g) * p.x, p.y, sin(g) * p.x * squash))
			ns.append(Vector3(cos(g) * nr.x, nr.y, sin(g) * nr.x / squash).normalized())
	var w := sides + 1
	for i in cnt - 1:
		for k in sides:
			var o := i * w + k
			id.append_array(PackedInt32Array([o, o + 1, o + w, o + 1, o + w + 1, o + w]))
	return _plain(vs, ns, id)


## A round tube along points (hoses, straps, frames); flat < 1 makes it a band
static func hose(path: Array, r: float, sides := 8, flat := 1.0, closed := false) -> ArrayMesh:
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var id := PackedInt32Array()
	var cnt := path.size()
	var side := Vector3.ZERO
	for i in cnt:
		var a: Vector3 = path[(i - 1 + cnt) % cnt] if closed else path[maxi(i - 1, 0)]
		var b: Vector3 = path[(i + 1) % cnt] if closed else path[mini(i + 1, cnt - 1)]
		var t := (b - a).normalized()
		if side == Vector3.ZERO:
			side = t.cross(Vector3.UP if absf(t.y) < 0.9 else Vector3.BACK).normalized()
		side = (side - t * side.dot(t)).normalized()
		var o := side.cross(t).normalized()
		for k in sides + 1:
			var g := TAU * k / sides
			var d := side * cos(g) + o * sin(g) * flat
			vs.append((path[i] as Vector3) + d * r)
			ns.append((side * cos(g) * flat + o * sin(g)).normalized())
	var w := sides + 1
	for i in (cnt if closed else cnt - 1):
		for k in sides:
			var o2 := i * w + k
			var q := ((i + 1) % cnt) * w + k
			id.append_array(PackedInt32Array([o2, q, o2 + 1, o2 + 1, q, q + 1]))
	return _plain(vs, ns, id)


static func ball(r: float, seg := 16, rings := 10) -> SphereMesh:
	return CMesh.ball(r, seg, rings)


## Bellows: soft rings along -y (joints)
static func bellows(k: Kit, y0: float, y1: float, r0: float, r1: float, cnt: int, squash := 1.0, sides := 18) -> void:
	var prof := []
	for i in cnt * 6 + 1:
		var t := float(i) / (cnt * 6)
		prof.append(Vector2(lerpf(r0, r1, t) * (0.93 + 0.07 * absf(sin(t * PI * cnt))), lerpf(y0, y1, t)))
	k.add(turned(prof, sides, squash), DARK, RUBBER)


# ================================================================== the parts
var mat: ShaderMaterial          # body
var mat_l: ShaderMaterial        # left glove (its own finger curl)
var mat_r: ShaderMaterial
var mat_s: ShaderMaterial        # first person sleeves (stretched)
var boots: ShaderMaterial
var visor: ShaderMaterial
var body := []                   # meshes hidden in first person (they still cast a shadow)
var trunk := []                  # chest and hips: you see them when you look down at yourself
var hips: Node3D
var torso: Node3D
var head: Node3D
var arm_l: Node3D
var arm_r: Node3D
var fore_l: Node3D
var fore_r: Node3D
var hand_l: Node3D
var hand_r: Node3D
var leg_l: Node3D
var leg_r: Node3D
var shin_l: Node3D
var shin_r: Node3D
var foot_l: Node3D
var foot_r: Node3D
var lamp: SpotLight3D
var fp: Node3D                   # first person arms (moved with the camera)
var fpa_l: Node3D
var fpa_r: Node3D
var fp_hand_l: Node3D
var fp_hand_r: Node3D
var fp_up_l: MeshInstance3D      # first person: the sleeves from the shoulders to the elbows
var fp_up_r: MeshInstance3D
var core_light := 0.0


func _put(parent: Node3D, k: Kit, m: Material, hide := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = k.mesh()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	if hide:
		body.append(mi)
	return mi


## The shadow is thrown by a few simple shapes (the detailed body would be drawn three more times)
func _shade(parent: Node3D, a: Vector3, b: Vector3, r: float, flat := 1.0) -> void:
	var mi := MeshInstance3D.new()
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = maxf(a.distance_to(b) + r * 2.0, r * 2.01)
	c.radial_segments = 10
	c.rings = 2
	mi.mesh = c
	mi.position = (a + b) * 0.5
	var d := (b - a)
	if d.length() > 0.001 and absf(d.normalized().y) < 0.99:
		mi.basis = Basis(Quaternion(Vector3.UP, d.normalized()))
	mi.scale = Vector3(1, 1, flat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	parent.add_child(mi)


func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


func build() -> void:
	mat = make_mat()
	mat_l = make_mat()
	mat_r = make_mat()
	boots = make_mat()
	if _visor_sh == null:
		_visor_sh = ShaderStore.of(VISOR)
	visor = ShaderMaterial.new()
	visor.shader = _visor_sh
	hips = _pivot(self, Vector3(0, L_LEG, 0))
	torso = _pivot(hips, Vector3.ZERO)
	trunk = [_put(torso, _torso_kit(), mat, false), _put(hips, _hip_kit(), mat, false)]
	var nk := Kit.new()
	nk.add(CMesh.ring(0.074, 0.098, 32), GOLD, METAL, at(Vector3(0, 0.322, 0)))
	nk.add(CMesh.ring(0.078, 0.092, 32), DARK, RUBBER, at(Vector3(0, 0.334, 0)))
	_put(torso, nk, mat)
	head = _pivot(torso, Vector3(0, 0.325, 0))
	_put(head, _head_kit(), mat)
	var vk := Kit.new()
	vk.add(ball(1.0, 28, 18), Color.WHITE, SHELL, at(Vector3(0, 0.09, 0.028), Vector3.ZERO, Vector3(0.104, 0.092, 0.1)))
	_put(head, vk, visor)
	_shade(torso, Vector3(0, 0.02, 0), Vector3(0, 0.23, 0), 0.115, 0.8)
	_shade(torso, Vector3(0, 0.12, -0.15), Vector3(0, 0.27, -0.15), 0.1, 0.5)
	_shade(head, Vector3(0, 0.088, 0), Vector3(0, 0.092, 0), 0.113)
	for sx: float in [-1.0, 1.0]:
		var right := sx < 0.0
		var sh := _pivot(torso, Vector3(sx * 0.152, 0.265, 0))
		_put(sh, _upper_kit(sx), mat)
		var el := _pivot(sh, Vector3(0, -0.155, 0))
		_put(el, _fore_kit(sx), mat)
		var hd := _pivot(el, Vector3(0, -0.128, 0))
		_put(hd, _hand_kit(sx), mat_r if right else mat_l)
		var hp := _pivot(hips, Vector3(sx * 0.068, 0.0, 0))
		_put(hp, _thigh_kit(sx), mat, false)
		var kn := _pivot(hp, Vector3(0, -L_THIGH, 0))
		_put(kn, _shin_kit(sx), mat, false)
		var ft := _pivot(kn, Vector3(0, -L_SHIN + 0.012, 0))
		_put(ft, _boot_kit(), boots, false)
		_shade(sh, Vector3(0, -0.01, 0), Vector3(0, -0.14, 0), 0.043)
		_shade(el, Vector3.ZERO, Vector3(0, -0.19, 0), 0.032)
		_shade(hp, Vector3(0, -0.03, 0), Vector3(0, -0.19, 0), 0.05)
		_shade(kn, Vector3.ZERO, Vector3(0, -0.16, 0), 0.042)
		_shade(ft, Vector3(0, -0.012, -0.02), Vector3(0, -0.012, 0.08), 0.032)
		if right:
			arm_r = sh; fore_r = el; hand_r = hd; leg_r = hp; shin_r = kn; foot_r = ft
		else:
			arm_l = sh; fore_l = el; hand_l = hd; leg_l = hp; shin_l = kn; foot_l = ft
	_build_fp()


func _hip_kit() -> Kit:
	var k := Kit.new()
	k.add(turned([Vector2(0.098, 0.05), Vector2(0.112, 0.02), Vector2(0.116, -0.015), Vector2(0.1, -0.05), Vector2(0.05, -0.075), Vector2(0.001, -0.08)], 22, 0.82), WHITE, FABRIC)
	return k


func _torso_kit() -> Kit:
	var k := Kit.new()
	# waist bellows, chest, collar
	bellows(k, 0.125, 0.045, 0.1, 0.1, 3, 0.8, 24)
	k.add(turned([Vector2(0.001, 0.327), Vector2(0.03, 0.326), Vector2(0.075, 0.318), Vector2(0.108, 0.298), Vector2(0.13, 0.265), Vector2(0.136, 0.225),
		Vector2(0.13, 0.18), Vector2(0.117, 0.145), Vector2(0.108, 0.12), Vector2(0.1, 0.115)], 28, 0.76), WHITE, FABRIC)
	# side panels in orange
	for sx: float in [-1.0, 1.0]:
		k.add(rbox(Vector3(0.012, 0.055, 0.04), 0.01), ORANGE, SHELL, at(Vector3(sx * 0.121, 0.18, 0.0), Vector3(0, 0, sx * -0.12)))
		# shoulder straps: over the shoulder from the chest pack to the backpack
		var st := []
		for i in 13:
			var g := lerpf(-0.35, PI + 0.35, i / 12.0)
			st.append(Vector3(sx * lerpf(0.068, 0.078, sin(clampf(g, 0.0, PI))), 0.225 + sin(g) * 0.098, cos(g) * 0.108))
		k.add(hose(st, 0.016, 8, 0.32), GREY, FABRIC)
		k.add(rbox(Vector3(0.019, 0.013, 0.007), 0.004), GOLD, METAL, at(Vector3(sx * 0.068, 0.262, 0.1), Vector3(-0.5, 0, 0)))
		# air hoses from the chest unit around the ribs to the backpack
		k.add(hose([Vector3(sx * 0.045, 0.16, 0.112), Vector3(sx * 0.075, 0.138, 0.123), Vector3(sx * 0.115, 0.13, 0.095), Vector3(sx * 0.142, 0.14, 0.03),
			Vector3(sx * 0.138, 0.155, -0.045), Vector3(sx * 0.105, 0.165, -0.11)], 0.0115, 10), GREY, RUBBER)
		for q: Vector3 in [Vector3(sx * 0.045, 0.16, 0.112), Vector3(sx * 0.105, 0.165, -0.11)]:
			k.add(ball(0.0165, 12, 8), GOLD, METAL, at(q))
		# belt pouches
		k.add(rbox(Vector3(0.028, 0.026, 0.016), 0.007), WHITE.darkened(0.12), FABRIC, at(Vector3(sx * 0.078, 0.02, 0.083), Vector3(0, sx * 0.55, 0)))
		k.add(rbox(Vector3(0.0295, 0.009, 0.0175), 0.005), ORANGE, FABRIC, at(Vector3(sx * 0.078, 0.039, 0.084), Vector3(0, sx * 0.55, 0)))
		k.add(rbox(Vector3(0.016, 0.03, 0.026), 0.007), GREY, FABRIC, at(Vector3(sx * 0.118, 0.015, 0.012)))
	# belt with a buckle
	k.add(turned([Vector2(0.1, 0.062), Vector2(0.121, 0.06), Vector2(0.123, 0.05), Vector2(0.121, 0.036), Vector2(0.1, 0.034)], 28, 0.82), DARK, RUBBER)
	k.add(rbox(Vector3(0.021, 0.016, 0.006), 0.004), GOLD, METAL, at(Vector3(0, 0.048, 0.102)))
	# chest unit: frame, dark face, screen, buttons, a stripe
	k.add(rbox(Vector3(0.062, 0.043, 0.02), 0.012), HARD, SHELL, at(Vector3(0, 0.2, 0.105), Vector3(-0.08, 0, 0)))
	k.add(rbox(Vector3(0.05, 0.031, 0.006), 0.005), DARK, SHELL, at(Vector3(0, 0.202, 0.1235), Vector3(-0.08, 0, 0)))
	k.add(rbox(Vector3(0.022, 0.015, 0.002), 0.0018), Color("#46703f"), GLOW, at(Vector3(-0.02, 0.21, 0.13), Vector3(-0.08, 0, 0)))
	k.add(rbox(Vector3(0.058, 0.004, 0.003), 0.0025), ORANGE, SHELL, at(Vector3(0, 0.161, 0.124), Vector3(-0.08, 0, 0)))
	for i in 3:
		k.add(ball(0.0052, 10, 6), [Color("#b03a2c"), Color("#c2923a"), Color("#64884e")][i], PLASTIC, at(Vector3(0.016 + i * 0.0135, 0.214, 0.1295)))
		k.add(rbox(Vector3(0.0045, 0.0045, 0.003), 0.0015), GREY, SHELL, at(Vector3(0.016 + i * 0.0135, 0.193, 0.1305)))
	k.add(turned([Vector2(0.001, 0.006), Vector2(0.008, 0.006), Vector2(0.009, 0.004), Vector2(0.009, -0.004)], 14), GOLD, METAL, at(Vector3(-0.036, 0.186, 0.129), Vector3(PI * 0.5, 0, 0)))
	# ---- backpack
	k.add(rbox(Vector3(0.098, 0.125, 0.048), 0.026, 4), HARD, SHELL, at(Vector3(0, 0.2, -0.145)))
	k.add(rbox(Vector3(0.1, 0.02, 0.05), 0.016), ORANGE, SHELL, at(Vector3(0, 0.302, -0.145)))
	k.add(rbox(Vector3(0.056, 0.074, 0.012), 0.01), DARK, SHELL, at(Vector3(0, 0.205, -0.187)))
	# the core: a glowing tube behind bars
	k.add(turned([Vector2(0.001, 0.052), Vector2(0.014, 0.047), Vector2(0.017, 0.035), Vector2(0.017, -0.035), Vector2(0.014, -0.047), Vector2(0.001, -0.052)], 16), TEAL, CORE, at(Vector3(0, 0.205, -0.19)))
	for i in 5:
		k.add(hose([Vector3(-0.026, 0.165 + i * 0.02, -0.196), Vector3(-0.015, 0.165 + i * 0.02, -0.211), Vector3(0.015, 0.165 + i * 0.02, -0.211), Vector3(0.026, 0.165 + i * 0.02, -0.196)], 0.0028, 6), GREY, METAL)
	for sx: float in [-1.0, 1.0]:
		k.add(turned([Vector2(0.001, 0.105), Vector2(0.018, 0.1), Vector2(0.027, 0.085), Vector2(0.0285, 0.07), Vector2(0.0285, -0.07), Vector2(0.026, -0.085), Vector2(0.018, -0.096), Vector2(0.001, -0.1)], 16), WHITE.darkened(0.08), SHELL, at(Vector3(sx * 0.108, 0.195, -0.158)))
		for yy: float in [0.055, -0.05]:
			k.add(turned([Vector2(0.0285, 0.009), Vector2(0.0305, 0.007), Vector2(0.0305, -0.007), Vector2(0.0285, -0.009)], 16), ORANGE, SHELL, at(Vector3(sx * 0.108, 0.195 + yy, -0.158)))
		k.add(turned([Vector2(0.007, 0.018), Vector2(0.009, 0.012), Vector2(0.009, -0.01)], 10), GOLD, METAL, at(Vector3(sx * 0.108, 0.305, -0.158)))
		# small jets at the bottom
		k.add(turned([Vector2(0.011, 0.012), Vector2(0.014, 0.0), Vector2(0.02, -0.02), Vector2(0.017, -0.02), Vector2(0.009, 0.0)], 14), GREY, METAL, at(Vector3(sx * 0.045, 0.066, -0.15)))
		for i in 4:
			k.add(rbox(Vector3(0.012, 0.0022, 0.002), 0.001), DARK, RUBBER, at(Vector3(sx * 0.075, 0.232 + i * 0.011, -0.194)))
	# antenna with a red light
	k.add(hose([Vector3(0.07, 0.31, -0.16), Vector3(0.072, 0.4, -0.166), Vector3(0.075, 0.49, -0.176)], 0.003, 6), GREY, METAL)
	k.add(ball(0.0085, 10, 6), Color("#c03a26"), GLOW, at(Vector3(0.075, 0.495, -0.177)))
	# a rolled blanket under the pack
	k.add(turned([Vector2(0.001, 0.088), Vector2(0.02, 0.086), Vector2(0.026, 0.078), Vector2(0.026, -0.078), Vector2(0.02, -0.086), Vector2(0.001, -0.088)], 14), Color("#6c7058"), FABRIC, at(Vector3(0, 0.07, -0.172), Vector3(0, 0, PI * 0.5)))
	for sx: float in [-0.045, 0.045]:
		k.add(turned([Vector2(0.026, 0.006), Vector2(0.0285, 0.004), Vector2(0.0285, -0.004), Vector2(0.026, -0.006)], 14), DARK, RUBBER, at(Vector3(sx, 0.07, -0.172), Vector3(0, 0, PI * 0.5)))
	return k


func _head_kit() -> Kit:
	var k := Kit.new()
	k.add(ball(0.112, 32, 20), HARD, SHELL, at(Vector3(0, 0.09, 0)))
	# frame around the visor
	var fr := []
	for i in 40:
		var g := TAU * i / 40.0
		fr.append(Vector3(cos(g) * 0.1035, 0.09 + sin(g) * 0.081, lerpf(0.0455, 0.079, sin(g) * sin(g))))
	k.add(hose(fr, 0.0078, 8, 1.0, true), DARK, RUBBER)
	# an orange stripe over the top, a peak above the visor
	var cr := []
	for i in 15:
		var g := lerpf(0.62, PI + 0.35, i / 14.0)
		cr.append(Vector3(0, 0.09 + sin(g) * 0.1125, cos(g) * 0.1125))
	k.add(hose(cr, 0.018, 10, 0.24), ORANGE, SHELL)
	var pk := []
	for i in 13:
		var g := lerpf(0.5, PI - 0.5, i / 12.0)
		pk.append(Vector3(cos(g) * 0.108, 0.09 + sin(g) * 0.0885, lerpf(0.05, 0.088, sin(g) * sin(g))))
	k.add(hose(pk, 0.01, 8, 0.5), HARD, SHELL)
	for sx: float in [-1.0, 1.0]:
		# ear pieces with lamps
		k.add(turned([Vector2(0.001, 0.016), Vector2(0.024, 0.015), Vector2(0.03, 0.009), Vector2(0.032, -0.002), Vector2(0.032, -0.02)], 20), ORANGE, SHELL, at(Vector3(sx * 0.108, 0.088, -0.018), Vector3(0, 0, -sx * PI * 0.5)))
		k.add(turned([Vector2(0.001, 0.0185), Vector2(0.012, 0.0185), Vector2(0.014, 0.014)], 16), GREY, METAL, at(Vector3(sx * 0.108, 0.088, -0.018), Vector3(0, 0, -sx * PI * 0.5)))
		k.add(rbox(Vector3(0.012, 0.012, 0.022), 0.006), DARK, SHELL, at(Vector3(sx * 0.103, 0.146, 0.012), Vector3(0, 0, -sx * 0.7)))
		k.add(ball(0.0105, 12, 8), Color("#e8cf9c"), GLOW, at(Vector3(sx * 0.103, 0.146, 0.032), Vector3.ZERO, Vector3(1, 1, 0.5)))
	k.add(CMesh.ring(0.066, 0.088, 28), GREY, METAL, at(Vector3(0, 0.0, 0)))
	return k


func _upper_kit(sx: float) -> Kit:
	var k := Kit.new()
	k.add(turned([Vector2(0.001, 0.045), Vector2(0.03, 0.04), Vector2(0.046, 0.022), Vector2(0.05, 0.0), Vector2(0.0485, -0.03), Vector2(0.045, -0.07), Vector2(0.0405, -0.11), Vector2(0.037, -0.13)], 20), WHITE, FABRIC)
	# shoulder cap
	k.add(turned([Vector2(0.001, 0.052), Vector2(0.03, 0.048), Vector2(0.049, 0.031), Vector2(0.056, 0.006), Vector2(0.0555, -0.012), Vector2(0.052, -0.014)], 22), HARD, SHELL, at(Vector3(sx * 0.006, 0.004, 0), Vector3(0, 0, -sx * 0.45)))
	k.add(turned([Vector2(0.0555, 0.003), Vector2(0.0572, 0.001), Vector2(0.0572, -0.008), Vector2(0.0555, -0.01)], 22), ORANGE, SHELL, at(Vector3(sx * 0.006, 0.004, 0), Vector3(0, 0, -sx * 0.45)))
	# badge: a small sun
	k.add(turned([Vector2(0.001, 0.004), Vector2(0.0165, 0.004), Vector2(0.018, 0.0)], 18), Color("#8f2f24"), SHELL, at(Vector3(sx * 0.0455, -0.052, 0.0), Vector3(0, 0, -sx * PI * 0.5)))
	k.add(turned([Vector2(0.001, 0.006), Vector2(0.008, 0.006), Vector2(0.009, 0.003)], 14), Color("#c99a45"), SHELL, at(Vector3(sx * 0.0455, -0.052, 0.0), Vector3(0, 0, -sx * PI * 0.5)))
	bellows(k, -0.122, -0.158, 0.039, 0.037, 3)
	return k


func _fore_kit(sx: float) -> Kit:
	var k := Kit.new()
	bellows(k, 0.012, -0.022, 0.036, 0.038, 2)
	k.add(turned([Vector2(0.034, -0.012), Vector2(0.0395, -0.022), Vector2(0.0415, -0.045), Vector2(0.039, -0.075), Vector2(0.0345, -0.1), Vector2(0.032, -0.108)], 20), WHITE, FABRIC)
	k.add(turned([Vector2(0.034, -0.098), Vector2(0.0385, -0.1), Vector2(0.0395, -0.106), Vector2(0.0385, -0.112), Vector2(0.033, -0.114)], 20), GOLD, METAL)
	k.add(turned([Vector2(0.041, -0.04), Vector2(0.0428, -0.043), Vector2(0.0425, -0.053), Vector2(0.04, -0.056)], 20), ORANGE, FABRIC)
	if sx > 0.0:
		# wrist computer on the left arm
		k.add(rbox(Vector3(0.009, 0.027, 0.022), 0.006), DARK, SHELL, at(Vector3(sx * 0.041, -0.077, 0.004)))
		k.add(rbox(Vector3(0.002, 0.019, 0.015), 0.0018), Color("#46703f"), GLOW, at(Vector3(sx * 0.0505, -0.077, 0.004)))
	return k


## A glove: palm, four fingers with three joints, thumb (bent in the shader: curl)
func _hand_kit(sx: float, sides := 10) -> Kit:
	var k := Kit.new()
	var ps := -sx                  # the palm looks towards the body
	k.add(turned([Vector2(0.034, 0.018), Vector2(0.0375, 0.012), Vector2(0.036, -0.004), Vector2(0.028, -0.014), Vector2(0.02, -0.016)], 18), DARK, RUBBER)
	k.add(rbox(Vector3(0.0135, 0.031, 0.027), 0.012, 4), GREY, FABRIC, at(Vector3(0, -0.036, 0)))
	k.add(rbox(Vector3(0.006, 0.024, 0.022), 0.005), HARD, SHELL, at(Vector3(-ps * 0.0125, -0.034, 0)))
	k.add(rbox(Vector3(0.004, 0.0055, 0.0235), 0.003), ORANGE, SHELL, at(Vector3(-ps * 0.0155, -0.054, 0)))
	k.add(rbox(Vector3(0.004, 0.02, 0.02), 0.0035), DARK, RUBBER, at(Vector3(ps * 0.0125, -0.038, 0)))
	var tag := 0.0 if ps > 0.0 else 10.0
	var lens := [0.043, 0.049, 0.047, 0.038]
	for i in 4:
		var z := 0.0195 - i * 0.0132
		var base := Vector3(0, -0.063 + (0.002 if i in [1, 2] else 0.0), z)
		var ln: float = lens[i]
		var kind := tag + (2.0 if i == 0 else 1.0)
		var r := 0.0075 if i < 3 else 0.0066
		var prof := []
		for j in 15:
			var t := j / 14.0
			var rr := r * (1.0 - 0.18 * t) * (1.0 + 0.1 * (exp(-pow((t - 0.38) / 0.07, 2.0)) + exp(-pow((t - 0.68) / 0.07, 2.0))))
			if t > 0.9:
				rr *= sqrt(maxf(0.0, 1.0 - pow((t - 0.9) / 0.1, 2.0)))
			prof.append(Vector2(maxf(rr, 0.0002), -t * ln))
		k.add(turned(prof, sides), GREY, FABRIC, at(base), Vector4(base.x, base.y, base.z, 0), ln, kind)
		# finger tip and knuckle guards
		k.add(rbox(Vector3(0.0028, 0.0068, 0.0052), 0.0025, 2), HARD, SHELL, at(base + Vector3(-ps * r * 0.92, -ln * 0.19, 0)), Vector4(base.x, base.y, base.z, 0), ln, kind)
		k.add(rbox(Vector3(0.0028, 0.005, 0.0048), 0.0025, 2), ORANGE, SHELL, at(base + Vector3(-ps * r * 0.8, -ln * 0.53, 0)), Vector4(base.x, base.y, base.z, 0), ln, kind)
	# thumb
	var tb := Vector3(ps * 0.006, -0.02, 0.026)
	var tl := 0.044
	var tp := []
	for j in 13:
		var t := j / 12.0
		var rr := 0.0092 * (1.0 - 0.15 * t)
		if t > 0.86:
			rr *= sqrt(maxf(0.0, 1.0 - pow((t - 0.86) / 0.14, 2.0)))
		tp.append(Vector2(maxf(rr, 0.0002), -t * tl))
	var before := k.v.size()
	k.add(turned(tp, sides), GREY, FABRIC, at(tb), Vector4(tb.x, tb.y, tb.z, 0), tl, tag + 3.0)
	k.add(rbox(Vector3(0.0045, 0.007, 0.003), 0.0025, 2), HARD, SHELL, at(tb + Vector3(0, -tl * 0.45, 0.0075)), Vector4(tb.x, tb.y, tb.z, 0), tl, tag + 3.0)
	# the thumb stands off to the front
	var lean := Basis.from_euler(Vector3(-0.62, 0, 0))
	for i in range(before, k.v.size()):
		k.v[i] = tb + lean * (k.v[i] - tb)
		k.n[i] = lean * k.n[i]
	return k


func _thigh_kit(sx: float) -> Kit:
	var k := Kit.new()
	k.add(turned([Vector2(0.001, 0.036), Vector2(0.016, 0.034), Vector2(0.034, 0.026), Vector2(0.055, 0.010), Vector2(0.0625, -0.015), Vector2(0.0625, -0.06), Vector2(0.057, -0.11), Vector2(0.0505, -0.155), Vector2(0.046, -0.18)], 20), WHITE, FABRIC)
	k.add(rbox(Vector3(0.011, 0.036, 0.028), 0.007), WHITE.darkened(0.1), FABRIC, at(Vector3(sx * 0.0605, -0.085, 0.002), Vector3(0, 0, -sx * 0.08)))
	k.add(rbox(Vector3(0.0125, 0.01, 0.0295), 0.005), ORANGE, FABRIC, at(Vector3(sx * 0.0625, -0.057, 0.002), Vector3(0, 0, -sx * 0.08)))
	k.add(turned([Vector2(0.052, -0.128), Vector2(0.0563, -0.13), Vector2(0.0553, -0.142), Vector2(0.0505, -0.144)], 20), DARK, RUBBER)
	bellows(k, -0.17, -0.214, 0.0465, 0.045, 3)
	return k


func _shin_kit(_sx: float) -> Kit:
	var k := Kit.new()
	bellows(k, 0.014, -0.026, 0.0445, 0.046, 2)
	k.add(turned([Vector2(0.04, -0.012), Vector2(0.0475, -0.024), Vector2(0.0515, -0.055), Vector2(0.0485, -0.095), Vector2(0.0425, -0.135), Vector2(0.038, -0.15)], 20), WHITE, FABRIC)
	# knee pad and shin guard
	k.add(ball(1.0, 18, 12), ORANGE, SHELL, at(Vector3(0, -0.002, 0.018), Vector3.ZERO, Vector3(0.037, 0.036, 0.036)))
	k.add(ball(1.0, 16, 10), HARD, SHELL, at(Vector3(0, -0.002, 0.026), Vector3.ZERO, Vector3(0.026, 0.026, 0.034)))
	k.add(rbox(Vector3(0.024, 0.041, 0.01), 0.009), HARD, SHELL, at(Vector3(0, -0.084, 0.045), Vector3(0.12, 0, 0)))
	k.add(rbox(Vector3(0.0045, 0.03, 0.0105), 0.004), ORANGE, SHELL, at(Vector3(0, -0.084, 0.0465), Vector3(0.12, 0, 0)))
	return k


func _boot_kit() -> Kit:
	var k := Kit.new()
	# origin = ankle, the sole ends 0.042 below it
	k.add(turned([Vector2(0.041, 0.062), Vector2(0.047, 0.06), Vector2(0.0475, 0.05), Vector2(0.045, 0.04), Vector2(0.044, 0.01), Vector2(0.042, -0.02)], 20), GREY, SHELL)
	k.add(turned([Vector2(0.046, 0.05), Vector2(0.0495, 0.048), Vector2(0.0495, 0.04), Vector2(0.045, 0.037)], 20), ORANGE, SHELL)
	k.add(rbox(Vector3(0.041, 0.026, 0.07), 0.024, 4), GREY, SHELL, at(Vector3(0, -0.012, 0.03)))
	k.add(rbox(Vector3(0.0425, 0.02, 0.026), 0.018, 4), HARD, SHELL, at(Vector3(0, -0.015, 0.079)))
	k.add(rbox(Vector3(0.0455, 0.0105, 0.082), 0.008), DARK, RUBBER, at(Vector3(0, -0.0325, 0.03)))
	k.add(rbox(Vector3(0.0462, 0.0026, 0.0828), 0.002), ORANGE, SHELL, at(Vector3(0, -0.0225, 0.03)))
	for i in 7:
		k.add(rbox(Vector3(0.0465, 0.005, 0.006), 0.002, 2), DARK, RUBBER, at(Vector3(0, -0.0395, -0.036 + i * 0.022)))
	for i in 3:
		k.add(hose([Vector3(-0.036, 0.004 + i * 0.013, 0.036 - i * 0.012), Vector3(0, 0.012 + i * 0.013, 0.056 - i * 0.016), Vector3(0.036, 0.004 + i * 0.013, 0.036 - i * 0.012)], 0.0052, 8, 0.6), DARK, RUBBER)
	return k


# ================================================================== first person arms
const FP_SCALE := 1.5           # model size of the arms in front of the camera (they are close)

func _build_fp() -> void:
	fp = Node3D.new()
	fp.top_level = true
	fp.visible = false
	add_child(fp)
	for sx: float in [-1.0, 1.0]:
		# in camera space the right side is +x, so the parts are turned half around (y)
		var piv := _pivot(fp, Vector3.ZERO)
		var el := _pivot(piv, Vector3.ZERO)
		el.scale = Vector3.ONE * FP_SCALE
		var fk := _fore_kit(sx)
		# the elbow: soft folds, closed at the back
		fk.add(turned([Vector2(0.001, 0.052), Vector2(0.022, 0.048), Vector2(0.036, 0.034), Vector2(0.041, 0.016), Vector2(0.038, 0.004)], 20), WHITE, FABRIC)
		# the sleeve from the shoulder to the elbow (1 long, stretched into place every frame)
		var uk := Kit.new()
		uk.add(turned([Vector2(0.001, 1.04), Vector2(0.04, 1.02), Vector2(0.058, 0.97), Vector2(0.064, 0.88), Vector2(0.061, 0.7), Vector2(0.057, 0.45), Vector2(0.054, 0.2), Vector2(0.052, 0.02), Vector2(0.036, -0.06), Vector2(0.001, -0.09)], 22), WHITE, FABRIC)
		uk.add(turned([Vector2(0.0635, 0.80), Vector2(0.0665, 0.79), Vector2(0.0655, 0.73), Vector2(0.0615, 0.72)], 22), ORANGE, FABRIC)
		if mat_s == null:
			mat_s = make_mat()
			mat_s.set_shader_parameter("stretch", Vector3(1.0, 0.24, 1.0))
		var up_mi := _put(fp, uk, mat_s, false)
		up_mi.extra_cull_margin = 2.0
		if sx < 0.0:
			fp_up_r = up_mi
		else:
			fp_up_l = up_mi
		var a := _put(el, fk, mat, false)
		var hd := _pivot(el, Vector3(0, -0.128, 0))
		var b := _put(hd, _hand_kit(sx, 16), mat_r if sx < 0.0 else mat_l, false)
		for m: MeshInstance3D in [a, b]:
			m.extra_cull_margin = 2.0
		if sx < 0.0:
			fpa_r = piv; fp_hand_r = hd
		else:
			fpa_l = piv; fp_hand_l = hd


var first := false

func set_first(on: bool) -> void:
	first = on
	for m: MeshInstance3D in body:
		m.visible = not on
	trunk_on = not on
	for m: MeshInstance3D in trunk:
		m.visible = trunk_on
	fp.visible = on


## (Dec 27) Your own chest and hips: there when you look down at yourself, never when you look ahead. They
## are switched on and off while they are below the picture, so you never see them come or go
var trunk_on := true
var trunk_off := false           # climbing into the capsule: only the arms (said again for every picture)
const FP_TAN := 0.7954           # half the height of the first person view (77 degrees)
const TRUNK_PTS := [Vector3(0, 0.312, 0.085), Vector3(0.068, 0.27, 0.108), Vector3(-0.068, 0.27, 0.108), Vector3(0, 0.244, 0.130), Vector3(0, 0.200, 0.136),
	Vector3(0.075, 0.138, 0.135), Vector3(-0.075, 0.138, 0.135), Vector3(0, 0.048, 0.110)]

func trunk_view(cam: Transform3D, ex: Explorer) -> void:
	var fwd := -cam.basis.z.normalized()
	var cu := cam.basis.y.normalized()
	var p := asin(clampf(fwd.dot(ex.up()), -1.0, 1.0))
	# (swimming you lie flat: your eyes would look into your own back)
	var want := p < -0.20 and not trunk_off and ex.swim_k < 0.05 and ex.zoom < 2.5
	if want and not trunk_on:
		trunk_on = p < -0.65 or trunk_below(cam, fwd, cu, ex.zoom)
	elif not want:
		trunk_on = false
	trunk_off = false
	for m: MeshInstance3D in trunk:
		m.visible = trunk_on


func trunk_below(cam: Transform3D, fwd: Vector3, cu: Vector3, zoom: float) -> bool:
	var tf := torso.global_transform
	for q: Vector3 in TRUNK_PTS:
		var v := tf * q - cam.origin
		var f := v.dot(fwd)
		if f > 0.02 and v.dot(cu) > -f * FP_TAN / zoom:
			return false
	return true


# ---- actions: short movements on top of the walk cycle
var act := ""
var act_t := 0.0
var act_len := 0.5
var sway := Vector2.ZERO
var gait := 0.0
var air := 0.0
var land := 0.0                  # knees give after a landing
var hold := 0.0                  # 0..1: something is held in the right hand
var want_hold := false
var step_side := 0
signal stepped(left: bool, run: bool)


## "reach" (grab / catch), "throw", "hammer", "point"
func play(what: String, len := 0.5) -> void:
	act = what
	act_t = 0.0
	act_len = len


## The left arm: "scan" (wrist computer up), "whistle" (fingers to the helmet), "press" (a button)
var act_l := ""
var act_lt := 0.0
var act_ll := 0.5
func play_l(what: String, len := 0.5) -> void:
	act_l = what
	act_lt = 0.0
	act_ll = len


func wrist_point(fp_view: bool) -> Vector3:
	if fp_view and first:
		return fp_hand_l.global_transform * Vector3(0.05, 0.05, 0.004)
	return hand_l.global_transform * Vector3(0.05, 0.05, 0.0)


func hand_point() -> Vector3:
	return hand_r.global_transform * Vector3(0.012, -0.075, 0.0)


func _to(n: Node3D, r: Vector3, k: float) -> void:
	n.rotation = n.rotation.lerp(r, k)


func animate(ex: Explorer, delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	act_t += delta
	if act != "" and act_t > act_len:
		act = ""
	act_lt += delta
	if act_l != "" and act_lt > act_ll:
		act_l = ""
	hold = move_toward(hold, 1.0 if want_hold else 0.0, delta * 5.0)
	var spd := ex.vel.length()
	var fast := minf(1.0, delta * 12.0)
	var soft := minf(1.0, delta * 7.0)
	air = 0.0 if ex.on_ground or ex.swimming else air + delta
	if air == 0.0 and land_v > 3.0:
		land = clampf(land_v / 12.0, 0.2, 1.0)
	land_v = -ex.fall if air > 0.05 else 0.0
	land = move_toward(land, 0.0, delta * 3.2)
	if ex.swimming:
		_swim(ex, delta, t)
	elif ex.seated:
		_sit(ex, delta)
	elif air > 0.08:
		_air(ex, soft, t)
	else:
		_walk(ex, delta, spd, fast, soft, t)
	_actions(delta)
	_fingers(delta, t, spd, ex)
	var cl := 0.7 + 0.3 * sin(t * 1.7)
	core_light = cl


var land_v := 0.0

func _walk(ex: Explorer, delta: float, spd: float, fast: float, soft: float, t: float) -> void:
	var sea := ex.water_state == "seabed"
	var move := smoothstep(0.05, 1.0, spd)
	var run := smoothstep(Explorer.WALK + 0.2, Explorer.RUN - 0.4, spd)
	var amp := lerpf(lerpf(0.42, 0.66, clampf(spd / Explorer.WALK, 0.0, 1.0)), 0.92, run) * move
	# the step length follows the speed, so the feet don't slide over the ground
	var leg := L_LEG * Explorer.MODEL_SCALE
	var glide := lerpf(1.25, 1.75, run)
	if amp > 0.02:
		var g0 := gait
		gait += delta * spd * PI / (2.0 * leg * sin(amp) * glide) * (0.7 if sea else 1.0)
		if floorf(g0 / PI) != floorf(gait / PI):
			step_side = 1 - step_side
			stepped.emit(step_side == 0, run > 0.5)
	ex.gait = gait
	var s := sin(gait)
	var c := cos(gait)
	var lean := lerpf(0.05, 0.24, run) * move
	# (Dec 26) into the wind: the whole body becomes one slanted line, the feet push from behind, the
	# head stays up, one arm shields the visor. In your own eyes only a little of it (the chest would
	# come into the picture)
	var wl := ex.wind_lean * (0.25 if first else 1.0)
	var brace := maxf(0.0, wl.x)
	lean += brace * 0.62 + minf(0.0, wl.x) * 0.16
	var idle := 1.0 - move
	# ---- legs: swing forward with a bent knee, straight when the foot is on the ground
	var stand := lean - brace * 0.62
	var hl := -s * amp * (1.0 - brace * 0.25) - stand * 0.35 + brace * 0.30
	var hr := s * amp * (1.0 - brace * 0.25) - stand * 0.35 + brace * 0.30
	var kl := lerpf(0.10, 0.22, run) * move + pow(maxf(0.0, c), 1.3) * lerpf(0.95, 1.75, run) * move + 0.03
	var kr := lerpf(0.10, 0.22, run) * move + pow(maxf(0.0, -c), 1.3) * lerpf(0.95, 1.75, run) * move + 0.03
	# (in your own eyes you really crouch: they go down 30 cm, and the body has to come along)
	var bent := sin(minf(1.0, land) * PI) * 0.5 if land > 0.0 else 0.0
	var dip := bent + ex.sneak_k * (1.15 if first else 0.42)
	var bow := bent + ex.sneak_k * (0.25 if first else 0.42)
	hl -= dip * 0.9
	hr -= dip * 0.9
	kl += dip * 1.7
	kr += dip * 1.7
	# standing: the weight shifts slowly from one leg to the other
	var shift := sin(t * 0.45) * idle
	kl += maxf(0.0, shift) * 0.16
	hl -= maxf(0.0, shift) * 0.1
	kr += maxf(0.0, -shift) * 0.16
	hr -= maxf(0.0, -shift) * 0.1
	leg_l.rotation = Vector3(hl, 0.0, lerpf(0.045, 0.015, move))
	leg_r.rotation = Vector3(hr, 0.0, -lerpf(0.045, 0.015, move))
	shin_l.rotation = Vector3(kl, 0, 0)
	shin_r.rotation = Vector3(kr, 0, 0)
	# feet: flat while they carry the body, toes down when they push off, up before they land
	var sl := clampf(-c * 1.6 + 0.2, 0.0, 1.0)
	var sr := clampf(c * 1.6 + 0.2, 0.0, 1.0)
	foot_l.rotation.x = lerpf(foot_l.rotation.x, lerpf(0.35 * maxf(0.0, -s) - 0.3 * maxf(0.0, s), -(hl + kl), sl if move > 0.3 else 1.0), fast)
	foot_r.rotation.x = lerpf(foot_r.rotation.x, lerpf(0.35 * maxf(0.0, s) - 0.3 * maxf(0.0, -s), -(hr + kr), sr if move > 0.3 else 1.0), fast)
	# ---- hips: as low as the longer leg allows, so a foot is always on the ground
	var dl := L_THIGH * cos(hl) + L_SHIN * cos(hl + kl)
	var dr := L_THIGH * cos(hr) + L_SHIN * cos(hr + kr)
	var y := maxf(dl, dr) + (L_LEG - L_THIGH - L_SHIN)
	y += run * 0.035 * absf(c)                       # both feet off the ground for a moment
	hips.position = hips.position.lerp(Vector3(-shift * 0.012 + c * 0.012 * move * (1.0 - run), y, brace * 0.10), minf(1.0, delta * 25.0))
	hips.rotation = Vector3(0, s * 0.13 * move, c * 0.03 * move + shift * 0.02)
	# ---- upper body against the hips, breathing
	var br := sin(t * 1.9)
	torso.rotation = torso.rotation.lerp(Vector3(lean * (0.5 if first else 1.0) + br * 0.008 + bow * 0.35, -s * 0.26 * move, -c * 0.035 * move - shift * 0.025 - wl.y * 0.26), fast)
	torso.position.y = br * 0.0018
	var look := clampf(-ex.pitch * 0.45, -0.5, 0.5)
	head.rotation = head.rotation.lerp(Vector3(look - lean * 0.8, s * 0.1 * move + sin(t * 0.37) * sin(t * 0.21) * 0.35 * idle, 0), soft)
	# ---- arms
	var sw := lerpf(0.55, 0.95, run) * move
	var out := lerpf(0.13, 0.2, run)
	var el := lerpf(0.22, 1.45, run) * move + 0.18
	var shield := smoothstep(0.30, 0.62, brace) if not first and act_l == "" else 0.0
	_to(arm_l, Vector3(s * sw + 0.03 + br * 0.01, 0.0, out + shift * 0.02).lerp(Vector3(-1.75 + s * 0.05, 0.0, -0.22), shield), fast)
	_to(arm_r, Vector3(-s * sw + 0.03 + br * 0.01, 0.0, -out + shift * 0.02), fast)
	_to(fore_l, Vector3(lerpf(-el - maxf(0.0, -s) * 0.35 * move, -1.45, shield), 0, 0), fast)
	_to(fore_r, Vector3(-el - maxf(0.0, s) * 0.35 * move, 0, 0), fast)
	if sea:
		arm_l.rotation.z = 0.6 - sin(t * 1.5) * 0.15
		arm_r.rotation.z = -0.6 + sin(t * 1.5) * 0.15


func _air(ex: Explorer, k: float, t: float) -> void:
	# rising: one knee up; falling: legs reach down, arms out for balance
	var up := clampf(ex.fall / 5.0, -1.0, 1.0)
	var r := smoothstep(-0.4, 0.6, up)
	_to(leg_l, Vector3(lerpf(-0.35, -1.0, r), 0, 0.06), k)
	_to(leg_r, Vector3(lerpf(-0.1, 0.25, r), 0, -0.06), k)
	_to(shin_l, Vector3(lerpf(0.45, 1.35, r), 0, 0), k)
	_to(shin_r, Vector3(lerpf(0.3, 0.55, r), 0, 0), k)
	foot_l.rotation.x = lerpf(foot_l.rotation.x, 0.25, k)
	foot_r.rotation.x = lerpf(foot_r.rotation.x, 0.4, k)
	hips.position = hips.position.lerp(Vector3(0, L_LEG, 0), k)
	hips.rotation = hips.rotation.lerp(Vector3.ZERO, k)
	_to(torso, Vector3(lerpf(0.02, 0.2, r), 0, 0), k)
	_to(head, Vector3(lerpf(0.35, -0.1, r), 0, 0), k)
	var w := sin(t * 7.0) * 0.12 * (1.0 - r)
	_to(arm_l, Vector3(lerpf(-0.2, -1.2, r), 0, lerpf(1.15, 0.45, r) + w), k)
	_to(arm_r, Vector3(lerpf(-0.2, 0.5, r), 0, -lerpf(1.15, 0.35, r) + w), k)
	_to(fore_l, Vector3(-0.6, 0, 0), k)
	_to(fore_r, Vector3(-0.7, 0, 0), k)


var seat_w := 0.3

func _sit(ex: Explorer, delta: float) -> void:
	var k := minf(1.0, delta * 8.0)
	var spread := clampf(seat_w, 0.15, 0.7)
	_to(leg_l, Vector3(-1.3, 0, spread), k)
	_to(leg_r, Vector3(-1.3, 0, -spread), k)
	_to(shin_l, Vector3(1.42, 0, 0), k)
	_to(shin_r, Vector3(1.42, 0, 0), k)
	foot_l.rotation.x = lerpf(foot_l.rotation.x, -0.15, k)
	foot_r.rotation.x = lerpf(foot_r.rotation.x, -0.15, k)
	hips.position = hips.position.lerp(Vector3(0, L_LEG, 0), k)
	hips.rotation = hips.rotation.lerp(Vector3.ZERO, k)
	_to(torso, Vector3(0.14 + ex.ride_lean, 0, 0), k)
	_to(head, Vector3(clampf(-ex.pitch * 0.4, -0.5, 0.5) - 0.1, 0, 0), k)
	_to(arm_l, Vector3(-0.85, 0, -0.1), k)
	_to(arm_r, Vector3(-0.85, 0, 0.1), k)
	_to(fore_l, Vector3(-0.55, 0, 0), k)
	_to(fore_r, Vector3(-0.55, 0, 0), k)


func _swim(ex: Explorer, delta: float, t: float) -> void:
	var v3 := ex.vel + ex.up() * ex.fall
	var sw := v3.length()
	gait += delta * (2.0 + sw * 2.2)
	var k := minf(1.0, delta * 8.0)
	hips.position = hips.position.lerp(Vector3(0, L_LEG, 0), k)
	hips.rotation = hips.rotation.lerp(Vector3.ZERO, k)
	if sw > 0.15:
		# front crawl with a rolling body and a small, fast kick
		var kick := sin(gait * 2.4) * 0.32
		_to(leg_l, Vector3(kick, 0, 0.03), k * 2.0)
		_to(leg_r, Vector3(-kick, 0, -0.03), k * 2.0)
		_to(shin_l, Vector3(0.15 + maxf(0.0, -kick), 0, 0), k * 2.0)
		_to(shin_r, Vector3(0.15 + maxf(0.0, kick), 0, 0), k * 2.0)
		foot_l.rotation.x = 0.9
		foot_r.rotation.x = 0.9
		var a := fposmod(gait * 0.9, TAU)
		var b := fposmod(gait * 0.9 + PI, TAU)
		arm_l.rotation = Vector3(-PI + a if a < PI else -(a - PI), 0, 0.12 + (0.45 if a > PI else 0.0) * sin(a - PI))
		arm_r.rotation = Vector3(-PI + b if b < PI else -(b - PI), 0, -0.12 - (0.45 if b > PI else 0.0) * sin(b - PI))
		fore_l.rotation.x = -0.25 - (0.9 * sin(a - PI) if a > PI else 0.35 * sin(a))
		fore_r.rotation.x = -0.25 - (0.9 * sin(b - PI) if b > PI else 0.35 * sin(b))
		_to(torso, Vector3(0, cos(gait * 0.9) * 0.3, 0), k)
		_to(head, Vector3(-0.75, 0, 0), k)
	else:
		_to(leg_l, Vector3(-0.35 + sin(t * 2.4) * 0.4, 0, 0.12), k)
		_to(leg_r, Vector3(-0.35 - sin(t * 2.4) * 0.4, 0, -0.12), k)
		_to(shin_l, Vector3(0.75 - sin(t * 2.4 + 0.6) * 0.35, 0, 0), k)
		_to(shin_r, Vector3(0.75 + sin(t * 2.4 + 0.6) * 0.35, 0, 0), k)
		_to(arm_l, Vector3(-0.5, 0, 0.95 - sin(t * 2.8) * 0.3), k)
		_to(arm_r, Vector3(-0.5, 0, -0.95 + sin(t * 2.8) * 0.3), k)
		_to(fore_l, Vector3(-0.6, 0, 0), k)
		_to(fore_r, Vector3(-0.6, 0, 0), k)
		_to(torso, Vector3.ZERO, k)
		_to(head, Vector3.ZERO, k)


## Right arm on top of whatever the body does: holding, reaching, throwing, hammering
func _actions(_delta: float) -> void:
	if hold > 0.0 and act == "":
		arm_r.rotation = arm_r.rotation.lerp(Vector3(-0.75, 0, -0.12), hold * 0.9)
		fore_r.rotation = fore_r.rotation.lerp(Vector3(-0.85, 0, 0), hold * 0.9)
	if act_l != "":
		var y := clampf(act_lt / act_ll, 0.0, 1.0)
		var kl := smoothstep(0.0, 0.18, y) * (1.0 - smoothstep(0.8, 1.0, y))
		match act_l:
			"scan":
				arm_l.rotation = arm_l.rotation.lerp(Vector3(-1.25, 0.0, -0.25), kl)
				fore_l.rotation = fore_l.rotation.lerp(Vector3(-0.55, 0.0, 0.0), kl)
			"whistle":
				arm_l.rotation = arm_l.rotation.lerp(Vector3(-1.35, 0.0, -0.35), kl)
				fore_l.rotation = fore_l.rotation.lerp(Vector3(-2.1, 0.0, 0.0), kl)
			"press":
				arm_l.rotation = arm_l.rotation.lerp(Vector3(-1.45, 0.0, -0.1), kl)
				fore_l.rotation = fore_l.rotation.lerp(Vector3(-0.2, 0.0, 0.0), kl)
	if act == "":
		return
	var x := clampf(act_t / act_len, 0.0, 1.0)
	match act:
		"reach":
			var k := sin(x * PI)
			arm_r.rotation = arm_r.rotation.lerp(Vector3(-1.5, 0, 0.12), k)
			fore_r.rotation = fore_r.rotation.lerp(Vector3(-0.12, 0, 0), k)
			torso.rotation.x += 0.12 * k
		"throw":
			var a := lerpf(0.0, -2.7, smoothstep(0.0, 0.42, x)) if x < 0.42 else lerpf(-2.7, -0.7, smoothstep(0.42, 0.7, x))
			var k2 := 1.0 - smoothstep(0.75, 1.0, x)
			arm_r.rotation = arm_r.rotation.lerp(Vector3(a, 0, -0.15), k2)
			fore_r.rotation = fore_r.rotation.lerp(Vector3(lerpf(-1.4, -0.1, smoothstep(0.4, 0.65, x)), 0, 0), k2)
			torso.rotation.y += sin(x * TAU) * 0.3
		"climb":
			# (Dec 24: Pilot tips the whole body forward) the hands go through the low door first, close
			# together; one foot on the step, then both legs trail behind and are pulled in
			var k5 := smoothstep(0.02, 0.17, x)
			var flat := smoothstep(0.16, 0.50, x)
			var in2 := smoothstep(0.50, 0.90, x)
			arm_r.rotation = arm_r.rotation.lerp(Vector3(lerpf(-1.35, -2.75, flat), 0, 0.10 * flat), k5)
			arm_l.rotation = arm_l.rotation.lerp(Vector3(lerpf(-1.20, -2.60, flat), 0, -0.10 * flat), k5)
			fore_r.rotation = fore_r.rotation.lerp(Vector3(lerpf(-0.35, -0.12, flat), 0, 0), k5)
			fore_l.rotation = fore_l.rotation.lerp(Vector3(lerpf(-0.45, -0.18, flat), 0, 0), k5)
			var stepk := smoothstep(0.14, 0.32, x) * (1.0 - smoothstep(0.50, 0.70, x))
			var kick := sin(in2 * PI * 2.0) * 0.28
			leg_l.rotation.x = lerpf(-flat * 1.30 * (1.0 - in2), -2.0, stepk) + kick
			shin_l.rotation.x = lerpf(0.10 + 0.25 * in2, 1.55, stepk)
			leg_r.rotation.x = -flat * 1.36 * (1.0 - in2) - kick
			shin_r.rotation.x = 0.06 + 0.30 * in2
			leg_l.rotation.z = 0.0
			leg_r.rotation.z = 0.0
			torso.rotation = Vector3(0.04 * flat, 0, 0)
			head.rotation.x = -0.55 * flat * (1.0 - in2 * 0.6)
		"hammer":
			var a2 := lerpf(-0.8, -2.6, smoothstep(0.0, 0.5, x)) if x < 0.5 else lerpf(-2.6, -0.8, smoothstep(0.5, 0.72, x))
			arm_r.rotation = Vector3(a2, 0, 0.1)
			fore_r.rotation = Vector3(-0.55, 0, 0)
			torso.rotation.x += 0.15


var curl_v := Vector3(0.35, 0.25, 0.25)
var curl_l := Vector3(0.35, 0.25, 0.25)

func _fingers(delta: float, t: float, spd: float, ex: Explorer) -> void:
	var run := smoothstep(Explorer.WALK, Explorer.RUN, spd)
	var rest := Vector3((0.52 if first else 0.34) + sin(t * 0.8) * 0.03, (0.42 if first else 0.24) + sin(t * 0.8 + 1.0) * 0.03, 0.26).lerp(Vector3(1.05, 1.0, 0.6), run)
	if ex.seated:
		rest = Vector3(1.05, 1.0, 0.65)
	if ex.swimming:
		rest = Vector3(0.08, 0.08, 0.1)
	var r := rest
	if hold > 0.0:
		r = rest.lerp(Vector3(0.55, 0.5, 0.35), hold)
	if act == "reach":
		var x := act_t / act_len
		r = Vector3(0.05, 0.03, 0.0) if x < 0.5 else Vector3(0.6, 0.55, 0.4)
	elif act == "throw":
		r = Vector3(0.55, 0.5, 0.4) if act_t / act_len < 0.52 else Vector3(0.05, 0.05, 0.05)
	elif act == "hammer" or gripping:
		r = Vector3(1.0, 1.0, 0.8)
	curl_v = curl_v.lerp(r, minf(1.0, delta * 14.0))
	mat_r.set_shader_parameter("curl", curl_v.x)
	mat_r.set_shader_parameter("curl_i", curl_v.y)
	mat_r.set_shader_parameter("curl_t", curl_v.z)
	var rl := rest
	if act_l == "press":
		rl = Vector3(1.1, 0.05, 0.7)          # (one finger out)
	elif act_l == "whistle":
		rl = Vector3(0.9, 0.35, 0.5)
	curl_l = curl_l.lerp(rl, minf(1.0, delta * 14.0))
	mat_l.set_shader_parameter("curl", curl_l.x)
	mat_l.set_shader_parameter("curl_i", curl_l.y)
	mat_l.set_shader_parameter("curl_t", curl_l.z)


var gripping := false            # a tool is in the right hand


## First person arms: called with the camera's transform every frame
var fp_swim := 0.0

func fp_update(cam: Transform3D, ex: Explorer, delta: float) -> void:
	if not first:
		return
	fp.visible = ex.zoom < 1.35                 # (zoomed in your own arms would fill the picture)
	trunk_view(cam, ex)
	fp_swim = clampf(ex.swim_k * 4.0, 0.0, 1.0)
	# (Dec 24, like Minecraft) the arms hang straight down at your sides: looking ahead you do not
	# see them at all. They come up when you look down, when you hold or do something, and a little
	# when you run.
	var down := smoothstep(0.22, 0.90, -ex.pitch)
	var low := maxf(0.0, -ex.pitch - 0.25)
	var arm_pitch := low * 0.62
	# from the level of the body into the (tilted) space of the arms
	var level := Basis(Vector3.RIGHT, -(ex.pitch + arm_pitch))
	fp.global_transform = Transform3D(cam.basis.orthonormalized() * Basis(Vector3.RIGHT, arm_pitch), cam.origin)
	var t := Time.get_ticks_msec() / 1000.0
	var spd := ex.vel.length()
	var move := smoothstep(0.1, 1.2, spd) if ex.on_ground else 0.0
	var run := smoothstep(Explorer.WALK + 0.2, Explorer.RUN - 0.4, spd)
	# the hands lag behind when you turn
	var d := ex.look_d
	ex.look_d = Vector2.ZERO
	sway = (sway + d * 0.35).limit_length(0.09)
	sway = sway.lerp(Vector2.ZERO, minf(1.0, delta * 9.0))
	var s := sin(gait)
	var c2 := absf(cos(gait))
	var br := sin(t * 1.9) * 0.003
	var drop := clampf(-ex.fall * 0.012, -0.05, 0.06) if air > 0.05 else -land * 0.05
	for sx: float in [1.0, -1.0]:
		var right := sx > 0.0
		# where the elbow is and where the hand points (camera space: -z ahead)
		var ph := s if right else -s
		var wk := move * (1.0 - run)
		# hanging: elbow beside the ribs, hand beside the hip; they swing with the steps
		var eb := Vector3(sx * 0.315, -0.56, 0.02 - ph * 0.045 * wk)
		var hb := Vector3(sx * 0.300, -0.86 + absf(ph) * 0.02 * wk, -0.06 - ph * 0.17 * wk)
		# looking down: the forearms come forward a little, so that you see your own hands
		eb = eb.lerp(Vector3(sx * 0.315, -0.53, -0.02 - ph * 0.03 * wk), down)
		hb = hb.lerp(Vector3(sx * 0.255, -0.68 + ph * 0.02 * wk, -0.27 - ph * 0.08 * wk), down)
		# running: bent elbows, the fists swing up into the lower edge of the view
		if run > 0.0:
			eb = eb.lerp(Vector3(sx * 0.31, -0.50, 0.04 - ph * 0.14), run * move)
			hb = hb.lerp(Vector3(sx * (0.22 - maxf(ph, 0.0) * 0.05), -0.46 + ph * 0.10, -0.26 - ph * 0.14), run * move)
		var elbow := level * eb
		var hand := level * hb
		if ex.seated:
			hand = Vector3(sx * 0.11, -0.25, -0.44)
			elbow = Vector3(sx * 0.27, -0.38, -0.08)
		if ex.swimming:
			var ga := fposmod(gait * 0.9 + (0.0 if right else PI), TAU)
			hand = Vector3(sx * (0.1 + 0.2 * smoothstep(0.0, 1.0, sin(ga) * 0.5 + 0.5)), -0.18 - 0.1 * cos(ga), -0.45 - 0.16 * cos(ga))
			elbow = Vector3(sx * 0.34, -0.34, -0.05 - 0.1 * cos(ga))
		var roll := 0.25
		if right:
			if hold > 0.0:
				# what you hold is in the lower right corner, the forearm pointing up to it
				hand = hand.lerp(Vector3(0.215, -0.235, -0.43) + Vector3(sin(gait) * 0.010, -c2 * 0.012, 0) * move, hold)
				elbow = elbow.lerp(Vector3(0.36, -0.52, -0.20), hold)
				roll = lerpf(roll, 1.35, hold)
			var x := clampf(act_t / act_len, 0.0, 1.0)
			match act:
				"reach":
					var k := sin(x * PI)
					hand = hand.lerp(Vector3(0.07, -0.06, -0.66), k)
					elbow = elbow.lerp(Vector3(0.2, -0.22, -0.3), k)
					roll = lerpf(roll, 0.9, k)
				"throw":
					var w := smoothstep(0.0, 0.4, x) * (1.0 - smoothstep(0.42, 0.62, x))
					var f := smoothstep(0.42, 0.62, x) * (1.0 - smoothstep(0.7, 1.0, x))
					hand = hand.lerp(Vector3(0.3, 0.12, -0.25), w).lerp(Vector3(0.04, -0.03, -0.68), f)
					elbow = elbow.lerp(Vector3(0.36, -0.12, 0.0), w).lerp(Vector3(0.18, -0.2, -0.32), f)
				"hammer":
					var w2 := smoothstep(0.0, 0.5, x) * (1.0 - smoothstep(0.52, 0.7, x))
					hand = Vector3(0.17, -0.2, -0.5).lerp(Vector3(0.24, 0.08, -0.36), w2)
					elbow = Vector3(0.31, -0.42, -0.16).lerp(Vector3(0.32, -0.16, -0.05), w2)
		elif act_l != "":
			var y := clampf(act_lt / act_ll, 0.0, 1.0)
			var k3 := smoothstep(0.0, 0.2, y) * (1.0 - smoothstep(0.8, 1.0, y))
			match act_l:
				"scan":
					# the wrist computer in front of you, its screen towards your eyes
					hand = hand.lerp(Vector3(-0.10, -0.13, -0.42), k3)
					elbow = elbow.lerp(Vector3(-0.38, -0.27, -0.24), k3)
					roll = lerpf(roll, -0.5, k3)
				"whistle":
					hand = hand.lerp(Vector3(-0.05, -0.20, -0.20), k3)
					elbow = elbow.lerp(Vector3(-0.32, -0.40, -0.26), k3)
				"press":
					hand = hand.lerp(Vector3(-0.08, -0.08, -0.60), k3)
					elbow = elbow.lerp(Vector3(-0.24, -0.26, -0.26), k3)
		var off := Vector3(-sway.x * 0.9, -sway.y * 0.8 + br * (1.0 if right else -1.0) + drop, 0)
		elbow += off * 0.6
		hand += off
		place_arm(right, elbow, hand, roll, FP_SCALE)


## One arm of the first person view: where the elbow and the wrist are (in the space of `fp`)
func place_arm(right: bool, elbow: Vector3, hand: Vector3, roll: float, big: float) -> void:
	var sx := 1.0 if right else -1.0
	var piv := fpa_r if right else fpa_l
	(piv.get_child(0) as Node3D).scale = Vector3.ONE * big
	var dir := (hand - elbow).normalized()
	# the arm model hangs along -y; its front (+z, thumb side) turns up / inwards
	var yb := -dir
	# (an arm that hangs down has the thumb in front, one that points ahead has it on top)
	var front := Vector3(-sx * sin(roll), cos(roll), -1.6 * maxf(0.0, -dir.y))
	front = (front - yb * front.dot(yb)).normalized()
	var xb := yb.cross(front)
	piv.transform = Transform3D(Basis(xb, yb, front), hand - dir * 0.128 * big)
	# the sleeve: from the real shoulder of the body to this elbow
	var sh: Node3D = arm_r if right else arm_l
	var a0 := fp.global_transform.affine_inverse() * sh.global_position
	a0 += Vector3(sx * 0.03, 0.0, 0.03)
	# (swimming the body lies behind you: its shoulders would pull the sleeves right through the picture)
	a0 = a0.lerp(Vector3(sx * 0.27, -0.40, 0.16), fp_swim)
	var b0 := piv.position
	var ax := a0 - b0
	var ln := maxf(ax.length(), 0.05)
	var yu := ax / ln
	var zu := (Vector3.BACK - yu * yu.z).normalized()
	var um: MeshInstance3D = fp_up_r if right else fp_up_l
	um.transform = Transform3D(Basis(yu.cross(zu), yu, zu) * Basis.from_scale(Vector3(big * 0.8, ln, big * 0.8)), b0)


## Strapped into the seat of the capsule: hips and legs still, the arms are placed by the cockpit
func seat_pose() -> void:
	hips.position = Vector3(0, L_LEG, 0)
	hips.rotation = Vector3.ZERO
	torso.rotation = Vector3(-0.10, 0, 0)
	head.rotation = Vector3.ZERO
	for sx: float in [1.0, -1.0]:
		var hp := leg_l if sx > 0.0 else leg_r
		var kn := shin_l if sx > 0.0 else shin_r
		hp.rotation = Vector3(-1.46, 0, sx * 0.16)
		kn.rotation = Vector3(1.30, 0, 0)
	foot_l.rotation.x = 0.15
	foot_r.rotation.x = 0.15


# ================================================================== shows and tools
## Repairing / building: the explorer itself is paused then, the body animates on its own
var showing := false

func show_mode(on: bool) -> void:
	showing = on
	process_mode = Node.PROCESS_MODE_ALWAYS if on else Node.PROCESS_MODE_INHERIT


func _process(delta: float) -> void:
	if showing:
		var ex := get_parent() as Explorer
		ex.vel = Vector3.ZERO
		animate(ex, delta)


static func hammer() -> Node3D:
	var k := Kit.new()
	k.add(turned([Vector2(0.001, 0.0), Vector2(0.011, 0.004), Vector2(0.0125, 0.03), Vector2(0.011, 0.1), Vector2(0.009, 0.11)].map(func(q: Vector2) -> Vector2: return Vector2(q.x, 0.11 - q.y)), 12), DARK, RUBBER, at(Vector3.ZERO, Vector3(PI * 0.5, 0, 0)))
	k.add(turned([Vector2(0.0085, 0.27), Vector2(0.0085, 0.1)], 12), GREY, METAL, at(Vector3.ZERO, Vector3(PI * 0.5, 0, 0)))
	k.add(rbox(Vector3(0.021, 0.044, 0.02), 0.007), HARD, SHELL, at(Vector3(0, 0, 0.262)))
	k.add(turned([Vector2(0.001, 0.072), Vector2(0.019, 0.071), Vector2(0.0225, 0.066), Vector2(0.0225, 0.048), Vector2(0.018, 0.04)], 16), GREY, METAL, at(Vector3(0, 0, 0.262)))
	k.add(turned([Vector2(0.018, -0.04), Vector2(0.021, -0.046), Vector2(0.021, -0.06), Vector2(0.012, -0.074), Vector2(0.001, -0.076)], 16), ORANGE, SHELL, at(Vector3(0, 0, 0.262)))
	k.add(rbox(Vector3(0.0225, 0.007, 0.0215), 0.004), ORANGE, SHELL, at(Vector3(0, 0.018, 0.262)))
	var n := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = k.mesh()
	mi.material_override = make_mat()
	n.add_child(mi)
	return n
