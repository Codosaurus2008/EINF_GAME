class_name Minerals
extends RefCounted
## (Dec 24) What "grows" where nothing can grow: on worlds without liquid water the ground is
## alive with crystals instead of plants - all of them real things from geology:
##   frostflower, rimefan, penitente   ice that grows out of the cold air and sharp blades of snow (Glacia)
##   beads, geode, obsidian            drops of molten rock from meteor hits, crystal caves in a stone (Pebble)
##   sulfur, ironbloom, fumarole       crusts and needles around hot vents (Ferrum)
##   fulgurite, bismuth                sand melted by lightning, metal that grows in stairs (Voltara)
##   sandrose, halite, selenite        desert roses, salt cubes, giant gypsum beams (Solara)
##   quartz                            crystals of every colour
## Each is one mesh with flat facets. Vertex colour rgb; alpha 1 = takes the plant's own tint
## (INSTANCE_CUSTOM in the meadow, `tint` for the big ones). UV.y = height (0 ground .. 1 top).

const KINDS := ["quartz", "frostflower", "rimefan", "penitente", "beads", "geode", "obsidian", "sulfur", "ironbloom", "fumarole", "fulgurite", "bismuth", "sandrose", "halite", "selenite"]

## gloss, clear, iridescent, glow
const LOOK := {
	"quartz": [0.92, 0.7, 0.0, 0.10], "frostflower": [0.55, 0.85, 0.0, 0.05], "rimefan": [0.5, 0.8, 0.0, 0.04], "penitente": [0.55, 0.65, 0.0, 0.03],
	"beads": [0.95, 0.35, 0.12, 0.0], "geode": [0.75, 0.5, 0.0, 0.10], "obsidian": [0.97, 0.1, 0.06, 0.0], "sulfur": [0.6, 0.5, 0.0, 0.05],
	"ironbloom": [0.6, 0.1, 0.18, 0.0], "fumarole": [0.25, 0.0, 0.0, 0.0], "fulgurite": [0.6, 0.2, 0.0, 0.12], "bismuth": [0.85, 0.0, 0.85, 0.05],
	"stone": [0.12, 0.0, 0.0, 0.0], "agave": [0.35, 0.55, 0.0, 0.02], "lotus": [0.3, 0.7, 0.0, 0.10], "coral": [0.4, 0.45, 0.0, 0.06], "ember": [0.5, 0.6, 0.0, 1.0],
	"sandrose": [0.35, 0.25, 0.0, 0.0], "halite": [0.85, 0.75, 0.0, 0.03], "selenite": [0.9, 0.8, 0.0, 0.06],
}

const SHADER := "shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
uniform float reach = 18.0;
uniform vec3 centre = vec3(0.0);
uniform float gloss = 0.8;
uniform float clear = 0.5;
uniform float irid = 0.0;
uniform float glow = 0.0;
uniform float pulse = 0.0;
uniform float big = 0.0;
uniform vec4 tint : source_color = vec4(1.0);
global uniform vec3 sw_capsule;
global uniform float sw_snow;
global uniform float sw_wet;
varying vec3 v_c;
varying float v_h;
varying float v_r;
varying vec3 v_n;
void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 up = normalize(root - centre);
	float r = fract(dot(root, vec3(3.17, 5.31, 7.73)));
	if (big < 0.5) {
		float dist = distance(root, CAMERA_POSITION_WORLD);
		float alive = 1.0 - smoothstep(reach * 0.75, reach, dist + r * 2.0);
		alive *= mix(0.12, 1.0, smoothstep(0.8, 1.5, distance(root, sw_capsule)));
		VERTEX = root + (VERTEX - root) * alive;
		v_c = mix(COLOR.rgb, COLOR.rgb * INSTANCE_CUSTOM.rgb, COLOR.a);
	} else {
		v_c = mix(COLOR.rgb, COLOR.rgb * tint.rgb, COLOR.a);
	}
	v_h = UV.y;
	v_r = r;
	v_n = NORMAL;
}
void fragment() {
	vec3 n = normalize((VIEW_MATRIX * vec4(normalize(v_n), 0.0)).xyz);
	if (!FRONT_FACING) { n = -n; }
	NORMAL = n;
	float nv = clamp(dot(n, VIEW), 0.0, 1.0);
	float fr = pow(1.0 - nv, 3.0);
	vec3 c = v_c * mix(0.62, 1.15, smoothstep(0.0, 0.7, v_h));
	// colours of a thin film: they change with the angle and from step to step
	if (irid > 0.001) {
		float ph = nv * 0.55 + v_h * 0.7 + v_r * 3.0 + dot(v_n, vec3(0.31, 0.53, 0.21));
		vec3 ir = 0.5 + 0.5 * cos(6.28318 * (ph + vec3(0.0, 0.33, 0.67)));
		ir = mix(vec3(dot(ir, vec3(0.333))), ir, 0.62);
		c = mix(c, ir * mix(vec3(0.85), c, 0.35) * 0.62, irid);
	}
	c = mix(c, vec3(0.86, 0.90, 0.96), sw_snow * 0.4 * smoothstep(0.2, 0.8, v_n.y));
	ALBEDO = c * (1.0 - clear * 0.30);
	BACKLIGHT = c * clear * 0.9;
	METALLIC = irid * 0.55;
	ROUGHNESS = mix(0.75, 0.07, gloss);
	SPECULAR = 0.35 + 0.5 * gloss;
	float p = mix(1.0, 0.45 + 0.55 * sin(TIME * 2.2 + v_r * 40.0), pulse);
	EMISSION = c * (glow * p + clear * fr * 0.22 + clear * 0.05);
}
"

