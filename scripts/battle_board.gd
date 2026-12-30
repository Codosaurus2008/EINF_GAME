class_name BattleBoard
extends Node3D
## (Dec 24) The arena of a battle. Real hexagonal slabs of the planet's own stone - ice, mossy rock,
## coral sand, iron plates, sun-carved gold ... - lie in a frame. Your half is held by the ship's white
## and orange frame with lamps and your flag; the other half is overgrown by the Umbra: black thorns,
## violet veins that creep over the slabs. The more combats you win, the further the darkness retreats.

const SHADER := "shader_type spatial;
render_mode specular_schlick_ggx;
uniform sampler3D noise3 : repeat_enable, filter_linear;
uniform sampler2D cells : repeat_enable, filter_linear_mipmap;
uniform vec4 c0 : source_color; uniform vec4 c1 : source_color; uniform vec4 c2 : source_color; uniform vec4 gl : source_color;
uniform int kind = 0;
uniform float rough = 0.8; uniform float metal = 0.0;
uniform float umbra = 1.0; uniform float x0 = -8.0; uniform float x1 = 8.0;
varying vec3 wp; varying vec3 lp; varying flat vec4 cu; varying vec3 wn;
void vertex() { lp = VERTEX; cu = INSTANCE_CUSTOM; VERTEX.y += (cu.y - 0.5) * 0.030 * step(cu.x, 1.5); wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = NORMAL; }
float hexd(vec2 p) { p = abs(p); return max(p.x * 0.8660254 + p.y * 0.5, p.y); }
float n3(vec3 p) { return texture(noise3, p).r; }
float line(float d, float w) { float f = fwidth(d) + 0.0008; return 1.0 - smoothstep(w, w + f * 1.4, abs(d)); }
void fragment() {
	vec2 q = lp.xz;
	float r = hexd(q);               // 0 middle .. 0.84 edge
	float top = smoothstep(0.7, 0.95, wn.y);
	float sd = cu.y * 7.31;
	float ca = cos(sd * 9.0), sa = sin(sd * 9.0);
	vec2 u = mat2(vec2(ca, sa), vec2(-sa, ca)) * q + vec2(sd * 3.1, sd * 1.7);
	vec3 w = vec3(u.x, wp.y * 0.7 + sd, u.y);
	// (Dec 24) details never finer than a pixel: they fade out where the slabs are far away
	float px = max(length(dFdx(q)), length(dFdy(q)));
	float dk = 1.0 - smoothstep(0.004, 0.014, px);
	float a = n3(w * 0.23); float b = texture(noise3, w * 0.71 + 0.3).g; float c = mix(0.5, texture(noise3, w * 1.7 + 0.6).b, mix(0.55, 1.0, dk)); float d = mix(0.5, texture(noise3, w * 4.3).r, dk);
	float f = a * 0.5 + b * 0.30 + c * 0.16 + d * 0.04;
	vec4 ce = texture(cells, u * 0.23); vec4 ce2 = texture(cells, u * 0.71 + 0.3);
	vec3 col = mix(c0.rgb, c1.rgb, smoothstep(0.34, 0.66, f + (cu.y - 0.5) * 0.16));
	float ro = rough; float me = metal; vec3 em = vec3(0.0);
	float hgt = f * 0.34 + d * 0.05;
	float crack = 1.0 - smoothstep(0.0, 0.030, ce.r);
	float fine = 1.0 - smoothstep(0.0, 0.05, ce2.r);
	// cast concrete: grey, stained, full of small pores; what the planet made of it lies on top
	vec3 conc = mix(vec3(0.255, 0.245, 0.225), vec3(0.375, 0.362, 0.332), smoothstep(0.30, 0.70, b * 0.6 + a * 0.4 + (cu.z - 0.5) * 0.30));
	conc *= 0.93 + 0.14 * c;
	float pore = (1.0 - smoothstep(0.03, 0.10, texture(cells, u * 1.9 + 0.17).r)) * smoothstep(0.46, 0.60, c) * dk;
	conc *= 1.0 - pore * 0.35;
	float stain = smoothstep(0.52, 0.72, texture(noise3, w * 0.52 + 0.71).r);
	conc = mix(conc, conc * vec3(0.70, 0.60, 0.48), stain * 0.55);
	float split = line(ce.r - 0.004, 0.005) * smoothstep(0.56, 0.62, a) * step(0.55, cu.z);       // a hairline crack in some of them
	conc *= 1.0 - split * 0.60;
	float ch = hgt * 0.4 - pore * 0.05 - split * 0.10;
	if (kind == 0) {          // moon dust in the corners
		float dust = smoothstep(0.44, 0.62, a * 0.5 + b * 0.3 + smoothstep(0.45, 0.85, r) * 0.20); col = mix(conc, mix(col, c2.rgb, 0.25), dust * 0.75); hgt = mix(ch, hgt * 0.6 + dust * 0.08, dust);
	} else if (kind == 1) {   // ice: deep blue inside, white cracks, frost at the edge
		float deep = n3(vec3(u * 0.5 + (VIEW.xz) * 0.25, sd)); col = mix(c0.rgb, c1.rgb, smoothstep(0.35, 0.65, deep)); col = mix(col, conc * 0.9, 0.30); col = mix(col, c2.rgb, clamp(crack * 0.6 + fine * 0.12, 0.0, 1.0)); float fr = smoothstep(0.54, 0.86, r + (b - 0.5) * 0.5); col = mix(col, c2.rgb * 0.86, fr * 0.70); ro = mix(0.14, 0.70, max(fr, crack * 0.5)); em = c0.rgb * 0.05; hgt = b * 0.08 - crack * 0.06 + fr * 0.05;
	} else if (kind == 2) {   // fungus wood: growth rings, glowing threads
		float ring = length(q + (vec2(a, b) - 0.5) * 0.35); float rg = abs(fract(ring * 7.0 + c * 0.7) - 0.5) * 2.0; col = mix(mix(col, c2.rgb, smoothstep(0.45, 1.0, rg) * 0.20), conc, 0.28); col *= 0.92 + 0.16 * d; em = gl.rgb * line(ce.r - 0.012, 0.006) * smoothstep(0.52, 0.64, b) * (0.7 + 0.3 * sin(TIME * 1.3 + sd * 9.0)) * 0.55; hgt = b * 0.10 + rg * 0.05;
	} else if (kind == 3) {   // washed up sand on the concrete, puddles
		float sand = smoothstep(0.47, 0.60, a * 0.55 + b * 0.30 + smoothstep(0.40, 0.85, r) * 0.15); float rip = sin((u.x + b * 0.9) * 26.0) * 0.5 + 0.5; col = mix(conc, mix(c0.rgb, c1.rgb, 0.35 + 0.4 * rip * dk) , sand * 0.80); float wet = smoothstep(0.42, 0.36, a) * (1.0 - sand); col *= 1.0 - wet * 0.42; ro = mix(0.88, 0.08, wet); hgt = mix(mix(ch, 0.0, wet), 0.05 + rip * 0.035, sand);
	} else if (kind == 4) {   // moss over cast leaves
		float carve = line(r - 0.44, 0.016) + line(r - 0.52, 0.008) + (line(q.x * 0.5 + q.y * 0.8660, 0.007) + line(q.x * 0.5 - q.y * 0.8660, 0.007) + line(q.x, 0.007)) * step(r, 0.44); carve = min(carve, 1.0); float moss = smoothstep(0.50, 0.62, b * 0.55 + a * 0.32 + smoothstep(0.45, 0.85, r) * 0.24); col = conc * (1.0 - carve * 0.38); col = mix(col, c2.rgb * (0.75 + 0.5 * c), moss * 0.88); ro = mix(ro, 1.0, moss); hgt = ch - carve * 0.10 * (1.0 - moss) + moss * (0.05 + c * 0.10);
	} else if (kind == 5) {   // forged iron with rivets, rust
		float brush = texture(noise3, vec3(u.x * 0.25, u.y * 2.2, sd)).r; col *= 0.86 + 0.28 * brush; float an = atan(q.y, q.x); vec2 rv = vec2(abs(fract(an / 1.0471975 + 0.5) - 0.5) * 1.05 * r, r - 0.70); float riv = smoothstep(0.055, 0.045, length(rv)); float rust = smoothstep(0.50, 0.66, b); col = mix(col, c1.rgb * 1.2, riv); col = mix(col, c2.rgb, rust * 0.65 * (1.0 - riv)); me = metal * (1.0 - rust * 0.8); float seam = line(r - 0.60, 0.012); hgt = brush * 0.03 + riv * 0.22 - seam * 0.10; col *= 1.0 - seam * 0.5;
	} else if (kind == 6) {   // storm slate with veins of light
		col = mix(col, conc, 0.35) * (0.90 + 0.20 * c); float v = line(ce.r - 0.010, 0.004) * smoothstep(0.46, 0.62, b); float run = smoothstep(0.75, 1.0, n3(vec3(u * 0.4, TIME * 0.35))) ; em = gl.rgb * v * (0.22 + 2.0 * run); hgt = ch - crack * 0.05;
	} else if (kind == 7) {   // a cast sun, desert sand in the relief
		float an = atan(q.y, q.x); float rays = smoothstep(0.35, 0.5, abs(fract(an / 6.2831853 * 12.0) - 0.5)) * step(0.27, r) * step(length(q), 0.60); float cv = min(line(length(q) - 0.23, 0.014) + rays * 0.6 + line(length(q) - 0.64, 0.010), 1.0); float sd2 = smoothstep(0.46, 0.60, a * 0.5 + b * 0.34 + smoothstep(0.45, 0.85, r) * 0.18); col = mix(conc * vec3(1.06, 0.98, 0.84), col * 0.80, 0.25 + sd2 * 0.55); col *= 1.0 - cv * 0.30; hgt = ch - cv * 0.09 + sd2 * 0.04;
	} else {                  // the Sun: burnt slabs over embers
		col = mix(col, conc * 0.55, 0.45); em = gl.rgb * (pow(crack, 2.0) * 1.1 + fine * 0.05) * (0.7 + 0.3 * sin(TIME * 0.9 + a * 20.0)); ro = 0.45; hgt = ch - crack * 0.06;
	}
	// darkness: from the Umbra's edge towards the middle
	float far = smoothstep(x0, x1, wp.x);
	float smoke = texture(noise3, vec3(wp.xz * 0.045, TIME * 0.02)).r * 0.6 + texture(noise3, vec3(wp.xz * 0.15 + 0.4, TIME * 0.03)).g * 0.4;
	float dark = smoothstep(0.46, 0.60, far * 0.62 * umbra + smoke * 0.55 - 0.06) * step(0.01, umbra) * smoothstep(0.42, 0.56, far) * step(cu.x, 1.5);
	vec4 cw = texture(cells, wp.xz * 0.085 + 0.13);
	float vein = (1.0 - smoothstep(0.004, 0.026, cw.r)) * smoothstep(0.40, 0.55, far * 0.6 * umbra + smoke * 0.5) * smoothstep(0.45, 0.55, far) * step(0.01, umbra) * step(cu.x, 1.5);
	col = mix(col, vec3(0.105, 0.070, 0.150) + col * 0.30, dark * 0.82);       // (dusk, not night: creatures must stand out)
	em += vec3(0.42, 0.06, 0.75) * vein * (0.55 + 0.45 * sin(TIME * 1.6 - wp.x * 1.1)) * 1.5;
	ro = mix(ro, 0.28, dark * 0.7); em *= 1.0 - dark * 0.3 * step(vein, 0.01);
	// relief from the height
	vec3 dpx = dFdx(VERTEX); vec3 dpy = dFdy(VERTEX); float hx = dFdx(hgt); float hy = dFdy(hgt);
	vec3 r1 = cross(dpy, NORMAL); vec3 r2 = cross(NORMAL, dpx); float det = dot(dpx, r1);
	NORMAL = normalize(abs(det) * NORMAL - sign(det) * (hx * r1 + hy * r2) * 0.80);
	// the joint is dark, the rim carries the colour of its side
	float ed = smoothstep(0.835, 0.775, r);
	col *= mix(0.42, 1.0, max(ed, 0.0));
	vec3 side = cu.x < 0.5 ? vec3(0.62, 0.80, 0.50) : (cu.x < 1.5 ? vec3(0.90, 0.15, 0.10) : vec3(0.88, 0.80, 0.64));
	float rim = line(r - 0.770, 0.0190) * top;
	float gone = smoothstep(0.60, 0.68, b * 0.55 + c * 0.45) * 0.75;      // the paint has come off here and there
	col = mix(col, side * 0.62, rim * (1.0 - gone)); ro = mix(ro, 0.6, rim); me *= 1.0 - rim;
	em += side * rim * (1.0 - gone) * (cu.x > 1.5 ? 0.16 : 0.42);
	em += side * smoothstep(0.62, 0.80, r) * top * 0.030;
	if (cu.w > 0.5) { em += vec3(1.0, 0.70, 0.20) * top * (0.30 + 0.12 * sin(TIME * 6.0) + rim * 1.5); }
	ALBEDO = col * 0.80; ROUGHNESS = ro; METALLIC = me; SPECULAR = 0.45; EMISSION = em; AO = mix(0.5, 1.0, ed); AO_LIGHT_AFFECT = 0.5;
}
"

