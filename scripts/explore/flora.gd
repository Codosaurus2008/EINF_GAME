class_name Flora
extends RefCounted
## Detailed vegetation (visual upgrade, first used on Verdis): leaf / grass / frond / flower
## textures drawn in code, plants built from many textured "cards" (merged into one mesh each,
## so they draw fast), detailed jungle trees with bark, roots, branches, leafy crowns and vines,
## and instanced ground cover (MultiMesh: thousands of plants in a few draw calls).

static var _tex := {}
static var _mats := {}
static var _bark: StandardMaterial3D


## (Dec 25) A small group of real mushrooms for the ground: h metres high (the lightest model)
static func _tuft(kinds: Array, rng: RandomNumberGenerator, glow: Color, h: float) -> ArrayMesh:
	var k := str(kinds[rng.randi() % kinds.size()])
	var src: ArrayMesh = Fungi.grown(k, rng.randi() % 16, 0).get_meta("far")
	var arr := Geo.arrays(src, 0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var s := h * rng.randf_range(0.8, 1.2)
	for i in v.size():
		v[i] *= s
	arr[Mesh.ARRAY_VERTEX] = v
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, Fungi.skin(k, glow))
	return m


# ================================================================== textures
## kind: leaf, blade, frond, flower. Base of the plant at the bottom of the picture.
static func texture(kind: String) -> Texture2D:
	if _tex.has(kind):
		return _tex[kind]
	var w := 64 if kind in ["blade", "shard", "straw"] else 128
	var h := 128 if kind in ["flower", "crust", "lily", "crack"] else 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in h:
		for x in w:
			var u := (x + 0.5) / w
			var v := (y + 0.5) / h
			var c := _pixel(kind, u, v)
			if c.a > 0.0:
				img.set_pixel(x, y, c)
	img.fix_alpha_edges()                 # (no black rim round leaves and blades)
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_tex[kind] = t
	return t


static var _crack_p: Array[Vector2] = []
static var _crust_n: FastNoiseLite = null

static func _pixel(kind: String, u: float, v: float) -> Color:
	var t := 1.0 - v                    # 0 at the base, 1 at the tip
	var dx := absf(u - 0.5)
	match kind:
		"leaf":
			# lance-shaped leaf: serrated edge, midrib, angled side veins, rich greens
			var half := 0.47 * pow(sin(PI * pow(clampf(t, 0.0, 1.0), 0.8)), 0.9)
			half *= 1.0 - 0.06 * absf(sin(t * 46.0))                      # small teeth along the edge
			if t < 0.06:
				return Color(0.2, 0.3, 0.1) if dx < 0.025 else Color(0, 0, 0, 0)
			if dx > half:
				return Color(0, 0, 0, 0)
			var edge := dx / maxf(half, 0.001)
			var c := Color(0.08, 0.32, 0.1).lerp(Color(0.16, 0.55, 0.2), t * 0.7).lerp(Color(0.3, 0.62, 0.14), edge * 0.35)
			c = c.lerp(Color(0.05, 0.42, 0.24), 0.25 * absf(sin(u * 9.0 + v * 13.0)))   # emerald mottling
			c = c.darkened(edge * edge * 0.35)
			if dx < 0.016:
				c = c.lightened(0.3)                                         # midrib
			elif absf(fmod(dx * 2.4 - t * 1.0 + 4.0, 0.13) - 0.065) < 0.008:
				c = c.lightened(0.15)                                        # side veins, angled to the tip
			return c
		"blade":
			var half2 := 0.46 * pow(1.0 - t, 0.6)
			if dx > half2:
				return Color(0, 0, 0, 0)
			var c2 := Color(0.06, 0.26, 0.07).lerp(Color(0.2, 0.55, 0.15), smoothstep(0.0, 0.6, t)).lerp(Color(0.55, 0.72, 0.2), smoothstep(0.65, 1.0, t))
			return c2.lightened(0.12) if dx < 0.05 else c2.darkened(dx * 0.6)
		"lily":
			# a water-lily pad: round, a notch to the middle, veins radiating out, glossy rim
			var lq := Vector2(u - 0.5, v - 0.5) * 2.0
			var lr := lq.length()
			var la := atan2(lq.y, lq.x)
			if lr > 0.96 or (absf(la) < 0.22 and lr > 0.08):
				return Color(0, 0, 0, 0)
			var lc := Color(0.16, 0.42, 0.14).lerp(Color(0.32, 0.56, 0.2), lr)
			if absf(sin(la * 9.0)) < 0.06 * lr + 0.01:
				lc = lc.lightened(0.18)
			return lc.darkened(0.25) if lr > 0.9 else lc
		"straw":
			# dry savanna grass: golden, paler towards the tip, a darker stem line
			var half4 := 0.44 * pow(1.0 - t, 0.5)
			if dx > half4:
				return Color(0, 0, 0, 0)
			var c4 := Color(0.5, 0.38, 0.16).lerp(Color(0.86, 0.7, 0.36), smoothstep(0.0, 0.45, t)).lerp(Color(0.97, 0.9, 0.62), smoothstep(0.55, 1.0, t))
			return c4.darkened(0.15) if dx < 0.04 else c4.darkened(dx * 0.5)
		"frond":
			if dx < 0.03:
				return Color(0.3, 0.45, 0.15) if t > 0.02 else Color(0, 0, 0, 0)
			var reach := 0.46 * pow(sin(PI * clampf(t * 0.95 + 0.04, 0.0, 1.0)), 0.7)
			if dx > reach:
				return Color(0, 0, 0, 0)
			var seg := fmod(t * 16.0 + dx * 2.2, 1.0)
			if seg > 0.62:
				return Color(0, 0, 0, 0)
			return Color(0.2, 0.48, 0.18).lerp(Color(0.4, 0.66, 0.22), dx / 0.46).darkened(absf(seg - 0.31) * 0.6)
		"flower":
			var p := Vector2(u - 0.5, v - 0.5)
			var r := p.length()
			var a := atan2(p.y, p.x)
			if r < 0.11:
				return Color(1.0, 0.85, 0.3).darkened(r * 2.0)
			var petal := 0.44 * (0.55 + 0.45 * absf(cos(a * 3.0)))
			if r > petal:
				return Color(0, 0, 0, 0)
			return Color(1, 1, 1).darkened(r * 0.5).lerp(Color(1.0, 0.9, 0.95), 0.3)
		"crust":
			# lichen / moss / salt lying on the ground: (Dec 25) grown together out of spots, thin and
			# broken up towards the edge, a paler young rim, darker old middle
			if _crust_n == null:
				_crust_n = FastNoiseLite.new()
				_crust_n.seed = 9
				_crust_n.frequency = 1.0
				_crust_n.fractal_octaves = 3
			var q := Vector2(u - 0.5, v - 0.5) * 2.0
			var n1 := _crust_n.get_noise_2d(q.x * 2.1, q.y * 2.1)
			var n2 := _crust_n.get_noise_2d(q.x * 8.0 + 30.0, q.y * 8.0)
			var dens := 0.60 - q.length() + n1 * 0.62 + n2 * 0.55
			if dens < 0.0 or q.length() > 0.97:
				return Color(0, 0, 0, 0)
			var cb := Color(0.75, 0.78, 0.7) * (0.74 + 0.55 * n2 + 0.22 * (1.0 - smoothstep(0.0, 0.22, dens)) - 0.18 * smoothstep(0.35, 0.8, dens))
			cb.a = 1.0
			return cb
		"crack":
			# (Dec 25) a net of cracks with lava deep down: white hot in the middle, dark burnt rims
			if _crack_p.is_empty():
				var cr := RandomNumberGenerator.new()
				cr.seed = 41
				for i in 15:
					_crack_p.append(Vector2(cr.randf_range(-1.1, 1.1), cr.randf_range(-1.1, 1.1)))
			var cq := Vector2(u - 0.5, v - 0.5) * 2.0
			cq += Vector2(sin(cq.y * 9.0 + 1.0), sin(cq.x * 8.0)) * 0.05
			var f1 := 9.0
			var f2 := 9.0
			for cp in _crack_p:
				var cd := cq.distance_to(cp)
				if cd < f1:
					f2 = f1
					f1 = cd
				elif cd < f2:
					f2 = cd
			var fade := 1.0 - smoothstep(0.45, 0.98, cq.length() * (1.0 + 0.16 * sin(atan2(cq.y, cq.x) * 5.0 + 0.7)))
			var cw := 0.115 * fade
			var gap := f2 - f1
			if gap > cw * 1.7 or fade < 0.06:
				return Color(0, 0, 0, 0)
			var heat := 1.0 - smoothstep(0.10, 0.85, gap / maxf(cw, 0.001))
			return Color(0.02, 0.015, 0.012).lerp(Color(1.0, 0.86, 0.62), heat * lerpf(0.55, 1.0, fade))
		"shard":
			# thin crystal blade, bright edges
			var half3 := 0.45 * (1.0 - t) + 0.02
			if dx > half3:
				return Color(0, 0, 0, 0)
			var e := dx / half3
			return Color(0.85, 0.9, 1.0, 0.85).lerp(Color(1, 1, 1, 1), e * e)
	return Color(0, 0, 0, 0)


## (Dec 23) leaves rendered from real leaf shapes (art/nature): colour, bumps, light shining through
const LEAF_PICS := {"leaf": "twig", "frond": "palm", "twig": "twig", "twig2": "twig2", "tropic": "tropic", "palm": "palm", "fern": "fern",
	"acacia": "acacia", "bigleaf": "bigleaf", "monstera": "monstera"}


