class_name Meadow
extends Node3D
## (Dec 23) The thick, living ground cover: real curved grass blades (about 90 per square metre
## close to you) and flowers with real petals, growing in drifts and clumps. One function decides
## where it grows and in which colour (grow / colour below) - the ground shader uses the same
## answer, so the far hills look like the same meadow without drawing a single blade there.
## The planet is divided into small cells (6 m); the ones around you are filled a little every
## frame. Every cell is always filled the same way (its own seed).

## Per planet: cover (0..1 of the ground), height and width of a blade (m), three colours (deep,
## light, dry), how much the zone's own colour mixes in, glow at the tips, and the flowers:
## [shape, petal colour, second colour, how many per m² inside a drift, glow].
const KIND := {
	"aquora": {"cover": 0.93, "h": 0.33, "w": 0.0098, "deep": Color("#3f6426"), "light": Color("#8aa845"), "dry": Color("#8c8a48"), "zone": 0.0,
		"flowers": [["daisy", Color("#e4e0d2"), Color("#f2b81e"), 3.4, 0.0], ["poppy", Color("#e0432a"), Color("#1e1812"), 1.9, 0.0], ["bell", Color("#8e96dc"), Color("#cfd6ff"), 2.2, 0.0], ["star", Color("#f3c93a"), Color("#c98a12"), 2.4, 0.0], ["spike", Color("#c65aa6"), Color("#7e2f78"), 1.5, 0.0]]},
	"verdis": {"cover": 0.95, "h": 0.36, "w": 0.0108, "deep": Color("#2f5520"), "light": Color("#749a35"), "dry": Color("#97963f"), "zone": 0.0,
		"flowers": [["lily", Color("#f0592a"), Color("#ffd24a"), 1.7, 0.0], ["orchid", Color("#e65fae"), Color("#fff0c0"), 1.8, 0.0], ["spike", Color("#e2314a"), Color("#8a1424"), 1.5, 0.0], ["star", Color("#ffffff"), Color("#ffe06a"), 2.6, 0.0], ["globe", Color("#a86fe0"), Color("#e8d0ff"), 1.4, 0.0]],
		# the two savanna zones: tall golden grass
		"dryland": {"zones": [1, 2], "h": 0.52, "deep": Color("#6f5a3a"), "light": Color("#a18a5c"), "dry": Color("#c2b189"),
			"flowers": [["globe", Color("#e8b23a"), Color("#fff0b0"), 0.7, 0.0], ["star", Color("#e06a2a"), Color("#8a2a10"), 0.8, 0.0]]}},
	# (Dec 24) worlds without liquid water: no plants - needles of ice, glass or metal ("needle") and
	# crystals instead of flowers (Minerals: they need no soil, so they stand on bare ground too)
	"glacia": {"cover": 0.46, "h": 0.17, "w": 0.0050, "needle": {"clear": 0.8, "shine": 0.75}, "deep": Color("#8fa9bd"), "light": Color("#d3e2ea"), "dry": Color("#eef5f9"), "zone": 0.0,
		"flowers": [["frostflower", Color("#dcecf8"), Color("#ffffff"), 3.2, 0.0], ["rimefan", Color("#cfe4f4"), Color("#f4faff"), 1.5, 0.0], ["quartz", Color("#8fc8f0"), Color("#c8a8f8"), 0.9, 0.0]]},
	"mycelia": {"cover": 0.72, "h": 0.22, "w": 0.0092, "deep": Color("#2c3a52"), "light": Color("#64789e"), "dry": Color("#9070a8"), "zone": 0.38, "glow": Color("#2ad6c8"), "glow_e": 0.10,
		"flowers": [["puff", Color("#8ff5e0"), Color("#e0fff8"), 2.6, 0.9], ["bell", Color("#e07ae8"), Color("#ffd0ff"), 1.8, 0.6], ["globe", Color("#ffb45a"), Color("#fff0c8"), 1.2, 0.5]]},
	"voltara": {"cover": 0.44, "h": 0.24, "w": 0.0042, "needle": {"clear": 0.05, "shine": 1.0}, "deep": Color("#46455a"), "light": Color("#9a98b4"), "dry": Color("#c8c6d8"), "zone": 0.12, "glow": Color("#6fd8ff"), "glow_e": 0.34,
		"flowers": [["bismuth", Color("#c8b8d8"), Color("#e0d0a0"), 0.8, 0.0], ["fulgurite", Color("#a89ab0"), Color("#d0c0a8"), 0.7, 0.0], ["quartz", Color("#9f7bff"), Color("#5fe8ff"), 0.9, 0.6]]},
	"solara": {"cover": 0.20, "h": 0.15, "w": 0.0062, "needle": {"clear": 0.9, "shine": 0.9}, "deep": Color("#8f7248"), "light": Color("#c2a878"), "dry": Color("#dccfae"), "zone": 0.1,
		"flowers": [["sandrose", Color("#c4925f"), Color("#e0b88a"), 1.1, 0.0], ["halite", Color("#f2e4dc"), Color("#f0c0b8"), 0.7, 0.0], ["quartz", Color("#ffd890"), Color("#fff4d8"), 0.7, 0.2]]},
	# Pele's hair: threads of volcanic glass that the wind spins out of the lava
	"ferrum": {"cover": 0.30, "h": 0.24, "w": 0.0024, "needle": {"clear": 0.5, "shine": 0.95, "lay": 0.85}, "deep": Color("#3a2414"), "light": Color("#96683a"), "dry": Color("#c89a58"), "zone": 0.05,
		"flowers": [["sulfur", Color("#e6c41e"), Color("#f4e070"), 1.0, 0.1], ["obsidian", Color("#1a171e"), Color("#241a16"), 1.0, 0.0], ["ironbloom", Color("#8a4426"), Color("#b87038"), 0.6, 0.0]]},
	# no air, no water: dust, glass drops from the meteor hits, stones full of crystals
	"pebble": {"cover": 0.0, "bare": true, "h": 0.1, "w": 0.005, "needle": {"clear": 0.5, "shine": 0.7}, "deep": Color("#4a4c50"), "light": Color("#868a90"), "dry": Color("#b0aca0"), "zone": 0.1,
		"flowers": [["beads", Color("#3c4a3e"), Color("#5a4634"), 0.75, 0.0], ["quartz", Color("#8fd0c8"), Color("#d8a8c8"), 0.35, 0.0], ["obsidian", Color("#2a2a30"), Color("#3a322c"), 0.4, 0.0], ["geode", Color("#8a5ad0"), Color("#3fb0c8"), 0.12, 0.2]]},
}
const CELL := 5.0                 # size of one cell (m)
const REACH := 24.0              # the furthest blade (m); the horizon of a small planet is about here
const TUFTS := 4.0               # tufts per square metre
const NEAR := 9.6                # cells closer than this: all blades, finely curved
const MIDDLE := 17.0             # up to here fewer, simpler blades; behind it single triangles
const BLADES := 58               # per tuft (about 230 per square metre around you)
const FLOWER_NEAR := 7.5         # flowers with every petal curved
const FLOWER_REACH := 18.0
## height (m) of the small crystals that are built 1 m tall
const SMALL := {"fulgurite": 0.30, "geode": 0.17, "obsidian": 0.15}
var work_us := 1500              # µs per frame (the loading screen gives it more)
var cost := [0, 0]               # µs and cells so far (for the log)

