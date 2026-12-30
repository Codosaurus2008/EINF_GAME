class_name Fungi
extends RefCounted
## (Dec 23) Mushrooms grown in code: turned caps with a wavy, slightly rolled rim, real gills
## underneath, curved stems with a skirt and a bulb, warts, brackets, trumpets, puffballs, coral
## fungi. One mesh per plant (vertex colours), one material (Looks.FUNGUS): light shines through
## the caps, the gills glow in the dark. COLOR.a = how much of the glow a part gives off.

const CREAM := Color(0.62, 0.52, 0.40)

var v := PackedVector3Array()
var nn := PackedVector3Array()
var uv := PackedVector2Array()
var uv2 := PackedVector2Array()
var col := PackedColorArray()
var idx := PackedInt32Array()
var xf := Transform3D.IDENTITY


func add(p: Vector3, n: Vector3, c: Color, a := Vector2.ZERO, b := Vector2.ZERO) -> int:
	v.append(xf * p)
	nn.append((xf.basis * n).normalized())
	uv.append(a)
	uv2.append(b)
	col.append(c)
	return v.size() - 1


## A turned shape: prof = [[radius, height, colour, gill 0/1], ...]; wave = how wavy the rim is
func lathe(prof: Array, seg: int, wave := 0.0, ph := 0.0, bend := Vector3.ZERO, top_y := 1.0) -> void:
	var first := v.size()
	var rows := prof.size()
	for i in rows:
		var e: Array = prof[i]
		var r := float(e[0])
		var y := float(e[1])
		# the slope of the outline gives the normal
		var e0: Array = prof[maxi(i - 1, 0)]
		var e1: Array = prof[mini(i + 1, rows - 1)]
		var t := Vector2(float(e1[0]) - float(e0[0]), float(e1[1]) - float(e0[1])).normalized()
		var n2 := Vector2(t.y, -t.x)
		var k := clampf(y / maxf(top_y, 0.001), 0.0, 1.0)
		for q in seg + 1:
			var a := TAU * q / seg
			var o := Vector3(cos(a), 0, sin(a))
			var w := 1.0 + wave * (sin(a * 3.0 + ph) * 0.5 + sin(a * 5.0 + ph * 2.3) * 0.32 + sin(a * 8.0 + ph * 4.1) * 0.18)
			var dy := wave * r * (sin(a * 4.0 + ph * 1.7) * 0.45 + sin(a * 7.0 + ph) * 0.2)
			add(o * r * w + Vector3(0, y + dy, 0) + bend * k * k, o * n2.x + Vector3(0, n2.y, 0), e[2], Vector2(float(q) / seg, float(i) / maxf(rows - 1, 1)), Vector2(float(e[3]) if e.size() > 3 else 0.0, 0.0))
	for i in rows - 1:
		for q in seg:
			var a2 := first + i * (seg + 1) + q
			var b2 := a2 + seg + 1
			idx.append_array(PackedInt32Array([a2, a2 + 1, b2, a2 + 1, b2 + 1, b2]))


func mesh(mat: Material) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	Geo.keep(m, arr)
	m.surface_set_material(0, mat)
	return m


static var _mats := {}


static func material(glow: Color, energy := 1.0, shine := 0.35) -> ShaderMaterial:
	var key := "%s|%.2f|%.2f" % [glow.to_html(), energy, shine]
	if not _mats.has(key):
		_mats[key] = ExploreShaders.material("fungus", {"glow": glow, "energy": energy, "shine": shine})
	return _mats[key]


## (Dec 25) The skin of a real species: [how many gills, how shiny, radial fibres, how much its glow counts]
const SKIN := {"agaric": [58.0, 0.62, 0.10, 0.5], "deathcap": [60.0, 0.42, 0.30, 0.5], "parasol": [64.0, 0.10, 0.22, 0.45], "inkcap": [46.0, 0.12, 0.20, 0.6],
	"chanterelle": [22.0, 0.16, 0.18, 0.7], "horn": [18.0, 0.10, 0.25, 1.1], "honey": [44.0, 0.40, 0.22, 0.6], "morel": [30.0, 0.08, 0.0, 0.8], "amethyst": [26.0, 0.18, 0.28, 0.9],
	"verdigris": [48.0, 0.85, 0.10, 0.6], "veil": [30.0, 0.30, 0.0, 0.8], "oyster": [34.0, 0.22, 0.0, 0.6], "bracket": [30.0, 0.35, 0.0, 0.5], "puff": [30.0, 0.10, 0.0, 1.0], "star": [30.0, 0.15, 0.10, 1.0],
	"coral": [30.0, 0.22, 0.0, 0.9], "tower": [48.0, 0.30, 0.25, 0.7], "slab": [70.0, 0.55, 0.12, 0.6], "trunk": [30.0, 0.0, 0.1, 0.5]}


