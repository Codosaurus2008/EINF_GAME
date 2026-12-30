class_name RockKit
extends RefCounted
## (Dec 23) Rock and earth: layered cliffs that really stand in the ground, caves, and floating
## islands - solid soil with a meadow on top, rock and roots hanging underneath, and open air
## below: you can walk on them and walk through under them.

const ROCK := """
shader_type spatial;
uniform sampler2D cli_a : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cli_n : filter_linear_mipmap, repeat_enable;
uniform sampler3D noise3 : filter_linear, repeat_enable;
uniform vec4 color : source_color = vec4(0.45, 0.42, 0.38, 1.0);
uniform vec4 soil : source_color = vec4(0.30, 0.22, 0.15, 1.0);
uniform vec4 moss : source_color = vec4(0.22, 0.32, 0.12, 1.0);
uniform float moss_k = 0.6;
uniform float tile = 0.28;
uniform float soil_y = -999.0;       // above this height of the model it is soil, not rock
uniform vec4 glow : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 inner : source_color = vec4(0.0, 0.0, 0.0, 1.0);        // the light of what glows inside a cave
global uniform float sw_wet;
global uniform float sw_snow;
varying vec3 lp;
varying vec3 ln;
varying vec3 wu;
varying vec3 wn;
varying vec3 vx;
varying vec3 vy;
varying vec3 vz;
void vertex() {
	vx = normalize((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	vy = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vz = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
	vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	lp = VERTEX * sc;
	ln = normalize(NORMAL / sc);
	wn = normalize((MODEL_MATRIX * vec4(NORMAL / (sc * sc), 0.0)).xyz);
	wu = normalize((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
}
void fragment() {
	vec3 b = pow(abs(normalize(ln)), vec3(5.0));
	b /= b.x + b.y + b.z;
	vec3 q = lp * tile;
	vec4 a = vec4(0.0);
	vec4 n = vec4(0.0);
	vec2 bx = vec2(0.0);
	vec2 bz = vec2(0.0);
	a += texture(cli_a, vec2(q.z, -q.y)) * b.x;
	vec4 nx = texture(cli_n, vec2(q.z, -q.y));
	a += texture(cli_a, vec2(q.x, -q.y) + 0.37) * b.z;
	vec4 nz = texture(cli_n, vec2(q.x, -q.y) + 0.37);
	vec4 ay = texture(cli_a, q.xz * 1.3);
	vec4 ny = texture(cli_n, q.xz * 1.3);
	a += ay * b.y;
	n = nx * b.x + nz * b.z + ny * b.y;
	vec3 m1 = texture(noise3, lp * 0.06).rgb;
	vec3 m2 = texture(noise3, lp * 0.31).rgb;
	float up = dot(normalize(wn), wu);
	vec3 base = mix(color.rgb, soil.rgb, smoothstep(soil_y - 0.5, soil_y + 0.2, lp.y + (m2.b - 0.5) * 1.2) * step(-900.0, soil_y));
	vec3 c = base * a.rgb * 2.381 * (0.45 + 0.55 * n.a) * (0.72 + 0.56 * (m1.b * 0.6 + m2.g * 0.4));
	// dark streaks where water runs down
	c *= 1.0 - 0.35 * smoothstep(0.55, 0.8, texture(noise3, vec3(lp.x * 0.35, lp.y * 0.03, lp.z * 0.35)).b) * (1.0 - abs(up));
	float mk = smoothstep(0.35, 0.8, up + (m2.b - 0.5) * 0.9 + (a.a - 0.5) * 0.3) * moss_k;
	c = mix(c, moss.rgb * (0.55 + 0.9 * m2.g) * (0.6 + 0.8 * a.a), mk);
	float sn = smoothstep(0.35, 0.8, up) * sw_snow;
	ALBEDO = mix(c * (1.0 - sw_wet * 0.3), vec3(0.9, 0.93, 1.0), sn) * (0.40 + 0.60 * COLOR.r);      // (dark cracks, feet and caves)
	ROUGHNESS = clamp(mix(0.86, 0.95, mk) - sw_wet * 0.45, 0.1, 1.0);
	SPECULAR = 0.35;
	vec3 nn = normalize(ln);
	vec2 tx = (nx.xy * 2.0 - 1.0) * b.x;
	vec2 tz = (nz.xy * 2.0 - 1.0) * b.z;
	vec2 ty = (ny.xy * 2.0 - 1.0) * b.y;
	nn += vec3(tz.x + ty.x, tx.y + tz.y, tx.x + ty.y) * 1.1 * (1.0 - mk * 0.6);
	nn = normalize(nn);
	NORMAL = normalize(vx * nn.x + vy * nn.y + vz * nn.z);
	AO = COLOR.r * mix(1.0, n.a, 0.8) * (0.55 + 0.45 * smoothstep(-1.0, 0.4, up));
	// glowing cracks: as thin as a pixel at most, far away they melt into a faint glow (no sparkling)
	float gw = fwidth(m2.r);
	EMISSION = glow.rgb * smoothstep(0.030 + gw * 1.6, gw * 0.4, abs(m2.r - 0.5)) * (0.030 / (0.030 + gw * 1.3)) * (0.55 + 0.75 * m2.g) * (1.0 - mk);
	EMISSION += inner.rgb * c * n.a * max(COLOR.b - COLOR.r, 0.0) * 2.2;
}
"""
static var _sh: Shader = null
static var _mats := {}


