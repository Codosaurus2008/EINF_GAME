class_name WorldProps
extends RefCounted
## Builds the plants, rocks and formations of the planets out of simple 3D shapes.
## make(kind, ...) returns a Node3D standing on its own origin (the ground).
## Nodes with the meta "anim" are animated by SphereWorld (floating rocks, geysers ...).
## To add a new prop: add a case in make() and use the kind in Biomes "props".

static var _mats := {}
static var _meshes := {}
static var _detail_tex: NoiseTexture2D
static var _detail_nrm: NoiseTexture2D
static var _rock_tex: NoiseTexture2D
static var _rock_nrm: NoiseTexture2D
static var _rock_meshes: Array = []
static var _rock_mats := {}
## Colours of the zone where the next prop stands (set by SphereWorld, see Biomes "palettes")
static var palette: Dictionary = {}


static func pick(key: String, fallback: Array, rng: RandomNumberGenerator) -> Color:
	var list: Array = palette.get(key, fallback)
	if list.is_empty():
		list = fallback
	return list[rng.randi() % list.size()]

## Where a prop may stand: land (dry), water (under water), shore, any
const PLACE := {"lake_log": "lake", "bank_rock": "bank", "driftwood": "shore", "kelp": "water", "coral": "water", "reef_rock": "water", "sea_fan": "water", "tube_sponge": "water", "palm": "shore", "beach_rock": "shore", "mangrove": "shore", "palm_hd": "shore"}

## Recipes for branching plants (Flora.branch_tree): every planet grows in its own way
const TREES := {
	# Pebble: slow mineral plants in thin light - stony stems with crystal tips, wiry shrubs
	"lithophyte": {"h": 1.6, "r": 0.09, "depth": 2, "forks": 3, "spread": 0.8, "up": 0.25, "roots": 3, "bark": Color("#5a524a"),
		"tip": "crystal", "tip_tint": Color("#3f7f86"), "glow": Color("#3fd6e0"), "tip_count": 3, "tip_size": 0.6, "trunk": 0.4},
	"wire_shrub": {"h": 1.2, "r": 0.04, "depth": 3, "forks": 3, "spread": 0.9, "up": 0.0, "droop": 0.05, "roots": 2, "bark": Color("#6a5040"),
		"tip": "needle", "tip_tint": Color("#8a7a5a"), "tip_count": 4, "tip_size": 0.35, "trunk": 0.3, "sway": 0.05},
	# Glacia: frost-trees with blue needles and ice-pods, rime bushes
	"frost_tree": {"h": 9.0, "r": 0.32, "depth": 3, "forks": 3, "spread": 0.55, "up": 0.2, "droop": 0.15, "roots": 5, "bark": Color("#4a5468"),
		"tip": "needle", "tip_tint": Color("#9ad8ff"), "tip_count": 12, "tip_size": 1.2, "trunk": 0.5, "sway": 0.06},
	"rime_bush": {"h": 1.8, "r": 0.07, "depth": 3, "forks": 3, "spread": 0.9, "up": 0.15, "roots": 3, "bark": Color("#6a7488"),
		"tip": "crystal", "tip_tint": Color("#dff4ff"), "glow": Color("#5fb8ff") * 0.4, "tip_count": 3, "tip_size": 0.4, "trunk": 0.25},
	# Mycelia: branching spore trees with glowing caps, curtains of hanging roots
	"spore_tree": {"h": 8.0, "r": 0.35, "depth": 3, "forks": 3, "spread": 0.75, "up": 0.3, "roots": 6, "bark": Color("#5a3a5a"),
		"tip": "cap", "tip_tint": Color("#c46fd8"), "glow": Color("#ff6fb7") * 0.7, "tip_size": 1.3, "trunk": 0.45, "bend": 0.3},
	"root_curtain": {"h": 4.5, "r": 0.18, "depth": 2, "forks": 4, "spread": 1.0, "up": 0.0, "droop": 0.9, "roots": 6, "bark": Color("#4a3a2a"),
		"tip": "blade", "tip_tint": Color("#2fa898"), "glow": Color("#4ff2ff") * 0.5, "tip_count": 6, "tip_size": 0.9, "trunk": 0.6, "sway": 0.2},
	# Aquora sea floor: fan corals and tube sponges
	"sea_fan": {"h": 2.4, "r": 0.06, "depth": 3, "forks": 3, "spread": 1.0, "up": 0.35, "roots": 0, "bark": Color("#c8506a"),
		"tip": "blade", "tip_tint": Color("#ff8aa8"), "glow": Color("#ff9ad0") * 0.4, "tip_count": 4, "tip_size": 0.5, "trunk": 0.25, "sway": 0.25},
	"tube_sponge": {"h": 1.6, "r": 0.14, "depth": 1, "forks": 5, "spread": 0.45, "up": 0.6, "roots": 0, "bark": Color("#e0a040"),
		"tip": "bulb", "tip_tint": Color("#ffd27a"), "glow": Color("#7ff5ff") * 0.6, "tip_size": 0.3, "trunk": 0.3, "shrink": 1.0},
	# Aquora: mangroves on stilt roots at the water's edge, tall palms
	"mangrove": {"h": 7.0, "r": 0.22, "depth": 3, "forks": 3, "spread": 0.8, "up": 0.1, "roots": 9, "bark": Color("#5a4a3a"),
		"tip": "leaf", "tip_tint": Color("#3a8a4a"), "tip_count": 9, "tip_size": 0.9, "trunk": 0.35},
	"palm_hd": {"h": 12.0, "r": 0.28, "depth": 1, "forks": 7, "spread": 1.2, "up": -0.05, "droop": 0.5, "roots": 4, "bark": Color("#7a6a50"),
		"tip": "frond", "tip_tint": Color("#5aa83a"), "tip_count": 10, "tip_size": 1.6, "trunk": 0.85, "lean": 0.35, "shrink": 0.35, "sway": 0.2},
	# Verdis: dense jungle undergrowth
	"jungle_shrub": {"h": 2.6, "r": 0.08, "depth": 2, "forks": 4, "spread": 0.9, "up": 0.15, "droop": 0.1, "roots": 3, "bark": Color("#4a3a22"),
		"tip": "leaf", "tip_tint": Color("#2f7a2a"), "tip_count": 9, "tip_size": 0.85, "trunk": 0.3, "sway": 0.15},
	# Verdis savanna: thorn bushes, bare dead trees, candelabra succulents; tropics: palms
	"thorn_bush": {"h": 2.2, "r": 0.06, "depth": 2, "forks": 4, "spread": 1.0, "up": 0.05, "droop": 0.05, "roots": 3, "bark": Color("#5a4a3a"),
		"tip": "frond", "tip_tint": Color("#8aa83a"), "tip_count": 3, "tip_size": 0.6, "trunk": 0.2, "sway": 0.08},
	"dead_tree": {"h": 9.0, "r": 0.3, "depth": 3, "forks": 3, "spread": 0.8, "up": 0.15, "bend": 0.3, "roots": 4, "bark": Color("#8a8078"),
		"tip": "crystal", "tip_tint": Color("#8a8078"), "tip_count": 0, "tip_size": 0.1, "trunk": 0.45},
	"candelabra": {"h": 4.5, "r": 0.16, "depth": 1, "forks": 6, "spread": 0.3, "up": 1.0, "roots": 2, "bark": Color("#4a6a2a"),
		"tip": "bulb", "tip_tint": Color("#5a8a2a"), "glow": Color("#d6ff6b") * 0.25, "tip_size": 0.35, "trunk": 0.4, "shrink": 1.0},
	"tropic_palm": {"h": 13.0, "r": 0.26, "depth": 1, "forks": 8, "spread": 1.2, "up": -0.05, "droop": 0.5, "roots": 4, "bark": Color("#6a5a40"),
		"tip": "frond", "tip_tint": Color("#3f9a2a"), "tip_count": 10, "tip_size": 1.7, "trunk": 0.85, "lean": 0.3, "shrink": 0.35, "sway": 0.2},
	# Ferrum: charred ash trees, fat heat succulents with glowing pods
	"ash_tree": {"h": 7.5, "r": 0.3, "depth": 3, "forks": 2, "spread": 0.9, "up": 0.05, "bend": 0.35, "roots": 5, "bark": Color("#1e1a18"),
		"tip": "pod", "tip_tint": Color("#3a1a0a"), "glow": Color("#ff6a1a"), "tip_size": 0.45, "trunk": 0.5},
	"succulent": {"h": 1.4, "r": 0.16, "depth": 1, "forks": 5, "spread": 0.7, "up": 0.5, "roots": 3, "bark": Color("#5a4a2a"),
		"tip": "bulb", "tip_tint": Color("#8a6a2a"), "glow": Color("#ffb347") * 0.6, "tip_size": 0.6, "trunk": 0.2, "shrink": 1.0},
	# Voltara: conducting reed clumps and rod trees that collect charge
	"storm_reed": {"h": 2.8, "r": 0.05, "depth": 1, "forks": 6, "spread": 0.35, "up": 0.6, "roots": 2, "bark": Color("#3a3858"),
		"tip": "bulb", "tip_tint": Color("#9ff3ff"), "glow": Color("#9ff3ff"), "tip_size": 0.25, "trunk": 0.15, "shrink": 1.3},
	"rod_tree": {"h": 10.0, "r": 0.25, "depth": 2, "forks": 4, "spread": 0.5, "up": 0.5, "roots": 5, "bark": Color("#2a2a40"),
		"tip": "crystal", "tip_tint": Color("#6a5ad8"), "glow": Color("#c48bff"), "tip_count": 4, "tip_size": 1.0, "trunk": 0.6},
	# Solara: glass trees that grow crystals, mirror cacti
	"crystal_tree": {"h": 7.0, "r": 0.25, "depth": 3, "forks": 3, "spread": 0.6, "up": 0.35, "roots": 4, "bark": Color("#c8a070"),
		"tip": "crystal", "tip_tint": Color("#fff4d0"), "glow": Color("#ffd27a"), "tip_count": 5, "tip_size": 0.9, "trunk": 0.45},
	"sun_cactus": {"h": 3.0, "r": 0.3, "depth": 1, "forks": 3, "spread": 0.9, "up": 0.9, "roots": 0, "bark": Color("#c87a3a"),
		"tip": "bulb", "tip_tint": Color("#fff4d0"), "glow": Color("#ffffff") * 0.5, "tip_size": 0.35, "trunk": 0.6, "shrink": 0.6},
}
## Props that must not stand too close to each other (big ones)
const BIG := ["palm_tree", "acacia", "tropic_palm", "dead_tree", "frost_tree", "spore_tree", "mangrove", "palm_hd", "ash_tree", "rod_tree", "crystal_tree", "cliff", "cave",
	"glacier", "giant_mushroom", "jungle_tree", "jungle_tree_hd", "rock_arch", "metal_spire", "rock_spire", "light_pillar", "basalt"]