static func skin(kind: String, glow: Color, power := 1.0) -> ShaderMaterial:
	var key := "%s|%s|%.1f" % [kind, glow.to_html(), power]
	if not _mats.has(key):
		var q: Array = SKIN.get(kind, [60.0, 0.3, 0.1, 0.6])
		_mats[key] = ExploreShaders.material("fungus", {"glow": glow, "energy": float(q[3]) * power, "shine": q[1], "gill_n": q[0], "fibre": q[2]})
	return _mats[key]


## How many different ones of each kind were grown (gen/fungi/fungi.py)
const GROWN := {"agaric": 5, "deathcap": 4, "parasol": 4, "inkcap": 4, "chanterelle": 5, "horn": 5, "honey": 4, "morel": 4, "amethyst": 5, "verdigris": 4,
	"veil": 3, "oyster": 5, "bracket": 5, "puff": 3, "star": 3, "coral": 4, "tower": 5, "slab": 4, "trunk": 6}
static var _grown := {}


## A grown mushroom (one metre high); size 0 = big, seen from close by, 1 = small
static func grown(kind: String, v: int, small := 0) -> ArrayMesh:
	var n := "%s_%d" % [kind, v % int(GROWN[kind])]
	if not _grown.has(n):
		_grown[n] = load("res://art/fungi/%s.res" % n)
	var m: ArrayMesh = _grown[n]
	if small == 0:
		return m
	# (coral fungi have so many branches that the lightest model is enough)
	var s: ArrayMesh = m.get_meta("mid" if kind != "coral" else "far")
	if kind == "coral":
		s.set_meta("lightest", true)
	elif not s.has_meta("far"):
		s.set_meta("far", m.get_meta("far"))
	return s


static func _l(c: Color, a := 0.0) -> Color:
	var o := c.srgb_to_linear()
	o.a = a
	return o