static func foliage_mat(kind: String, tint: Color, sway: float, glow := Color.BLACK) -> ShaderMaterial:
	var key := "%s|%s|%.2f|%s" % [kind, tint.to_html(), sway, glow.to_html()]
	if not _mats.has(key):
		var p := {"sway": sway, "glow": glow}
		if LEAF_PICS.has(kind) and Looks.tex(str(LEAF_PICS[kind]) + "_a") != null:
			p["tex"] = Looks.tex(str(LEAF_PICS[kind]) + "_a")
			p["ntex"] = Looks.tex(str(LEAF_PICS[kind]) + "_n")
			p["has_n"] = 1.0
			var hi := maxf(tint.r, maxf(tint.g, tint.b))
			var lo := minf(tint.r, minf(tint.g, tint.b))
			if lo > 0.55:
				p["tint"] = tint                                  # a light tint over the leaf's own green
			elif tint.g > tint.r * 1.06 and tint.g > tint.b * 1.06:
				p["tint"] = Color(1, 1, 1).lerp(Color(tint.r / hi, 1.0, tint.b / hi), 0.35) * 1.05     # green plants stay green
			else:
				p["tint"] = tint
				p["recolor"] = 1.0                                # ice, fungus, ash: only the leaf's light and dark
		else:
			p["tex"] = texture(kind)
			p["tint"] = tint
		_mats[key] = ExploreShaders.material("foliage", p)
	return _mats[key]


## Bark: stretched noise with a bump map
static func bark() -> StandardMaterial3D:
	if _bark == null:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_CELLULAR
		n.frequency = 0.03
		n.fractal_octaves = 3
		var g := Gradient.new()
		g.set_color(0, Color("#2e2216"))
		g.set_color(1, Color("#7a6248"))
		var tex := NoiseTexture2D.new()
		tex.width = 256
		tex.height = 256
		tex.seamless = true
		tex.noise = n
		tex.color_ramp = g
		var nt := NoiseTexture2D.new()
		nt.width = 256
		nt.height = 256
		nt.seamless = true
		nt.noise = n
		nt.as_normal_map = true
		nt.bump_strength = 6.0
		_bark = StandardMaterial3D.new()
		_bark.albedo_texture = tex
		_bark.normal_enabled = true
		_bark.normal_texture = nt
		_bark.roughness = 0.95
		_bark.uv1_scale = Vector3(3.0, 1.0, 1.0)
	return _bark


# ================================================================== card meshes
## Collects textured quads and turns them into one mesh
class Cards:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()

	## A card standing at `base`, growing along `up`, `w` wide, `h` long
	func add(base: Vector3, up: Vector3, side: Vector3, w: float, h: float, col := Color.WHITE) -> void:
		var i := verts.size()
		var s := side.normalized() * w * 0.5
		var top := base + up.normalized() * h
		verts.append_array(PackedVector3Array([base - s, base + s, top + s, top - s]))
		var n := side.cross(up).normalized()
		norms.append_array(PackedVector3Array([n, n, n, n]))
		uvs.append_array(PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]))
		cols.append_array(PackedColorArray([col, col, col, col]))
		idx.append_array(PackedInt32Array([i, i + 1, i + 2, i, i + 2, i + 3]))

	## A long leaf or frond as one bent strip (one picture over its whole length): it rises along
	## `dir`, arches over and hangs. droop: how much it bends down over its length (radians)
	func arch(base: Vector3, dir: Vector3, w: float, l: float, droop: float, segs := 5, fold := 0.25, col := Color.WHITE, roll := 0.0) -> void:
		var d := dir.normalized()
		var side := d.cross(Vector3.UP)
		if side.length() < 0.05:
			side = Vector3.RIGHT
		side = side.normalized().rotated(d, roll)
		var p := base
		var first := verts.size()
		for k in segs + 1:
			var t := k / float(segs)
			var n := side.cross(d).normalized()
			var lift := n * w * 0.5 * fold
			var y := 1.0 - t
			verts.append_array(PackedVector3Array([p - side * w * 0.5 + lift, p, p + side * w * 0.5 + lift]))
			norms.append_array(PackedVector3Array([(n + side * fold).normalized(), n, (n - side * fold).normalized()]))
			uvs.append_array(PackedVector2Array([Vector2(0, y), Vector2(0.5, y), Vector2(1, y)]))
			var c := col * lerpf(0.72, 1.06, t)
			cols.append_array(PackedColorArray([c, c, c]))
			if k < segs:
				p += d * l / segs
				d = d.rotated(side, -droop / segs)
		for k in segs:
			var i := first + k * 3
			idx.append_array(PackedInt32Array([i, i + 1, i + 3, i + 1, i + 4, i + 3, i + 1, i + 2, i + 4, i + 2, i + 5, i + 4]))

	## The leaves added since `from` belong to one round crown: lit softly from outside, darker
	## towards its middle (squash: < 1 for flat crowns)
	func puff(from: int, centre: Vector3, r: float, squash := 1.0, dark := 0.42) -> void:
		for i in range(from, verts.size()):
			var o := verts[i] - centre
			var q := Vector3(o.x, o.y / squash, o.z)
			var k := clampf(q.length() / maxf(r, 0.01), 0.0, 1.0)
			norms[i] = (norms[i] * 0.25 + (q + Vector3(0, r * 0.25, 0)).normalized()).normalized()
			var up := clampf(0.5 + 0.5 * q.y / maxf(r, 0.01), 0.0, 1.0)
			var c := cols[i] * lerpf(dark, 1.0, k * k * 0.75 + up * 0.25)
			c.a = 1.0
			cols[i] = c

	func mesh(mat: Material) -> ArrayMesh:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = norms
		arr[Mesh.ARRAY_TEX_UV] = uvs
		arr[Mesh.ARRAY_COLOR] = cols
		arr[Mesh.ARRAY_INDEX] = idx
		var m := ArrayMesh.new()
		if verts.size() > 0:
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			m.surface_set_material(0, mat)
			Geo.keep(m, arr)
		return m


static func _rand_dir(rng: RandomNumberGenerator) -> Vector3:
	return Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()


static func _shade(rng: RandomNumberGenerator, amount := 0.18) -> Color:
	var k := 1.0 + rng.randf_range(-amount, amount)
	return Color(k, k * rng.randf_range(0.95, 1.05), k * rng.randf_range(0.9, 1.0))


## Tuft of grass blades
static func grass_mesh(rng: RandomNumberGenerator, tint: Color) -> ArrayMesh:
	var c := Cards.new()
	var greens: Array = [Color(0.55, 0.85, 0.5), Color(0.75, 1.0, 0.6), Color(0.5, 0.95, 0.7), Color(0.95, 1.05, 0.55), Color(1.15, 1.15, 0.6), Color(0.45, 0.7, 0.4)]
	for i in rng.randi_range(18, 28):
		var a := rng.randf() * TAU
		var out := Vector3(cos(a), 0, sin(a))
		var h := rng.randf_range(0.25, 0.95)
		var lean := rng.randf_range(0.1, 0.55)
		var up1 := (Vector3.UP + out * lean * 0.5).normalized()
		var up2 := (Vector3.UP + out * lean * 1.6).normalized()
		var base := out * rng.randf_range(0.0, 0.18)
		var w := rng.randf_range(0.05, 0.11)
		var col: Color = greens[rng.randi() % greens.size()] * rng.randf_range(0.85, 1.1)
		# a blade in two parts, bending over towards its tip
		c.add(base, up1, out.cross(Vector3.UP), w, h * 0.55, col)
		c.add(base + up1 * h * 0.55, up2, out.cross(Vector3.UP), w * 0.75, h * 0.5, col.lightened(0.05))
	return c.mesh(foliage_mat("blade", tint, 0.14))


## (Dec 18) A wide, low turf: ~34 short blades spread over about a metre, leaning every way -
## laid edge to edge (the "turf" ground kind, close to you) they hide the bare ground completely
static func turf_mesh(rng: RandomNumberGenerator, tint: Color) -> ArrayMesh:
	# (Dec 21: lighter - 20 wider blades of one card each, 40 triangles instead of 136; the turf
	# was most of the ground's triangles)
	var c := Cards.new()
	var greens: Array = [Color(0.5, 0.8, 0.45), Color(0.62, 0.9, 0.5), Color(0.45, 0.75, 0.5), Color(0.75, 0.9, 0.5), Color(0.4, 0.62, 0.36)]
	for i in rng.randi_range(18, 22):
		var a := rng.randf() * TAU
		var out := Vector3(cos(a), 0, sin(a))
		var h := rng.randf_range(0.12, 0.26)
		var lean := rng.randf_range(0.2, 0.8)
		var up1 := (Vector3.UP + out * lean).normalized()
		var base := out * sqrt(rng.randf()) * 0.5
		var w := rng.randf_range(0.07, 0.12)
		var col: Color = greens[rng.randi() % greens.size()] * rng.randf_range(0.85, 1.1)
		c.add(base, up1, out.cross(Vector3.UP), w, h, col)
	return c.mesh(foliage_mat("blade", tint, 0.14))