static func material(col: Color, moss := Color("#5a7a2c"), moss_k := 0.6, soil_y := -999.0, soil := Color("#5a4632"), glow := Color.BLACK, inner := Color.BLACK) -> ShaderMaterial:
	var key := "%s|%s|%.2f|%.1f|%s|%s|%s" % [col.to_html(), moss.to_html(), moss_k, soil_y, soil.to_html(), glow.to_html(), inner.to_html()]
	if not _mats.has(key):
		ExploreShaders.ensure_globals()
		if _sh == null:
			_sh = ShaderStore.of(ROCK)
		var m := ShaderMaterial.new()
		m.shader = _sh
		for e: Array in [["cli_a", Looks.tex("cliff_a")], ["cli_n", Looks.tex("cliff_n")], ["noise3", Looks.noise3()], ["color", col], ["moss", moss], ["moss_k", moss_k], ["soil_y", soil_y], ["soil", soil], ["glow", glow], ["inner", inner]]:
			m.set_shader_parameter(str(e[0]), e[1])
		_mats[key] = m
	return _mats[key]


## What grows on rocks of a planet (the colour of its meadow), and how much
static func moss_of(pid: String) -> Array:
	var k: Dictionary = Meadow.KIND.get(pid, {})
	if k.is_empty():
		return [Color("#5a5a4a"), 0.0]
	return [Color(k["deep"]).lerp(k["light"], 0.4), {"aquora": 0.75, "verdis": 0.9, "mycelia": 0.7, "glacia": 0.85, "voltara": 0.35, "solara": 0.25, "ferrum": 0.1, "pebble": 0.3}.get(pid, 0.4)]


static var _n1: FastNoiseLite = null


static func _nz(p: Vector3) -> float:
	if _n1 == null:
		_n1 = FastNoiseLite.new()
		_n1.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_n1.frequency = 1.0
		_n1.fractal_octaves = 3
	return _n1.get_noise_3dv(p)


## Which way round do the triangles go? (Dec 26: the towers were inside out - only their far side was
## drawn, half a hill that always turned its open side to you. Now the shape itself is asked.)
static func outside(v: PackedVector3Array, idx: PackedInt32Array) -> PackedInt32Array:
	var c := Vector3.ZERO
	for p in v:
		c += p
	c /= maxf(v.size(), 1.0)
	var vol := 0.0
	for q in range(0, idx.size() - 2, 3):
		vol += (v[idx[q]] - c).dot((v[idx[q + 2]] - c).cross(v[idx[q + 1]] - c))
	if vol >= 0.0:
		return idx
	var out := idx.duplicate()
	for q in range(0, idx.size() - 2, 3):
		out[q + 1] = idx[q + 2]
		out[q + 2] = idx[q + 1]
	return out