## A cap standing with the middle of its underside at y: r wide, h high.
## shape: parasol, bell, cone, funnel, button
func cap(rng: RandomNumberGenerator, shape: String, y: float, r: float, h: float, c: Color, gill: Color, stem_r: float, seg: int, bend := Vector3.ZERO, warts := 0) -> void:
	var c0 := _l(c.darkened(0.25), 0.04)                 # the middle: darker
	var c1 := _l(c, 0.05)
	var c2 := _l(c.lightened(0.28).lerp(Color("#f0e0c8"), 0.22), 0.16)   # the rim: pale, thin, lit through
	var g0 := _l(gill.lerp(Color("#e8d8c0"), 0.45).darkened(0.25), 0.55)
	var g1 := _l(gill.lerp(Color("#f0e4d0"), 0.4), 1.0)
	var top: Array = []
	match shape:
		"bell":
			top = [[0.0, 1.0], [0.16, 0.985], [0.34, 0.90], [0.50, 0.72], [0.62, 0.48], [0.74, 0.22], [0.90, 0.04], [1.0, -0.02]]
		"cone":
			top = [[0.0, 1.0], [0.08, 0.93], [0.24, 0.72], [0.44, 0.50], [0.66, 0.29], [0.86, 0.11], [0.97, 0.01], [1.0, -0.05]]
		"funnel":
			top = [[0.0, 0.18], [0.14, 0.22], [0.32, 0.42], [0.52, 0.68], [0.74, 0.88], [0.90, 0.98], [0.98, 0.99], [1.0, 0.93]]
		"button":
			top = [[0.0, 1.0], [0.26, 0.96], [0.52, 0.84], [0.74, 0.64], [0.90, 0.38], [0.985, 0.12], [0.99, -0.03], [0.93, -0.10]]
		_:
			top = [[0.0, 1.0], [0.10, 0.99], [0.26, 0.90], [0.46, 0.73], [0.66, 0.50], [0.84, 0.25], [0.96, 0.05], [1.0, -0.06]]
	var prof: Array = []
	for i in top.size():
		var e: Array = top[i]
		var k := i / float(top.size() - 1)
		var cc := c0.lerp(c1, smoothstep(0.0, 0.55, k)).lerp(c2, smoothstep(0.72, 1.0, k))
		prof.append([float(e[0]) * r, float(e[1]) * h, cc, 0.0])
	# under the rim and back to the stem: the gills
	var last: Array = top[top.size() - 1]
	var ry := float(last[1]) * h
	var under: Array = [[float(last[0]) * r * 0.97, ry - r * 0.012, g1, 0.6], [r * 0.84, ry + h * 0.05, g1, 1.0], [r * 0.52, ry + h * 0.17, g0.lerp(g1, 0.5), 1.0], [maxf(stem_r * 1.2, r * 0.12), ry + h * 0.13, g0, 1.0], [stem_r * 0.9, ry - h * 0.05, g0, 0.4]]
	if shape == "funnel":
		under = [[r * 0.96, 0.86 * h, g1, 0.7], [r * 0.70, 0.66 * h, g1, 1.0], [r * 0.42, 0.30 * h, g0.lerp(g1, 0.5), 1.0], [maxf(stem_r * 1.5, r * 0.16), -0.05 * h, g0, 1.0], [stem_r, -0.25 * h, g0, 0.3]]
	prof.append_array(under)
	var old := xf
	xf = xf * Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.13, 0.13), rng.randf() * TAU, rng.randf_range(-0.13, 0.13))), bend + Vector3(0, y, 0))
	lathe(prof, seg, 0.045 if shape != "button" else 0.02, rng.randf() * 9.0)
	# little raised flakes on the skin
	for w in warts:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * 0.82
		var hy := 0.0
		for i in top.size() - 1:
			if d >= float(top[i][0]) and d <= float(top[i + 1][0]):
				hy = lerpf(float(top[i][1]), float(top[i + 1][1]), (d - float(top[i][0])) / maxf(float(top[i + 1][0]) - float(top[i][0]), 0.001))
		var at := Vector3(cos(a) * d * r, hy * h, sin(a) * d * r)
		var up := (Vector3(cos(a) * d * h, r * 0.75, sin(a) * d * h)).normalized()
		_wart(at, up, r * rng.randf_range(0.035, 0.075), _l(Color("#efe2c8").lerp(gill, 0.25), 0.5))
	xf = old


func _wart(at: Vector3, up: Vector3, r: float, c: Color) -> void:
	var s := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).normalized()
	var f := up.cross(s)
	var t := add(at + up * r * 0.55, up, c)
	var first := v.size()
	for q in 6:
		var o := s * cos(q * TAU / 6.0) + f * sin(q * TAU / 6.0)
		add(at + o * r * (0.85 + 0.3 * float(q % 2)) - up * r * 0.12, (o + up).normalized(), c * 0.8)
	for q in 6:
		idx.append_array(PackedInt32Array([t, first + (q + 1) % 6, first + q]))


## A stem from the ground to height h, r wide in the middle; bend = where its top leans to
func stem(h: float, r: float, seg: int, bend: Vector3, c: Color, ring := 0.0, bulb := 1.5) -> void:
	var a := _l(c.darkened(0.42), 0.0)
	var b := _l(c.darkened(0.08), 0.02)
	var d := _l(c.lightened(0.1), 0.10)
	lathe([[r * bulb * 0.9, -r * 0.8, a], [r * bulb, r * 0.4, a.lerp(b, 0.4)], [r * 1.12, h * 0.16, b], [r * 0.96, h * 0.38, b], [r * 0.86, h * 0.66, b.lerp(d, 0.5)], [r * 0.90, h * 0.90, d], [r * 1.05, h, d]], seg, 0.03, h * 7.0, bend, h)
	if ring > 0.0:
		var y := h * ring
		var k := ring * ring
		var old := xf
		xf = xf * Transform3D(Basis(), bend * k)
		lathe([[r * 0.88, y + r * 0.25, d], [r * 1.5, y, d], [r * 2.1, y - r * 0.65, _l(c.lightened(0.15), 0.3)], [r * 2.0, y - r * 0.72, b], [r * 0.9, y - r * 0.2, a]], seg, 0.10, h * 3.0)
		xf = old