## Tall dry savanna grass: a dense tuft of thin golden blades, some with seed heads
static func savanna_grass_mesh(rng: RandomNumberGenerator, tint: Color, green := 0.0) -> ArrayMesh:
	var c := Cards.new()
	var golds: Array = [Color(1.0, 0.95, 0.85), Color(1.1, 1.0, 0.8), Color(0.9, 0.8, 0.62), Color(1.05, 1.02, 0.78), Color(0.95, 0.9, 0.7)]
	for i in rng.randi_range(26, 36):
		var a := rng.randf() * TAU
		var out := Vector3(cos(a), 0, sin(a))
		var h := rng.randf_range(0.45, 1.3)
		var lean := rng.randf_range(0.05, 0.45)
		var up1 := (Vector3.UP + out * lean * 0.4).normalized()
		var up2 := (Vector3.UP + out * lean * 1.4).normalized()
		var base := out * rng.randf_range(0.0, 0.2)
		var w := rng.randf_range(0.03, 0.06)
		var col: Color = golds[rng.randi() % golds.size()] * rng.randf_range(0.85, 1.1)
		if rng.randf() < green:
			col = col.lerp(Color(0.55, 0.9, 0.35), 0.6)
		c.add(base, up1, out.cross(Vector3.UP), w, h * 0.6, col)
		c.add(base + up1 * h * 0.6, up2, out.cross(Vector3.UP), w * 0.7, h * 0.45, col.lightened(0.08))
		# feathery pale seed plumes on the tallest stalks (the bright speckles over the grass)
		if h > 0.9 and rng.randf() < 0.65:
			var tip := base + up1 * h * 0.6 + up2 * h * 0.45
			var plume := Color(1.25, 1.18, 0.95)
			c.add(tip - up2 * 0.02, up2, out.cross(Vector3.UP), 0.08, 0.22, plume)
			c.add(tip - up2 * 0.02, up2, out, 0.08, 0.22, plume)
	return c.mesh(foliage_mat("straw", tint, 0.2))


## Reeds and rushes at the water's edge: tall thin leaves, some brown cattail heads
static func reed_mesh(rng: RandomNumberGenerator, tint: Color) -> ArrayMesh:
	var c := Cards.new()
	for i in rng.randi_range(10, 16):
		var a := rng.randf() * TAU
		var out := Vector3(cos(a), 0, sin(a))
		var h := rng.randf_range(0.8, 1.7)
		var up1 := (Vector3.UP + out * rng.randf_range(0.0, 0.15)).normalized()
		var up2 := (Vector3.UP + out * rng.randf_range(0.2, 0.7)).normalized()
		var base := out * rng.randf_range(0.0, 0.18)
		var col := Color(0.8, 1.0, 0.7).lerp(Color(1.1, 1.05, 0.7), rng.randf() * 0.4) * rng.randf_range(0.85, 1.1)
		c.add(base, up1, out.cross(Vector3.UP), 0.05, h * 0.65, col)
		c.add(base + up1 * h * 0.65, up2, out.cross(Vector3.UP), 0.04, h * 0.4, col.lightened(0.05))
	var mesh := c.mesh(foliage_mat("blade", tint, 0.12))
	var stems: Array = []
	var heads: Array = []
	for k in rng.randi_range(1, 4):
		var p := Vector3(rng.randf_range(-0.15, 0.15), 0, rng.randf_range(-0.15, 0.15))
		var hh := rng.randf_range(1.1, 1.7)
		stems.append([WorldProps.cyl(0.008, 0.012, hh, 4), _xf(p + Vector3(0, hh * 0.5, 0), Vector3.ZERO, Vector3.ONE)])
		heads.append([WorldProps.cyl(0.035, 0.035, 0.22, 6), _xf(p + Vector3(0, hh - 0.12, 0), Vector3.ZERO, Vector3.ONE)])
	return _add_surface(mesh, _groups([[stems, WorldProps.std(Color("#6a7a3a"), 0.8)], [heads, WorldProps.std(Color("#5a3a22"), 0.9)]]))


## Leafy water weed (lakes and the sea): a few long, swaying stems, leaves along them
static func leafweed_mesh(rng: RandomNumberGenerator, tint: Color, tall: float) -> ArrayMesh:
	var stems := Cards.new()
	var leaves := Cards.new()
	for i in rng.randi_range(3, 6):
		var base := Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3))
		var h := rng.randf_range(0.6, 1.0) * tall
		var lean := Vector3(rng.randf_range(-0.2, 0.2), 1.0, rng.randf_range(-0.2, 0.2)).normalized()
		var side := lean.cross(Vector3.RIGHT if absf(lean.x) < 0.9 else Vector3.FORWARD).normalized()
		stems.add(base, lean, side, 0.03, h, Color(0.9, 1.0, 0.75))
		var y := 0.12
		var flip := 1.0
		while y < h:
			var at := base + lean * y
			var a := rng.randf() * TAU
			var out := (Vector3(cos(a), 0.0, sin(a)) * flip + Vector3.UP * 0.9).normalized()
			var lw := rng.randf_range(0.05, 0.09) * (1.0 - y / h * 0.4)
			leaves.add(at, out, out.cross(Vector3.UP if absf(out.y) < 0.95 else Vector3.RIGHT), lw * 1.6, rng.randf_range(0.18, 0.32), _shade(rng, 0.25))
			y += rng.randf_range(0.08, 0.16)
			flip = -flip
	var m := stems.mesh(foliage_mat("blade", tint, 0.25))
	return _add_surface(m, leaves.mesh(foliage_mat("leaf", tint * Color(1.15, 1.2, 0.8), 0.25)))


## A tropical palm: a slender ringed trunk that curves up, a crown of long feathery fronds
## arching out and drooping (each frond bends along 4 pieces), a few hanging fruit clusters
static func palm_tree(rng: RandomNumberGenerator, leaf_tint: Color) -> Array:
	var n := Node3D.new()
	var h := rng.randf_range(14.0, 24.0)
	var r0 := rng.randf_range(0.28, 0.38)
	var bk := bark_tinted(Color("#7a7060"))
	var ring := bark_tinted(Color("#5a5246"))
	var bend := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized() * h * rng.randf_range(0.05, 0.2)
	var segs := 7
	var pts: Array = []
	for i in segs + 1:
		var k := float(i) / segs
		pts.append(Vector3(0, h * k, 0) + bend * k * k)
	for i in segs:
		var k0 := float(i) / segs
		_limb(n, pts[i], pts[i + 1], r0 * lerpf(0.9, 0.65, k0 + 1.0 / segs), r0 * lerpf(1.1, 0.65, k0), bk, 8)
		# the rings left by old leaves
		_limb(n, pts[i + 1] - Vector3(0, 0.12, 0), pts[i + 1] + Vector3(0, 0.05, 0), r0 * lerpf(0.98, 0.72, k0), r0 * lerpf(1.0, 0.74, k0), ring, 8)
	var top: Vector3 = pts[segs]
	var fronds := Cards.new()
	var nf := rng.randi_range(15, 20)
	for i in nf:
		var a := i * 2.39996 + rng.randf_range(-0.15, 0.15)
		var out := Vector3(cos(a), 0, sin(a))
		var age := i / float(nf)                       # young ones stand up, old ones hang
		var l := rng.randf_range(7.0, 9.5) * lerpf(0.8, 1.0, age)
		fronds.arch(top + out * r0 * 0.4, (out + Vector3.UP * lerpf(2.0, 0.15, age)).normalized(), l * 0.36, l, lerpf(1.0, 1.75, age) * rng.randf_range(0.85, 1.15), 7, 0.42, _shade(rng, 0.16) * lerpf(1.05, 0.82, age))
	# a few dry ones hang down the trunk
	for i in 4:
		var a := rng.randf() * TAU
		var out := Vector3(cos(a), 0, sin(a))
		fronds.arch(top - Vector3(0, 0.3, 0), (out + Vector3.UP * -0.4).normalized(), 2.0, rng.randf_range(4.0, 5.5), 1.15, 5, 0.5, Color(1.5, 1.05, 0.62) * rng.randf_range(0.7, 0.95))
	var fm := MeshInstance3D.new()
	fm.mesh = fronds.mesh(foliage_mat("palm", leaf_tint, 0.18))
	n.add_child(fm)
	# fruit clusters hanging under the crown
	for i in rng.randi_range(0, 3):
		var a3 := rng.randf() * TAU
		WorldProps.part(n, WorldProps.sphere(1.0, 8, 6), WorldProps.std(Color("#7a3a20"), 0.7), top + Vector3(cos(a3) * 0.7, -1.2, sin(a3) * 0.7), Vector3.ZERO, Vector3(0.45, 0.9, 0.45))
	return [n, r0]


## Tree fern: a hairy dark trunk with a wide crown of fern fronds
static func tree_fern(rng: RandomNumberGenerator, leaf_tint: Color) -> Array:
	var n := Node3D.new()
	var h := rng.randf_range(4.0, 9.0)
	var r0 := rng.randf_range(0.2, 0.3)
	_limb(n, Vector3.ZERO, Vector3(rng.randf_range(-0.5, 0.5), h, rng.randf_range(-0.5, 0.5)), r0 * 0.8, r0 * 1.2, bark_tinted(Color("#3a2e24")), 7)
	var top := Vector3(0, h, 0)
	var fr := Cards.new()
	var nf := rng.randi_range(16, 22)
	for i in nf:
		var a := i * 2.39996 + rng.randf_range(-0.2, 0.2)
		var out := Vector3(cos(a), 0, sin(a))
		var age := i / float(nf)
		var l := rng.randf_range(3.4, 5.0)
		fr.arch(top + out * 0.12, (out + Vector3.UP * lerpf(1.8, 0.25, age)).normalized(), l * 0.44, l, lerpf(1.1, 1.7, age), 6, 0.2, _shade(rng, 0.16) * lerpf(1.1, 0.85, age))
	var fm := MeshInstance3D.new()
	fm.mesh = fr.mesh(foliage_mat("fern", leaf_tint * Color(0.95, 1.05, 0.9), 0.15))
	n.add_child(fm)
	return [n, r0]