var world: SphereWorld
var t: SphereTerrain
var conf: Dictionary
var n := 20
var cells := {}                  # key -> {node, near, far, level}
var jobs: Array = []
var tick := 0.0
var mat: ShaderMaterial
var mat_far: ShaderMaterial
var near_meshes: Array = []
var mid_meshes: Array = []
var far_meshes: Array = []
var flowers: Array = []          # [{mesh, mat, per, seed, dry}]
var bare := false                # crystals also stand on bare ground
var quality := 1.0               # 1 = all blades; less on a slow graphics chip (set_quality)
var _fl_noise := FastNoiseLite.new()

## (Dec 26) A cell that is being planted on another processor core; it only gets what it needs, copied
class Job:
	var key := 0
	var f := 0
	var i := 0
	var j := 0
	var centre := Vector3.ZERO
	var wl := -999.0
	var sea := false
	var ground := {}                # the drawn ground here: number of the piece -> [heights, cells along it]
	var buf := PackedFloat32Array()
	var count := 0
	var fl: Array = []
	var box := AABB()
	var tr: SphereTerrain
	var stop := false
	var task := -1
var running: Array[Job] = []
var minds: Array[SphereTerrain] = []     # one for each worker, waiting here while it has nothing to do


# ================================================================== where and which colour
## Set up on the terrain (before the ground mesh is made): SphereTerrain keeps the answer
class Field:
	var on := false
	var bare := false             # nothing covers the ground here (only single crystals)
	var cover := 0.0
	var deep: Color
	var light: Color
	var dry: Color
	var zone_k := 0.0
	var dry_zones: Array = []
	var d_deep: Color
	var d_light: Color
	var d_dry: Color
	var patch := FastNoiseLite.new()
	var tone := FastNoiseLite.new()

	func _init(pid: String) -> void:
		if not KIND.has(pid):
			return
		var c: Dictionary = KIND[pid]
		on = true
		bare = c.has("bare")
		cover = float(c["cover"])
		deep = Color(c["deep"]).srgb_to_linear()
		light = Color(c["light"]).srgb_to_linear()
		dry = Color(c["dry"]).srgb_to_linear()
		zone_k = float(c["zone"])
		if c.has("dryland"):
			var dl: Dictionary = c["dryland"]
			dry_zones = dl["zones"]
			d_deep = Color(dl["deep"]).srgb_to_linear()
			d_light = Color(dl["light"]).srgb_to_linear()
			d_dry = Color(dl["dry"]).srgb_to_linear()
		patch.seed = hash(pid) + 31
		patch.frequency = 0.05
		patch.fractal_octaves = 3
		tone.seed = hash(pid) + 32
		tone.frequency = 0.035
		tone.fractal_octaves = 3

	## 0 = bare ground .. 1 = closed meadow. p = place, sl = steepness (0 flat .. 1 wall)
	func grow(p: Vector3, sl: float) -> float:
		if not on or bare or sl > 0.26:
			return 0.0
		var v := patch.get_noise_3dv(p) * 0.75 + 0.5
		var k := smoothstep(1.0 - cover - 0.14, 1.0 - cover + 0.10, v) if cover < 0.99 else 1.0
		return k * (1.0 - smoothstep(0.10, 0.25, sl))

	## The meadow's colour here (linear light). zone = the zone number, zc = the zone's own colour
	func colour(p: Vector3, zone: float, zc: Color) -> Color:
		var a := tone.get_noise_3dv(p) * 0.8 + 0.5
		var b := tone.get_noise_3dv(p * 4.3 + Vector3(17, 5, 9)) * 0.8 + 0.5
		var m := clampf(a * 0.62 + b * 0.38, 0.0, 1.0)
		var dr := smoothstep(0.60, 0.85, tone.get_noise_3dv(p * 1.7 + Vector3(90, 40, 3)) * 0.8 + 0.5)
		var c := deep.lerp(light, smoothstep(0.25, 0.8, m)).lerp(dry, dr * 0.6)
		if not dry_zones.is_empty():
			var dk := dryland(zone)
			if dk > 0.0:
				c = c.lerp(d_deep.lerp(d_light, smoothstep(0.2, 0.75, m)).lerp(d_dry, dr * 0.7), dk)
		if zone_k > 0.0:
			c = c.lerp(zc, zone_k)
		return c

	func dryland(zone: float) -> float:
		var k := 0.0
		for z in dry_zones:
			k = maxf(k, 1.0 - smoothstep(0.45, 0.75, absf(zone - (float(z) + 0.5))))
		return k