static var _mats := {}
static var _sh: Shader
static var _big := {}


static func material(kind: String, reach := 18.0, tint := Color.WHITE, is_big := false, glow_k := 1.0, pulse := 0.0) -> ShaderMaterial:
	var key := "%s|%.1f|%s|%s|%.2f|%.2f" % [kind, reach, tint.to_html(), is_big, glow_k, pulse]
	if _mats.has(key):
		return _mats[key]
	if _sh == null:
		_sh = ShaderStore.of(SHADER)
	var m := ShaderMaterial.new()
	m.shader = _sh
	var l: Array = LOOK[kind]
	m.set_shader_parameter("reach", reach)
	m.set_shader_parameter("gloss", l[0])
	m.set_shader_parameter("clear", l[1])
	m.set_shader_parameter("irid", l[2])
	m.set_shader_parameter("glow", float(l[3]) * glow_k)
	m.set_shader_parameter("pulse", pulse)
	m.set_shader_parameter("big", 1.0 if is_big else 0.0)
	m.set_shader_parameter("tint", tint)
	_mats[key] = m
	return m


## A big one as a thing in the landscape: a few shapes per kind, any size (they share meshes)
static func prop(rng: RandomNumberGenerator, kind: String, tint: Color, size: float, glow_k := 1.0, pulse := 0.0) -> Node3D:
	var vi := rng.randi() % 4
	var key := "%s%d" % [kind, vi]
	if not _big.has(key):
		var r2 := RandomNumberGenerator.new()
		r2.seed = hash(key)
		_big[key] = make(r2, kind, false, 1.0)
	var n := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _big[key]
	mi.material_override = material(kind, 400.0, Color(snappedf(tint.r, 0.05), snappedf(tint.g, 0.05), snappedf(tint.b, 0.05)), true, glow_k, pulse)
	mi.scale = Vector3.ONE * size
	mi.rotation.y = rng.randf() * TAU
	n.add_child(mi)
	if size > 1.2 and not kind in ["beads", "sandrose"]:
		WorldProps.solid_cyl(n, size * 0.26, size * 0.8, Vector3(0, size * 0.4, 0))
	return n


# ================================================================== the shapes
var v := PackedVector3Array()
var nn := PackedVector3Array()
var uv := PackedVector2Array()
var col := PackedColorArray()
var idx := PackedInt32Array()
var top := 0.2
var far := false