## Big glossy lance leaves in a rosette (tropical undergrowth)
static func bigleaf_mesh(rng: RandomNumberGenerator, tint: Color) -> ArrayMesh:
	var c := Cards.new()
	var mon := rng.randf() < 0.45
	var nl := rng.randi_range(7, 11)
	for i in nl:
		var a := i * 2.39996 + rng.randf() * 0.3
		var out := Vector3(cos(a), 0, sin(a))
		var l := rng.randf_range(0.7, 1.15)
		c.arch(out * 0.03, (out * rng.randf_range(0.5, 1.0) + Vector3.UP * rng.randf_range(0.9, 1.6)).normalized(), l * (0.85 if mon else 0.42), l, rng.randf_range(0.9, 1.7), 5, 0.3, _shade(rng, 0.15))
	return c.mesh(foliage_mat("monstera" if mon else "bigleaf", tint, 0.1))


## Acacia: the flat-topped tree of the savanna. A short leaning trunk forks into a few zig-zag
## limbs that spread out wide; on top a broad, flat, layered roof of feathery leaves.
## young = smaller and thinner. Returns [node, trunk radius].
static func acacia(rng: RandomNumberGenerator, leaf_tint: Color, young := false) -> Array:
	var n := Node3D.new()
	var h := rng.randf_range(20.0, 30.0) * (0.6 if young else 1.0)
	var r0 := h * 0.032
	var bk := bark_tinted(Color("#3e3026"))
	var lean := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized() * h * rng.randf_range(0.04, 0.14)
	var fork := Vector3(0, h * rng.randf_range(0.38, 0.52), 0) + lean * 0.6
	# trunk: three slightly crooked pieces
	var pts: Array = [Vector3.ZERO]
	for i in 2:
		pts.append(fork * (i + 1) / 3.0 + Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * r0 * 0.8)
	pts.append(fork)
	for i in 3:
		_limb(n, pts[i], pts[i + 1], r0 * lerpf(0.95, 0.7, (i + 1) / 3.0), r0 * lerpf(0.95, 0.7, i / 3.0) * (1.25 if i == 0 else 1.0), bk, 8)
	var top_y := h * rng.randf_range(0.82, 0.9)
	var wide := h * rng.randf_range(0.42, 0.6)
	var limbs := rng.randi_range(3, 5)
	# the crown is made of several flat "tables" of leaves at slightly different heights (as
	# real umbrella acacias grow), one at the end of every limb, plus one in the middle on top
	var pads: Array = [[Vector3(0, top_y + h * 0.03, 0) + lean, wide * rng.randf_range(0.35, 0.5)]]
	for i in limbs:
		var a := TAU * i / limbs + rng.randf_range(-0.4, 0.4)
		var out := Vector3(cos(a), 0, sin(a))
		var end := Vector3(0, top_y - rng.randf_range(0.0, h * 0.09), 0) + lean + out * wide * rng.randf_range(0.35, 0.62)
		var mid := fork.lerp(end, 0.5) + out * wide * 0.12 - Vector3(0, h * 0.03, 0)
		_limb(n, fork, mid, r0 * 0.45, r0 * 0.65, bk, 6)
		_limb(n, mid, end, r0 * 0.25, r0 * 0.45, bk, 6)
		for k in 2:
			var tw := end + out * wide * 0.22 + Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * wide * 0.2 + Vector3(0, h * 0.02, 0)
			_limb(n, end, tw, r0 * 0.1, r0 * 0.22, bk, 5)
		pads.append([end + out * wide * 0.12 + Vector3(0, h * 0.03, 0), wide * rng.randf_range(0.32, 0.46)])
	var leaves := Cards.new()
	for pd: Array in pads:
		var centre: Vector3 = pd[0]
		var pr := float(pd[1])
		var count := int(pr * pr * 1.5) + 9
		var from := leaves.verts.size()
		for j in count:
			var rr := sqrt(rng.randf()) * pr
			var a2 := rng.randf() * TAU
			var edge := rr / pr
			var p := centre + Vector3(cos(a2) * rr, 0, sin(a2) * rr)
			# flat on top, a thin ragged underside, the rim drooping a little
			p.y += rng.randf_range(-h * 0.03, h * 0.012) * (1.0 - edge * 0.5) - edge * edge * h * 0.025
			var b := rng.randf() * TAU
			var dir := Vector3(cos(b), rng.randf_range(-0.1, 0.2), sin(b)).normalized()
			var side := Vector3(-sin(b), 0, cos(b))
			# darker underneath (shade), lit on top
			var col := _shade(rng, 0.18) * (0.7 if p.y < centre.y - h * 0.012 else 1.0)
			leaves.add(p - dir * 1.2, dir, side, rng.randf_range(2.6, 3.6), rng.randf_range(2.8, 3.8), col)
		leaves.puff(from, centre - Vector3(0, pr * 0.15, 0), pr, 0.35, 0.6)
	var lm := MeshInstance3D.new()
	lm.mesh = leaves.mesh(foliage_mat("acacia", leaf_tint, 0.05))
	n.add_child(lm)
	return [n, r0]


## Moss / leaf litter / fungal fragments lying on the ground
static func litter_mesh(rng: RandomNumberGenerator, kind: String, tint: Color) -> ArrayMesh:
	match kind:
		"twigs":
			var parts: Array = []
			for i in rng.randi_range(2, 4):
				var l := rng.randf_range(0.3, 0.8)
				var a := rng.randf() * TAU
				var dir := Vector3(cos(a), 0.05, sin(a))
				var p0 := Vector3(rng.randf_range(-0.3, 0.3), 0.02, rng.randf_range(-0.3, 0.3))
				parts.append([CMesh.limb(p0, p0 + dir * l, 0.025, 0.012, Vector3(0, 0.03, 0), 0.0, 5), Transform3D.IDENTITY])
				parts.append([CMesh.limb(p0 + dir * l * 0.5, p0 + dir * l * 0.5 + (dir + Vector3(-dir.z, 0.2, dir.x)).normalized() * l * 0.35, 0.012, 0.006, Vector3.ZERO, 0.0, 4), Transform3D.IDENTITY])
			return _groups([[parts, bark_tinted(tint)]])
		"pebbles":
			var parts2: Array = []
			for i in rng.randi_range(4, 9):
				var sz := rng.randf_range(0.04, 0.2) * (1.0 if rng.randf() < 0.8 else 2.0)
				var sink := rng.randf_range(0.2, 0.55)              # partly buried
				parts2.append([WorldProps.pebble_mesh(rng.randi()), _xf(Vector3(rng.randf_range(-0.6, 0.6), sz * (0.25 - sink * 0.4), rng.randf_range(-0.6, 0.6)),
					Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.4, 0.4)), Vector3(sz * rng.randf_range(0.8, 1.4), sz * rng.randf_range(0.5, 0.9), sz))])
			var mats: Array = []
			for k in 3:
				mats.append(WorldProps.rock_mat(tint.lerp(Color(rng.randf(), rng.randf(), rng.randf()).lerp(tint, 0.75), 0.4).darkened(rng.randf_range(-0.1, 0.25)), 0.95))
			var groups: Array = [[[], mats[0]], [[], mats[1]], [[], mats[2]]]
			for i2 in parts2.size():
				groups[i2 % 3][0].append(parts2[i2])
			return _groups(groups)
	# moss / leaf litter: flat patches
	return _flat_cards(rng, "crust", tint, 6, Vector2(0.2, 0.55))


## Fern: arched fronds made of two bent cards each
static func fern_mesh(rng: RandomNumberGenerator, tint: Color) -> ArrayMesh:
	var c := Cards.new()
	var n := rng.randi_range(9, 14)
	for i in n:
		var a := i * 2.39996 + rng.randf() * 0.3
		var out := Vector3(cos(a), 0, sin(a))
		var age := i / float(n)
		var l := rng.randf_range(0.75, 1.2)
		c.arch(out * 0.03, (out + Vector3.UP * lerpf(2.6, 0.7, age)).normalized(), l * 0.44, l, lerpf(1.0, 1.55, age), 5, 0.18, _shade(rng) * lerpf(1.1, 0.8, age))
	return c.mesh(foliage_mat("fern", tint, 0.09))


## Small flowering plant (crossed flower cards on a short stem)
static func flower_mesh(rng: RandomNumberGenerator, petal: Color) -> ArrayMesh:
	var stem := Cards.new()
	var h := rng.randf_range(0.3, 0.6)
	for i in 3:
		var a := TAU * i / 3.0
		stem.add(Vector3.ZERO, Vector3(cos(a) * 0.3, 1, sin(a) * 0.3), Vector3(-sin(a), 0, cos(a)), 0.1, h * 0.8)
	var m := stem.mesh(foliage_mat("blade", Color(0.8, 1.0, 0.8), 0.05))
	var fl := Cards.new()
	for k in 2:
		var side := Vector3(1, 0, 0) if k == 0 else Vector3(0, 0, 1)
		fl.add(Vector3(0, h * 0.75, 0), Vector3.UP, side, 0.32, 0.32)
	fl.add(Vector3(0, h * 0.9, -0.16), Vector3(0, 0, 1), Vector3(1, 0, 0), 0.32, 0.32)
	var fm := fl.mesh(foliage_mat("flower", petal, 0.05, petal * 0.15))
	# merge the second surface into the first mesh
	var arr := Geo.arrays(fm, 0)
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(1, fm.surface_get_material(0))
	return m