## shade = how much light reaches every corner (1 = all of it): the foot, the cracks, the inside of a cave
## lit = how much of the light inside a cave falls on it
static func _commit(v: PackedVector3Array, idx: PackedInt32Array, shade := PackedFloat32Array(), lit := PackedFloat32Array()) -> ArrayMesh:
	idx = outside(v, idx)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	var col := PackedColorArray()
	col.resize(v.size())
	col.fill(Color.WHITE)
	for i in mini(shade.size(), v.size()):
		var s := clampf(shade[i], 0.0, 1.0)
		col[i] = Color(s, s, clampf(s + lit[i], 0.0, 1.0) if i < lit.size() else s)
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_INDEX] = idx
	var st := SurfaceTool.new()
	st.create_from_arrays(arr)
	st.generate_normals()
	return Geo.keep(st.commit(), st.commit_to_arrays())


## A standing rock tower: layered ledges, a broken outline, its foot deep in the ground.
## rx, rz = half widths (m), h = height above the ground
static func tower(rng: RandomNumberGenerator, rx: float, rz: float, h: float, deep := 1.6) -> ArrayMesh:
	var seg := 26
	var rows := maxi(8, int(h * 2.2) + 5)
	var off := Vector3(rng.randf(), rng.randf(), rng.randf()) * 60.0
	var lean := Vector2(rng.randf_range(-0.12, 0.12), rng.randf_range(-0.12, 0.12))
	var v := PackedVector3Array()
	var sd := PackedFloat32Array()
	var idx := PackedInt32Array()
	# ledges: every layer sticks out a little more or less than the one below
	var led: Array = []
	for i in rows + 1:
		led.append(rng.randf_range(-0.09, 0.09))
	for i in rows:
		var k := i / float(rows - 1)
		var y := lerpf(-deep, h, k)
		var kk := clampf(y / h, 0.0, 1.0)
		var taper := lerpf(1.18, 0.74, kk) * (1.0 - smoothstep(0.90, 1.0, kk) * 0.18)
		if y < 0.4:
			taper *= 1.0 + minf(0.4 - y, 2.0) * 0.13              # the foot spreads into the ground
		for q in seg:
			var a := TAU * q / seg
			var o := Vector2(cos(a), sin(a))
			# a squarish outline with cracks running up
			var sq := 1.0 / pow(pow(absf(o.x), 3.0) + pow(absf(o.y), 3.0), 1.0 / 3.0)
			var big := _nz(Vector3(o.x * 0.9, y * 0.10, o.y * 0.9) + off)
			var mid := _nz(Vector3(o.x * 2.6, y * 0.35, o.y * 2.6) + off * 1.7)
			var crack := absf(_nz(Vector3(o.x * 2.0, y * 0.05, o.y * 2.0) + off * 2.3))
			var r := taper * lerpf(1.0, sq, 0.55) * (1.0 + big * 0.42 + mid * 0.13 + float(led[i]) - 0.20 * (1.0 - smoothstep(0.0, 0.10, crack)))
			v.append(Vector3(o.x * rx * r + lean.x * y, y + mid * 0.25 * kk, o.y * rz * r + lean.y * y))
			var hollow := float(led[mini(i + 1, rows)]) - float(led[i])         # (under an overhanging layer it is darker)
			sd.append(lerpf(0.52, 1.0, smoothstep(0.0, 1.8, y)) * (0.62 + 0.38 * smoothstep(0.0, 0.10, crack)) * (1.0 - clampf(hollow * 2.4, 0.0, 0.34)))
	for i in rows - 1:
		for q in seg:
			var a0 := i * seg + q
			var a1 := i * seg + (q + 1) % seg
			idx.append_array(PackedInt32Array([a0, a0 + seg, a1, a1, a0 + seg, a1 + seg]))
	# the top: gently domed, uneven
	var base := (rows - 1) * seg
	var prev := base
	var cen := Vector3.ZERO
	for q in seg:
		cen += v[base + q]
	cen /= seg
	for ring in 3:
		var k := 1.0 - (ring + 1) / 4.0
		var first := v.size()
		for q in seg:
			var p := cen.lerp(v[base + q], k)
			p.y += (1.0 - k) * 0.25 + _nz(p * 0.7 + off) * 0.28
			v.append(p)
		for q in seg:
			var q1 := (q + 1) % seg
			idx.append_array(PackedInt32Array([prev + q, first + q, prev + q1, prev + q1, first + q, first + q1]))
		prev = first
	var c := v.size()
	v.append(cen + Vector3(0, 0.3 + _nz(cen * 0.7 + off) * 0.28, 0))
	for q in seg:
		idx.append_array(PackedInt32Array([prev + q, c, prev + (q + 1) % seg]))
	return _commit(v, idx, sd)