# ================================================================== the meshes
## One tuft: `count` blades spread over about half a metre, `seg` pieces each. The numbers the
## shader needs are in the vertices (see Looks.GRASS). The blades are sorted: the last ones are
## the first to go when the meadow thins out with distance.
static func tuft_mesh(rng: RandomNumberGenerator, count: int, seg: int, keep := 1.0) -> ArrayMesh:
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	# blades grow in little clumps that share a direction and a height (as real grass does)
	var clumps: Array = []
	for i in 5:
		clumps.append([Vector2(rng.randf_range(-0.36, 0.36), rng.randf_range(-0.36, 0.36)), rng.randf_range(0.72, 1.25)])
	for i in count:
		var r := (i + 0.5) / float(count)
		var a := rng.randf() * TAU
		var q := Vector2(cos(a), sin(a)) * sqrt(rng.randf()) * 0.44
		var cl: Array = clumps[rng.randi() % clumps.size()]
		q = q.lerp(cl[0], rng.randf() * 0.42)
		var h := rng.randf_range(0.55, 1.05) * float(cl[1])
		var jit := rng.randf()
		if r > keep:
			continue
		var base := v.size()
		# (r carries two numbers: which blade goes first, and its own random value)
		var rr := r
		for s in seg:
			var k := float(s) / seg
			for sd: float in [0.0, 1.0]:
				v.append(Vector3(q.x, 0.0, q.y))
				nn.append(Vector3.UP)
				uv.append(Vector2(sd, k))
				uv2.append(Vector2(rr, h + jit * 0.0001))
				col.append(Color(1, 1, 1, 1))
		v.append(Vector3(q.x, 0.0, q.y))
		nn.append(Vector3.UP)
		uv.append(Vector2(0.5, 1.0))
		uv2.append(Vector2(rr, h + jit * 0.0001))
		col.append(Color(1, 1, 1, 1))
		for s in seg - 1:
			var o := base + s * 2
			idx.append_array(PackedInt32Array([o, o + 1, o + 2, o + 1, o + 3, o + 2]))
		var o2 := base + (seg - 1) * 2
		idx.append_array(PackedInt32Array([o2, o2 + 1, o2 + 2]))
	return _mesh(v, nn, uv, uv2, col, idx)