## Leafy bush: leaves around a rounded volume
static func shrub_mesh(rng: RandomNumberGenerator, tint: Color) -> ArrayMesh:
	var c := Cards.new()
	var r := rng.randf_range(0.6, 1.0)
	var mid := Vector3(0, r * 0.62, 0)
	for i in 17:
		var y := 1.0 - 1.25 * (i + 0.5) / 17.0
		var a := i * 2.39996
		var d := Vector3(cos(a) * sqrt(1.0 - y * y), y, sin(a) * sqrt(1.0 - y * y))
		var up := (d + Vector3.UP * 0.35 + _rand_dir(rng) * 0.25).normalized()
		var sz := r * rng.randf_range(0.85, 1.15)
		c.add(mid + d * r * 0.25 - up * sz * 0.25, up, up.cross(_rand_dir(rng)), sz, sz, _shade(rng))
	c.puff(0, mid, r * 1.05)
	return c.mesh(foliage_mat("twig2" if rng.randf() < 0.6 else "twig", tint, 0.06))


# ================================================================== instanced ground cover
## Scatters `count` copies of `mesh` on the planet within `radius` metres of `centre` (a direction).
## Each copy stands on the curved ground, turned and sized randomly. ok(dir) decides where plants grow.
static func scatter(world: SphereWorld, mesh: Mesh, centre: Vector3, radius: float, count: int, size_min: float, size_max: float,
		ok: Callable, rng: RandomNumberGenerator, view_dist: float, tint_fn := Callable()) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	var xf: Array = []
	var cs: Array = []
	var c := centre.normalized()
	for i in count * 3:
		if xf.size() >= count:
			break
		var b := SphereTerrain.surface_basis(c, rng.randf() * TAU)
		var ang := sqrt(rng.randf()) * radius / world.radius
		var d := c.rotated(b.x, ang).normalized()
		if not bool(ok.call(d)):
			continue
		var s := rng.randf_range(size_min, size_max)
		var basis := SphereTerrain.surface_basis(d, rng.randf() * TAU).scaled(Vector3(s, s, s))
		xf.append(Transform3D(basis, world.ground_point(d, -0.04)))
		var shade := _shade(rng, 0.15)
		if tint_fn.is_valid():
			shade *= tint_fn.call(d)
		cs.append(shade)
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
		mm.set_instance_color(i, cs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = view_dist
	return mmi


# ================================================================== detailed jungle tree
## Curved trunk with bark, root flares, branches, leafy crowns and hanging vines.
## Returns [node, trunk radius].
## A tropical rainforest tree (Dec 2026, worked out from real ones): a tall, straight, pale trunk
## that only branches high up; big plank buttress roots - thin fins taller than you - around its
## foot; a wide, flat umbrella crown of many leaf layers; woody lianas sagging from the crown to
## the ground; bromeliads and ferns (epiphytes) sitting on the branches and the trunk; moss on
## the lower trunk. Returns [node, trunk radius].
static func jungle_tree(rng: RandomNumberGenerator, leaf_tint: Color) -> Array:
	var n := Node3D.new()
	var h := rng.randf_range(18.0, 30.0)
	var r0 := rng.randf_range(0.6, 1.05)
	var bk := bark_tinted(Color("#5e5444").lerp(Color("#7a7060"), rng.randf()))
	var moss_m := bark_tinted(Color("#3a4a2a"))
	# trunk: nearly straight, a slight lean; tapered segments
	var segs := 7
	var lean := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized() * rng.randf_range(0.3, 1.4)
	var pts: Array = []
	for i in segs + 1:
		var k := float(i) / segs
		pts.append(Vector3(0, h * k, 0) + lean * k * k + Vector3(sin(k * 5.0) * 0.12, 0, cos(k * 4.0) * 0.12) * k)
	for i in segs:
		var k0 := float(i) / segs
		var ra := r0 * lerpf(1.0, 0.5, k0)
		var rb := r0 * lerpf(1.0, 0.5, k0 + 1.0 / segs)
		_limb(n, pts[i], pts[i + 1], rb, ra, moss_m if i == 0 and rng.randf() < 0.7 else bk, 12)
	# plank buttress roots: thin, tall fins that run out from the trunk and slope down to the ground
	var fins := rng.randi_range(4, 6)
	for i in fins:
		var a := TAU * i / fins + rng.randf_range(-0.3, 0.3)
		var out := Vector3(cos(a), 0, sin(a))
		var reach := r0 * rng.randf_range(2.6, 4.2)
		var tall := r0 * rng.randf_range(2.4, 3.8)
		var fin := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.left_to_right = 0.0                 # a right triangle: high at the trunk, down to the ground
		pm.size = Vector3(reach, tall, r0 * 0.16)
		fin.mesh = pm
		fin.material_override = bk
		n.add_child(fin)
		fin.position = out * (reach * 0.5 + r0 * 0.35) + Vector3(0, tall * 0.5 - 0.15, 0)
		fin.basis = Basis(Vector3.UP, -a)
		# its foot runs on as a surface root
		_limb(n, out * (reach + r0 * 0.2), out * (reach + r0 * rng.randf_range(1.0, 2.0)) + Vector3(0, -0.1, 0), r0 * 0.05, r0 * 0.1, bk, 6)
	# the crown: branches only in the top fifth, spreading wide and nearly flat
	var leaves := Cards.new()
	var tops: Array = [pts[segs]]
	var branch_n := rng.randi_range(4, 6)
	for i in branch_n:
		var k := rng.randf_range(0.78, 0.94)
		var base: Vector3 = pts[int(k * segs)].lerp(pts[mini(int(k * segs) + 1, segs)], fmod(k * segs, 1.0))
		var a := TAU * i / branch_n + rng.randf_range(-0.4, 0.4)
		var dir := Vector3(cos(a), rng.randf_range(0.25, 0.55), sin(a)).normalized()
		var end := base + dir * rng.randf_range(5.0, 8.5)
		_limb(n, base, end, r0 * 0.1, r0 * 0.26, bk, 8)
		tops.append(end)
	for tp: Vector3 in tops:
		var cr := rng.randf_range(3.5, 5.5)
		# clusters of leafy twigs all over the crown, lit from outside
		var from := leaves.verts.size()
		for j in 30:
			var y := 1.0 - 1.35 * (j + 0.5) / 30.0
			var a := j * 2.39996 + rng.randf() * 0.4
			var d := Vector3(cos(a) * sqrt(maxf(0.0, 1.0 - y * y)), y * 0.42, sin(a) * sqrt(maxf(0.0, 1.0 - y * y)))
			var up := (d + Vector3.UP * 0.25 + _rand_dir(rng) * 0.3).normalized()
			var sz := cr * rng.randf_range(0.62, 0.85)
			leaves.add(tp + d * cr * 0.62 - up * sz * 0.3, up, up.cross(_rand_dir(rng)), sz, sz, _shade(rng, 0.2))
		leaves.puff(from, tp, cr, 0.5)
	# lianas: woody ropes from the crown, sagging, down to the ground (some loop back up)
	for v in rng.randi_range(2, 4):
		var tp2: Vector3 = tops[rng.randi() % tops.size()]
		var a3 := rng.randf() * TAU
		var top_p := tp2 + Vector3(cos(a3), -0.6, sin(a3)) * rng.randf_range(1.5, 4.0)
		var foot := Vector3(cos(a3), 0, sin(a3)) * rng.randf_range(r0 * 4.0, r0 * 9.0) + Vector3(0, -0.1, 0)
		var sag := Vector3(cos(a3), 0, sin(a3)) * rng.randf_range(0.5, 2.0)
		var prev := top_p
		var thick := rng.randf_range(0.05, 0.11)
		for q in range(1, 9):
			var kq := float(q) / 8.0
			var pq := top_p.lerp(foot, kq) + sag * sin(kq * PI) + Vector3(sin(kq * 9.0 + a3), 0, cos(kq * 7.0)) * 0.15
			_limb(n, prev, pq, thick, thick * 1.05, bk, 5)
			# a few leaves along it
			if q % 2 == 0:
				var sd := Vector3(cos(a3 + q), 0, sin(a3 + q))
				leaves.add(pq, (sd + Vector3.DOWN * 0.4).normalized(), sd.cross(Vector3.UP), 1.0, 1.1, _shade(rng))
			prev = pq
	# epiphytes: bromeliad rosettes and small ferns on the branches and the upper trunk
	var epi := Cards.new()
	for e in rng.randi_range(5, 9):
		var on_trunk := rng.randf() < 0.4
		var ep: Vector3
		if on_trunk:
			var ke := rng.randf_range(0.25, 0.75)
			var a4 := rng.randf() * TAU
			ep = (pts[int(ke * segs)] as Vector3) + Vector3(cos(a4), 0, sin(a4)) * r0 * lerpf(1.0, 0.5, ke)
		else:
			ep = tops[rng.randi() % tops.size()] + Vector3(rng.randf_range(-1, 1), -0.5, rng.randf_range(-1, 1))
		var rs := rng.randf_range(0.25, 0.5)
		for l in 9:
			var a5 := l * 2.39996
			var sd2 := Vector3(cos(a5), 0, sin(a5))
			epi.arch(ep, (sd2 + Vector3.UP * lerpf(1.6, 0.4, l / 9.0)).normalized(), rs * 1.1, rs * 2.6, 1.5, 4, 0.2, _shade(rng, 0.15))
	var em := MeshInstance3D.new()
	em.mesh = epi.mesh(foliage_mat("fern", leaf_tint, 0.1))
	n.add_child(em)
	var lm := MeshInstance3D.new()
	lm.mesh = leaves.mesh(foliage_mat("tropic" if rng.randf() < 0.55 else "twig2", leaf_tint, 0.1))
	n.add_child(lm)
	return [n, r0]


## A tapered cylinder from a to b
static func _limb(parent: Node3D, a: Vector3, b: Vector3, r_top: float, r_bottom: float, mat: Material, seg: int) -> MeshInstance3D:
	var seg_len := a.distance_to(b)
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bottom
	cm.height = seg_len
	cm.radial_segments = seg
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	parent.add_child(mi)
	mi.position = (a + b) * 0.5
	var dir := (b - a).normalized()
	var axis := Vector3.UP.cross(dir)
	if axis.length() > 0.001:
		mi.basis = Basis(axis.normalized(), Vector3.UP.angle_to(dir))
	return mi


# ================================================================== atmosphere pieces
## Slanted beam of sunlight through the leaves
static func light_shaft(mat: ShaderMaterial, length: float, width: float) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(width, length)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Patch of low mist
static func mist_patch(mat: ShaderMaterial, size: float) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(size, size * 0.45)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


# ================================================================== ground cover for every planet
## Merges several primitive meshes (each with its own place) into one surface
static func _merge(parts: Array) -> Array:
	var st := SurfaceTool.new()
	st.create_from_arrays(Geo.merge(parts))
	st.generate_tangents()
	return st.commit_to_arrays()


## A mesh made of groups: [[parts, material], ...] - one surface per group
static func _groups(groups: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for g: Array in groups:
		var parts: Array = g[0]
		if parts.is_empty():
			continue
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _merge(parts))
		mesh.surface_set_material(mesh.get_surface_count() - 1, g[1])
	return mesh


static func _xf(pos: Vector3, rot: Vector3, scl: Vector3) -> Transform3D:
	return Transform3D(Basis.from_euler(rot).scaled(scl), pos)


## Little cards lying flat on the ground (lichen, moss, leaves)
static func _flat_cards(rng: RandomNumberGenerator, kind: String, tint: Color, count: int, size: Vector2, glow := Color.BLACK) -> ArrayMesh:
	var c := Cards.new()
	for i in count:
		var p := Vector3(rng.randf_range(-0.8, 0.8), 0.03 + i * 0.002, rng.randf_range(-0.8, 0.8))
		var fwd := Vector3(cos(rng.randf() * TAU), 0, sin(rng.randf() * TAU)).normalized()
		var sz := rng.randf_range(size.x, size.y)
		c.add(p - fwd * sz * 0.5, fwd, fwd.cross(Vector3.UP), sz, sz, _shade(rng, 0.2))
	return c.mesh(foliage_mat(kind, tint, 0.0, glow))


## Upright blades / shards fanning out
static func _blades(rng: RandomNumberGenerator, kind: String, tint: Color, count: int, h: Vector2, w: float, lean: float, sway: float, glow := Color.BLACK) -> ArrayMesh:
	var c := Cards.new()
	for i in count:
		var a := rng.randf() * TAU
		var out := Vector3(cos(a), 0, sin(a))
		var up := (Vector3.UP + out * rng.randf_range(0.0, lean)).normalized()
		c.add(out * rng.randf_range(0.0, 0.15), up, out.cross(Vector3.UP), w * rng.randf_range(0.7, 1.3), rng.randf_range(h.x, h.y), _shade(rng))
	return c.mesh(foliage_mat(kind, tint, sway, glow))


## Small stones (real rock shapes) lying together
static var _ember: ImageTexture = null

## A net of thin bright cracks on black that repeats without a seam
static func _ember_tex() -> ImageTexture:
	if _ember != null:
		return _ember
	var r := RandomNumberGenerator.new()
	r.seed = 12
	var pts: Array[Vector2] = []
	for i in 9:
		var p := Vector2(r.randf(), r.randf())
		for dx in [-1.0, 0.0, 1.0]:
			for dy in [-1.0, 0.0, 1.0]:
				pts.append(p + Vector2(dx, dy))
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	for y in 64:
		for x in 64:
			var q := Vector2((x + 0.5) / 64.0, (y + 0.5) / 64.0)
			var a := 9.0
			var b := 9.0
			for p2 in pts:
				var d := q.distance_squared_to(p2)
				if d < a:
					b = a
					a = d
				elif d < b:
					b = d
			var k := 1.0 - smoothstep(0.0, 0.11, sqrt(b) - sqrt(a))
			img.set_pixel(x, y, Color(1, 1, 1) * k * k)
	img.generate_mipmaps()
	_ember = ImageTexture.create_from_image(img)
	return _ember


static func _gravel(rng: RandomNumberGenerator, col: Color, count: int, size: Vector2, rough := 0.95, metal := 0.0, glow := Color.BLACK) -> ArrayMesh:
	var parts: Array = []
	for i in count:
		var s := rng.randf_range(size.x, size.y)
		parts.append([WorldProps.pebble_mesh(rng.randi()), _xf(Vector3(rng.randf_range(-0.7, 0.7), s * 0.1, rng.randf_range(-0.7, 0.7)),
			Vector3(0, rng.randf() * TAU, 0), Vector3(s, s * rng.randf_range(0.6, 1.0), s))])
	var mat: Material = WorldProps.rock_mat(col, rough, metal)
	if glow != Color.BLACK:
		var gm := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
		# (Dec 25) cinders: burnt outside, the glow is down in the cracks
		gm.emission_enabled = true
		gm.emission = glow
		gm.emission_texture = _ember_tex()
		gm.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		gm.emission_energy_multiplier = 3.2
		gm.uv1_scale = Vector3.ONE * 4.0
		mat = gm
	return _groups([[parts, mat]])


## Planet-specific ground cover. Returns [mesh, where ("land", "shore", "water"), size range]
## Adds the (first) surface of `other` as a new surface of m (keeps its material)
static func _add_surface(m: ArrayMesh, other: Mesh) -> ArrayMesh:
	for i in other.get_surface_count():
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, Geo.arrays(other, i))
		m.surface_set_material(m.get_surface_count() - 1, other.surface_get_material(i))
	return m