## (Dec 26) A cave you can walk into: one hollow hill of layered rock, open in front (+z), its walls deep in the
## ground, getting darker towards its end. w = half its width, h = its height, l = its length (m). Before, it was
## three towers with slabs across and a black ball behind them - from the side you saw through under the slabs.
static func cave(rng: RandomNumberGenerator, w: float, h: float, l: float) -> ArrayMesh:
	var off := Vector3(rng.randf(), rng.randf(), rng.randf()) * 60.0
	var v := PackedVector3Array()
	var sd := PackedFloat32Array()
	var gl := PackedFloat32Array()
	var idx := PackedInt32Array()
	var seg := 26
	var deep := 3.4
	var bend := rng.randf_range(-0.22, 0.22)
	# from the closed back over the outside to the mouth, then inside back to its end: [z, size, inside?, light]
	var rows: Array = []
	for i in 13:
		var k := i / 12.0
		rows.append([-1.0 + 1.0 * k, pow(sin(minf(k * 1.25, 1.0) * PI * 0.5), 0.62), 0.0, 1.0])
	rows.append([0.02, 0.93, 0.15, 0.9])
	for i in 11:
		var k := i / 10.0
		rows.append([-0.80 * k, lerpf(1.0, 0.80, k) * pow(maxf(cos(k * PI * 0.5), 0.0), 0.35), 1.0, lerpf(0.88, 0.13, pow(k, 0.7))])
	for ri in rows.size():
		var e: Array = rows[ri]
		var ins := float(e[2])
		for q in seg + 1:
			var k := q / float(seg)
			var a := lerpf(-0.5, PI + 0.5, k)
			var up := maxf(sin(a), 0.0)
			var o := Vector3(-cos(clampf(a, 0.0, PI)), up, 0.0)
			# the wall goes on straight down into the earth
			var sink := maxf(maxf(-a, a - PI), 0.0) / 0.5 * deep
			var sz := float(e[1])
			var z := float(e[0]) * l
			var at := Vector3(o.x * w, o.y * h, z * 0.8)
			var big := _nz(at * 0.16 + off)
			var mid := _nz(at * 0.55 + off * 1.7)
			var led := sin((o.y * h * sz - sink) * 2.6 + big * 5.0) * 0.035          # layers
			var crack := absf(_nz(Vector3(at.x * 0.35, at.y * 0.06, at.z * 0.35) + off * 2.3))
			var gro := 1.0 + (big * 0.42 + mid * 0.16 + led - 0.10 * (1.0 - smoothstep(0.0, 0.10, crack))) * (1.0 - ins * 0.62)
			var thick := lerpf(1.0, 0.60 + 0.05 * mid, ins)
			var foot := 1.0 + 0.16 * (1.0 - smoothstep(0.0, 0.35, o.y)) * (1.0 - ins)
			var p := Vector3(o.x * w * sz * gro * thick * foot, o.y * h * sz * gro * lerpf(1.0, 0.66, ins) - sink, z)
			# the mouth is broken off unevenly, the roof reaches further forward than the walls
			p.z += (mid * 0.09 + big * 0.10 + (o.y - 0.4) * 0.16) * l * smoothstep(-0.45, 0.0, float(e[0]))
			p.x += bend * p.z * p.z / l
			v.append(p + Vector3(0.0, 0.0, l * 0.5))
			var s := float(e[3])
			if ins < 0.5:
				s *= lerpf(0.55, 1.0, smoothstep(0.0, 1.8, p.y)) * (0.66 + 0.34 * smoothstep(0.0, 0.10, crack))
			else:
				s *= 0.75 + 0.5 * maxf(mid, 0.0)
			sd.append(s)
			gl.append(ins * smoothstep(0.02, 0.45, -float(e[0])) * (0.62 - 0.40 * o.y) * (0.8 + mid) * 0.5)
	var n := seg + 1
	for i in rows.size() - 1:
		for q in seg:
			var a0 := i * n + q
			idx.append_array(PackedInt32Array([a0, a0 + n, a0 + 1, a0 + 1, a0 + n, a0 + n + 1]))
	return _commit(v, idx, sd, gl)