## top = height in metres of the small ones in the meadow; the big ones are built 1 m tall
static func make(rng: RandomNumberGenerator, kind: String, light := false, height := 0.0) -> ArrayMesh:
	var b := Minerals.new()
	b.far = light
	var w := Color(1, 1, 1, 1)
	match kind:
		"quartz":
			b.top = 0.16
			for i in (4 if light else 8):
				var a := rng.randf() * TAU
				var t := 0.0 if i == 0 else rng.randf_range(0.25, 0.95)
				var d := Vector3(cos(a) * t, 1.0, sin(a) * t).normalized()
				var l := rng.randf_range(0.10, 0.16) if i < 3 else rng.randf_range(0.04, 0.09)
				b._prism(Vector3(cos(a) * t * 0.022, -0.01, sin(a) * t * 0.022), d, l, l * rng.randf_range(0.11, 0.17), 6, 0.28, w, rng.randf(), 0.88)
		"selenite":
			b.top = 1.0
			for i in (3 if light else 7):
				var a := rng.randf() * TAU
				var t := rng.randf_range(0.15, 1.1)
				var d := Vector3(cos(a) * t, 1.0, sin(a) * t).normalized()
				var l := rng.randf_range(0.55, 1.05)
				b._prism(Vector3(cos(a), 0, sin(a)) * 0.08 - d * 0.06, d, l, l * rng.randf_range(0.06, 0.10), 4 if i % 2 == 0 else 6, 0.12, w, rng.randf(), 0.96)
		"frostflower":
			b.top = 0.07
			var cnt := 7 if light else 13
			for i in cnt:
				var a := TAU * i / cnt + rng.randf() * 0.3
				b._feather(Vector3.ZERO, a, rng.randf_range(0.05, 0.085), rng.randf_range(0.012, 0.018), rng.randf_range(0.5, 1.5), Color(1, 1, 1, 1))
		"rimefan":
			b.top = 0.22
			for i in (3 if light else 5):
				var a := rng.randf() * TAU
				b._fan(Vector3(rng.randf_range(-0.05, 0.05), -0.01, rng.randf_range(-0.05, 0.05)), a, rng.randf_range(0.13, 0.22), 5 if light else 9, w)
		"penitente":
			# blades of snow all leaning towards the midday sun
			b.top = 1.0
			for i in (4 if light else 9):
				var p := Vector3(rng.randf_range(-0.5, 0.5), -0.05, rng.randf_range(-0.5, 0.5))
				var h := rng.randf_range(0.45, 1.0)
				b._blade(p, h, h * rng.randf_range(0.16, 0.26), h * 0.07, Vector3(0.16, 1.0, 0.10), w, rng)
		"beads":
			b.top = 0.05
			for i in (4 if light else 11):
				var a := rng.randf() * TAU
				var r := rng.randf_range(0.006, 0.020)
				var q := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.0, 0.16)
				b._gem(q + Vector3(0, r * 0.75, 0), r, 4 if light else 6, w * rng.randf_range(0.6, 1.3))
		"halite":
			b.top = 0.14
			for i in (3 if light else 8):
				var s := rng.randf_range(0.018, 0.045)
				var q := Vector3(rng.randf_range(-0.06, 0.06), s * rng.randf_range(0.2, 1.4), rng.randf_range(-0.06, 0.06))
				b._cube(q, Vector3.ONE * s, Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))), w)
		"bismuth":
			b.top = 0.16
			for i in (1 if light else 3):
				var bs := Basis.from_euler(Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5)))
				var q := Vector3(rng.randf_range(-0.05, 0.05), 0.0, rng.randf_range(-0.05, 0.05)) * float(i)
				b._hopper(q, bs, rng.randf_range(0.045, 0.07), 3 if light else 5, w)
		"agave", "lotus":
			# leaves (or petals) in a rosette, the inner ones steeper
			b.top = 1.0
			var cnt2 := 8 if light else 17
			for i in cnt2:
				var s2 := float(i) / cnt2
				b._feather(Vector3.ZERO, i * 2.39996, lerpf(1.0, 0.55, s2), lerpf(0.17, 0.10, s2) if kind == "agave" else lerpf(0.26, 0.17, s2), lerpf(0.35, 1.35, s2), w * lerpf(0.72, 1.12, s2))
		"coral":
			b.top = 1.0
			for i in 3:
				var a := TAU * i / 3.0 + rng.randf()
				b._tube(rng, Vector3.ZERO, Vector3(cos(a) * 0.45, 1, sin(a) * 0.45).normalized(), rng.randf_range(0.7, 1.0), 0.075, 4 if light else 6, 0 if light else 2, w)
		"ember":
			b.top = 1.0
			for i in 3:
				var a := TAU * i / 3.0
				b._prism(Vector3.ZERO, Vector3(cos(a) * 0.3, 1, sin(a) * 0.3).normalized(), rng.randf_range(0.7, 1.0), 0.13, 5, 0.6, w, rng.randf(), 0.8)
		"stone":
			b.top = 1.0
			for i in 4:
				var a := rng.randf() * TAU
				var t := rng.randf_range(0.1, 0.6)
				var l := rng.randf_range(0.6, 1.0) if i < 2 else rng.randf_range(0.35, 0.6)
				b._shard(Vector3(cos(a), 0, sin(a)) * 0.10 * i, Vector3(cos(a) * t, 1, sin(a) * t).normalized(), l, l * rng.randf_range(0.30, 0.48), rng, w * rng.randf_range(0.8, 1.15))
		"obsidian":
			b.top = 0.16
			for i in (2 if light else 5):
				var a := rng.randf() * TAU
				var t := rng.randf_range(0.2, 0.9)
				var l := rng.randf_range(0.05, 0.16)
				b._shard(Vector3(cos(a), 0, sin(a)) * 0.03 * i - Vector3.UP * 0.01, Vector3(cos(a) * t, 1, sin(a) * t).normalized(), l, l * rng.randf_range(0.2, 0.42), rng, w)
		"sulfur":
			b.top = 0.09
			b._mound(rng, 0.10, 0.022, Color(0.75, 0.7, 0.6, 1), light)
			for i in (4 if light else 11):
				var a := rng.randf() * TAU
				var r := rng.randf_range(0.0, 0.07)
				var l := rng.randf_range(0.018, 0.05)
				b._bipyramid(Vector3(cos(a) * r, 0.018, sin(a) * r), Vector3(cos(a) * r * 9.0, 1.0, sin(a) * r * 9.0).normalized(), l, l * 0.42, w * rng.randf_range(0.85, 1.15))
		"ironbloom":
			b.top = 0.13
			for i in (9 if light else 26):
				var g := i * 2.39996
				var y := 1.0 - (i + 0.5) / (9.0 if light else 26.0) * 1.05
				var rr := sqrt(maxf(0.0, 1.0 - y * y))
				var d := Vector3(cos(g) * rr, maxf(y, 0.02), sin(g) * rr).normalized()
				b._prism(Vector3(0, 0.03, 0), d, rng.randf_range(0.06, 0.10), 0.0045, 4, 0.5, w, 0.0, 0.8)
		"fulgurite":
			b.top = 1.0
			b._tube(rng, Vector3(0, -0.05, 0), Vector3(rng.randf_range(-0.15, 0.15), 1, rng.randf_range(-0.15, 0.15)).normalized(), 1.0, 0.060, 3 if light else 7, 2 if not light else 0, w)
		"geode":
			b.top = 0.5
			b._geode(rng, 0.34, w, light)
		"sandrose":
			b.top = 0.12
			for i in (5 if light else 13):
				var a := rng.randf() * TAU
				var tl := rng.randf_range(0.15, 1.35)
				var nrm := Vector3(cos(a) * sin(tl), cos(tl), sin(a) * sin(tl)).normalized()
				var rad := rng.randf_range(0.035, 0.062)
				b._disc(Vector3(rng.randf_range(-0.035, 0.035), rng.randf_range(0.01, 0.055), rng.randf_range(-0.035, 0.035)), nrm, rad, rad * 0.13, 6 if light else 9, w * rng.randf_range(0.85, 1.1))
		"fumarole":
			b.top = 1.0
			b._chimney(rng, w, light)
	return b._commit(height)