## Small glowing / coloured balls on short stems (spore puffs, sprout bulbs)
static func _bulbs(rng: RandomNumberGenerator, count: int, h: Vector2, r: float, col: Color, glow: Color) -> ArrayMesh:
	var stems: Array = []
	var balls: Array = []
	for i in count:
		var hh := rng.randf_range(h.x, h.y)
		var p := Vector3(rng.randf_range(-0.35, 0.35), 0, rng.randf_range(-0.35, 0.35))
		var lean := Vector3(rng.randf_range(-0.2, 0.2), 1.0, rng.randf_range(-0.2, 0.2)).normalized()
		stems.append([WorldProps.cyl(0.012, 0.02, hh, 5), Transform3D(CMesh.along(Vector3.ZERO, lean).basis, p + lean * hh * 0.5)])
		var rr := r * rng.randf_range(0.7, 1.3)
		balls.append([WorldProps.sphere(1.0, 8, 5), _xf(p + lean * hh, Vector3.ZERO, Vector3(rr, rr, rr))])
	return _groups([[stems, WorldProps.std(col.darkened(0.3).lerp(Color("#d8ccc0"), 0.5), 0.8)], [balls, ExploreShaders.nature(col, glow, 1.6, 0.04, 0.5, 0.4)]])


static func cover(kind: String, rng: RandomNumberGenerator, tint: Color) -> Array:
	match kind:
		"tall_grass": return [grass_mesh(rng, tint), "land", Vector2(1.0, 1.0)]
		"broad_grass": return [_blades(rng, "leaf", tint, 7, Vector2(0.3, 0.7), 0.16, 0.5, 0.12), "land", Vector2(1.0, 1.0)]
		"bush", "wind_bush": return [shrub_mesh(rng, tint), "land", Vector2(1.0, 1.0)]
		"stones": return [_gravel(rng, tint, 2, Vector2(0.3, 0.55)), "any", Vector2(1.0, 1.0)]
		"wet_stones": return [_gravel(rng, tint, 4, Vector2(0.15, 0.4), 0.18), "shore", Vector2(1.0, 1.0)]
		"metal_nodules": return [_gravel(rng, tint, 5, Vector2(0.05, 0.16), 0.3, 0.8), "any", Vector2(1.0, 1.0)]
		"hardy_sprout":
			var hs := _blades(rng, "blade", tint, 5, Vector2(0.15, 0.35), 0.06, 0.4, 0.05)
			return [_add_surface(hs, _bulbs(rng, 2, Vector2(0.15, 0.3), 0.04, Color("#ffcf8a"), Color("#ffb347") * 0.4)), "land", Vector2(1.0, 1.0)]
		"frost_fern": return [_blades(rng, "shard", tint, 8, Vector2(0.3, 0.7), 0.12, 0.6, 0.03, Color(0.45, 0.35, 0.95) * 0.35), "land", Vector2(1.0, 1.0)]
		"snow_patch": return [_flat_cards(rng, "crust", Color(1.25, 1.3, 1.4), 6, Vector2(0.35, 0.8)), "land", Vector2(1.0, 1.0)]
		"salt_crust": return [_flat_cards(rng, "crust", Color(1.3, 1.25, 1.15), 6, Vector2(0.3, 0.7)), "land", Vector2(1.0, 1.0)]
		"lava_crack": return [_flat_cards(rng, "crack", Color(0.5, 0.32, 0.25), 4, Vector2(0.6, 1.15), Color(1.0, 0.33, 0.05) * 1.1), "land", Vector2(1.0, 1.0)]
		"ember_plant": return [_blades(rng, "blade", Color(0.45, 0.16, 0.1), 7, Vector2(0.2, 0.5), 0.08, 0.5, 0.05, Color(1.0, 0.4, 0.1) * 0.5), "land", Vector2(1.0, 1.0)]
		"seagrass": return [_blades(rng, "blade", tint, 12, Vector2(0.4, 1.2), 0.06, 0.25, 0.35), "water", Vector2(1.0, 1.0)]
		"spore_puffs":
			return [_tuft(["puff", "star"], rng, tint, 0.34), "land", Vector2(1.0, 1.0)]
		"bell_mushrooms":
			return [_tuft(["inkcap", "amethyst"], rng, tint, 0.55), "land", Vector2(1.0, 1.0)]
		"sun_dish": return [flower_mesh(rng, Color("#ffd24a")), "land", Vector2(1.0, 1.0)]
		"flowers": return [flower_mesh(rng, tint), "land", Vector2(1.0, 1.0)]
		"grass": return [grass_mesh(rng, tint), "land", Vector2(0.8, 1.5)]
		"turf": return [turf_mesh(rng, tint), "land", Vector2(1.0, 1.0)]
		"savanna_grass": return [savanna_grass_mesh(rng, tint, 0.05), "land", Vector2(1.0, 1.0)]
		"reeds": return [reed_mesh(rng, tint), "land", Vector2(1.0, 1.0)]
		"big_leaf": return [bigleaf_mesh(rng, tint), "land", Vector2(1.0, 1.0)]
		"lake_weed": return [leafweed_mesh(rng, tint, 1.6), "water", Vector2(1.0, 1.0)]
		"sea_leafweed": return [leafweed_mesh(rng, tint, 2.4), "water", Vector2(1.0, 1.0)]
		"lily_pads":
			var pads := _flat_cards(rng, "lily", tint, rng.randi_range(4, 8), Vector2(0.25, 0.5))
			if rng.randf() < 0.5:
				pads = _add_surface(pads, flower_mesh(rng, [Color("#ffb0d0"), Color("#ffffff"), Color("#ffe08a")][rng.randi() % 3]))
			return [pads, "water", Vector2(1.0, 1.0)]
		"bed_stones": return [_gravel(rng, tint, rng.randi_range(3, 6), Vector2(0.12, 0.32), 0.35), "any", Vector2(1.0, 1.0)]
		"sea_stones": return [_gravel(rng, tint, rng.randi_range(2, 4), Vector2(0.25, 0.6), 0.8), "any", Vector2(1.0, 1.0)]
		"dry_tuft": return [_blades(rng, "straw", tint, 14, Vector2(0.25, 0.6), 0.05, 0.6, 0.12), "land", Vector2(1.0, 1.0)]
		"green_tuft": return [savanna_grass_mesh(rng, tint, 0.85), "land", Vector2(1.0, 1.0)]
		"red_earth": return [_flat_cards(rng, "crust", tint, 6, Vector2(0.4, 0.9)), "land", Vector2(1.0, 1.0)]
		"pebbles": return [litter_mesh(rng, "pebbles", tint), "any", Vector2(0.8, 1.6)]
		"twigs": return [litter_mesh(rng, "twigs", tint), "land", Vector2(0.8, 1.4)]
		"moss": return [_flat_cards(rng, "crust", tint, 7, Vector2(0.25, 0.6)), "land", Vector2(0.8, 1.6)]
		"leaf_litter": return [_flat_cards(rng, "leaf", tint, 8, Vector2(0.12, 0.25)), "land", Vector2(0.8, 1.4)]
		"fern": return [fern_mesh(rng, tint), "land", Vector2(0.8, 1.8)]
		"shrub": return [shrub_mesh(rng, tint), "land", Vector2(0.8, 1.6)]
		"flower": return [flower_mesh(rng, [Color("#ff6fb7"), Color("#ffd27a"), Color("#9f8bff")][rng.randi() % 3]), "land", Vector2(0.8, 1.3)]
		"gravel": return [_gravel(rng, tint, 6, Vector2(0.06, 0.22)), "land", Vector2(0.7, 1.6)]
		"lichen": return [_flat_cards(rng, "crust", tint, 5, Vector2(0.25, 0.6)), "land", Vector2(0.8, 1.6)]
		"scrap":
			var parts: Array = []
			for i in 5:
				parts.append([WorldProps.box(Vector3(rng.randf_range(0.08, 0.35), 0.03, rng.randf_range(0.05, 0.2))),
					_xf(Vector3(rng.randf_range(-0.6, 0.6), 0.02, rng.randf_range(-0.6, 0.6)), Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.4, 0.4)), Vector3.ONE)])
			return [_groups([[parts, WorldProps.std(Color("#8a6a4a"), 0.45, 0.85)]]), "land", Vector2(0.7, 1.4)]
		"frost_grass": return [_blades(rng, "blade", Color(0.8, 0.95, 1.1), 9, Vector2(0.25, 0.6), 0.1, 0.4, 0.06), "land", Vector2(0.8, 1.4)]
		"snow_clump":
			var sp: Array = []
			for i in 4:
				var s2 := rng.randf_range(0.2, 0.5)
				sp.append([WorldProps.pebble_mesh(rng.randi()), _xf(Vector3(rng.randf_range(-0.5, 0.5), 0.0, rng.randf_range(-0.5, 0.5)), Vector3(0, rng.randf() * TAU, 0), Vector3(s2, s2 * 0.45, s2))])
			return [_groups([[sp, WorldProps.std(Color("#f4f9ff"), 0.6)]]), "land", Vector2(0.8, 1.6)]
		"ice_shard", "spark_crystal":
			var parts2: Array = []
			for i in rng.randi_range(3, 6):
				var hh := rng.randf_range(0.2, 0.7)
				parts2.append([CMesh.crystal(hh, hh * 0.13, 6), _xf(Vector3(rng.randf_range(-0.3, 0.3), -0.04, rng.randf_range(-0.3, 0.3)),
					Vector3(rng.randf_range(-0.5, 0.5), rng.randf(), rng.randf_range(-0.5, 0.5)), Vector3.ONE)])
			var cm: Material = WorldProps.std(Color("#bfe6ff"), 0.05, 0.2, Color("#4f9fff"), 0.5, 0.85)
			if kind == "spark_crystal":
				# (a clear dark stone with a light deep inside, not a white cut-out)
				cm = ExploreShaders.nature(Color("#4a3f8a"), [Color("#2f9fd0"), Color("#c79020"), Color("#7a45d0")][rng.randi() % 3], 0.6, 0.0, 0.9, 0.12, 0.35)
			return [_groups([[parts2, cm]]), "land", Vector2(0.7, 1.5)]
		"mini_mushroom":
			return [_tuft(["honey", "agaric", "verdigris", "chanterelle", "deathcap"], rng, [Color("#7dffcf"), Color("#ff7de0"), Color("#9fd0ff")][rng.randi() % 3], 0.40), "land", Vector2(0.8, 1.6)]
		"fungal_thread": return [_blades(rng, "blade", tint, 7, Vector2(0.3, 0.8), 0.05, 0.7, 0.08, tint * 0.8), "land", Vector2(0.8, 1.5)]
		"beach_grass": return [_blades(rng, "blade", Color(1.15, 1.05, 0.7), 10, Vector2(0.4, 0.9), 0.08, 0.6, 0.14), "shore", Vector2(0.8, 1.4)]
		"seaweed": return [_blades(rng, "blade", Color(0.7, 0.85, 0.5), 6, Vector2(1.2, 3.0), 0.25, 0.2, 0.25), "water", Vector2(0.8, 1.5)]
		"shells":
			var sh: Array = []
			for i in 5:
				var s3 := rng.randf_range(0.04, 0.1)
				sh.append([WorldProps.sphere(1.0, 10, 5, true), _xf(Vector3(rng.randf_range(-0.6, 0.6), 0.0, rng.randf_range(-0.6, 0.6)), Vector3(0, rng.randf() * TAU, 0), Vector3(s3, s3 * 0.5, s3 * 1.3))])
			return [_groups([[sh, WorldProps.std(Color("#f0d8e0"), 0.3, 0.2)]]), "shore", Vector2(0.8, 1.5)]
		"heat_plant": return [_blades(rng, "shard", Color(0.35, 0.22, 0.18), 8, Vector2(0.3, 0.7), 0.12, 0.5, 0.03, Color(1.0, 0.4, 0.1) * 0.6), "land", Vector2(0.8, 1.5)]
		"cinders": return [_gravel(rng, Color("#2a2220"), 6, Vector2(0.05, 0.18), 0.9, 0.0, Color(1.0, 0.35, 0.08)), "land", Vector2(0.7, 1.5)]
		"storm_grass": return [_blades(rng, "blade", Color(0.6, 0.55, 1.0), 9, Vector2(0.3, 0.75), 0.09, 0.5, 0.2, Color(0.4, 0.8, 1.0) * 0.35), "land", Vector2(0.8, 1.4)]
		"crystal_grass": return [_blades(rng, "shard", Color(1.2, 1.0, 0.6), 7, Vector2(0.25, 0.7), 0.1, 0.35, 0.02, Color(1.0, 0.8, 0.4) * 0.5), "land", Vector2(0.8, 1.5)]
		"glass_pebble": return [_gravel(rng, Color("#d89a40"), 6, Vector2(0.05, 0.16), 0.08, 0.6), "land", Vector2(0.7, 1.4)]
	return [grass_mesh(rng, tint), "land", Vector2(0.8, 1.4)]