# ================================================================== helpers
static func std(col: Color, rough := 0.9, metal := 0.0, glow := Color.BLACK, energy := 1.0, alpha := 1.0) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f|%s|%.2f|%.2f" % [col.to_html(), rough, metal, glow.to_html(), energy, alpha]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col, alpha)
	m.roughness = rough
	m.metallic = metal
	if glow != Color.BLACK:
		m.emission_enabled = true
		m.emission = glow
		m.emission_energy_multiplier = energy
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	elif glow == Color.BLACK:
		# fine surface detail and small bumps on every solid surface
		_ensure_detail()
		m.albedo_texture = _detail_tex
		m.normal_enabled = true
		m.normal_texture = _detail_nrm
		m.normal_scale = 0.6
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(1.4, 1.4, 1.4)
	_mats[key] = m
	return m


static func _noise_tex(freq: float, octaves: int, lo: float, hi: float, normal: bool, bump := 4.0, cellular := true) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_CELLULAR if cellular else FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = octaves
	var t := NoiseTexture2D.new()
	t.width = 256
	t.height = 256
	t.seamless = true
	t.noise = n
	if normal:
		t.as_normal_map = true
		t.bump_strength = bump
	else:
		var g := Gradient.new()
		g.set_color(0, Color(lo, lo, lo))
		g.set_color(1, Color(hi, hi, hi))
		t.color_ramp = g
	return t


static func _ensure_detail() -> void:
	if _detail_tex == null:
		_detail_tex = _noise_tex(0.02, 3, 0.8, 1.04, false)
		_detail_nrm = _noise_tex(0.02, 3, 0.0, 1.0, true, 3.0)
		_rock_tex = _noise_tex(0.012, 5, 0.55, 1.1, false, 0.0, false)
		_rock_nrm = _noise_tex(0.03, 4, 0.0, 1.0, true, 7.0)


## Rock material: layered grain, cracks and bumps (textures mapped from all sides)
static func rock_mat(col: Color, rough := 0.95, metal := 0.0) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f" % [col.to_html(), rough, metal]
	if _rock_mats.has(key):
		return _rock_mats[key]
	_ensure_detail()
	var m := StandardMaterial3D.new()
	# (Dec 23) scanned rock (ambientCG, CC0), tinted
	m.albedo_color = Color(col.r * 0.98, col.g * 0.98, col.b * 0.98)
	m.albedo_texture = Looks.tex("cliff_c") if Looks.tex("cliff_c") != null else _rock_tex
	m.normal_enabled = true
	m.normal_texture = Looks.tex("cliff_b") if Looks.tex("cliff_b") != null else _rock_nrm
	m.normal_scale = 1.4
	m.roughness = rough
	m.metallic = metal
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.6, 0.6, 0.6)
	_rock_mats[key] = m
	return m


## 12 different irregular rock shapes (noise-shaped spheres with a flat bottom and layers)
static var _pebble_meshes: Array = []


## Small low-poly stone (about 60 triangles) for gravel and pebbles - thousands are drawn
static func pebble_mesh(i: int) -> Mesh:
	if _pebble_meshes.is_empty():
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.frequency = 1.1
		for v in 8:
			var sm := SphereMesh.new()
			sm.radius = 1.0
			sm.height = 2.0
			sm.radial_segments = 8
			sm.rings = 5
			var arr := sm.get_mesh_arrays()
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var off := Vector3(v * 5.3, v * 2.1, v * 3.7)
			var squash := 0.45 + 0.4 * fmod(v * 0.41, 1.0)
			for k in verts.size():
				var p := verts[k]
				p *= 1.0 + n.get_noise_3dv(p + off) * 0.4
				p.y *= squash
				if p.y < -0.2:
					p.y = -0.2 + (p.y + 0.2) * 0.3
				verts[k] = p
			arr[Mesh.ARRAY_VERTEX] = verts
			arr[Mesh.ARRAY_NORMAL] = null
			arr[Mesh.ARRAY_TANGENT] = null
			var st := SurfaceTool.new()
			st.create_from_arrays(arr)
			st.generate_normals()
			_pebble_meshes.append(Geo.keep(st.commit(), st.commit_to_arrays()))
	return _pebble_meshes[i % _pebble_meshes.size()]


static func rock_mesh(i: int) -> Mesh:
	if _rock_meshes.is_empty():
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.fractal_octaves = 4
		n.frequency = 0.9
		for v in 12:
			var sm := SphereMesh.new()
			sm.radius = 1.0
			sm.height = 2.0
			sm.radial_segments = 20
			sm.rings = 12
			var arr := sm.get_mesh_arrays()
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var off := Vector3(v * 7.3, v * 3.1, v * 5.7)
			var squash := 0.55 + 0.35 * fmod(v * 0.37, 1.0)
			for k in verts.size():
				var p := verts[k]
				var d := 1.0 + n.get_noise_3dv(p * 1.2 + off) * 0.45 + n.get_noise_3dv(p * 3.5 + off) * 0.12
				p *= d
				p.y *= squash
				if p.y < -0.25:
					p.y = -0.25 + (p.y + 0.25) * 0.25          # flat underside, sits on the ground
				p.y += sin(p.y * 14.0 + p.x * 2.0) * 0.015      # rock layers
				verts[k] = p
			arr[Mesh.ARRAY_VERTEX] = verts
			arr[Mesh.ARRAY_NORMAL] = null
			arr[Mesh.ARRAY_TANGENT] = null
			var st := SurfaceTool.new()
			st.create_from_arrays(arr)
			st.generate_normals()
			st.generate_tangents()
			_rock_meshes.append(Geo.keep(st.commit(), st.commit_to_arrays()))
	return _rock_meshes[i % _rock_meshes.size()]


static func sphere(r: float, seg := 10, rings := 6, hemi := false) -> SphereMesh:
	var key := "s%.2f|%d|%d|%s" % [r, seg, rings, hemi]
	if not _meshes.has(key):
		var m := SphereMesh.new()
		m.radius = r
		m.height = r if hemi else r * 2.0
		m.radial_segments = seg
		m.rings = rings
		m.is_hemisphere = hemi
		_meshes[key] = m
	return _meshes[key]


static func cyl(top: float, bottom: float, h: float, seg := 8) -> CylinderMesh:
	var key := "c%.2f|%.2f|%.2f|%d" % [top, bottom, h, seg]
	if not _meshes.has(key):
		var m := CylinderMesh.new()
		m.top_radius = top
		m.bottom_radius = bottom
		m.height = h
		m.radial_segments = seg
		m.rings = 1
		_meshes[key] = m
	return _meshes[key]