func _tri(a: Vector3, b: Vector3, c: Vector3, k: Color) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-16:
		return
	n = n.normalized()
	var i := v.size()
	for p: Vector3 in [a, b, c]:
		v.append(p)
		nn.append(n)
		uv.append(Vector2(0.5, clampf(p.y / top, 0.0, 1.0)))
		col.append(Color(k.r, k.g, k.b, 1.0))
	idx.append_array(PackedInt32Array([i, i + 2, i + 1]))


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, k: Color) -> void:
	_tri(a, b, c, k)
	_tri(a, c, d, k)


static func _frame(d: Vector3) -> Basis:
	var x := d.cross(Vector3(0.31, 0.17, 0.93) if absf(d.z) < 0.9 else Vector3.RIGHT).normalized()
	return Basis(x, d, x.cross(d))


## A crystal: a prism with a pointed end
func _prism(o: Vector3, d: Vector3, l: float, r: float, sides: int, tip: float, k: Color, turn := 0.0, taper := 0.9) -> void:
	var f := _frame(d)
	var a := []
	var b := []
	for i in sides:
		var g := TAU * (i + turn) / sides
		# (never quite regular)
		var rr := r * (1.0 + 0.16 * sin(i * 2.7 + turn * 9.0))
		a.append(o + f.x * cos(g) * rr + f.z * sin(g) * rr)
		b.append(o + d * l * (1.0 - tip * (0.85 + 0.3 * fposmod(i * 0.37 + turn, 1.0))) + (f.x * cos(g) + f.z * sin(g)) * rr * taper)
	var t := o + d * l + (f.x * cos(turn * 7.0) + f.z * sin(turn * 7.0)) * r * 0.22
	for i in sides:
		var j := (i + 1) % sides
		_quad(a[i], a[j], b[j], b[i], k)
		_tri(b[i], b[j], t, k * 1.12)