static func _mesh(v: PackedVector3Array, nn: PackedVector3Array, uv: PackedVector2Array, uv2: PackedVector2Array, col: PackedColorArray, idx: PackedInt32Array) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_TEX_UV] = uv
	if not uv2.is_empty():
		arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return Geo.keep(m, arr)


func setup(w: SphereWorld) -> void:
	world = w
	t = w.terrain
	name = "Meadow"
	if not t.meadow.on:
		set_process(false)
		return
	conf = KIND[w.pid]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(w.pid) + 400
	var nd: Dictionary = conf.get("needle", {})
	mat = ExploreShaders.material("needle" if not nd.is_empty() else "grass", {"height": float(conf["h"]), "width": float(conf["w"]), "reach": REACH,
		"glow": Color(conf.get("glow", Color.BLACK)) * float(conf.get("glow_e", 0.0))})
	for q: String in nd:
		mat.set_shader_parameter(q, nd[q])
	bare = not nd.is_empty()
	for i in 4:
		var sd := rng.randi()
		var a := RandomNumberGenerator.new()
		a.seed = sd
		var b := RandomNumberGenerator.new()
		b.seed = sd
		var c := RandomNumberGenerator.new()
		c.seed = sd
		near_meshes.append(tuft_mesh(a, BLADES, 3))
		mid_meshes.append(tuft_mesh(b, BLADES, 2, 0.43))
		far_meshes.append(tuft_mesh(c, BLADES, 1, 0.34))
		for ms: ArrayMesh in [near_meshes[i], mid_meshes[i], far_meshes[i]]:
			ms.surface_set_material(0, mat)
	var fl: Array = conf["flowers"]
	_add_flowers(rng, fl, false)
	if conf.has("dryland"):
		_add_flowers(rng, conf["dryland"]["flowers"], true)
	_fl_noise.seed = hash(w.pid) + 77
	_fl_noise.frequency = 0.075
	_fl_noise.fractal_octaves = 2
	n = clampi(int(round(w.radius * PI * 0.5 / CELL)), 8, 64)


func _add_flowers(rng: RandomNumberGenerator, list: Array, dryl: bool) -> void:
	for f: Array in list:
		var meshes: Array = []
		if Minerals.KINDS.has(str(f[0])):
			var kd := str(f[0])
			var mm := Minerals.material(kd, FLOWER_REACH, Color.WHITE, false, 1.0 + float(f[4]) * 8.0, minf(float(f[4]), 1.0))
			for i in 2:
				var gm := Minerals.make(rng, kd, false, float(SMALL.get(kd, 0.0)))
				gm.surface_set_material(0, mm)
				meshes.append(gm)
			var gl := Minerals.make(rng, kd, true, float(SMALL.get(kd, 0.0)))
			gl.surface_set_material(0, mm)
			flowers.append({"meshes": meshes, "light": gl, "per": float(f[3]), "col": Color(f[1]).srgb_to_linear(), "col2": Color(f[2]).srgb_to_linear(), "dry": dryl, "kind": kd, "seed": rng.randf() * 100.0})
			continue
		var m := ExploreShaders.material("flower", {"reach": FLOWER_REACH, "glow": float(f[4])})
		for i in 2:
			var fm := Blossom.make(rng, str(f[0]), Color(f[2]))
			fm.surface_set_material(0, m)
			meshes.append(fm)
		var lm := Blossom.make(rng, str(f[0]), Color(f[2]), true)
		lm.surface_set_material(0, m)
		flowers.append({"meshes": meshes, "light": lm, "per": float(f[3]), "col": Color(f[1]).srgb_to_linear(), "col2": Color(f[2]).srgb_to_linear(), "dry": dryl, "kind": str(f[0]), "seed": rng.randf() * 100.0})


# ================================================================== streaming
var _seen_from := Vector3.INF
var _seen_ground := -1


func _process(delta: float) -> void:
	var _pt := Time.get_ticks_usec()
	if world != null and world.built:
		_work()
		tick -= delta
		if tick <= 0.0:
			tick = 0.15
			# (nothing to look for while you stand still and the ground stays as it is)
			if pending > 0 or world.viewer.distance_to(_seen_from) > 0.7 or world.terrain_lod.version != _seen_ground:
				_seen_from = world.viewer
				_seen_ground = world.terrain_lod.version
				_plan()
	Prof.add("meadow", _pt)