# ================================================================== branching plants
static var _barks := {}


## Bark in any colour (same grain texture, tinted)
static func bark_tinted(col: Color) -> StandardMaterial3D:
	var key := col.to_html()
	if not _barks.has(key):
		var m := StandardMaterial3D.new()
		var pic := Looks.tex("bark_a")
		if pic == null:
			m = bark().duplicate()
			m.albedo_color = col * 2.2
		else:
			# (the picture's average is taken out, so the bark gets exactly this colour)
			var c := col.srgb_to_linear()
			m.albedo_color = Color(c.r / 0.150, c.g / 0.106, c.b / 0.066).linear_to_srgb()
			m.albedo_texture = pic
			m.normal_enabled = true
			m.normal_texture = Looks.tex("bark_n")
			m.normal_scale = 1.3
			m.roughness = 0.92
			m.metallic_specular = 0.25
			m.uv1_scale = Vector3(2.0, 1.0, 1.0)
		_barks[key] = m
	return _barks[key]


## Transform that stretches a 1 m tall cylinder (centred) from a to b
static func _seg_xf(a: Vector3, b: Vector3) -> Transform3D:
	var dir := b - a
	var l := dir.length()
	var y := dir / maxf(l, 0.0001)
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(y).normalized()
	return Transform3D(Basis(x, y * l, z), (a + b) * 0.5)