func _bipyramid(o: Vector3, d: Vector3, l: float, r: float, k: Color) -> void:
	var f := _frame(d)
	var m := []
	for i in 4:
		var g := TAU * i / 4.0
		m.append(o + d * l * 0.42 + (f.x * cos(g) + f.z * sin(g)) * r)
	for i in 4:
		_tri(m[i], m[(i + 1) % 4], o + d * l, k)
		_tri(m[(i + 1) % 4], m[i], o - d * l * 0.1, k * 0.85)


## A petal of ice with a toothed edge, bent outwards
func _feather(o: Vector3, a: float, l: float, w: float, rise: float, k: Color) -> void:
	var out := Vector3(cos(a), 0, sin(a))
	var side := Vector3(-out.z, 0, out.x)
	var seg := 2 if far else 4
	var pl := o
	var pr := o
	var pm := o
	for i in seg + 1:
		var s := float(i) / seg
		var ang := rise * (1.0 - s * 0.75)
		var p := o + (out * cos(ang) + Vector3.UP * sin(ang)) * l * s + Vector3.UP * 0.004
		var ww := w * sin(PI * (0.12 + 0.80 * s)) * (1.0 if i < seg else 0.05)
		var lift := Vector3.UP * ww * 0.5
		var q0 := p - side * ww + lift
		var q1 := p + side * ww + lift
		if i > 0:
			_quad(pl, pm, p, q0, k * (0.85 + 0.2 * s))
			_quad(pm, pr, q1, p, k * (0.92 + 0.2 * s))
			if not far:
				# teeth
				_tri(pl, q0, (pl + q0) * 0.5 - side * ww * 0.7 + out * l * 0.10, k * 1.1)
				_tri(pr, q1, (pr + q1) * 0.5 + side * ww * 0.7 + out * l * 0.10, k * 1.1)
		pl = q0
		pr = q1
		pm = p


## A fan of hoarfrost needles in one plane
func _fan(o: Vector3, a: float, l: float, cnt: int, k: Color) -> void:
	var x := Vector3(cos(a), 0, sin(a))
	var z := Vector3(-x.z, 0, x.x)
	for i in cnt:
		var g := lerpf(-1.15, 1.15, float(i) / (cnt - 1))
		var d := (Vector3.UP * cos(g) + x * sin(g) + z * 0.12 * sin(i * 3.1)).normalized()
		var ll := l * (0.62 + 0.38 * cos(g)) * (0.85 + 0.3 * fposmod(i * 0.61, 1.0))
		var w := ll * 0.045
		var p1 := o + d * ll * 0.55
		var sd := d.cross(z).normalized()
		_tri(o, p1 + sd * w, o + d * ll, k)
		_tri(o, o + d * ll, p1 - sd * w, k * 0.86)
		if not far:
			for q in 3:
				var s := 0.35 + 0.2 * q
				for sg: float in [-1.0, 1.0]:
					var r0 := o + d * ll * s
					var dd := (d + sd * sg * 1.1).normalized()
					_tri(r0, r0 + d * ll * 0.05, r0 + dd * ll * (0.30 - 0.07 * q), k * 1.08)