static func box(s: Vector3) -> BoxMesh:
	var key := "b%s" % s
	if not _meshes.has(key):
		var m := BoxMesh.new()
		m.size = s
		_meshes[key] = m
	return _meshes[key]


static func torus(inner: float, outer: float, seg := 24) -> TorusMesh:
	var key := "t%.2f|%.2f|%d" % [inner, outer, seg]
	if not _meshes.has(key):
		var m := TorusMesh.new()
		m.inner_radius = inner
		m.outer_radius = outer
		m.rings = seg
		m.ring_segments = 8
		_meshes[key] = m
	return _meshes[key]


static func part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi


## Solid obstacle the player bumps into (layer 1)
static func solid(parent: Node3D, shape: Shape3D, pos: Vector3, rot := Vector3.ZERO) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = pos
	cs.rotation = rot
	body.add_child(cs)
	parent.add_child(body)


static func solid_cyl(parent: Node3D, r: float, h: float, pos: Vector3) -> void:
	var s := CylinderShape3D.new()
	s.radius = r
	s.height = h
	solid(parent, s, pos)


static func solid_ball(parent: Node3D, r: float, pos: Vector3) -> void:
	var s := SphereShape3D.new()
	s.radius = r
	solid(parent, s, pos)


static func solid_box(parent: Node3D, size: Vector3, pos: Vector3, rot := Vector3.ZERO) -> void:
	var s := BoxShape3D.new()
	s.size = size
	solid(parent, s, pos, rot)


static func vary(c: Color, rng: RandomNumberGenerator, amount := 0.12) -> Color:
	var k := rng.randf_range(-amount, amount)
	return c.lightened(k) if k > 0.0 else c.darkened(-k)


static func tilt(rng: RandomNumberGenerator, amount: float) -> Vector3:
	return Vector3(rng.randf_range(-amount, amount), rng.randf() * TAU, rng.randf_range(-amount, amount))


## Natural rock: one to three irregular stones with layers, cracks and bumps
static func rock(rng: RandomNumberGenerator, col: Color, size: float, rough := 0.95, metal := 0.0) -> Node3D:
	var n := Node3D.new()
	# (Dec 23) broken, flat-faced stones with scanned rock, moss on top where things grow
	var mat: Material = rock_mat(vary(col, rng, 0.08), rough, metal)
	if metal < 0.1 and moss_col.a > 0.0:
		mat = RockKit.material(_quant(vary(col, rng, 0.06)), Color(moss_col, 1.0), moss_col.a)
	for i in rng.randi_range(1, 3):
		var s := size * rng.randf_range(0.5, 1.0)
		var off := Vector3(rng.randf_range(-0.8, 0.8), 0.0, rng.randf_range(-0.8, 0.8)) * size if i > 0 else Vector3.ZERO
		var mi := MeshInstance3D.new()
		mi.mesh = boulder_mesh(rng.randi())
		mi.material_override = mat
		mi.position = off - Vector3(0, s * 0.10, 0)
		mi.rotation = Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2))
		mi.scale = Vector3(s * rng.randf_range(0.8, 1.3), s * rng.randf_range(0.7, 1.1), s * rng.randf_range(0.8, 1.3))
		n.add_child(mi)
	if size > 1.1:
		solid_ball(n, size * 0.75, Vector3(0, size * 0.2, 0))
	return n


## What grows on stones here (set by SphereWorld): colour, alpha = how much
static var moss_col := Color(0, 0, 0, 0)
static var _boulders: Array = []


static func boulder_mesh(i: int) -> Mesh:
	if _boulders.is_empty():
		var r := RandomNumberGenerator.new()
		r.seed = 77
		for k in 12:
			_boulders.append(RockKit.boulder(r))
	return _boulders[absi(i) % _boulders.size()]


## (few different colours, so the stones share their materials)
static func _quant(c: Color) -> Color:
	return Color(snappedf(c.r, 0.05), snappedf(c.g, 0.05), snappedf(c.b, 0.05))


## Cluster of pointed crystals
static func crystals(rng: RandomNumberGenerator, col: Color, glow: Color, energy: float, size: float, count: int, pulse := 0.0, _alpha := 1.0) -> Node3D:
	# (Dec 24: real facets with pointed ends, light shines through - see Minerals)
	var n := Node3D.new()
	var tint := col.lerp(glow, clampf(energy * 0.22, 0.0, 0.5)) if glow != Color.BLACK else col
	for i in maxi(1, int(ceil(count * 0.5))):
		var c := Minerals.prop(rng, "quartz", tint, size * (rng.randf_range(1.15, 1.4) if i == 0 else rng.randf_range(0.5, 0.9)), 1.0 + energy * 2.2, pulse)
		if i > 0:
			var a := rng.randf() * TAU
			c.position = Vector3(cos(a), 0, sin(a)) * size * rng.randf_range(0.3, 0.6)
			c.rotation = Vector3(sin(a) * 0.3, 0, -cos(a) * 0.3)
		n.add_child(c)
	return n


static func anim(n: Node3D, data: Dictionary) -> Node3D:
	n.set_meta("anim", data)
	return n