## A vent: a low cone of layers that the hot water left behind, its foot running out into the ground, a crater on
## top (foot, mouth = radii, h = height)
static func vent(rng: RandomNumberGenerator, foot: float, mouth: float, h: float) -> ArrayMesh:
	var off := Vector3(rng.randf(), rng.randf(), rng.randf()) * 60.0
	var v := PackedVector3Array()
	var sd := PackedFloat32Array()
	var gl := PackedFloat32Array()
	var idx := PackedInt32Array()
	var seg := 28
	var rows: Array = []                       # [radius, height, light, glow]
	rows.append([foot * 1.5, -1.5, 0.6, 0.0])
	for i in 12:
		var k := i / 11.0
		var terrace := 0.055 * sin(k * 26.0) * (1.0 - k)
		rows.append([lerpf(foot, mouth * 1.12, pow(k, 0.55)) * (1.0 + terrace), h * pow(k, 1.15) - 0.12 * (1.0 - k), lerpf(0.62, 1.0, smoothstep(0.0, 0.35, k)) * (1.0 - maxf(terrace, 0.0) * 4.0), 0.0])
	rows.append([mouth * 0.92, h * 0.97, 0.8, 0.15])
	rows.append([mouth * 0.80, h - mouth * 0.5, 0.35, 0.65])
	rows.append([mouth * 0.62, h - mouth * 0.95, 0.15, 0.85])
	for i in rows.size():
		var e: Array = rows[i]
		for q in seg:
			var a := TAU * q / seg
			var o := Vector3(cos(a), 0, sin(a))
			var big := _nz(o * 0.9 + off)
			var mid := _nz(o * 2.6 + Vector3(0, float(e[1]) * 0.7, 0) + off * 1.7)
			var rr := float(e[0]) * (1.0 + big * 0.30 + mid * 0.12)
			var top := smoothstep(h * 0.6, h, float(e[1]))
			v.append(o * rr + Vector3(0, float(e[1]) + (big * 0.30 + mid * 0.14) * h * top, 0))
			sd.append(float(e[2]) * (0.85 + 0.3 * mid))
			gl.append(float(e[3]))
	for i in rows.size() - 1:
		for q in seg:
			var a0 := i * seg + q
			var a1 := i * seg + (q + 1) % seg
			idx.append_array(PackedInt32Array([a0, a0 + seg, a1, a1, a0 + seg, a1 + seg]))
	return _commit(v, idx, sd, gl)