## kind, colours (two of the stone, one extra), glow, roughness, metal
const LOOK := {
	"pebble": [0, "#5a4f46", "#8d7d6c", "#a88a64", "#000000", 0.92, 0.0],
	"glacia": [1, "#1d5c8c", "#5aa7d0", "#e8f6ff", "#6fd8ff", 0.15, 0.0],
	"mycelia": [2, "#5a4370", "#82609a", "#8a5a80", "#22e8cc", 0.85, 0.0],
	"aquora": [3, "#8f8468", "#b9ad88", "#5f9a94", "#4fe0ff", 0.75, 0.0],
	"verdis": [4, "#5a5f54", "#858c78", "#3c6a26", "#a0ff60", 0.88, 0.0],
	"ferrum": [5, "#4e525a", "#7c8290", "#7a3a20", "#ff6a1c", 0.42, 0.75],
	"voltara": [6, "#484870", "#6c6ca4", "#5a5a8c", "#6fb4ff", 0.55, 0.1],
	"solara": [7, "#a8743c", "#cf9c58", "#e8c890", "#ffd870", 0.85, 0.0],
	"sun": [8, "#46302a", "#6a483a", "#5a2a14", "#ff7a18", 0.3, 0.0],
}

var mat: ShaderMaterial
var mm: MultiMesh
var ids := {}                       # Vector2i -> instance
var custom: Array[Color] = []
var retreat := 1.0
var want := 1.0
var lamps: Array = []
var flag: MeshInstance3D
static var _hexm: ArrayMesh