# ================================================================== whole plants
## One mushroom, h high, standing at the origin. detail 0 (tiny) .. 2 (giant)
static func mushroom(rng: RandomNumberGenerator, h: float, cap_c: Color, glow: Color, detail := 1, shape := "") -> Fungi:
	var f := Fungi.new()
	f.grow(rng, h, cap_c, glow, detail, shape)
	return f


func grow(rng: RandomNumberGenerator, h: float, cap_c: Color, glow: Color, detail := 1, shape := "") -> float:
	var shapes: Array = ["parasol", "parasol", "bell", "button", "cone", "funnel"]
	var sh: String = shape if shape != "" else str(shapes[rng.randi() % shapes.size()])
	var seg: int = [9, 16, 30][detail]
	var wide: float = {"parasol": 0.46, "bell": 0.27, "button": 0.36, "cone": 0.32, "funnel": 0.40}.get(sh, 0.4)
	var tall: float = {"parasol": 0.24, "bell": 0.36, "button": 0.27, "cone": 0.32, "funnel": 0.22}.get(sh, 0.25)
	var r := h * wide * rng.randf_range(0.85, 1.2)
	var ch := h * tall * rng.randf_range(0.85, 1.15)
	var sr := h * rng.randf_range(0.045, 0.075)
	var a := rng.randf() * TAU
	var bend := Vector3(cos(a), 0, sin(a)) * h * rng.randf_range(0.02, 0.14)
	var sth := h - ch * (0.75 if sh != "funnel" else 0.6)
	stem(sth, sr, maxi(6, seg / 2), bend, Color("#e6d9c4").lerp(cap_c, 0.12), rng.randf_range(0.62, 0.78) if sh in ["parasol", "button"] and detail > 0 and rng.randf() < 0.65 else 0.0, rng.randf_range(1.2, 1.9))
	cap(rng, sh, sth - ch * 0.05, r, ch, cap_c, glow, sr, seg, bend, (rng.randi_range(9, 20) if detail == 1 else (34 if detail == 2 else 0)) if sh in ["parasol", "button"] and rng.randf() < 0.6 else 0)
	return r


## A bracket growing out of a wall: half a cap, flat, with rings of colour
func bracket(rng: RandomNumberGenerator, at: Vector3, out: Vector3, r: float, c: Color, glow: Color) -> void:
	var up := Vector3.UP
	var s := out.cross(up).normalized()
	var seg := 12
	var rows: Array = [[0.0, 0.16, 0.5], [0.35, 0.17, 0.75], [0.62, 0.13, 1.05], [0.80, 0.09, 0.7], [0.95, 0.02, 1.35], [1.0, -0.04, 1.6]]
	var first := v.size()
	var ph := rng.randf() * 6.0
	for i in rows.size():
		var e: Array = rows[i]
		for q in seg + 1:
			var a := PI * q / seg
			var w := 1.0 + 0.09 * sin(a * 5.0 + ph) + 0.05 * sin(a * 9.0 + ph)
			var p := at + (s * cos(a) + out * sin(a)) * r * float(e[0]) * w + up * r * float(e[1]) * (0.8 + 0.35 * sin(a * 3.0 + ph) * float(e[0]))
			var cc := _l(c * float(e[2]), 0.05 if i < 4 else 0.45)
			cc.a = 0.04 if i < 4 else 0.5
			add(p, (up + out * sin(a) * float(e[0]) * 0.6).normalized(), cc, Vector2(float(q) / seg, float(i) / 5.0))
	for i in rows.size() - 1:
		for q in seg:
			var a2 := first + i * (seg + 1) + q
			var b2 := a2 + seg + 1
			idx.append_array(PackedInt32Array([a2, b2, a2 + 1, a2 + 1, b2, b2 + 1]))
	# the pale underside
	var g := _l(glow.lerp(Color("#f0e4d0"), 0.4), 0.8)
	var mid := add(at - up * r * 0.10, -up, g * 0.5, Vector2(0.5, 1), Vector2(0.7, 0))
	var f2 := v.size()
	for q in seg + 1:
		var a := PI * q / seg
		var w := 1.0 + 0.09 * sin(a * 5.0 + ph) + 0.05 * sin(a * 9.0 + ph)
		add(at + (s * cos(a) + out * sin(a)) * r * 0.985 * w - up * r * 0.05, -up, g, Vector2(float(q) / seg, 0.0), Vector2(0.7, 0))
	for q in seg:
		idx.append_array(PackedInt32Array([mid, f2 + q, f2 + q + 1]))