func _blade(o: Vector3, h: float, w: float, th: float, lean: Vector3, k: Color, rng: RandomNumberGenerator) -> void:
	var d := lean.normalized()
	var a := rng.randf_range(-0.35, 0.35)
	var x := Vector3(cos(a), 0, sin(a))
	var z := Vector3(-x.z, 0, x.x)
	var seg := 2 if far else 4
	var prev := []
	for i in seg + 1:
		var s := float(i) / seg
		var ww := w * (1.0 - pow(s, 1.7)) * (1.0 + 0.18 * sin(s * 9.0 + a * 9.0)) + 0.004
		var tt := th * (1.0 - s) + 0.003
		var c := o + d * h * s + x * sin(s * 3.0 + a * 5.0) * w * 0.10
		var r := [c - x * ww, c + z * tt, c + x * ww, c - z * tt]
		if i > 0:
			for q in 4:
				_quad(prev[q], prev[(q + 1) % 4], r[(q + 1) % 4], r[q], k * lerpf(0.72, 1.1, s) * (0.93 if q % 2 == 0 else 1.0))
		prev = r


func _gem(o: Vector3, r: float, sides: int, k: Color) -> void:
	for j in 2:
		var y0 := [0.0, 0.62][j] as float
		var y1 := [0.62, 1.0][j] as float
		for i in sides:
			var g0 := TAU * i / sides
			var g1 := TAU * (i + 1) / sides
			var ra := sqrt(1.0 - y0 * y0) * r
			var rb := sqrt(maxf(0.0, 1.0 - y1 * y1)) * r
			var a := Vector3(cos(g0) * ra, y0 * r, sin(g0) * ra)
			var b := Vector3(cos(g1) * ra, y0 * r, sin(g1) * ra)
			var c := Vector3(cos(g1) * rb, y1 * r, sin(g1) * rb)
			var d := Vector3(cos(g0) * rb, y1 * r, sin(g0) * rb)
			_quad(o + a, o + b, o + c, o + d, k)
			if j == 0:
				_tri(o + b, o + a, o - Vector3.UP * r, k * 0.8)


func _cube(o: Vector3, h: Vector3, b: Basis, k: Color) -> void:
	for ax in 3:
		for sg: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = sg
			var x := Vector3.ZERO
			x[(ax + 1) % 3] = 1.0
			var y := Vector3.ZERO
			y[(ax + 2) % 3] = sg
			var c := n * h
			_quad(o + b * (c - x * h - y * h), o + b * (c + x * h - y * h), o + b * (c + x * h + y * h), o + b * (c - x * h + y * h), k)


## Metal that grows faster at its edges: square steps down into the middle
func _hopper(o: Vector3, b: Basis, s: float, steps: int, k: Color) -> void:
	for lvl in steps:
		var a := s * (1.0 - 0.13 * lvl)
		var y := s * 0.36 * lvl
		var h := s * 0.40
		var w := s * 0.11
		for q in 4:
			var r := b * Basis(Vector3.UP, PI * 0.5 * q)
			_cube(o + r * Vector3(0, y, a - w), Vector3(a, h * 0.5, w), r, k * (0.85 + 0.08 * lvl))
	_cube(o + b * Vector3(0, s * 0.05, 0), Vector3(s * 0.86, s * 0.06, s * 0.86), b, k * 0.6)