## A bow of rock standing on two broad feet (w = distance of the feet, h = height of its middle)
static func arch(rng: RandomNumberGenerator, w: float, h: float, thick: float) -> ArrayMesh:
	var seg := 16
	var rows := 34
	var off := Vector3(rng.randf(), rng.randf(), rng.randf()) * 60.0
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	for i in rows:
		var k := i / float(rows - 1)
		# from under the ground on one side to under the ground on the other
		var a := lerpf(-0.16, PI + 0.16, k)
		var c := Vector3(-cos(a) * w * 0.5 * (1.0 + 0.10 * absf(cos(a))), sin(a) * h, _nz(Vector3(k * 2.2, 0, 0) + off) * 0.9)
		var tan := Vector3(sin(a) * w * 0.5, cos(a) * h, 0).normalized()
		var side := Vector3(-tan.y, tan.x, 0)
		var foot := pow(absf(cos(a)), 2.5)
		var r := thick * (0.72 + 0.75 * foot)
		for q in seg:
			var g := TAU * q / seg
			var o := side * cos(g) + Vector3.BACK * sin(g) * 1.12
			var big := _nz((c + o * thick) * 0.28 + off)
			var mid := _nz((c + o * thick) * 0.9 + off * 1.7)
			var led := sin(c.y * 3.1 + big * 5.0) * 0.06
			v.append(c + o * r * (1.0 + big * 0.45 + mid * 0.16 + led))
	for i in rows - 1:
		for q in seg:
			var a0 := i * seg + q
			var a1 := i * seg + (q + 1) % seg
			idx.append_array(PackedInt32Array([a0, a1, a0 + seg, a1, a1 + seg, a0 + seg]))
	return _commit(v, idx)


## A loose boulder: a broken, flat-faced stone, sunk a little into the ground (r = 1)
static func boulder(rng: RandomNumberGenerator) -> ArrayMesh:
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 18
	sm.rings = 11
	var arr := sm.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var off := Vector3(rng.randf(), rng.randf(), rng.randf()) * 50.0
	# split faces: planes that cut the round stone
	var cuts: Array = []
	for i in 9:
		var d := Vector3(rng.randfn(), rng.randfn() * 0.8, rng.randfn()).normalized()
		cuts.append([d, rng.randf_range(0.62, 0.92)])
	for i in verts.size():
		var p := verts[i] * (1.0 + _nz(verts[i] * 0.8 + off) * 0.35)
		for c: Array in cuts:
			var e := p.dot(c[0]) - float(c[1])
			if e > 0.0:
				p -= Vector3(c[0]) * e * 0.92
		p += p.normalized() * _nz(verts[i] * 3.1 + off) * 0.05
		p.y = p.y * 0.78 + 0.28
		verts[i] = p
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	return _weld(verts, idx)


## Same as _commit, but points at the same place share their normal (no seams on a sphere)
static func _weld(v: PackedVector3Array, idx: PackedInt32Array) -> ArrayMesh:
	var at := {}
	var nv := PackedVector3Array()
	var mp := PackedInt32Array()
	for p in v:
		var key := Vector3i((p * 2000.0).round())
		if not at.has(key):
			at[key] = nv.size()
			nv.append(p)
		mp.append(int(at[key]))
	var ni := PackedInt32Array()
	for q in range(0, idx.size(), 3):
		var a := mp[idx[q]]
		var b := mp[idx[q + 1]]
		var c := mp[idx[q + 2]]
		if a != b and b != c and a != c:
			ni.append_array(PackedInt32Array([a, b, c]))
	var sd := PackedFloat32Array()
	for p in nv:
		sd.append(lerpf(0.58, 1.0, smoothstep(-0.25, 0.45, p.y)))         # (a stone is darker near the ground)
	return _commit(nv, ni, sd)