## A whole plant from a recipe: a trunk that forks again and again into thinner, shorter
## branches (each bends a little towards the light or droops), roots spreading into the
## ground, and something growing at the tips (leaves, fronds, crystals, caps, bulbs).
## Everything is merged into a few meshes (fast). Returns [node, trunk radius].
## c: h, r, depth, forks, spread, up, droop, shrink, bend, roots, bark, tip, tip_tint,
##    tip_count, tip_size, glow, sway
static func branch_tree(rng: RandomNumberGenerator, c: Dictionary) -> Array:
	var n := Node3D.new()
	var wood: Array = []
	var cards := Cards.new()
	var solids: Array = []
	var fun: Fungi = null
	var tips: Array = []
	var h := float(c.get("h", 6.0)) * rng.randf_range(0.75, 1.25)
	var r0 := float(c.get("r", 0.25)) * rng.randf_range(0.8, 1.2)
	var depth := int(c.get("depth", 3))
	var unit := CylinderMesh.new()
	unit.top_radius = 1.0
	unit.bottom_radius = 1.0
	unit.height = 1.0
	unit.radial_segments = 7
	unit.rings = 1
	unit.cap_top = false
	unit.cap_bottom = false
	# grow: [start, direction, length, radius, level]
	var todo: Array = [[Vector3.ZERO, (Vector3.UP + Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * float(c.get("lean", 0.08))).normalized(), h * float(c.get("trunk", 0.55)), r0, 0]]
	var guard := 0
	while not todo.is_empty() and guard < 400:
		guard += 1
		var b: Array = todo.pop_back()
		var start: Vector3 = b[0]
		var dir: Vector3 = b[1]
		var l: float = b[2]
		var r: float = b[3]
		var lvl: int = b[4]
		# a branch is 3 bending pieces, thinner towards the end
		var p := start
		var d := dir
		var pieces := 3
		for i in pieces:
			var nd := (d + Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.3, 0.3), rng.randf_range(-1, 1)) * float(c.get("bend", 0.18))
				+ Vector3.UP * float(c.get("up", 0.1)) - Vector3.UP * float(c.get("droop", 0.0)) * (lvl + 1) * 0.3).normalized()
			var q := p + nd * l / pieces
			var ra := r * lerpf(1.0, 0.65, float(i) / pieces)
			var rb := r * lerpf(1.0, 0.65, float(i + 1) / pieces)
			var xf := _seg_xf(p, q)
			# taper: scale x/z of the unit cylinder by the average radius
			var rr := (ra + rb) * 0.5
			xf.basis.x *= rr
			xf.basis.z *= rr
			wood.append([unit, xf])
			p = q
			d = nd
		if lvl >= depth:
			tips.append([p, d, r])
			continue
		var forks := int(c.get("forks", 3)) + rng.randi_range(-1, 1)
		var spread := float(c.get("spread", 0.7))
		for k in maxi(forks, 2):
			var side := d.cross(Vector3(rng.randfn(), rng.randfn(), rng.randfn())).normalized()
			var nd2 := (d * (1.0 - spread * 0.5) + side * spread).normalized()
			var from := start.lerp(p, rng.randf_range(0.55, 1.0)) if k > 0 else p
			todo.append([from, nd2, l * float(c.get("shrink", 0.68)) * rng.randf_range(0.8, 1.15), r * 0.62, lvl + 1])
	# roots: thick at the trunk, spreading and diving into the ground
	for i in int(c.get("roots", 4)):
		var a := TAU * i / float(c.get("roots", 4)) + rng.randf() * 0.7
		var out := Vector3(cos(a), 0, sin(a))
		var a0 := Vector3(0, r0 * 1.6, 0)
		var a1 := out * r0 * 2.2 + Vector3(0, r0 * 0.3, 0)
		var a2 := out * r0 * rng.randf_range(3.5, 5.0) + Vector3(0, -r0 * 0.6, 0)
		for seg: Array in [[a0, a1, r0 * 0.45], [a1, a2, r0 * 0.25]]:
			var xf2 := _seg_xf(seg[0], seg[1])
			xf2.basis.x *= float(seg[2])
			xf2.basis.z *= float(seg[2])
			wood.append([unit, xf2])
	var groups: Array = [[wood, bark_tinted(Color(c.get("bark", Color("#5a4632"))))]]
	# what grows at the tips
	var tip := str(c.get("tip", "leaf"))
	var tint: Color = c.get("tip_tint", Color("#3c8a2c"))
	var glow: Color = c.get("glow", Color.BLACK)
	var count := int(c.get("tip_count", 10))
	var tsize := float(c.get("tip_size", 1.0))
	for t: Array in tips:
		var tp: Vector3 = t[0]
		var td: Vector3 = t[1]
		match tip:
			"leaf", "needle":
				# leafy twig ends: a few big pictures of many leaves instead of single leaves
				var from := cards.verts.size()
				var many := maxi(3, int(count * (0.55 if tip == "leaf" else 0.5)))
				var rr2 := tsize * (1.15 if tip == "leaf" else 1.0)
				for j in many:
					var dd := (td * 0.7 + _rand_dir(rng) * 0.9 + Vector3.UP * 0.25).normalized()
					var sz := rr2 * rng.randf_range(1.0, 1.45)
					cards.add(tp - dd * sz * 0.22, dd, dd.cross(_rand_dir(rng)), sz, sz, _shade(rng, 0.2))
				cards.puff(from, tp + td * rr2 * 0.3, rr2 * 1.3, 0.8, 0.5)
			"frond":
				if tsize > 1.2:
					# (a palm: every tip is one long arched frond)
					for j in 2:
						var o := Vector3(td.x, 0, td.z).normalized().rotated(Vector3.UP, rng.randf_range(-0.5, 0.5))
						cards.arch(tp, (o + Vector3.UP * rng.randf_range(0.2, 1.2)).normalized(), tsize * 1.3, tsize * rng.randf_range(2.8, 3.8), rng.randf_range(1.1, 1.7), 6, 0.4, _shade(rng, 0.18))
				else:
					for j in count:
						var dd := (td * 0.7 + _rand_dir(rng)).normalized()
						var sz := tsize * rng.randf_range(0.9, 1.4)
						cards.add(tp - dd * sz * 0.2, dd, dd.cross(_rand_dir(rng)), sz, sz, _shade(rng, 0.2))
			"blade":
				for j in count:
					var dd := (td * 0.6 + _rand_dir(rng)).normalized()
					cards.add(tp + _rand_dir(rng) * 0.25 * tsize, dd, dd.cross(_rand_dir(rng)), rng.randf_range(0.5, 0.9) * tsize, rng.randf_range(0.8, 1.4) * tsize, _shade(rng, 0.25))
			"crystal":
				for j in count:
					var cl := rng.randf_range(0.2, 0.6) * tsize
					var cd := (td + _rand_dir(rng) * 0.6).normalized()
					var xf3 := _seg_xf(tp, tp + cd * cl)
					xf3.basis.x *= cl * 0.12
					xf3.basis.z *= cl * 0.12
					solids.append([WorldProps.cyl(0.0, 1.0, 1.0, 5), xf3])
			"cap", "bulb", "pod":
				var s := rng.randf_range(0.25, 0.5) * tsize
				var flat := 0.45 if tip == "cap" else (1.0 if tip == "bulb" else 1.6)
				var xf4 := Transform3D(Basis.looking_at(td, Vector3.UP if absf(td.y) < 0.95 else Vector3.RIGHT).scaled(Vector3(s, s, s * flat)), tp)
				if tip == "cap":
					if fun == null:
						fun = Fungi.new()
					fun.xf = Transform3D(Basis(), tp - Vector3(0, s * 0.35, 0))
					fun.cap(rng, "parasol" if rng.randf() < 0.6 else "bell", s * 0.3, s * 1.9, s * 0.95, tint, glow if glow != Color.BLACK else tint.lightened(0.3), r0 * 0.12, 14)
					continue
				solids.append([WorldProps.sphere(1.0, 10, 6, tip == "cap"), xf4])
	if not solids.is_empty():
		var sm: Material
		if tip == "crystal":
			sm = ExploreShaders.nature(tint, glow, 1.6, 0.0, 0.6, 0.12, 0.3)
		else:
			sm = ExploreShaders.nature(tint, glow, 1.3, float(c.get("sway", 0.05)), 0.4, 0.6)
		groups.append([solids, sm])
	var mi := MeshInstance3D.new()
	mi.mesh = _groups(groups)
	n.add_child(mi)
	if fun != null:
		n.add_child(Fungi.node(fun, glow, 1.1))
	if cards.verts.size() > 0:
		var lm := MeshInstance3D.new()
		var kind2 := tip
		match tip:
			"needle": kind2 = "acacia"
			"leaf": kind2 = "twig2" if h > 1.0 and rng.randf() < 0.5 else "twig"
			"frond": kind2 = "palm" if tsize > 1.2 else "acacia"
		lm.mesh = cards.mesh(foliage_mat(kind2, tint, float(c.get("sway", 0.12)), glow))
		n.add_child(lm)
	return [n, r0]