# ================================================================== props
static func make(kind: String, rng: RandomNumberGenerator, accent: Color) -> Node3D:
	match kind:
		# ---------------- Pebble
		"boulder":
			return rock(rng, Color("#6b625a"), rng.randf_range(0.5, 2.6))
		"pebbles":
			return rock(rng, Color("#7a7068"), rng.randf_range(0.12, 0.35))
		"debris":
			return _debris(rng)
		"mineral":
			return crystals(rng, [Color("#3f9f9a"), Color("#4f7fc0"), Color("#8f6fc0")][rng.randi() % 3], Color("#3fd6e0"), 0.5, rng.randf_range(1.6, 4.0), rng.randi_range(3, 6))
		"beads", "geode", "obsidian", "rimefan", "penitente", "frostflower", "sulfur", "ironbloom", "fulgurite", "bismuth", "sandrose", "halite", "selenite":
			return _mineral(kind, rng)
		"fumarole":
			return _fumarole(rng)
		"floater_rock":
			var fr := rock(rng, Color("#857a70"), rng.randf_range(0.5, 1.4))
			var holder := Node3D.new()
			fr.position.y = rng.randf_range(1.6, 4.5)
			holder.add_child(fr)
			return anim(holder, {"type": "float", "node": fr, "speed": rng.randf_range(0.2, 0.6), "base": fr.position.y})
		# ---------------- Glacia
		"ice_spike":
			return crystals(rng, pick("ice", [Color("#bfe6ff")], rng), pick("glow", [Color("#5fb8ff")], rng), 0.3, rng.randf_range(1.2, 4.5), rng.randi_range(2, 5), 0.0, 0.82)
		"ice_arch":
			return _ice_arch(rng)
		"crystal_field":
			var cf := Node3D.new()
			for i in rng.randi_range(6, 12):
				var c := crystals(rng, pick("ice", [Color("#9a7ae8")], rng), pick("glow", [Color("#b07aff")], rng), 1.2, rng.randf_range(0.5, 2.2), rng.randi_range(2, 4), 0.5)
				c.position = Vector3(rng.randf_range(-3, 3), 0, rng.randf_range(-3, 3))
				cf.add_child(c)
			return cf
		"glow_ice":
			var gi := crystals(rng, pick("ice", [Color("#4fe0d0")], rng), pick("glow", [Color("#4ff2e0")], rng), 2.4, rng.randf_range(2.5, 5.5), rng.randi_range(3, 6), 0.35)
			return gi
		"frost_flower":
			return _frost_flower(rng)
		"frozen_fern":
			var ff := Node3D.new()
			var fm := MeshInstance3D.new()
			fm.mesh = Flora.fern_mesh(rng, Color(0.65, 0.85, 1.25))
			fm.scale = Vector3.ONE * rng.randf_range(0.8, 1.6)
			ff.add_child(fm)
			for i in 4:
				part(ff, cyl(0.0, 0.05, 0.25, 6), std(Color("#dff4ff"), 0.05, 0.2, Color("#7fd8ff"), 0.6, 0.85), Vector3(rng.randf_range(-0.4, 0.4), 0.3, rng.randf_range(-0.4, 0.4)), tilt(rng, 0.5))
			return ff
		"glacier":
			return _glacier(rng)
		"snow_rock":
			var sr := rock(rng, Color("#5f6f80"), rng.randf_range(0.6, 2.2))
			var cap_s := rng.randf_range(0.7, 1.6)
			part(sr, sphere(1.0, 10, 5, true), std(Color("#f6faff"), 0.6), Vector3(0, cap_s * 0.35, 0), Vector3.ZERO, Vector3(cap_s, cap_s * 0.35, cap_s))
			return sr
		# ---------------- Mycelia
		"giant_mushroom":
			return _fungus(_species("big", rng), rng, rng.randf_range(4.0, 13.0), 0, 0.10)
		"tiered_cap":
			return _fungus("tower", rng, rng.randf_range(5.0, 11.0), 0, 0.075)
		"trumpet_fungus":
			return _fungus(_species("horn", rng), rng, rng.randf_range(2.0, 4.6), 0, 0.12)
		"veil_fungus":
			return _fungus("veil", rng, rng.randf_range(4.0, 8.0), 0, 0.09)
		"puffball":
			return _fungus("puff" if rng.randf() < 0.6 else "star", rng, rng.randf_range(0.7, 1.9), 1)
		"coral_fungus":
			return _fungus("coral", rng, rng.randf_range(1.4, 2.6), 1)
		"shelf_fungus":
			return _shelf(rng)
		"moss_mound":
			return _moss(rng)
		"small_mushrooms":
			return _fungus(_species("small", rng), rng, rng.randf_range(0.45, 1.1), 1)
		"tube_coral":
			if rng.randf() < 0.6:
				return _fungus("horn", rng, rng.randf_range(0.8, 1.8), 1)
			return _tubes(rng, [Color("#6a3f8a"), Color("#3a7f7a"), Color("#8a3f6a")][rng.randi() % 3], Color("#7dffcf"))
		"glow_bulb":
			return _bulb(rng, Color("#4a3a5a"), [Color("#7dffcf"), Color("#ff7de0"), Color("#9f8bff")][rng.randi() % 3], rng.randf_range(0.8, 2.4))
		# ---------------- Aquora
		"palm", "palm_hd":
			# (Dec 23) real palms at the shore too: slender, leaning over the beach
			var pr := Flora.palm_tree(rng, Color(1.0, 1.0, 0.92))
			(pr[0] as Node3D).set_meta("trunk_r", float(pr[1]))
			return pr[0]
		"beach_rock":
			return rock(rng, Color("#6f6a62"), rng.randf_range(0.4, 2.0))
		"kelp":
			return _kelp(rng)
		"coral":
			return _coral(rng)
		# ---------------- Verdis
		"jungle_tree":
			return _jungle_tree(rng)
		"palm_tree", "tree_fern":
			var pr: Array = Flora.palm_tree(rng, pick("leaf", [Color(1.0, 1.1, 0.9)], rng)) if kind == "palm_tree" else Flora.tree_fern(rng, Color.WHITE)
			var pn: Node3D = pr[0]
			pn.set_meta("trunk_r", pr[1])
			return pn
		"acacia", "acacia_young":
			var ar: Array = Flora.acacia(rng, pick("leaf", [Color(1.1, 1.15, 0.85)], rng), kind == "acacia_young")
			var an: Node3D = ar[0]
			an.set_meta("trunk_r", ar[1])
			return an
		"termite_mound":
			return _termite_mound(rng)
		"lake_log", "driftwood":
			return _log(rng, kind == "lake_log")
		"mossy_rock":
			var mr := Node3D.new()
			for i in rng.randi_range(1, 3):
				var b2 := rock(rng, Color("#4a6a32").lerp(Color("#3a4a30"), rng.randf()), rng.randf_range(0.5, 1.6), 0.95)
				b2.position = Vector3(rng.randf_range(-1.0, 1.0), -0.15, rng.randf_range(-1.0, 1.0))
				mr.add_child(b2)
			return mr
		"bank_rock":
			var br := Node3D.new()
			for i in rng.randi_range(1, 3):
				var b := rock(rng, pick("rock", [Color("#4a4c48")], rng), rng.randf_range(0.35, 1.1), 0.8)
				b.position = Vector3(rng.randf_range(-0.8, 0.8), -0.1, rng.randf_range(-0.8, 0.8))
				br.add_child(b)
			return br
		"savanna_rock":
			var kop := Node3D.new()
			for i in rng.randi_range(2, 5):
				var b := rock(rng, pick("rock", [Color("#9a8a78")], rng), rng.randf_range(0.6, 2.4), 0.9)
				b.position = Vector3(rng.randf_range(-2.0, 2.0), 0, rng.randf_range(-2.0, 2.0))
				kop.add_child(b)
			return kop
		"jungle_tree_hd":
			var tr: Array = Flora.jungle_tree(rng, Color.WHITE)
			var tn: Node3D = tr[0]
			tn.set_meta("trunk_r", tr[1])
			return tn
		"fern":
			return _fern(rng, [Color("#2f7a2a"), Color("#4a9a2a"), Color("#2a6a4a")][rng.randi() % 3], rng.randf_range(0.6, 1.8))
		"vine_plant":
			return _pitcher(rng)
		"bulb_plant":
			return _bulb(rng, Color("#2f5a22"), [Color("#d6ff6b"), Color("#ff9a4a"), Color("#ff5fa8")][rng.randi() % 3], rng.randf_range(0.6, 1.6))
		"jungle_rock":
			var jr := rock(rng, Color("#4f5a48"), rng.randf_range(0.6, 2.2))
			var ms := rng.randf_range(0.6, 1.4)
			part(jr, sphere(1.0, 10, 5, true), std(Color("#3f7a2a"), 1.0), Vector3(0, ms * 0.3, 0), Vector3.ZERO, Vector3(ms, ms * 0.3, ms))
			return jr
		# ---------------- Ferrum
		"basalt":
			return _columns(rng, Color("#2a2423"), Color.BLACK, 0.0, rng.randf_range(2.0, 6.0), false)
		"metal_spire":
			return _spire(rng, Color("#3a3230"), rng.randf_range(6.0, 16.0), 0.6, Color("#ff5a1a"))
		"ore_deposit":
			var oc: Color = pick("ore", [Color("#c87533"), Color("#d4af37"), Color("#b8c4cc")], rng)
			var od := rock(rng, Color("#2e2624"), rng.randf_range(0.6, 1.4))
			var cr := crystals(rng, oc, oc.darkened(0.6), 0.4, rng.randf_range(0.6, 1.3), rng.randi_range(3, 6))
			for c in cr.get_children():
				var mi := c as Node3D
				if mi:
					for g in mi.get_children():
						var gm := g as MeshInstance3D
						if gm:
							gm.material_override = std(oc, 0.25, 0.9)
							gm.mesh = Geo.turned(gm.mesh)
			od.add_child(cr)
			return od
		"geyser":
			return _geyser(rng)
		"dark_rock":
			return rock(rng, Color("#2c2830"), rng.randf_range(0.5, 2.4))
		# ---------------- Voltara
		"rock_arch":
			return _arch(rng)
		"rock_spire":
			return _spire(rng, Color("#3a3850"), rng.randf_range(5.0, 18.0), 0.0, Color.BLACK)
		"charged_crystal":
			var cc: Color = pick("glow", [Color("#9f7bff"), Color("#5fe8ff"), Color("#fff36b")], rng)
			return crystals(rng, cc.darkened(0.3), cc, 1.6, rng.randf_range(0.8, 2.6), rng.randi_range(3, 6), 0.8)
		# ---------------- Solara
		"sun_crystal":
			var sg := pick("glow", [Color("#ffd27a")], rng)
			return crystals(rng, sg.lerp(Color.WHITE, 0.6), sg, 1.3, rng.randf_range(1.2, 5.0), rng.randi_range(3, 7), 0.25)
		"glass_rock":
			return rock(rng, Color("#d89a40"), rng.randf_range(0.5, 2.2), 0.08, 0.6)
		"light_pillar":
			return _light_pillar(rng)
		"reef_rock":
			var rr := rock(rng, Color("#4a6a7a"), rng.randf_range(0.6, 2.0), 0.8)
			for i in rng.randi_range(2, 5):
				var cc := crystals(rng, [Color("#ff7a5a"), Color("#ffd27a"), Color("#c46fd8")][rng.randi() % 3], Color("#7ff5ff"), 0.4, rng.randf_range(0.2, 0.5), 3)
				cc.position = Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(0.3, 0.8), rng.randf_range(-0.6, 0.6))
				rr.add_child(cc)
			return rr
		"cliff":
			return _cliff(rng)
		"cave":
			return _cave(rng)
	if TREES.has(kind):
		var recipe: Dictionary = TREES[kind]
		var tree_c := recipe.duplicate()
		# colours follow the zone the plant grows in (if the planet has palettes)
		if palette.has("plant"):
			tree_c["tip_tint"] = pick("plant", [recipe["tip_tint"]], rng)
		if palette.has("glow") and recipe.has("glow"):
			tree_c["glow"] = pick("glow", [recipe["glow"]], rng) * 0.7
		tree_c["tip_tint"] = vary(Color(tree_c["tip_tint"]), rng, 0.08)
		var tree_res := Flora.branch_tree(rng, tree_c)
		var tree_n: Node3D = tree_res[0]
		tree_n.set_meta("trunk_r", float(tree_res[1]))
		return tree_n
	return rock(rng, Color.GRAY, 1.0)