## (Dec 24) For the landing films, which have all the time in the world: the meadow reaches over
## the whole planet you can see from above, and it is there before the capsule comes down.
var film_k := 1.0
func set_film(k: float, dir: Vector3) -> void:
	if mat == null:
		return
	film_k = k
	mat.set_shader_parameter("reach", REACH * k)
	for fl: Dictionary in flowers:
		for ms: Mesh in (fl["meshes"] as Array) + [fl["light"]]:
			(ms.surface_get_material(0) as ShaderMaterial).set_shader_parameter("reach", FLOWER_REACH * k)
	world.viewer = dir.normalized() * (t.radius + 3.0)
	for q in 60:
		_plan()
		if jobs.is_empty():
			break
		while not jobs.is_empty():
			_work()


func _cell_dir(f: int, a: float, b: float) -> Vector3:
	return t._cube_dir(f, a * 2.0 - 1.0, b * 2.0 - 1.0)


func _plan() -> void:
	var cam := world.viewer
	if cam.length() < 1.0 or world.terrain_lod == null:
		return
	var u := cam.normalized()
	var alt := cam.length() - t.surface_radius(u)
	var foot := u * t.radius
	var reach := REACH * film_k + CELL * 0.75
	var top := 26.0 if film_k <= 1.0 else 1e6
	# the cells around the point under the camera: from its place on the cube face outwards
	var want := {}
	if alt < top:
		var fuv := world.terrain_lod.cube_uv(u)
		var cell_m := t.radius * PI * 0.5 / n
		var span := int(ceil(reach / (cell_m * 0.72))) + 1
		var f0 := int(fuv.x)
		var ci := int((fuv.y + 1.0) * 0.5 * n)
		var cj := int((fuv.z + 1.0) * 0.5 * n)
		var edge := false
		for di in range(-span, span + 1):
			for dj in range(-span, span + 1):
				var i := ci + di
				var j := cj + dj
				if i < 0 or j < 0 or i >= n or j >= n:
					edge = true
					continue
				_consider(f0, i, j, foot, reach, want)
		if edge:
			# near an edge of the cube: cells of the neighbouring faces too (found by looking a
			# bit further in every direction)
			var b := SphereTerrain.surface_basis(u, 0.0)
			for ring in 4:
				for q in 20:
					var dd := (b.x * cos(q * TAU / 20.0) + b.z * sin(q * TAU / 20.0)) * reach * (ring + 1) / 4.0
					var pq := (foot + dd).normalized()
					var fq := world.terrain_lod.cube_uv(pq)
					if int(fq.x) != f0:
						for ei in range(-1, 2):
							for ej in range(-1, 2):
								var i2 := int((fq.y + 1.0) * 0.5 * n) + ei
								var j2 := int((fq.z + 1.0) * 0.5 * n) + ej
								if i2 >= 0 and j2 >= 0 and i2 < n and j2 < n:
									_consider(int(fq.x), i2, j2, foot, reach, want)
	for key in cells.keys():
		if not want.has(key):
			var c: Dictionary = cells[key]
			if Vector3(c["centre"]).distance_to(foot) > reach + 4.0 or alt >= top:
				(c["node"] as Node3D).queue_free()
				cells.erase(key)
	var todo: Array = []
	for key in want:
		var e: Array = want[key]
		if cells.has(key):
			var c2: Dictionary = cells[key]
			# the ground mesh here changed its detail: the blades' feet follow it
			if not bool(c2["queued"]) and (not bool(c2["done"]) or int(c2["level"]) != _level_at(e[1])):
				todo.append([float(e[0]) + 6.0, key, e, true])
		else:
			todo.append([float(e[0]), key, e, false])
	pending = todo.size()
	todo.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	for w: Array in todo:
		if jobs.size() >= (5 if film_k <= 1.0 else 60):
			break
		var e2: Array = w[2]
		var key2: int = w[1]
		if bool(w[3]):
			(cells[key2] as Dictionary)["queued"] = true
		else:
			var node := Node3D.new()
			add_child(node)
			node.position = e2[1]
			cells[key2] = {"node": node, "centre": e2[1], "level": -1, "queued": true, "done": false}
		var j := Job.new()
		j.key = key2
		j.f = int(e2[2])
		j.i = int(e2[3])
		j.j = int(e2[4])
		jobs.append(j)


func _consider(f: int, i: int, j: int, foot: Vector3, reach: float, want: Dictionary) -> void:
	var key := (f * n + i) * n + j
	if want.has(key):
		return
	var c := _cell_dir(f, (i + 0.5) / n, (j + 0.5) / n) * t.radius
	var d := c.distance_to(foot)
	if d < reach:
		want[key] = [d, c, f, i, j]