static func slab() -> ArrayMesh:
	if _hexm != null:
		return _hexm
	# rings from the middle over the bevel down the side: [radius, height, normal's upward part]
	var rings := [[0.0, 0.0, 1.0], [0.30, 0.0, 1.0], [0.60, 0.0, 1.0], [0.90, 0.0, 1.0], [0.930, -0.006, 0.85], [0.952, -0.026, 0.45], [0.960, -0.055, 0.05], [0.960, -0.36, 0.0]]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cs := Hex.corners(Vector2.ZERO, 1.0)
	for s in 6:
		var a := Vector3(-cs[s].y, 0, cs[s].x)
		var b := Vector3(-cs[(s + 1) % 6].y, 0, cs[(s + 1) % 6].x)
		var out := (a + b).normalized()
		for i in rings.size() - 1:
			var p: Array = rings[i]
			var q: Array = rings[i + 1]
			var np := (out * sqrt(1.0 - float(p[2]) * float(p[2])) + Vector3.UP * float(p[2])).normalized()
			var nq := (out * sqrt(1.0 - float(q[2]) * float(q[2])) + Vector3.UP * float(q[2])).normalized()
			var v := [a * float(p[0]) + Vector3.UP * float(p[1]), b * float(p[0]) + Vector3.UP * float(p[1]), a * float(q[0]) + Vector3.UP * float(q[1]), b * float(q[0]) + Vector3.UP * float(q[1])]
			for t: Array in [[0, 2, 1], [1, 2, 3]]:
				var tri := [v[t[0]], v[t[1]], v[t[2]]]
				var nn := [np if t[0] < 2 else nq, np if t[1] < 2 else nq, np if t[2] < 2 else nq]
				if ((tri[1] - tri[0]) as Vector3).cross(tri[2] - tri[0]).dot(nn[0] + nn[1] + nn[2]) > 0.0:
					var x: Vector3 = tri[1]
					tri[1] = tri[2]
					tri[2] = x
					var y: Vector3 = nn[1]
					nn[1] = nn[2]
					nn[2] = y
				for k in 3:
					st.set_normal(nn[k])
					st.add_vertex(tri[k])
	_hexm = st.commit()
	return _hexm