## A round puffball, a little squashed, warty, open at the top when ripe
func puffball(rng: RandomNumberGenerator, at: Vector3, r: float, c: Color, glow: Color) -> void:
	var old := xf
	xf = xf * Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.15, 0.15), rng.randf() * 6.0, rng.randf_range(-0.15, 0.15))), at)
	var a := _l(c.darkened(0.3).lerp(Color("#e8dcc4"), 0.25), 0.03)
	var b := _l(c.lightened(0.2).lerp(Color("#f0e8d4"), 0.4), 0.10)
	var g := _l(glow, 1.0)
	lathe([[r * 0.42, -r * 0.25, a], [r * 0.72, r * 0.15, a], [r * 0.98, r * 0.62, a.lerp(b, 0.5)], [r * 0.96, r * 1.05, b], [r * 0.72, r * 1.42, b], [r * 0.36, r * 1.62, b], [r * 0.17, r * 1.70, a.lerp(g, 0.3)], [r * 0.11, r * 1.62, g], [0.0, r * 1.5, g]], 16, 0.035, rng.randf() * 9.0)
	for i in 18:
		var y := rng.randf_range(-0.1, 0.85)
		var an := rng.randf() * TAU
		var o := Vector3(cos(an) * sqrt(1.0 - y * y), y, sin(an) * sqrt(1.0 - y * y))
		_wart(Vector3(0, r * 0.75, 0) + Vector3(o.x, o.y * 0.93, o.z) * r * 0.985, o, r * rng.randf_range(0.03, 0.06), _l(c.lightened(0.45), 0.35))
	xf = old


## Coral fungus: forking fingers, their tips glow
func coral(rng: RandomNumberGenerator, h: float, c: Color, glow: Color) -> void:
	var todo: Array = []
	for i in rng.randi_range(5, 8):
		var a := rng.randf() * TAU
		var lean := rng.randf_range(0.1, 0.7)
		todo.append([Vector3(cos(a), 0, sin(a)) * h * 0.06, Vector3(cos(a) * lean, 1.0, sin(a) * lean).normalized(), h * rng.randf_range(0.32, 0.48), h * 0.045, 0])
	var base := _l(c.darkened(0.25), 0.02)
	var tip := _l(c.lightened(0.35).lerp(glow, 0.4), 0.9)
	while not todo.is_empty():
		var b: Array = todo.pop_back()
		var p: Vector3 = b[0]
		var d: Vector3 = b[1]
		var l: float = b[2]
		var r: float = b[3]
		var lv: int = b[4]
		var q := p + d * l
		var k0 := clampf(p.y / h, 0.0, 1.0)
		var k1 := clampf(q.y / h, 0.0, 1.0)
		var last := lv >= 3
		var old := xf
		var s := d.cross(Vector3.RIGHT if absf(d.x) < 0.9 else Vector3.UP).normalized()
		xf = xf * Transform3D(Basis(s, d, s.cross(d)), p)
		if last:
			lathe([[r, 0.0, base.lerp(tip, k0 * 0.7)], [r * 0.8, l * 0.5, base.lerp(tip, 0.7)], [r * 0.75, l * 0.85, tip], [0.0, l, tip]], 5)
		else:
			lathe([[r, -r * 0.4, base.lerp(tip, k0 * 0.7)], [r * 0.72, l, base.lerp(tip, k1 * 0.7)]], 6)
		xf = old
		if not last:
			var a := rng.randf() * TAU
			for i in 2:
				var o := (s * cos(a + PI * i) + s.cross(d) * sin(a + PI * i))
				todo.append([q - d * r * 0.3, (d + o * rng.randf_range(0.35, 0.7) + Vector3.UP * 0.25).normalized(), l * rng.randf_range(0.55, 0.8), r * 0.72, lv + 1])


static func node(f: Fungi, glow: Color, energy := 1.0, shine := 0.35) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = f.mesh(material(glow, energy, shine))
	return mi