func _level_at(p: Vector3) -> int:
	var fuv := world.terrain_lod.cube_uv(p)
	var pf := TerrainLOD.PER_FACE
	var ii := clampi(int((fuv.y + 1.0) * 0.5 * pf), 0, pf - 1)
	var jj := clampi(int((fuv.z + 1.0) * 0.5 * pf), 0, pf - 1)
	return int((world.terrain_lod.chunks[(int(fuv.x) * pf + ii) * pf + jj] as Dictionary)["level"])


## After a crater, a building ...: the cells it touches grow again on the new ground
func refresh(dir: Vector3, reach: float) -> void:
	var p := dir.normalized() * t.radius
	for key in cells.keys():
		var c: Dictionary = cells[key]
		if Vector3(c["centre"]).distance_to(p) < reach + CELL:
			(c["node"] as Node3D).queue_free()
			cells.erase(key)
	tick = 0.0
	pending = maxi(pending, 1)


var pending := 1                 # cells around you that still wait to be filled


func busy() -> bool:
	return t != null and t.meadow.on and (not jobs.is_empty() or not running.is_empty() or pending > 0)


## Fewer fine blades and a shorter reach when the graphics chip can't hold 60 (k = 1 .. 0.6).
## Nothing is grown again: only the distances where the simpler tufts take over move closer.
func set_quality(k: float) -> void:
	if absf(k - quality) < 0.01 or mat == null:
		return
	quality = k
	mat.set_shader_parameter("thin_a", 3.2 * k)
	mat.set_shader_parameter("thin_b", 6.0 * k)
	mat.set_shader_parameter("reach", REACH * lerpf(0.55, 1.0, k))
	for key in cells:
		var nd: Node3D = (cells[key] as Dictionary)["node"]
		for c in nd.get_children():
			_ranges(c as MultiMeshInstance3D)


func _ranges(m: MultiMeshInstance3D) -> void:
	if m == null or not m.has_meta("lod"):
		return
	var q := quality
	var ends := [[0.0, NEAR * lerpf(0.4, 1.0, q)], [NEAR * lerpf(0.4, 1.0, q), MIDDLE * q], [MIDDLE * q, (REACH * film_k + CELL) * lerpf(0.55, 1.0, q)],
		[0.0, FLOWER_NEAR * q], [FLOWER_NEAR * q, (FLOWER_REACH * film_k + CELL * 0.6) * q]]
	var e: Array = ends[int(m.get_meta("lod"))]
	m.visibility_range_begin = e[0]
	m.visibility_range_end = e[1]


func _work() -> void:
	var loading := work_us > 5000
	if film_k != 1.0:
		# (the film rig waits for it)
		while not jobs.is_empty():
			var jf: Job = jobs.pop_front()
			if cells.has(jf.key):
				_ready_job(jf)
				_fill(jf, t)
				_finish(jf)
		return
	var k := 0
	while k < running.size():
		var j := running[k]
		if not WorkerThreadPool.is_task_completed(j.task):
			k += 1
			continue
		WorkerThreadPool.wait_for_task_completion(j.task)
		running.remove_at(k)
		minds.append(j.tr)
		if not cells.has(j.key):
			continue
		if j.stop:
			(cells[j.key] as Dictionary)["queued"] = false
			(cells[j.key] as Dictionary)["level"] = -2
			pending = maxi(pending, 1)
			continue
		_finish(j)
		cost[1] = int(cost[1]) + 1
		if not loading:
			break
	while running.size() < (6 if loading else 1) and not jobs.is_empty():
		var j2: Job = jobs.pop_front()
		if not cells.has(j2.key):
			continue
		j2.tr = minds.pop_back() if not minds.is_empty() else t.twin()
		_ready_job(j2)
		j2.task = WorkerThreadPool.add_task(_fill.bind(j2, j2.tr), loading, "meadow")
		running.append(j2)


## What the worker has to know (the lists of the drawn ground are handed over as they are now)
func _ready_job(j: Job) -> void:
	j.centre = (cells[j.key] as Dictionary)["centre"]
	j.wl = world.water_level
	j.sea = str(world.biome["water"]) == "ocean"
	var pf := TerrainLOD.PER_FACE
	var e := 0.4 / (t.radius * PI * 0.5)
	for a: float in [float(j.i) / n - e, float(j.i + 1) / n + e]:
		for b: float in [float(j.j) / n - e, float(j.j + 1) / n + e]:
			var c := (j.f * pf + int(clampf(a, 0.0, 0.999999) * pf)) * pf + int(clampf(b, 0.0, 0.999999) * pf)
			var ch: Dictionary = world.terrain_lod.chunks[c]
			if ch.has("hs"):
				j.ground[c] = [ch["hs"], int(ch["n"])]