## cells: [Vector2i, place, your side?], bench: places
func build(id: String, accent: Color, cells: Array, bench: Array) -> void:
	var k: Array = LOOK.get(id, LOOK["pebble"])
	mat = ShaderMaterial.new()
	mat.shader = ShaderStore.of(SHADER)
	mat.set_shader_parameter("noise3", Looks.noise3())
	PodModel.glass_mat(Color.WHITE)
	mat.set_shader_parameter("cells", PodModel._cells)
	mat.set_shader_parameter("kind", k[0])
	for i in 3:
		mat.set_shader_parameter("c%d" % i, Color(str(k[1 + i])))
	mat.set_shader_parameter("gl", Color(str(k[4])))
	mat.set_shader_parameter("rough", k[5])
	mat.set_shader_parameter("metal", k[6])
	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = slab()
	mm.instance_count = cells.size() + bench.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	var lo := Vector3(INF, 0, INF)
	var hi := Vector3(-INF, 0, -INF)
	var n := 0
	for c: Array in cells:
		var p: Vector3 = c[1]
		lo = Vector3(minf(lo.x, p.x), 0, minf(lo.z, p.z))
		hi = Vector3(maxf(hi.x, p.x), 0, maxf(hi.z, p.z))
		mm.set_instance_transform(n, Transform3D(Basis.IDENTITY, p))
		custom.append(Color(0.0 if c[2] else 1.0, rng.randf(), rng.randf(), 0.0))
		ids[c[0]] = n
		n += 1
	for p: Vector3 in bench:
		mm.set_instance_transform(n, Transform3D(Basis.IDENTITY, p))
		custom.append(Color(2.0, rng.randf(), rng.randf(), 0.0))
		n += 1
	for i in n:
		mm.set_instance_custom_data(i, custom[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	add_child(mi)
	mat.set_shader_parameter("x0", lo.x)
	mat.set_shader_parameter("x1", hi.x)
	_frame(id, accent, lo - Vector3(1.05, 0, 1.12), hi + Vector3(1.05, 0, 1.12), bench)


func light(c: Vector2i, on: bool) -> void:
	if not ids.has(c):
		return
	var i: int = ids[c]
	custom[i].a = 1.0 if on else 0.0
	mm.set_instance_custom_data(i, custom[i])


## 1 = the Umbra's half is dark, 0 = all light
func set_darkness(k: float, at_once := false) -> void:
	want = k
	if at_once:
		retreat = k
		mat.set_shader_parameter("umbra", k)


func _process(delta: float) -> void:
	if absf(want - retreat) > 0.001:
		retreat = move_toward(retreat, want, delta * 0.25)
		mat.set_shader_parameter("umbra", retreat)
	var t := Time.get_ticks_msec() / 1000.0
	for i in lamps.size():
		var l: Array = lamps[i]
		(l[0] as OmniLight3D).light_energy = float(l[1]) * (0.9 + 0.1 * sin(t * (1.7 if i < 2 else 3.1) + i * 2.0))


# ------------------------------------------------------------------ the frame
func _frame(id: String, accent: Color, lo: Vector3, hi: Vector3, bench: Array) -> void:
	var mid := (lo.x + hi.x) * 0.5
	var W := Suit.HARD
	var O := Suit.ORANGE
	var D := Suit.DARK
	var G := Suit.GREY
	var bed := StandardMaterial3D.new()
	bed.albedo_color = Color("#12100e")
	bed.roughness = 0.9
	var k := Suit.Kit.new()
	# the bed under the slabs: dark, light of the side shines up through the joints
	for e: Array in [[lo.x, mid, Color(0.26, 0.40, 0.20)], [mid, hi.x, Color(0.45, 0.06, 0.05)]]:
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(float(e[1]) - float(e[0]), 0.30, hi.z - lo.z)
		b.mesh = bm
		var m2 := bed.duplicate() as StandardMaterial3D
		m2.emission_enabled = true
		m2.emission = e[2]
		m2.emission_energy_multiplier = 0.07
		b.material_override = m2
		b.position = Vector3((float(e[0]) + float(e[1])) * 0.5, -0.24, (lo.z + hi.z) * 0.5)
		add_child(b)
	# your half: the ship's frame - white beams with orange corners, lamps, cables, hazard stripes
	var z0 := lo.z - 0.18
	var z1 := hi.z + 0.18
	var xl := lo.x - 0.18
	var len_x := mid - xl
	for z: float in [z0, z1]:
		k.add(Suit.rbox(Vector3(len_x * 0.5, 0.17, 0.17), 0.05, 3), W, Suit.SHELL, Suit.at(Vector3(xl + len_x * 0.5, -0.12, z)))
		k.add(Suit.rbox(Vector3(len_x * 0.5, 0.022, 0.05), 0.02, 2), D, Suit.RUBBER, Suit.at(Vector3(xl + len_x * 0.5, 0.055, z)))
		for i in 9:
			k.add(Suit.ball(0.030, 10, 6), Suit.TEAL, Suit.GLOW, Suit.at(Vector3(xl + 0.8 + i * (len_x - 1.2) / 8.0, 0.075, z)))
		for i in 5:
			k.add(Suit.rbox(Vector3(0.05, 0.178, 0.178), 0.03, 2), O, Suit.SHELL, Suit.at(Vector3(xl + 0.5 + i * (len_x - 0.8) / 4.0, -0.12, z)))
	k.add(Suit.rbox(Vector3(0.17, 0.17, (z1 - z0) * 0.5), 0.05, 3), W, Suit.SHELL, Suit.at(Vector3(xl, -0.12, (z0 + z1) * 0.5)))
	for i in 14:
		k.add(Suit.rbox(Vector3(0.175, 0.02, 0.10), 0.02, 2), O if i % 2 == 0 else D, Suit.SHELL, Suit.at(Vector3(xl, 0.052, lerpf(z0 + 0.7, z1 - 0.7, i / 13.0)), Vector3(0, 0.5, 0)))
	for z: float in [z0, z1]:
		# corner post with a lamp
		var c := Vector3(xl, 0, z)
		k.add(Suit.rbox(Vector3(0.30, 0.24, 0.30), 0.08, 4), O, Suit.SHELL, Suit.at(c + Vector3(0, -0.10, 0)))
		k.add(Suit.turned([Vector2(0.001, 1.34), Vector2(0.10, 1.32), Vector2(0.13, 1.24), Vector2(0.08, 1.16)], 20), W, Suit.SHELL, Suit.at(c))
		k.add(Suit.turned([Vector2(0.075, 1.17), Vector2(0.09, 1.08), Vector2(0.09, 0.98), Vector2(0.07, 0.92)], 18), Suit.TEAL, Suit.GLOW, Suit.at(c))
		k.add(Suit.turned([Vector2(0.10, 0.93), Vector2(0.11, 0.86), Vector2(0.05, 0.80), Vector2(0.05, 0.22), Vector2(0.12, 0.12)], 18), G, Suit.METAL, Suit.at(c))
		k.add(Suit.hose([c + Vector3(0.05, 0.75, 0), c + Vector3(0.35, 0.40, 0), c + Vector3(0.55, 0.05, 0)], 0.022, 8), D, Suit.RUBBER)
		_lamp(c + Vector3(0.3, 1.1, 0), Color("#ffcf8a"), 0.9)
	# the bench: a row of launch seats in the same frame
	if not bench.is_empty():
		var b0: Vector3 = bench[0]
		var b1: Vector3 = bench[bench.size() - 1]
		var bx0 := b0.x - 1.15
		var bx1 := b1.x + 1.15
		var bz := b0.z
		var bb := MeshInstance3D.new()
		var bm2 := BoxMesh.new()
		bm2.size = Vector3(bx1 - bx0, 0.30, 2.1)
		bb.mesh = bm2
		bb.material_override = bed
		bb.position = Vector3((bx0 + bx1) * 0.5, -0.24, bz)
		add_child(bb)
		for z: float in [bz - 1.12, bz + 1.12]:
			k.add(Suit.rbox(Vector3((bx1 - bx0) * 0.5, 0.13, 0.10), 0.04, 3), W, Suit.SHELL, Suit.at(Vector3((bx0 + bx1) * 0.5, -0.13, z)))
			for i in bench.size() + 1:
				k.add(Suit.rbox(Vector3(0.05, 0.138, 0.108), 0.03, 2), O, Suit.SHELL, Suit.at(Vector3(lerpf(bx0 + 0.1, bx1 - 0.1, i / float(bench.size())), -0.13, z)))
		for x: float in [bx0, bx1]:
			k.add(Suit.rbox(Vector3(0.10, 0.13, 1.22), 0.04, 3), W, Suit.SHELL, Suit.at(Vector3(x, -0.13, bz)))
			k.add(Suit.ball(0.06, 14, 10), Suit.TEAL, Suit.GLOW, Suit.at(Vector3(x, 0.04, bz)))
	var fm := MeshInstance3D.new()
	fm.mesh = k.mesh()
	var fmat := Suit.make_mat()
	fmat.set_shader_parameter("wsize", 3.0)
	fm.material_override = fmat
	add_child(fm)
	_flag(Vector3(xl, 0, z0))
	_floodlights(lo, hi)
	# the other half: thorns of the Umbra
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id) + 5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var xr := hi.x + 0.18
	var root := func(p: Vector3, d: Vector3, s: float) -> void:
		var sd := d.cross(Vector3.UP).normalized() * rng.randf_range(-0.5, 0.5)
		st.append_from(CMesh.horn(Vector3.ZERO, (Vector3.UP * rng.randf_range(0.7, 1.2) + d * rng.randf_range(0.2, 0.7) + sd) * s, 0.13 * s, d * -0.35 * s + sd * 0.4, 7, 0.3), 0, Transform3D(Basis.IDENTITY, p))
	for z: float in [z0, z1]:
		var x := mid + 0.15
		while x < xr:
			var o := Vector3(0, 0, -1.0 if z < 0.0 else 1.0)
			var far := (x - mid) / (xr - mid)
			root.call(Vector3(x, -0.22, z + rng.randf_range(-0.1, 0.1)), o + Vector3(rng.randf_range(-0.6, 0.6), 0, 0), rng.randf_range(0.42, 0.85) * (0.55 + far) * (1.0 if z < 0.0 else 0.50))
			x += rng.randf_range(0.18, 0.34)
	var zz := z0
	while zz < z1:
		root.call(Vector3(xr + rng.randf_range(-0.1, 0.12), -0.22, zz), Vector3(1, 0, rng.randf_range(-0.6, 0.6)), rng.randf_range(0.65, 1.45))
		zz += rng.randf_range(0.22, 0.42)
	for z: float in [z0, z1]:
		for i in 6:
			var a := TAU * i / 6.0
			root.call(Vector3(xr, -0.2, z) + Vector3(cos(a), 0, sin(a)) * 0.12, Vector3(cos(a), 0, sin(a)), rng.randf_range(1.1, 2.3) * (1.0 if z < 0.0 else 0.7))
	st.generate_normals()
	var th := MeshInstance3D.new()
	th.mesh = st.commit()
	var tm := WorldProps.std(Color("#120b1a"), 0.22, 0.25)
	tm.rim_enabled = true
	tm.rim = 0.9
	tm.rim_tint = 0.2
	tm.emission_enabled = true
	tm.emission = Color("#3a0a66")
	tm.emission_energy_multiplier = 0.35
	th.material_override = tm
	add_child(th)
	for z: float in [z0, z1]:
		# a watching eye on each corner
		var e := MeshInstance3D.new()
		e.mesh = Suit.ball(0.20, 20, 14)
		e.material_override = WorldProps.std(Color("#a8231c"), 0.12, 0.0, Color("#c4281c"), 1.4)
		e.position = Vector3(xr, 0.62, z)
		add_child(e)
		var pu := MeshInstance3D.new()
		pu.mesh = Suit.ball(0.17, 16, 10)
		pu.material_override = WorldProps.std(Color("#08030c"), 0.05)
		pu.position = Vector3(xr - 0.08, 0.62, z + 0.03)
		pu.scale = Vector3(0.9, 0.95, 0.25)
		add_child(pu)
		_lamp(Vector3(xr - 0.4, 0.9, z), Color("#d0503a"), 1.0)


func _lamp(p: Vector3, c: Color, e: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = c
	l.light_energy = e
	l.omni_range = 5.5
	l.omni_attenuation = 1.4
	l.position = p
	add_child(l)
	lamps.append([l, e])


## (Dec 24) Three floodlights of your crew stand beside the field: old film lamps on tripods, with
## round heads and a bundle of cable. At night and in bad weather they light the whole board, so
## every creature stands out. (The light is always on, only weaker by day: no new shader later.)
var spot: SpotLight3D
var faces: StandardMaterial3D
func flood(k: float) -> void:
	if spot != null:
		spot.light_energy = 0.25 + 6.5 * k
	if faces != null:
		faces.emission_energy_multiplier = 0.35 + 2.6 * k


func _floodlights(lo: Vector3, hi: Vector3) -> void:
	var xl := lo.x - 1.15
	var mid := (lo + hi) * 0.5
	var k := Suit.Kit.new()
	faces = StandardMaterial3D.new()
	faces.albedo_color = Color("#fff1d6")
	faces.emission_enabled = true
	faces.emission = Color("#ffdca8")
	faces.roughness = 0.4
	for p: Vector3 in [Vector3(xl - 0.25, -0.35, lo.z + 1.3), Vector3(xl - 0.55, -0.35, mid.z + 0.6), Vector3(lo.x + (hi.x - lo.x) * 0.34, -0.35, lo.z - 1.35)]:
		var h := 2.05
		for i in 3:
			var a := TAU * i / 3.0 + p.z
			k.add(Suit.hose([p + Vector3(0, 0.95, 0), p + Vector3(cos(a) * 0.42, 0.0, sin(a) * 0.42)], 0.030, 8), Suit.ORANGE, Suit.SHELL)
			k.add(Suit.ball(0.05, 10, 6), Suit.DARK, Suit.RUBBER, Suit.at(p + Vector3(cos(a) * 0.42, 0.02, sin(a) * 0.42)))
		k.add(Suit.hose([p + Vector3(0, 0.70, 0), p + Vector3(0, h, 0)], 0.036, 10), Suit.GREY, Suit.METAL)
		k.add(Suit.rbox(Vector3(0.07, 0.07, 0.07), 0.02, 2), Suit.DARK, Suit.RUBBER, Suit.at(p + Vector3(0, 0.95, 0)))
		k.add(Suit.hose([p + Vector3(0.05, h, 0), p + Vector3(0.10, 0.8, 0.10), p + Vector3(0.34, 0.03, 0.26), p + Vector3(0.72, 0.03, 0.10)], 0.018, 8), Suit.DARK, Suit.RUBBER)
		# the crossbar and the two heads look at the middle of the field
		var to := (mid - p)
		to.y = 0.0
		var yaw := atan2(to.x, to.z)
		var head := Transform3D(Basis(Vector3.UP, yaw), p + Vector3(0, h, 0))
		k.add(Suit.rbox(Vector3(0.44, 0.030, 0.030), 0.02, 2), Suit.GREY, Suit.METAL, head)
		for sx: float in [-0.30, 0.30]:
			var tl := head * Suit.at(Vector3(sx, 0.02, 0.05), Vector3(PI * 0.5 + 0.42, 0, 0))
			k.add(Suit.turned([Vector2(0.001, -0.20), Vector2(0.12, -0.19), Vector2(0.19, -0.10), Vector2(0.235, 0.06), Vector2(0.255, 0.10), Vector2(0.255, 0.13), Vector2(0.225, 0.13), Vector2(0.215, 0.09)], 24), Suit.HARD, Suit.HULL, tl)
			var f := MeshInstance3D.new()
			f.mesh = Suit.turned([Vector2(0.001, 0.112), Vector2(0.12, 0.106), Vector2(0.217, 0.088)], 24)
			f.material_override = faces
			f.transform = tl
			f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(f)
	var m := MeshInstance3D.new()
	m.mesh = k.mesh()
	var mt := Suit.make_mat()
	mt.set_shader_parameter("wsize", 1.6)
	m.material_override = mt
	add_child(m)
	spot = SpotLight3D.new()
	spot.light_color = Color("#ffe4bd")
	spot.light_energy = 0.25
	spot.spot_range = 24.0
	spot.spot_attenuation = 0.35
	spot.spot_angle = 40.0
	spot.spot_angle_attenuation = 0.55
	spot.shadow_enabled = true
	spot.shadow_blur = 1.4
	spot.shadow_bias = 0.10
	spot.shadow_normal_bias = 3.0
	var o := mid + Vector3(-7.5, 10.5, 6.0)
	spot.transform = Transform3D(Basis.looking_at(mid + Vector3(0.6, 0, 0.4) - o, Vector3.UP), o)
	add_child(spot)


## Your flag waves behind your half: a sun over a dark world
func _flag(p: Vector3) -> void:
	var pole := MeshInstance3D.new()
	pole.mesh = CMesh.cyl(0.025, 0.03, 2.9, 10)
	pole.material_override = WorldProps.std(Color("#b7b2a4"), 0.35, 0.6)
	pole.position = p + Vector3(0.02, 1.45, -0.28)
	add_child(pole)
	flag = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1.7, 1.0)
	pm.subdivide_width = 24
	pm.subdivide_depth = 6
	pm.orientation = PlaneMesh.FACE_Z
	flag.mesh = pm
	var m := ShaderMaterial.new()
	m.shader = ShaderStore.of("shader_type spatial; render_mode cull_disabled; varying float sh;
void vertex() { float k = UV.x; float a = k * 7.0 - TIME * 4.2; VERTEX.z += sin(a) * 0.13 * k + sin(a * 0.5 + UV.y * 3.0) * 0.08 * k; VERTEX.y -= k * k * 0.10; sh = cos(a) * k; NORMAL = normalize(vec3(-cos(a) * 0.75 * k, 0.0, 1.0)); }
void fragment() { vec2 p = (UV - vec2(0.42, 0.5)) * vec2(1.7, 1.0); float r = length(p); float an = atan(p.y, p.x);
	vec3 c = mix(vec3(0.42, 0.385, 0.30), vec3(0.50, 0.465, 0.365), UV.x);
	float f = fwidth(r) * 1.2; float ray = smoothstep(0.30, 0.36, abs(fract(an / 6.2831853 * 14.0) - 0.5)) ;
	c = mix(c, vec3(0.42, 0.075, 0.030), (1.0 - smoothstep(0.36, 0.36 + f, r)) * smoothstep(0.235, 0.235 + f, r) * ray);
	c = mix(c, vec3(0.55, 0.16, 0.035), 1.0 - smoothstep(0.205, 0.205 + f, r));
	float d2 = length(p - vec2(0.10, 0.10)); c = mix(c, vec3(0.07, 0.065, 0.06), (1.0 - smoothstep(0.17, 0.17 + f, d2)));
	float st = step(0.90, UV.x); c = mix(c, vec3(0.32, 0.055, 0.030), st);
	float hem = step(0.96, abs(UV.y - 0.5) * 2.0); c *= 1.0 - hem * 0.4;
	float we = 0.92 + 0.08 * sin(UV.x * 520.0) * sin(UV.y * 310.0);
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	ALBEDO = c * we * (0.9 + 0.25 * sh); ROUGHNESS = 0.85; BACKLIGHT = c * 0.4; }")
	flag.material_override = m
	flag.position = p + Vector3(0.90, 2.35, -0.28)
	add_child(flag)