func _shard(o: Vector3, d: Vector3, l: float, r: float, rng: RandomNumberGenerator, k: Color) -> void:
	var f := _frame(d)
	var a := []
	var b := []
	var sides := 5
	for i in sides:
		var g := TAU * (i + rng.randf_range(-0.3, 0.3)) / sides
		var rr := r * rng.randf_range(0.6, 1.2)
		a.append(o + (f.x * cos(g) + f.z * sin(g) * 0.6) * rr)
		b.append(o + d * l * rng.randf_range(0.35, 0.8) + (f.x * cos(g) + f.z * sin(g) * 0.6) * rr * rng.randf_range(0.5, 0.95))
	var t := o + d * l
	for i in sides:
		var j := (i + 1) % sides
		_quad(a[i], a[j], b[j], b[i], k)
		_tri(b[i], b[j], t, k * 1.2)


func _mound(rng: RandomNumberGenerator, r: float, h: float, k: Color, light: bool) -> void:
	var sides := 7 if light else 12
	var ring := []
	var ring2 := []
	for i in sides:
		var g := TAU * i / sides
		var q := rng.randf_range(0.75, 1.15)
		ring.append(Vector3(cos(g) * r * q, -0.008, sin(g) * r * q))
		ring2.append(Vector3(cos(g) * r * 0.55 * q, h * rng.randf_range(0.7, 1.1), sin(g) * r * 0.55 * q))
	for i in sides:
		var j := (i + 1) % sides
		_quad(ring[i], ring[j], ring2[j], ring2[i], k * rng.randf_range(0.85, 1.1))
		_tri(ring2[i], ring2[j], Vector3(0, h * 1.15, 0), k)


## A hollow, rough branch of melted sand
func _tube(rng: RandomNumberGenerator, o: Vector3, d: Vector3, l: float, r: float, seg: int, kids: int, k: Color) -> void:
	var sides := 5 if far else 7
	var prev := []
	var p := o
	var dd := d
	for i in seg + 1:
		var s := float(i) / seg
		var f := _frame(dd)
		var ring := []
		for q in sides:
			var g := TAU * q / sides
			var rr := r * lerpf(1.0, 0.38, s) * rng.randf_range(0.72, 1.32)
			ring.append(p + (f.x * cos(g) + f.z * sin(g)) * rr)
		if i > 0:
			for q in sides:
				_quad(prev[q], prev[(q + 1) % sides], ring[(q + 1) % sides], ring[q], k * rng.randf_range(0.72, 1.05))
		prev = ring
		if kids > 0 and i > 1 and i < seg and rng.randf() < 0.62:
			var a := rng.randf() * TAU
			_tube(rng, p, (dd + (f.x * cos(a) + f.z * sin(a)) * 1.1).normalized(), l * (1.0 - s) * 0.75, r * lerpf(0.8, 0.4, s), maxi(2, seg - 3), kids - 1, k)
		p += dd * l / seg
		dd = (dd + Vector3(rng.randf_range(-0.42, 0.42), rng.randf_range(-0.05, 0.2), rng.randf_range(-0.42, 0.42))).normalized()
	# (open at the top: dark inside)
	var m := Vector3.ZERO
	for q: Vector3 in prev:
		m += q / sides
	for q in sides:
		_tri(prev[q], prev[(q + 1) % sides], m - dd * r * 0.5, k * 0.18)


func _disc(o: Vector3, n: Vector3, r: float, th: float, sides: int, k: Color) -> void:
	var f := _frame(n)
	var e := []
	var i1 := []
	var i2 := []
	for i in sides:
		var g := TAU * i / sides
		var d := (f.x * cos(g) + f.z * sin(g)) * r * (1.0 + 0.07 * sin(i * 4.1))
		e.append(o + d)
		i1.append(o + d * 0.72 + n * th)
		i2.append(o + d * 0.72 - n * th)
	for i in sides:
		var j := (i + 1) % sides
		_quad(e[i], e[j], i1[j], i1[i], k * 1.14)
		_tri(i1[i], i1[j], o + n * th * 1.2, k)
		_quad(e[j], e[i], i2[i], i2[j], k * 0.9)
		_tri(i2[j], i2[i], o - n * th * 1.2, k * 0.8)