## Nobody plants any more when this returns (see TerrainLOD.hold)
func hold() -> void:
	for j in running:
		j.stop = true
	for j in running:
		WorkerThreadPool.wait_for_task_completion(j.task)
		minds.append(j.tr)
		if cells.has(j.key):
			(cells[j.key] as Dictionary)["queued"] = false
			(cells[j.key] as Dictionary)["level"] = -2
	running.clear()
	pending = maxi(pending, 1)


func _exit_tree() -> void:
	hold()


## Height of the drawn ground at a place of a cube face (the same triangles as the mesh)
func _drawn_h(tr: SphereTerrain, ground: Dictionary, f: int, a: float, b: float) -> float:
	var pf := TerrainLOD.PER_FACE
	var x := clampf(a, 0.0, 0.999999) * pf
	var y := clampf(b, 0.0, 0.999999) * pf
	var i := int(x)
	var j := int(y)
	var ch: Array = ground.get((f * pf + i) * pf + j, [])
	if ch.is_empty():
		return tr.height(_cell_dir(f, a, b))
	var hs: PackedFloat32Array = ch[0]
	var m := int(ch[1])
	var g := m + 3
	var gx := (x - i) * m
	var gy := (y - j) * m
	var gi := mini(int(gx), m - 1)
	var row := mini(int(gy), m - 1)
	var fu := gx - gi
	var fv := gy - row
	var k := (row + 1) * g + gi + 1
	if fu + fv <= 1.0:
		var ha := hs[k]
		return ha + fu * (hs[k + 1] - ha) + fv * (hs[k + g] - ha)
	var hd := hs[k + g + 1]
	return hd + (1.0 - fu) * (hs[k + g] - hd) + (1.0 - fv) * (hs[k + 1] - hd)


## Fills one cell (on another core; `tr` = the ground as that worker knows it)
func _fill(job: Job, tr: SphereTerrain) -> void:
	var f := job.f
	var i := job.i
	var j := job.j
	var cell_m := tr.radius * PI * 0.5 / n
	var side := maxi(2, int(round(cell_m * sqrt(TUFTS))))
	var total := side * side
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(job.key) + hash(tr.pid)
	for q in flowers.size():
		job.fl.append([PackedFloat32Array(), 0])
	var wet := _near_water(tr, f, i, j)
	var buf := PackedFloat32Array()
	var cnt := 0
	var centre := job.centre
	var lone := absi(hash(job.key * 7 + 3)) % 5
	var wl := job.wl
	var sea := job.sea
	var liquid := wl > -900.0
	var s := 0
	var e := 0.32 / cell_m / n             # (about 30 cm: for the slope)
	while s < total:
		if job.stop:
			return
		var a := (i + (s % side + rng.randf()) / side) / n
		var b := (j + (s / side + rng.randf()) / side) / n
		var yaw := rng.randf() * TAU
		var r1 := rng.randf()
		var r2 := rng.randf()
		s += 1
		var d := _cell_dir(f, a, b)
		var h := _drawn_h(tr, job.ground, f, a, b)
		if liquid and h < wl + (0.55 if sea else 0.25):
			continue
		var r := tr.radius
		var p := d * (r + h)
		var da := _cell_dir(f, a + e, b) * (r + _drawn_h(tr, job.ground, f, a + e, b)) - p
		var db := _cell_dir(f, a, b + e) * (r + _drawn_h(tr, job.ground, f, a, b + e)) - p
		var nrm := da.cross(db).normalized()
		if nrm.dot(d) < 0.0:
			nrm = -nrm
		var sl := 1.0 - nrm.dot(d)
		var gp := d * r
		var k := tr.meadow_k(d, gp, h, sl)
		var skip := k < 0.12 or r1 > k * 1.6
		if skip and not bare:
			continue
		if wet and tr.water_surface(d) > h - 0.12:
			continue
		var z := tr.zone_f(d)
		var c := tr.meadow.colour(gp, z, tr.meadow_zone_col(d, z))
		var dry := tr.meadow.dryland(z) if not tr.meadow.dry_zones.is_empty() else 0.0
		var hk := lerpf(0.62, 1.12, r2) * (0.45 + 0.55 * k)
		if dry > 0.0:
			hk *= lerpf(1.0, float(conf["dryland"]["h"]) / float(conf["h"]), dry)
		# a sheared frame: the blades stand upright, their feet follow the slope
		var fw := SphereTerrain.surface_basis(d, yaw)
		var ex := fw.x
		ex -= d * (ex.dot(nrm) / maxf(nrm.dot(d), 0.3))
		var ez := fw.z
		ez -= d * (ez.dot(nrm) / maxf(nrm.dot(d), 0.3))
		var o := p - centre
		if not skip:
			cnt += 1
			buf.append_array(PackedFloat32Array([ex.x, d.x, ez.x, o.x, ex.y, d.y, ez.y, o.y, ex.z, d.z, ez.z, o.z, c.r, c.g, c.b, hk]))
		# flowers: drifts of one kind each, a few loners in between
		if k > 0.5 or (bare and sl < 0.3):
			for q in flowers.size():
				var fl: Dictionary = flowers[q]
				if bool(fl["dry"]) != (dry > 0.5):
					continue
				var fnv := _fl_noise.get_noise_3dv(gp + Vector3.ONE * float(fl["seed"]) * 7.3)
				# (Dec 26: the loners of a cell are all of one kind - every kind in every cell was five orders to the
				# graphics driver for a handful of flowers)
				var dens := smoothstep(0.16, 0.44, fnv) * 1.12 + (0.16 if q % 5 == lone else 0.0)
				if rng.randf() < dens * float(fl["per"]) * (1.5 if k > 0.5 else 0.8) / TUFTS:
					var fe: Array = job.fl[q]
					var sc := rng.randf_range(0.62, 1.0)
					var fb := SphereTerrain.surface_basis((d + nrm * 0.4).normalized(), rng.randf() * TAU).scaled(Vector3.ONE * sc)
					var off := (ex * rng.randf_range(-0.2, 0.2) + ez * rng.randf_range(-0.2, 0.2))
					var fo := o + off
					var fc: Color = Color(fl["col"]).lerp(fl["col2"], rng.randf() * 0.22) * rng.randf_range(0.82, 1.12)
					var fbuf: PackedFloat32Array = fe[0]
					fe[0] = null
					fbuf.append_array(PackedFloat32Array([fb.x.x, fb.y.x, fb.z.x, fo.x, fb.x.y, fb.y.y, fb.z.y, fo.y, fb.x.z, fb.y.z, fb.z.z, fo.z, 1, 1, 1, 1, fc.r, fc.g, fc.b, 1.0]))
					fe[0] = fbuf
					fe[1] = int(fe[1]) + 1
					break
	job.buf = buf
	job.count = cnt
	# a tight box, so cells behind you are not drawn at all
	var lo := Vector3.ONE * 99.0
	var hi := -lo
	for q in cnt:
		var o := Vector3(buf[q * 16 + 3], buf[q * 16 + 7], buf[q * 16 + 11])
		lo = lo.min(o)
		hi = hi.max(o)
	job.box = AABB(lo - Vector3.ONE * 0.62, hi - lo + Vector3.ONE * 1.24)