## A fallen, water-worn tree trunk with a few broken-off branches (lying on a lake floor or a beach)
static func _log(rng: RandomNumberGenerator, sunken: bool) -> Node3D:
	var n := Node3D.new()
	var bk := Flora.bark_tinted(Color("#5a4e40") if sunken else Color("#9a8f80"))
	var l := rng.randf_range(1.6, 3.2)
	var r := rng.randf_range(0.11, 0.2)
	var a := Vector3(-l * 0.5, r * 0.7, 0)
	var b := Vector3(l * 0.5, r * 0.6, rng.randf_range(-0.3, 0.3))
	Flora._limb(n, a, b, r * 0.7, r, bk, 9)
	# the root end: a few thick stubs
	for i in 3:
		var ang := TAU * i / 3.0 + rng.randf() * 0.5
		Flora._limb(n, a, a + Vector3(-0.15, sin(ang) * 0.35, cos(ang) * 0.35), r * 0.25, r * 0.55, bk, 6)
	# broken branches
	for i in rng.randi_range(2, 4):
		var t := rng.randf_range(0.25, 0.85)
		var p := a.lerp(b, t)
		var dir := Vector3(rng.randf_range(0.1, 0.6), rng.randf_range(0.3, 1.0), rng.randf_range(-1.0, 1.0)).normalized()
		Flora._limb(n, p, p + dir * rng.randf_range(0.3, 0.7), r * 0.18, r * 0.4, bk, 6)
	n.set_meta("trunk_r", r)
	return n


## A termite mound: a lumpy reddish clay tower with a few chimneys
static func _termite_mound(rng: RandomNumberGenerator) -> Node3D:
	var n := Node3D.new()
	var col := vary(Color("#a8643a"), rng, 0.1)
	var mat := rock_mat(col, 0.98)
	var h := rng.randf_range(4.0, 9.0)
	var w := h * rng.randf_range(0.28, 0.4)
	part(n, sphere(1.0, 12, 8), mat, Vector3(0, w * 0.35, 0), Vector3.ZERO, Vector3(w, w * 0.6, w * 0.9))
	part(n, cyl(w * 0.18, w * 0.75, h * 0.8, 9), mat, Vector3(0, h * 0.42, 0), tilt(rng, 0.08))
	for i in rng.randi_range(2, 4):
		var a := rng.randf() * TAU
		var ch := h * rng.randf_range(0.35, 0.65)
		part(n, cyl(w * 0.06, w * 0.3, ch, 7), mat, Vector3(cos(a) * w * 0.45, ch * 0.5, sin(a) * w * 0.45), Vector3(sin(a) * 0.2, 0, -cos(a) * 0.2))
	part(n, sphere(1.0, 8, 6), mat, Vector3(0, h * 0.84, 0), Vector3.ZERO, Vector3.ONE * w * 0.2)
	n.set_meta("trunk_r", w * 0.8)
	return n


## A cliff wall: big leaning slabs of layered rock in a curved row
static func _cliff(rng: RandomNumberGenerator) -> Node3D:
	var n := Node3D.new()
	var col := _quant(pick("rock", [Color("#7a7066")], rng))
	var mat := RockKit.material(col, Color(moss_col, 1.0), moss_col.a)
	var count := rng.randi_range(3, 5)
	var bend := rng.randf_range(-0.22, 0.22)
	for i in count:
		var k := float(i) - (count - 1) * 0.5
		var h := rng.randf_range(6.0, 12.0) * (1.0 - absf(k) / count * 0.7)
		var mi := MeshInstance3D.new()
		mi.mesh = RockKit.tower(rng, rng.randf_range(2.0, 2.9), rng.randf_range(1.7, 2.6), h, 3.4)
		mi.material_override = mat
		mi.position = Vector3(k * 2.9, 0, k * k * bend + rng.randf_range(-0.6, 0.6))
		mi.rotation.y = rng.randf() * TAU
		n.add_child(mi)
	# fallen blocks at the foot of the cliff
	for i in rng.randi_range(4, 7):
		var b := rock(rng, col.darkened(0.08), rng.randf_range(0.5, 1.2))
		b.position = Vector3(rng.randf_range(-count * 1.6, count * 1.6), -0.2, rng.randf_range(2.6, 5.0) * (1.0 if rng.randf() < 0.7 else -1.0))
		n.add_child(b)
	return n                                    # (Dec 26: solid where its rock is, not one round wall about it)


## A cave: a hollow hill of rock you can walk into, a few blocks that fell from its roof, something glowing
## deep inside (its shape: RockKit.cave)
static func _cave(rng: RandomNumberGenerator) -> Node3D:
	var n := Node3D.new()
	var col := pick("rock", [Color("#5a524a")], rng)
	var w := rng.randf_range(5.0, 7.4)
	var h := w * rng.randf_range(0.95, 1.2)
	var l := w * rng.randf_range(1.9, 2.5)
	var gl := _quant(pick("glow", [Color("#7dffcf"), Color("#ffb347")], rng))
	var mat := RockKit.material(_quant(col), Color(moss_col, 1.0), moss_col.a, -999.0, Color.WHITE, Color.BLACK, gl)
	var hill := MeshInstance3D.new()
	hill.mesh = RockKit.cave(rng, w, h, l)
	hill.material_override = mat
	n.add_child(hill)
	n.set_meta("room", Vector2(w * 0.72, l * 0.55))          # (half its width and length: no grass inside)
	for i in rng.randi_range(4, 7):
		var b := rock(rng, col.darkened(0.08), rng.randf_range(0.4, 1.1))
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		b.position = Vector3(side * rng.randf_range(w * 0.5, w * 1.25), -0.2, l * 0.5 + rng.randf_range(0.2, 3.0))
		n.add_child(b)
	for i in rng.randi_range(5, 9):
		# (lumps of it on the floor along the walls)
		var side2 := 1.0 if rng.randf() < 0.5 else -1.0
		var s2 := rng.randf_range(0.10, 0.30)
		part(n, sphere(1.0, 9, 6), std(gl, 0.5, 0.0, gl, 1.1), Vector3(side2 * w * rng.randf_range(0.30, 0.46), s2 * 0.3, l * rng.randf_range(-0.22, 0.2)), Vector3(0, rng.randf() * TAU, 0), Vector3(s2 * rng.randf_range(0.8, 1.4), s2 * rng.randf_range(0.6, 1.5), s2))
	return n


# ================================================================== builders
static func _debris(rng: RandomNumberGenerator) -> Node3D:
	var n := Node3D.new()
	var metal: Color = [Color("#7a7f88"), Color("#8a5a3a"), Color("#b08a4a")][rng.randi() % 3]
	var mat := std(metal, 0.45, 0.85)
	match rng.randi() % 3:
		0:   # girder
			var l := rng.randf_range(2.0, 5.0)
			part(n, box(Vector3(l, 0.25, 0.4)), mat, Vector3(0, 0.15, 0), Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(0.1, 0.5)))
			solid_box(n, Vector3(l, 0.5, 0.5), Vector3(0, 0.2, 0))
		1:   # pipe with brass rings
			var p := Node3D.new()
			p.rotation = Vector3(PI / 2 - 0.25, rng.randf() * TAU, 0)
			p.position.y = 0.3
			n.add_child(p)
			part(p, cyl(0.35, 0.35, 2.6, 12), mat, Vector3.ZERO)
			for k in 2:
				part(p, torus(0.33, 0.45), std(Color("#c79a4a"), 0.3, 1.0), Vector3(0, -0.9 + k * 1.8, 0))
			solid_ball(n, 0.6, Vector3(0, 0.3, 0))
		2:   # hull plate with rivets
			var plate := Node3D.new()
			plate.rotation = tilt(rng, 0.6)
			plate.position.y = 0.2
			n.add_child(plate)
			part(plate, box(Vector3(1.8, 0.08, 1.2)), mat, Vector3.ZERO)
			for k in 5:
				part(plate, sphere(0.05, 6, 3), std(Color("#c79a4a"), 0.3, 1.0), Vector3(-0.8 + k * 0.4, 0.05, 0.5))
	return n