# ================================================================== floating islands
## The shape of one island: everything about it can be asked at any place (x, z in its own flat
## frame, metres), so walking on it and drawing it always agree.
class Isle:
	var pos := Vector3.ZERO          # the middle of its top (planet space)
	var up := Vector3.UP
	var ex := Vector3.RIGHT
	var ez := Vector3.BACK
	var r := 3.0
	var deep := 2.0
	var ph := 0.0
	var hill := 0.3

	func edge(a: float) -> float:
		return r * (1.0 + 0.14 * sin(a * 2.0 + ph) + 0.09 * sin(a * 3.0 + ph * 2.1) + 0.05 * sin(a * 5.0 + ph * 3.7))

	func top(x: float, z: float) -> float:
		var q := sqrt(x * x + z * z) / r
		return hill * (0.5 * sin(x * 0.9 + ph) * cos(z * 0.8 + ph * 1.3) + 0.35 * sin(x * 2.1 + z * 1.7 + ph)) - 0.14 * q * q * q * q * minf(r * 0.4, 1.0)

	func bottom(x: float, z: float) -> float:
		var d := sqrt(x * x + z * z)
		var q := clampf(d / maxf(edge(atan2(z, x)), 0.01), 0.0, 1.0)
		var spikes := 0.75 + 0.5 * RockKit._nz(Vector3(x * 0.9, ph * 3.0, z * 0.9)) + 0.25 * RockKit._nz(Vector3(x * 2.4, ph, z * 2.4))
		return -0.35 - deep * pow(1.0 - q, 0.72) * clampf(spikes, 0.3, 1.5)

	## [x, z, inside?] of a point
	func local(p: Vector3) -> Vector3:
		var d := p - pos
		return Vector3(d.dot(ex), d.dot(up), d.dot(ez))

	func inside(l: Vector3, grow := 0.0) -> bool:
		var d2 := l.x * l.x + l.z * l.z
		var e := edge(atan2(l.z, l.x)) + grow
		return d2 < e * e

	func at(x: float, y: float, z: float) -> Vector3:
		return pos + ex * x + up * y + ez * z


static func isle_mesh(o: Isle) -> ArrayMesh:
	var seg := clampi(int(o.r * 7.0), 20, 56)
	var rings := clampi(int(o.r * 1.8), 4, 12)
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	# top
	v.append(Vector3(0, o.top(0, 0), 0))
	for i in rings:
		var k := (i + 1) / float(rings)
		for q in seg:
			var a := TAU * q / seg
			var d := o.edge(a) * k
			v.append(Vector3(cos(a) * d, o.top(cos(a) * d, sin(a) * d), sin(a) * d))
	for q in seg:
		idx.append_array(PackedInt32Array([0, 1 + q, 1 + (q + 1) % seg]))
	for i in rings - 1:
		for q in seg:
			var a0 := 1 + i * seg + q
			var a1 := 1 + i * seg + (q + 1) % seg
			idx.append_array(PackedInt32Array([a0, a0 + seg, a1, a1, a0 + seg, a1 + seg]))
	# the side: a rounded lip of soil, then the ragged underside down to the middle
	var last := 1 + (rings - 1) * seg
	for i in rings + 2:
		var first := v.size()
		var k := 1.0 - float(i) / (rings + 2)
		for q in seg:
			var a := TAU * q / seg
			var e := o.edge(a)
			var d := e * (1.015 if i == 0 else k)
			var x := cos(a) * d
			var z := sin(a) * d
			var y := (o.top(cos(a) * e, sin(a) * e) - 0.20) if i == 0 else o.bottom(x, z)
			v.append(Vector3(x, y, z))
		for q in seg:
			var a0 := last + q
			var a1 := last + (q + 1) % seg
			var b0 := first + q
			var b1 := first + (q + 1) % seg
			idx.append_array(PackedInt32Array([a0, b0, a1, a1, b0, b1]))
		last = first
	var c := v.size()
	v.append(Vector3(0, o.bottom(0, 0), 0))
	for q in seg:
		idx.append_array(PackedInt32Array([last + q, c, last + (q + 1) % seg]))
	return _commit(v, idx)