func _finish(job: Job) -> void:
	var c: Dictionary = cells[job.key]
	var node: Node3D = c["node"]
	for ch in node.get_children():
		ch.queue_free()
	c["queued"] = false
	c["done"] = true
	c["level"] = _level_at(c["centre"])
	var cnt := job.count
	var box := job.box
	var vi := absi(hash(job.key)) % near_meshes.size()
	if cnt > 0:
		var buf := job.buf
		for lod in 3:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = [near_meshes, mid_meshes, far_meshes][lod][vi]
			mm.instance_count = cnt
			mm.buffer = buf
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.custom_aabb = box
			mmi.set_meta("lod", lod)
			_ranges(mmi)
			node.add_child(mmi)
	for q in flowers.size():
		var fe: Array = job.fl[q]
		if int(fe[1]) == 0:
			continue
		for lod in 2:
			var fm := MultiMesh.new()
			fm.transform_format = MultiMesh.TRANSFORM_3D
			fm.use_colors = true
			fm.use_custom_data = true
			fm.mesh = ((flowers[q] as Dictionary)["meshes"] as Array)[vi % 2] if lod == 0 else (flowers[q] as Dictionary)["light"]
			fm.instance_count = int(fe[1])
			fm.buffer = fe[0]
			var fi := MultiMeshInstance3D.new()
			fi.multimesh = fm
			fi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			fi.custom_aabb = box
			fi.set_meta("lod", 3 + lod)
			_ranges(fi)
			node.add_child(fi)


## Is a river, pool or lake close to this cell? (on the worker)
func _near_water(tr: SphereTerrain, f: int, i: int, j: int) -> bool:
	if tr.rivers.is_empty() and tr.lakes.is_empty():
		return false
	for a in 3:
		for b in 3:
			if tr.water_edge(_cell_dir(f, (i + a * 0.5) / n, (j + b * 0.5) / n)) < 3.2:
				return true
	return false