static func _columns(rng: RandomNumberGenerator, col: Color, glow: Color, energy: float, h: float, shiny: bool) -> Node3D:
	var n := Node3D.new()
	var mat: Material = std(vary(col, rng, 0.08), 0.3, 0.5, glow, energy) if shiny else RockKit.material(_quant(vary(col.lightened(0.16), rng, 0.05)), Color(moss_col, 1.0), 0.15)
	var count := rng.randi_range(9, 17)
	for i in count:
		var a := TAU * i / count + rng.randf() * 0.4
		var d := 0.0 if i == 0 else rng.randf_range(0.45, 1.9)
		var hh := h * (1.0 if i == 0 else rng.randf_range(0.3, 0.95) * (1.0 - d * 0.22))
		var r := rng.randf_range(0.28, 0.45)
		part(n, cyl(r, r, hh, 6), mat, Vector3(cos(a) * d, hh * 0.5 - 0.2, sin(a) * d), Vector3(rng.randf_range(-0.08, 0.08), rng.randf(), 0))
	solid_cyl(n, 1.1, h, Vector3(0, h * 0.5, 0))
	return n


static func _ice_mat(tone := Color("#7fb2d2")) -> ShaderMaterial:
	return RockKit.material(tone, Color("#dfeaf2"), 1.0, -999.0, Color.WHITE, Color("#1c5a86") * 0.35)


## (Dec 23) A real tongue of ice: broken towers of blue ice side by side with snow on their tops
## and fallen blocks in front (it was a box)
static func _glacier(rng: RandomNumberGenerator) -> Node3D:
	var n := Node3D.new()
	var ice := _ice_mat()
	var count := rng.randi_range(4, 6)
	var yaw := rng.randf() * TAU
	var b := Basis(Vector3.UP, yaw)
	for i in count:
		var k := i - (count - 1) * 0.5
		var h := rng.randf_range(4.5, 9.5) * (1.0 - absf(k) / count * 0.8)
		var mi := MeshInstance3D.new()
		mi.mesh = RockKit.tower(rng, rng.randf_range(2.2, 3.4), rng.randf_range(2.0, 3.2), h)
		mi.material_override = ice
		mi.position = b * Vector3(k * 3.3, 0, rng.randf_range(-0.9, 0.9) + k * k * 0.25)
		mi.rotation = Vector3(0, rng.randf() * TAU, 0)
		n.add_child(mi)
	for i in rng.randi_range(5, 8):
		var bl := MeshInstance3D.new()
		bl.mesh = boulder_mesh(rng.randi())
		bl.material_override = ice
		var sz := rng.randf_range(0.5, 1.5)
		bl.position = b * Vector3(rng.randf_range(-count * 1.7, count * 1.7), -0.1 * sz, rng.randf_range(3.2, 6.0))
		bl.rotation = Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.4, 0.4))
		bl.scale = Vector3(sz, sz * rng.randf_range(0.7, 1.2), sz)
		n.add_child(bl)
	return n


## (Dec 25) A grown mushroom group (art/fungi): real species, several out of one root, h high
static func _fungus(kind: String, rng: RandomNumberGenerator, h: float, small := 0, trunk := 0.0) -> Node3D:
	var n := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = Fungi.grown(kind, rng.randi() % 16, small)
	mi.material_override = Fungi.skin(kind, pick("glow", [Color("#7dffcf"), Color("#ff7de0")], rng))
	mi.scale = Vector3.ONE * h
	n.add_child(mi)
	n.set_meta("grown", true)
	if trunk > 0.0:
		n.set_meta("trunk_r", trunk * h)
	return n


## A species that grows in this part of Mycelia: which = big, small, horn
static func _species(which: String, rng: RandomNumberGenerator) -> String:
	var f: Dictionary = palette.get("fungi", {})
	var l: Array = f.get(which, ["agaric", "amethyst", "honey"] if which != "horn" else ["horn"])
	return str(l[rng.randi() % l.size()])


static func _tubes(rng: RandomNumberGenerator, col: Color, glow: Color) -> Node3D:
	var n := Node3D.new()
	for i in rng.randi_range(3, 7):
		var h := rng.randf_range(0.8, 3.2)
		var r := rng.randf_range(0.12, 0.3)
		var p := Vector3(rng.randf_range(-0.7, 0.7), 0, rng.randf_range(-0.7, 0.7))
		var t := Node3D.new()
		t.position = p
		t.rotation = Vector3(rng.randf_range(-0.25, 0.25), 0, rng.randf_range(-0.25, 0.25))
		n.add_child(t)
		part(t, cyl(r, r * 0.8, h, 10), ExploreShaders.nature(vary(col, rng), Color.BLACK, 1.0, 0.03, 0.0, 0.7), Vector3(0, h * 0.5, 0))
		part(t, torus(r * 0.75, r * 1.05, 12), ExploreShaders.nature(glow, glow, 1.5, 0.03, 0.6), Vector3(0, h, 0))
	return n


static func _bulb(rng: RandomNumberGenerator, stalk: Color, glow: Color, h: float) -> Node3D:
	var n := Node3D.new()
	var sway := 0.05
	part(n, cyl(0.03, 0.06, h, 6), ExploreShaders.nature(stalk, Color.BLACK, 1.0, sway), Vector3(0, h * 0.5, 0))
	part(n, sphere(0.16 * h / 1.5 + 0.08, 12, 6), ExploreShaders.nature(glow, glow, 2.0, sway, 0.6, 0.3), Vector3(0, h, 0))
	for i in 2:
		part(n, sphere(0.25, 8, 4), ExploreShaders.nature(stalk.lightened(0.15), Color.BLACK, 1.0, sway * 0.5),
			Vector3((i * 2 - 1) * 0.15, h * 0.3, 0), Vector3(0, 0, (i * 2 - 1) * 0.8), Vector3(1.0, 0.15, 0.45))
	return n


static func _palm(rng: RandomNumberGenerator) -> Node3D:
	var n := Node3D.new()
	var h := rng.randf_range(5.0, 9.0)
	var lean := rng.randf_range(0.1, 0.35)
	var dir := rng.randf() * TAU
	var bark := std(Color("#8a6a48"), 0.9)
	var segs := 6
	var top := Vector3.ZERO
	for i in segs:
		var t0 := float(i) / segs
		var p := Vector3(sin(dir), 0, cos(dir)) * lean * h * t0 * t0 + Vector3(0, h * t0, 0)
		part(n, cyl(0.17, 0.22, h / segs + 0.1, 8), bark, p + Vector3(0, h / segs * 0.5, 0), Vector3(cos(dir) * lean * t0 * 1.6, 0, -sin(dir) * lean * t0 * 1.6))
		top = p + Vector3(0, h / segs, 0)
	var leaf := ExploreShaders.nature(Color("#3f8a3a"), Color.BLACK, 1.0, 0.12, 0.0, 0.7)
	for i in 8:
		var a := TAU * i / 8.0 + rng.randf() * 0.3
		var holder := Node3D.new()
		holder.position = top
		holder.rotation = Vector3(0, a, 0)
		n.add_child(holder)
		part(holder, box(Vector3(0.5, 0.04, 3.2)), leaf, Vector3(0, -0.4, 1.4), Vector3(0.45, 0, 0))
	part(n, sphere(0.35, 8, 5), std(Color("#5a4028")), top + Vector3(0, -0.2, 0))
	solid_cyl(n, 0.3, h, Vector3(0, h * 0.5, 0))
	return n


static func _kelp(rng: RandomNumberGenerator) -> Node3D:
	var n := Node3D.new()
	var mat := ExploreShaders.nature(Color("#4a6a2a"), Color("#1a3a10"), 0.4, 0.15, 0.0, 0.8)
	for i in rng.randi_range(2, 5):
		var h := rng.randf_range(2.0, 6.0)
		part(n, box(Vector3(0.25, h, 0.04)), mat, Vector3(rng.randf_range(-0.5, 0.5), h * 0.5, rng.randf_range(-0.5, 0.5)), Vector3(0, rng.randf() * TAU, 0))
	return n


static func _coral(rng: RandomNumberGenerator) -> Node3D:
	var n := Node3D.new()
	var col: Color = [Color("#ff6f7d"), Color("#ffb34a"), Color("#c46fff"), Color("#4af0d0")][rng.randi() % 4]
	var mat := ExploreShaders.nature(col, col, 0.35, 0.02, 0.4, 0.6)
	for i in rng.randi_range(4, 9):
		var h := rng.randf_range(0.3, 1.2)
		var t := Node3D.new()
		t.position = Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.5, 0.5))
		t.rotation = Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.6, 0.6))
		n.add_child(t)
		part(t, cyl(0.06, 0.1, h, 6), mat, Vector3(0, h * 0.5, 0))
		part(t, sphere(0.12, 8, 4), mat, Vector3(0, h, 0))
	return n