## A broken stone, hollow and full of crystals
func _geode(rng: RandomNumberGenerator, r: float, k: Color, light: bool) -> void:
	var rock := Color(0.20, 0.17, 0.145, 1)
	var sides := 8 if light else 14
	var rows := 3 if light else 5
	var tilt := Basis.from_euler(Vector3(0.55, 0, 0.1))
	var o := Vector3(0, r * 0.62, 0)
	var sv := col.size()
	var grid := []
	for j in rows + 1:
		var a := lerpf(-PI * 0.5, 0.35, float(j) / rows)
		var ring := []
		for i in sides:
			var g := TAU * i / sides
			var rr := r * (1.0 + 0.10 * sin(i * 2.3 + j) + 0.05 * sin(i * 5.1 + j * 2.0))
			ring.append(o + tilt * Vector3(cos(g) * cos(a) * rr, sin(a) * rr, sin(g) * cos(a) * rr))
		grid.append(ring)
	for j in rows:
		for i in sides:
			var q := (i + 1) % sides
			_quad(grid[j][i], grid[j][q], grid[j + 1][q], grid[j + 1][i], rock * rng.randf_range(0.8, 1.15))
	# the rim, then the hollow
	var rim: Array = grid[rows]
	var inner := []
	for i in sides:
		inner.append(o + (rim[i] - o) * 0.80)
	for i in sides:
		var q := (i + 1) % sides
		_quad(rim[i], rim[q], inner[q], inner[i], Color(0.62, 0.58, 0.55, 1))
		_tri(inner[i], inner[q], o - tilt.y * r * 0.45, k * 0.28)
	for i in range(sv, col.size()):
		var c := col[i]
		col[i] = Color(c.r, c.g, c.b, 0.0)
	for i in (7 if light else 26):
		var g := rng.randf() * TAU
		var q := sqrt(rng.randf()) * 0.74
		var base := o + tilt * Vector3(cos(g) * q * r, -r * 0.50 * (1.0 - q * q) + r * 0.06, sin(g) * q * r)
		var d := (o + tilt.y * r * 0.9 - base).normalized()
		var l := r * rng.randf_range(0.20, 0.46)
		_prism(base - d * l * 0.2, d, l, l * 0.17, 6, 0.34, k * rng.randf_range(0.75, 1.2), rng.randf(), 0.95)


## A vent: a cone of crust with a dark mouth and a yellow rim (tint = the crust at the rim)
func _chimney(rng: RandomNumberGenerator, k: Color, light: bool) -> void:
	var sides := 9 if light else 16
	var prof := [[0.62, -0.04], [0.46, 0.16], [0.33, 0.42], [0.25, 0.70], [0.215, 0.92], [0.15, 1.0], [0.10, 0.90], [0.05, 0.55]]
	var prev := []
	for j in prof.size():
		var ring := []
		for i in sides:
			var g := TAU * i / sides
			var rr := float(prof[j][0]) * (1.0 + 0.10 * sin(i * 2.1 + j * 1.3) + 0.06 * rng.randf_range(-1, 1))
			ring.append(Vector3(cos(g) * rr, float(prof[j][1]) + rng.randf_range(-0.02, 0.02), sin(g) * rr))
		if j > 0:
			for i in sides:
				var q := (i + 1) % sides
				var c := Color(0.11, 0.085, 0.075, 1) * rng.randf_range(0.8, 1.2)
				var yel := smoothstep(2.0, 4.5, float(j) + rng.randf_range(-1.0, 1.0)) if j < 6 else 0.0
				var s := col.size()
				_quad(prev[i], prev[q], ring[q], ring[i], k.lerp(k, 1.0) * rng.randf_range(0.8, 1.1) if yel > 0.5 else c)
				if yel <= 0.5:
					for u in range(s, col.size()):
						var cc := col[u]
						col[u] = Color(cc.r, cc.g, cc.b, 0.0)
		prev = ring


func _commit(height: float) -> ArrayMesh:
	if height > 0.0:
		var hi := 0.001
		for p in v:
			hi = maxf(hi, p.y)
		var s := height / hi
		for i in v.size():
			v[i] *= s
			uv[i] = Vector2(0.5, clampf(v[i].y / height, 0.0, 1.0))
	return Meadow._mesh(v, nn, uv, PackedVector2Array(), col, idx)