static func _jungle_tree(rng: RandomNumberGenerator) -> Node3D:
	var n := Node3D.new()
	var h := rng.randf_range(15.0, 28.0)
	var r := rng.randf_range(0.8, 1.6)
	var bark := std(Color("#5a4632"), 0.95)
	part(n, cyl(r * 0.55, r, h, 12), bark, Vector3(0, h * 0.5, 0))
	for i in 5:   # buttress roots
		var a := TAU * i / 5.0 + rng.randf() * 0.4
		part(n, cyl(0.15, r * 0.55, 3.2, 6), bark, Vector3(cos(a) * r * 1.1, 1.0, sin(a) * r * 1.1), Vector3(sin(a) * 0.5, 0, -cos(a) * 0.5))
	var greens: Array = [Color("#2d6a24"), Color("#3c8a2c"), Color("#25582a")]
	for i in rng.randi_range(4, 7):
		var cr := rng.randf_range(3.5, 7.0)
		var p := Vector3(rng.randf_range(-4, 4), h + rng.randf_range(-3.0, 1.5), rng.randf_range(-4, 4))
		var g: Color = greens[rng.randi() % greens.size()]
		part(n, sphere(1.0, 12, 7), ExploreShaders.nature(g, Color.BLACK, 1.0, 0.08, 0.0, 0.85), p, Vector3.ZERO, Vector3(cr, cr * 0.6, cr))
	var vine := ExploreShaders.nature(Color("#3f6a2a"), Color.BLACK, 1.0, 0.25, 0.0, 0.8)
	for i in rng.randi_range(3, 7):
		var l := rng.randf_range(5.0, 13.0)
		var a := rng.randf() * TAU
		var d := rng.randf_range(2.0, 5.0)
		part(n, cyl(0.05, 0.05, l, 5), vine, Vector3(cos(a) * d, h - 2.0 - l * 0.5, sin(a) * d))
	solid_cyl(n, r, h, Vector3(0, h * 0.5, 0))
	return n


static func _fern(rng: RandomNumberGenerator, col: Color, size: float) -> Node3D:
	var n := Node3D.new()
	var mat := ExploreShaders.nature(col, Color.BLACK, 1.0, 0.07, 0.0, 0.8)
	var count := rng.randi_range(5, 9)
	for i in count:
		var holder := Node3D.new()
		holder.rotation = Vector3(0, TAU * i / count + rng.randf() * 0.3, 0)
		n.add_child(holder)
		part(holder, sphere(1.0, 8, 4), mat, Vector3(0, size * 0.35, size * 0.55), Vector3(-0.6, 0, 0), Vector3(size * 0.18, size * 0.04, size * 0.6))
	return n


static func _pitcher(rng: RandomNumberGenerator) -> Node3D:
	var n := Node3D.new()
	var h := rng.randf_range(0.8, 1.8)
	part(n, cyl(0.35, 0.15, h, 12), ExploreShaders.nature(Color("#7a2a4a"), Color.BLACK, 1.0, 0.03, 0.0, 0.6), Vector3(0, h * 0.5, 0))
	part(n, cyl(0.3, 0.3, 0.05, 12), ExploreShaders.nature(Color("#d6ff6b"), Color("#b6ff4b"), 1.2, 0.03, 0.4), Vector3(0, h - 0.1, 0))
	part(n, torus(0.3, 0.42, 16), ExploreShaders.nature(Color("#a03a6a"), Color.BLACK, 1.0, 0.03), Vector3(0, h, 0))
	n.add_child(_fern(rng, Color("#2f6a2a"), 0.8))
	return n


static func _spire(rng: RandomNumberGenerator, col: Color, h: float, metal: float, crack: Color) -> Node3D:
	var n := Node3D.new()
	# (Dec 23) a slender tower of layered rock with one or two smaller ones leaning on it
	var mat := RockKit.material(_quant(vary(col.lightened(0.12), rng, 0.06)), Color(moss_col, 1.0), moss_col.a * 0.6, -999.0, Color.WHITE, crack * (0.9 if metal > 0.0 else 0.4))
	var r := h * rng.randf_range(0.11, 0.16) + 0.5
	for i in rng.randi_range(2, 4):
		var hh := h * (1.0 if i == 0 else rng.randf_range(0.3, 0.7))
		var rr := r * (1.0 if i == 0 else rng.randf_range(0.45, 0.75))
		var a := rng.randf() * TAU
		var mi := MeshInstance3D.new()
		mi.mesh = RockKit.tower(rng, rr, rr * rng.randf_range(0.8, 1.1), hh)
		mi.material_override = mat
		if i > 0:
			mi.position = Vector3(cos(a), 0, sin(a)) * (r + rr * 0.45)
			mi.rotation = Vector3(sin(a) * -0.08, rng.randf() * TAU, cos(a) * 0.08)
		n.add_child(mi)
	return n


## The big versions of the crystals (Minerals): [colours, smallest, biggest (m, built 1 m tall), pulse]
const MINERAL := {
	"beads": [[Color("#2c3a30"), Color("#3a2c26")], 0.3, 0.7, 0.0],
	"geode": [[Color("#8a5ad0"), Color("#3fb0c8"), Color("#e0a040"), Color("#d8608a")], 1.6, 4.5, 0.0],
	"obsidian": [[Color("#15131a"), Color("#1c1512")], 1.5, 5.0, 0.0],
	"rimefan": [[Color("#e4f0f8"), Color("#c4e0f4")], 1.2, 3.6, 0.0],
	"penitente": [[Color("#eef5fb"), Color("#d0e6f6")], 3.0, 8.0, 0.0],
	"frostflower": [[Color("#e4f2fc")], 0.5, 1.0, 0.0],
	"sulfur": [[Color("#e8c820"), Color("#f0dc50")], 0.9, 2.4, 0.0],
	"ironbloom": [[Color("#7a3a20"), Color("#a05a2a"), Color("#4a3230")], 1.0, 3.0, 0.0],
	"fulgurite": [[Color("#b8a894"), Color("#8f8aa8")], 2.5, 7.5, 0.6],
	"bismuth": [[Color("#c8b8d8")], 1.2, 4.0, 0.0],
	"sandrose": [[Color("#c89a6a"), Color("#d8b080"), Color("#b87a52")], 1.2, 4.2, 0.0],
	"halite": [[Color("#f4e8e0"), Color("#f0c8c0")], 1.0, 3.0, 0.0],
	"selenite": [[Color("#f6ecd0"), Color("#ffe4b0")], 4.0, 13.0, 0.0],
}


static func _mineral(kind: String, rng: RandomNumberGenerator) -> Node3D:
	var m: Array = MINERAL[kind]
	var cs: Array = m[0]
	var n := Node3D.new()
	var s := rng.randf_range(float(m[1]), float(m[2]))
	n.add_child(Minerals.prop(rng, kind, cs[rng.randi() % cs.size()], s, 1.0 if float(m[3]) == 0.0 else 4.0, float(m[3])))
	# its smaller brothers around it
	for i in rng.randi_range(1, 3):
		var a := rng.randf() * TAU
		var c := Minerals.prop(rng, kind, cs[rng.randi() % cs.size()], s * rng.randf_range(0.22, 0.5), 1.0 if float(m[3]) == 0.0 else 4.0, float(m[3]))
		c.position = Vector3(cos(a), 0, sin(a)) * s * rng.randf_range(0.45, 0.8)
		n.add_child(c)
	return n


## A smoking vent with a yellow sulphur rim
static func _fumarole(rng: RandomNumberGenerator) -> Node3D:
	var n := Node3D.new()
	var s := rng.randf_range(1.5, 4.0)
	n.add_child(Minerals.prop(rng, "fumarole", [Color("#d8b420"), Color("#e8d050"), Color("#c87a20")][rng.randi() % 3], s))
	for i in 3:
		var a := rng.randf() * TAU
		var c := Minerals.prop(rng, "sulfur", Color("#e8c820"), rng.randf_range(0.5, 1.1))
		c.position = Vector3(cos(a), 0, sin(a)) * s * rng.randf_range(0.5, 0.8)
		n.add_child(c)
	var p := CPUParticles3D.new()
	p.amount = 14
	p.lifetime = 3.6
	p.preprocess = 3.0
	p.local_coords = false
	p.position = Vector3(0, s * 0.98, 0)
	p.direction = Vector3.UP
	p.spread = 12.0
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 1.1
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.25))
	curve.add_point(Vector2(1, 1.0))
	p.scale_amount_curve = curve
	p.mesh = Particles.soft_quad(0.9)
	p.material_override = Particles.material(Color(0.92, 0.88, 0.74, 0.30), false)
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.95, 0.8, 0.55))
	g.set_color(1, Color(0.7, 0.66, 0.6, 0.0))
	p.color_ramp = g
	p.visibility_range_end = 60.0
	n.add_child(p)
	return n


static func _geyser(rng: RandomNumberGenerator) -> Node3D:
	var n := Node3D.new()
	# (Dec 26: a cone of layers with a glowing crater, before it was a plain brown cone with a disc on top)
	var cone := MeshInstance3D.new()
	cone.mesh = RockKit.vent(rng, rng.randf_range(2.6, 3.4), 0.62, rng.randf_range(1.3, 1.9))
	cone.material_override = RockKit.material(_quant(vary(Color("#6a4a38"), rng, 0.08)), Color("#c8a060"), 0.25, -999.0, Color.WHITE, Color.BLACK, Color("#ff7a2a"))
	n.add_child(cone)
	part(n, cyl(0.42, 0.42, 0.05, 10), std(Color("#ff7a2a"), 0.5, 0.0, Color("#ff5a10"), 3.0), Vector3(0, cone.mesh.get_aabb().end.y - 0.55, 0))
	var p := CPUParticles3D.new()
	p.amount = 60
	p.lifetime = 2.6
	p.emitting = false
	p.local_coords = false
	p.position = Vector3(0, 1.0, 0)
	p.direction = Vector3.UP
	p.spread = 9.0
	p.initial_velocity_min = 7.0
	p.initial_velocity_max = 11.0
	p.gravity = Vector3(0, -3.0, 0)
	p.scale_amount_min = 0.8
	p.scale_amount_max = 2.2
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.3))
	curve.add_point(Vector2(1, 1.0))
	p.scale_amount_curve = curve
	p.mesh = Particles.soft_quad(0.9)
	p.material_override = Particles.material(Color(1, 1, 1, 0.35), false)
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.85, 0.7, 0.5))
	g.set_color(1, Color(0.6, 0.55, 0.5, 0.0))
	p.color_ramp = g
	n.add_child(p)
	solid_cyl(n, 1.4, 1.2, Vector3(0, 0.5, 0))
	return anim(n, {"type": "geyser", "particles": p, "period": rng.randf_range(7.0, 13.0), "phase": rng.randf() * 10.0})


static func _arch(rng: RandomNumberGenerator) -> Node3D:
	return _stone_arch(rng, rng.randf_range(6.0, 11.0), rng.randf_range(6.0, 10.0), rng.randf_range(1.3, 1.9), RockKit.material(Color("#4a4664"), Color(moss_col, 1.0), moss_col.a, -999.0, Color.WHITE, Color("#4f8fff") * 0.35))


## A natural arch: one bow of rock with broad feet, thinner at the top
static func _stone_arch(rng: RandomNumberGenerator, w: float, h: float, thick: float, mat: Material) -> Node3D:
	var n := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = RockKit.arch(rng, w, h, thick)
	mi.material_override = mat
	n.add_child(mi)
	for i in rng.randi_range(3, 6):
		var bl := MeshInstance3D.new()
		bl.mesh = boulder_mesh(rng.randi())
		bl.material_override = mat
		var sz := rng.randf_range(0.4, 1.1)
		bl.position = Vector3(w * 0.5 * (1.0 if rng.randf() < 0.5 else -1.0) + rng.randf_range(-1.8, 1.8), -0.1 * sz, rng.randf_range(1.4, 3.0) * (1.0 if rng.randf() < 0.5 else -1.0))
		bl.rotation.y = rng.randf() * TAU
		bl.scale = Vector3.ONE * sz
		n.add_child(bl)
	n.rotation.y = rng.randf() * TAU
	return n


static func _light_pillar(rng: RandomNumberGenerator) -> Node3D:
	var n := Node3D.new()
	var h := rng.randf_range(6.0, 12.0)
	part(n, cyl(0.4, 0.8, h, 6), std(Color("#fff6dc"), 0.05, 0.2, Color("#ffd27a"), 1.8, 0.85), Vector3(0, h * 0.5, 0))
	part(n, cyl(0.6, 0.6, 40.0, 12), ExploreShaders.material("holo", {"color": Color(1.0, 0.9, 0.6, 0.25), "stripes": 6.0}), Vector3(0, h + 20.0, 0))
	solid_cyl(n, 0.8, h, Vector3(0, h * 0.5, 0))
	return n


# ---------------------------------------------------------------- Mycelia fungi
static func _cap_colors(rng: RandomNumberGenerator) -> Array:
	return [vary(pick("caps", [Color("#7a3fa0"), Color("#2f8a80")], rng), rng, 0.1), pick("glow", [Color("#7dffcf"), Color("#ff7de0")], rng)]


## Shelves of oyster mushrooms growing out of the side of a rock, two or three groups
static func _shelf(rng: RandomNumberGenerator) -> Node3D:
	var n := rock(rng, Color("#3a2e3a"), rng.randf_range(0.9, 1.6))
	var glow := pick("glow", [Color("#7dffcf")], rng)
	var a := rng.randf() * TAU
	for i in rng.randi_range(2, 3):
		var mi := MeshInstance3D.new()
		var sk := "oyster" if rng.randf() < 0.6 else "bracket"
		mi.mesh = Fungi.grown(sk, rng.randi() % 16, 1)
		mi.material_override = Fungi.skin(sk, glow)
		var out := Vector3(cos(a), 0, sin(a))
		mi.transform = Transform3D(Basis(Vector3.UP, PI * 0.5 - a).scaled(Vector3.ONE * rng.randf_range(0.9, 1.35)), out * 0.52 + Vector3(0, rng.randf_range(-0.05, 0.2), 0))
		n.add_child(mi)
		a += rng.randf_range(1.6, 2.6)
	return n


## Soft mound of moss with tiny lights
static func _moss(rng: RandomNumberGenerator) -> Node3D:
	var n := Node3D.new()
	var cc := _cap_colors(rng)
	var mc: Color = Color(cc[0]).darkened(0.35)
	for i in rng.randi_range(2, 4):
		var r := rng.randf_range(0.6, 1.6)
		part(n, sphere(1.0, 14, 6, true), rock_mat(mc, 1.0), Vector3(rng.randf_range(-0.8, 0.8), -0.05, rng.randf_range(-0.8, 0.8)), Vector3.ZERO, Vector3(r, r * 0.4, r))
	for i in 10:
		part(n, sphere(0.04, 5, 3), std(cc[1], 0.4, 0.0, cc[1], 2.5), Vector3(rng.randf_range(-1.2, 1.2), rng.randf_range(0.1, 0.5), rng.randf_range(-1.2, 1.2)))
	return n


# ---------------------------------------------------------------- Glacia ice
## An arch of coloured ice - a small ice cave you can walk through
static func _ice_arch(rng: RandomNumberGenerator) -> Node3D:
	var w := rng.randf_range(6.0, 10.0)
	var h := rng.randf_range(5.0, 8.0)
	var mat := _ice_mat(Color("#6fa6d0"))
	var n := _stone_arch(rng, w, h, rng.randf_range(1.2, 1.7), mat)
	# icicles under the bow
	for i in 14:
		var a := rng.randf_range(0.28, 0.72) * PI
		var l := rng.randf_range(0.5, 1.6)
		part(n, cyl(0.10, 0.0, l, 6), mat, Vector3(-cos(a) * w * 0.5, sin(a) * h - 1.2 - l * 0.5, rng.randf_range(-0.6, 0.6)))
	return n


## A flower of thin ice petals
static func _frost_flower(rng: RandomNumberGenerator) -> Node3D:
	var n := Node3D.new()
	var ic := pick("ice", [Color("#c0a0ff")], rng)
	var gl := pick("glow", [Color("#b07aff")], rng)
	var h := rng.randf_range(0.3, 0.8)
	part(n, cyl(0.02, 0.03, h, 5), std(Color("#dff4ff"), 0.1, 0.2), Vector3(0, h * 0.5, 0))
	for i in 7:
		var a := TAU * i / 7.0
		var p := Node3D.new()
		p.position = Vector3(0, h, 0)
		p.rotation = Vector3(0, a, 0)
		n.add_child(p)
		part(p, cyl(0.0, 0.05, 0.35, 4), std(ic, 0.05, 0.2, gl, 0.8, 0.8), Vector3(0, 0.1, 0.15), Vector3(1.0, 0, 0))
	part(n, sphere(0.05, 8, 4), std(gl, 0.3, 0.0, gl, 3.0), Vector3(0, h + 0.03, 0))
	return n
