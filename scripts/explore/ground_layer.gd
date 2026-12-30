class_name GroundLayer
extends Node3D
## The living ground around the player: grass, bushes, small plants, flowers, moss, pebbles,
## stones, twigs, fungi and other small things - different on every planet (Biomes "ground").
## The planet's surface is divided into patches (a grid on each of the 6 cube faces). Patches
## near the camera are filled (each kind = a few GPU-instanced MultiMeshes, so thousands of
## blades cost only a few draw calls) and patches that are far away are removed again.
## Every patch is always filled the same way (its own seed). Things grow in natural clumps:
## dense in fertile flat places, sparse on rock; pebbles the other way round.

## kind: [where, smallest, biggest size (m), view distance (m), sink into the ground]
## where: land, shore, water, any, rock (prefers slopes), crack (only slopes)
const KINDS := {
	# (Dec 18) turf: a dense carpet close to you (only to 16 m: beyond that the ground's own colour)
	"turf": ["carpet", 0.75, 1.05, 13.0, 0.0],
	"grass": ["land", 0.14, 0.28, 30.0, 0.0], "tall_grass": ["land", 0.28, 0.5, 34.0, 0.0],
	"broad_grass": ["land", 0.12, 0.24, 28.0, 0.0], "fern": ["land", 0.12, 0.24, 32.0, 0.0],
	"bush": ["land", 0.12, 0.28, 50.0, 0.0], "wind_bush": ["land", 0.12, 0.26, 50.0, 0.0],
	"flowers": ["land", 0.1, 0.2, 26.0, 0.0], "flower": ["land", 0.1, 0.2, 26.0, 0.0],
	"moss": ["land", 0.25, 0.6, 24.0, 0.0], "leaf_litter": ["land", 0.25, 0.5, 22.0, 0.0],
	"twigs": ["land", 0.25, 0.55, 24.0, 0.0], "pebbles": ["rock", 0.18, 0.45, 26.0, 0.02],
	"stones": ["rock", 0.12, 0.35, 45.0, 0.04], "gravel": ["rock", 0.25, 0.5, 24.0, 0.0],
	"lichen": ["rock", 0.25, 0.5, 24.0, 0.0], "scrap": ["land", 0.2, 0.4, 26.0, 0.0],
	"hardy_sprout": ["crack", 0.12, 0.24, 26.0, 0.0], "crack_moss": ["crack", 0.25, 0.55, 26.0, 0.0],
	"frost_grass": ["land", 0.15, 0.3, 28.0, 0.0], "snow_clump": ["land", 0.15, 0.35, 32.0, 0.02],
	"snow_patch": ["land", 0.3, 0.7, 30.0, 0.0], "ice_shard": ["any", 0.12, 0.3, 32.0, 0.02],
	"frost_fern": ["land", 0.12, 0.26, 30.0, 0.0],
	"mini_mushroom": ["land", 0.12, 0.3, 30.0, 0.0], "bell_mushrooms": ["land", 0.12, 0.3, 32.0, 0.0],
	"spore_puffs": ["land", 0.12, 0.28, 30.0, 0.0], "fungal_thread": ["land", 0.12, 0.28, 26.0, 0.0],
	"beach_grass": ["shore", 0.15, 0.3, 30.0, 0.0], "shells": ["shore", 0.15, 0.3, 22.0, 0.0],
	"wet_stones": ["shore", 0.15, 0.35, 34.0, 0.03], "seaweed": ["water", 0.2, 0.45, 26.0, 0.0],
	"seagrass": ["water", 0.15, 0.35, 24.0, 0.0],
	"heat_plant": ["land", 0.12, 0.26, 28.0, 0.0], "cinders": ["any", 0.2, 0.45, 26.0, 0.0],
	"lava_crack": ["land", 0.3, 0.7, 40.0, 0.0], "ember_plant": ["land", 0.12, 0.25, 30.0, 0.0],
	"storm_grass": ["land", 0.14, 0.28, 28.0, 0.0], "spark_crystal": ["any", 0.12, 0.25, 32.0, 0.02],
	"metal_nodules": ["rock", 0.2, 0.45, 26.0, 0.02],
	"crystal_grass": ["land", 0.12, 0.25, 28.0, 0.0], "glass_pebble": ["any", 0.2, 0.45, 26.0, 0.0],
	"sun_dish": ["land", 0.12, 0.24, 30.0, 0.0], "salt_crust": ["land", 0.3, 0.7, 30.0, 0.0],
	"savanna_grass": ["land", 0.38, 0.62, 36.0, 0.0], "dry_tuft": ["land", 0.2, 0.4, 28.0, 0.0],
	"green_tuft": ["land", 0.28, 0.48, 32.0, 0.0], "red_earth": ["land", 0.4, 0.9, 30.0, 0.0],
	# water: bed = in streams / rivers, bank = along any water's edge, pad = floating on lakes and
	# pools, lakebed = on a lake's floor; water = the sea floor
	"bed_stones": ["bed", 0.5, 1.0, 34.0, 0.03], "bed_pebbles": ["bed", 0.3, 0.6, 26.0, 0.02],
	"reeds": ["bank", 0.45, 0.8, 40.0, 0.0], "big_leaf": ["land", 0.5, 0.9, 40.0, 0.0], "lily_pads": ["pad", 0.6, 1.0, 34.0, 0.0],
	"lake_weed": ["lakebed", 0.5, 0.9, 30.0, 0.0], "sea_leafweed": ["water", 0.5, 0.9, 30.0, 0.0],
	"sea_stones": ["water", 0.5, 1.1, 40.0, 0.04],
}
## (Dec 23) grass, flowers and flat patches: now the Meadow (real blades, real petals) and the
## ground pictures themselves
const REPLACED := ["turf", "grass", "tall_grass", "broad_grass", "savanna_grass", "green_tuft", "dry_tuft", "flowers", "flower", "sun_dish",
	"moss", "crack_moss", "lichen", "leaf_litter", "red_earth", "salt_crust", "snow_patch", "storm_grass", "crystal_grass", "frost_grass",
	"fungal_thread", "hardy_sprout", "beach_grass"]
const CELL := 20.0               # patch size (m)
const SIZE_K := 1.75             # final size of all ground detail (Dec 18: x1.3 for the bigger explorer)
## (fewer of them, as they are bigger: the same ground cover with 40 % fewer triangles)
const COUNT_K := 0.6
const LIGHT_FROM := 13.0        # patches whose middle is further away use the light meshes
const MARGIN := 12.0             # keep patches this much beyond their view distance
const G := 17                    # height samples along a patch (about 1.2 m apart)

var world: SphereWorld
var kinds: Array = []            # [kind, per square metre, tint, [meshes], [colour zones] or []]
var n := 8                       # patches along a cube face
var centres: Array = []          # [key, centre point]
var loaded := {}                 # key -> Node3D with the patch's MultiMeshes
var max_view := 30.0
var tick := 0.0
var noise := FastNoiseLite.new()


func setup(w: SphereWorld, entries: Array) -> void:
	world = w
	noise.seed = hash(w.pid) + 99
	noise.frequency = 0.07
	noise.fractal_octaves = 3
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(w.pid) + 5
	for e: Array in entries:
		var kind: String = e[0]
		if not KINDS.has(kind) or REPLACED.has(kind):
			continue
		var tint: Color = e[2] if e.size() > 2 else Color.WHITE
		var meshes: Array = []
		var lights: Array = []
		var tall := 0.0
		for v in 3:
			var src := "moss" if kind == "crack_moss" else kind
			var cv: Array = Flora.cover(src, rng, tint)
			# (Dec 23) close by half of the triangles are enough for a thing of 20 cm, further away a fifth
			tall = maxf(tall, (cv[0] as Mesh).get_aabb().end.y)
			meshes.append(Simplify.light(cv[0], 0.5, 160))
			lights.append(Simplify.light(cv[0], 0.2, 40))
		# optional 4th entry: only in these colour zones of the planet (Verdis: jungle / savanna)
		kinds.append([kind, float(e[1]), tint, meshes, e[3] if e.size() > 3 else [], lights, tall])
		max_view = maxf(max_view, float(KINDS[kind][3]))
	n = clampi(int(round(w.radius * PI * 0.5 / CELL)), 6, 30)
	for f in 6:
		for i in n:
			for j in n:
				var d := _dir(f, (i + 0.5) / n, (j + 0.5) / n)
				centres.append(["%d|%d|%d" % [f, i, j], d * w.radius, f, i, j])


## Point on the unit sphere for cube face f and face coordinates a, b (0 .. 1)
func _dir(f: int, a: float, b: float) -> Vector3:
	var u := a * 2.0 - 1.0
	var v := b * 2.0 - 1.0
	match f:
		0: return Vector3(1, u, v).normalized()
		1: return Vector3(-1, u, v).normalized()
		2: return Vector3(u, 1, v).normalized()
		3: return Vector3(u, -1, v).normalized()
		4: return Vector3(u, v, 1).normalized()
	return Vector3(u, v, -1).normalized()


## (Dec 26) A patch that is worked out on another processor core: where everything stands, kind by kind
class Job:
	var key := ""
	var f := 0
	var i := 0
	var j := 0
	var node: Node3D
	var tr: SphereTerrain
	var out: Array = []           # [kind number, how many, their places, seed]
	var at := 0                   # so many kinds are standing already
	var done := false
	var stop := false
	var task := -1
	var near := -1                # is there a river or lake close by? (-1: not asked yet)
var jobs: Array[Job] = []
var minds: Array[SphereTerrain] = []
var work_us := 2000           # µs per frame for filling patches (measured, not counted) - the loading screen gives it more


func _process(delta: float) -> void:
	var _pt := Time.get_ticks_usec()
	_update_frame(delta)
	Prof.add("ground_layer", _pt)


func _update_frame(delta: float) -> void:
	if world == null:
		return
	_work()
	tick -= delta
	if tick > 0.0:
		return
	tick = 0.2
	var cam := world.viewer
	if cam.length() < 1.0:
		return
	# high above the ground (flying): less (or nothing) of this can be seen
	var alt := cam.length() - world.terrain.surface_radius(cam.normalized())
	var reach := (max_view + MARGIN) * maxf(world.detail_k, 0.6) - clampf(alt, 0.0, max_view + MARGIN)
	var want: Array = []
	for c: Array in centres:
		var key: String = c[0]
		var p: Vector3 = c[1]
		var dd := p.distance_to(cam)
		if loaded.has(key):
			if dd > reach + CELL + 8.0:
				(loaded[key] as Node3D).queue_free()
				loaded.erase(key)
		elif dd < reach + CELL * 0.7:
			want.append([dd, c])
	# the nearest patches first
	want.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	for w: Array in want:
		if jobs.size() >= 4:
			break
		var c2: Array = w[1]
		var node := Node3D.new()
		add_child(node)
		loaded[str(c2[0])] = node
		var jb := Job.new()
		jb.key = str(c2[0])
		jb.f = int(c2[2])
		jb.i = int(c2[3])
		jb.j = int(c2[4])
		jb.node = node
		jobs.append(jb)


## After a crater: the patches it touches are filled again (on the new ground)
func refresh(dir: Vector3, reach: float) -> void:
	var p := dir.normalized() * world.radius
	for c: Array in centres:
		var key: String = c[0]
		var cp: Vector3 = c[1]
		if loaded.has(key) and cp.distance_to(p) < CELL * 0.75 + reach:
			(loaded[key] as Node3D).queue_free()
			loaded.erase(key)
	tick = 0.0


## The patches are worked out by the workers; here their plants and stones only get their place in the picture,
## a few kinds at a time
func _work() -> void:
	var t0 := Time.get_ticks_usec()
	var loading := work_us > 5000
	var busy := 0
	for job in jobs:
		if job.task >= 0 and not job.done:
			busy += 1
	var q := 0
	while q < jobs.size():
		var job := jobs[q]
		if job.task < 0:
			if not is_instance_valid(job.node):
				jobs.remove_at(q)
				continue
			if busy < (4 if loading else 1):
				job.tr = minds.pop_back() if not minds.is_empty() else world.terrain.twin()
				job.task = WorkerThreadPool.add_task(_plant.bind(job), loading, "ground layer")
				busy += 1
			q += 1
			continue
		if not job.done:
			if not WorkerThreadPool.is_task_completed(job.task):
				q += 1
				continue
			WorkerThreadPool.wait_for_task_completion(job.task)
			job.done = true
			busy -= 1
			minds.append(job.tr)
		while is_instance_valid(job.node) and job.at < job.out.size() and Time.get_ticks_usec() - t0 < work_us:
			var o: Array = job.out[job.at]
			job.at += 1
			_show_kind(job, kinds[int(o[0])], int(o[1]), o[2], int(o[3]))
		if not is_instance_valid(job.node) or job.at >= job.out.size():
			jobs.remove_at(q)
			continue
		break


## Nobody plants any more when this returns (see TerrainLOD.hold): the patches under way start again
func hold() -> void:
	for job in jobs:
		job.stop = true
	for job in jobs:
		if job.task >= 0 and not job.done:
			WorkerThreadPool.wait_for_task_completion(job.task)
			minds.append(job.tr)
		if is_instance_valid(job.node):
			job.node.queue_free()
		loaded.erase(job.key)
	jobs.clear()
	tick = 0.0


func _exit_tree() -> void:
	hold()


## (on another core) One patch: a height grid (as fine as the terrain mesh, so nothing floats or sinks), then
## every kind
func _plant(job: Job) -> void:
	var hs := PackedFloat32Array()
	for gi in G:
		if job.stop:
			return
		for gj in G:
			hs.append(job.tr.height(_dir(job.f, (job.i + gi / float(G - 1)) / n, (job.j + gj / float(G - 1)) / n)))
	for ki in kinds.size():
		if job.stop:
			return
		_fill_kind(job, ki, hs, hash(job.tr.pid + job.key + str(ki)))


## Is there a river, stream, pool or lake in (or right next to) this patch? (Asked once per patch)
func _patch_near_water(job: Job) -> bool:
	if job.near < 0:
		job.near = 0
		for a in 5:
			for b in 5:
				var d := _dir(job.f, (job.i + a / 4.0) / n, (job.j + b / 4.0) / n)
				if job.tr.water_edge(d) < 6.0:
					job.near = 1
	return job.near > 0


## One kind of plant / stone in one patch
func _fill_kind(job: Job, ki: int, hs: PackedFloat32Array, seed_value: int) -> void:
	var tr := job.tr
	var f := job.f
	var i := job.i
	var j := job.j
	var k: Array = kinds[ki]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var g := G
	var wl := world.water_level
	var has_sea := str(world.biome["water"]) == "ocean"
	var lava := str(world.biome["water"]) == "lava"
	var cell_m := world.radius * PI * 0.5 / n
	var area := cell_m * cell_m
	var kind: String = k[0]
	var spec: Array = KINDS[kind]
	var where: String = spec[0]
	var want := int(area * float(k[1]) * (1.0 if spec[0] == "carpet" else COUNT_K))
	var list: Array = []
	var has_water := not tr.rivers.is_empty() or not tr.lakes.is_empty()
	var zones_k: Array = k[4]
	var rain_kind := zones_k.has("rain")
	if rain_kind:
		var pc := _dir(f, (i + 0.5) / n, (j + 0.5) / n)
		if tr.rain_r <= 0.0 or pc.angle_to(tr.rain_c) * world.radius > tr.rain_r * 1.4 + cell_m:
			return
	if where in ["bed", "bank", "pad", "lakebed"] and not (has_water and _patch_near_water(job)):
		return
	# the patch's own origin (its centre on the ground): visibility distance is measured from here
	var centre := _dir(f, (i + 0.5) / n, (j + 0.5) / n) * world.radius
	for s in want:
		var a := rng.randf()
		var b := rng.randf()
		# height and slope from the little grid
		var fx := a * (g - 1)
		var fy := b * (g - 1)
		var x0 := mini(int(fx), g - 2)
		var y0 := mini(int(fy), g - 2)
		var tx := fx - x0
		var ty := fy - y0
		var h00 := (hs[x0 * g + y0])
		var h10 := (hs[(x0 + 1) * g + y0])
		var h01 := (hs[x0 * g + y0 + 1])
		var h11 := (hs[(x0 + 1) * g + y0 + 1])
		var h := lerpf(lerpf(h00, h01, ty), lerpf(h10, h11, ty), tx)
		var step := cell_m / (g - 1)
		var slope := clampf(maxf(absf(h10 - h00), absf(h01 - h00)) / step, 0.0, 2.0)
		var d2 := _dir(f, (i + a) / n, (j + b) / n)
		var lift := 0.0                 # (floating things: from the ground up to the water level)
		var ok := true
		match where:
			"bed":
				ok = has_water and tr.river_surface(d2) > h + 0.04
			"bank":
				if has_water:
					var ed := tr.water_edge(d2)
					ok = ed > -0.3 and ed < 1.6 and slope < 0.9 and (not has_sea or h > wl + 0.1)
				else:
					ok = false
			"pad":
				var ws := tr.water_surface(d2) if has_water else -INF
				ok = ws > h + 0.3 and tr.river_flow(d2) == Vector3.ZERO
				lift = ws - h + 0.015 if ok else 0.0
			"lakebed":
				ok = has_water and tr.lake_surface(d2) > h + 0.6
			"land", "crack":
				ok = (not has_sea or h > wl + 0.15) and not (lava and h < wl + 0.4) and slope < 0.9
			"carpet":
				ok = (not has_sea or h > wl + 0.35) and slope < 1.1
			"rock":
				ok = (not has_sea or h > wl - 4.0) and not (lava and h < wl + 0.4)
			"shore":
				ok = has_sea and h > wl - 0.1 and h < wl + 1.4
			"water":
				ok = has_sea and h < wl - 0.25 and h > wl - 7.0
			"any":
				ok = (not has_sea or h > wl - 6.0) and not (lava and h < wl + 0.4)
		if not ok:
			continue
		var zl: Array = k[4]
		if rain_kind:
			if tr.rain_k(d2) + rng.randf_range(-0.25, 0.25) < 0.5:
				continue
		elif not zl.is_empty():
			# ragged borders: the zone is looked up a little off the real value
			var zi := int(tr.zone_f(d2) + rng.randf_range(-0.3, 0.3))
			if not zl.has(zi):
				continue
		# nothing of the land grows in rivers, pools or lakes (they have their own plants)
		if has_water and not (where in ["bed", "pad", "lakebed"]) and tr.water_surface(d2) > -INF:
			continue
		# natural clumps
		var nz := noise.get_noise_3dv(d2 * world.radius) * 0.5 + 0.5
		var keep := 1.0
		match where:
			"bed", "pad", "lakebed", "bank":
				keep = 0.25 + nz * 0.75
			"land", "shore", "water":
				keep = nz * (1.0 - clampf(slope * 1.2, 0.0, 0.85)) * 1.4 - 0.1
			"rock":
				# (Dec 25) they gather at the foot of slopes; none hangs on a steep face
				keep = ((1.0 - nz) * 0.7 + clampf(slope * 0.8, 0.0, 0.45)) * (1.0 - smoothstep(0.55, 0.9, slope))
			"crack":
				keep = clampf((slope - 0.15) * 2.5, 0.0, 1.0) * (0.4 + nz)
			"any":
				keep = (0.35 + nz * 0.65) * (1.0 - smoothstep(0.7, 1.05, slope))
			"carpet":
				keep = 1.0 - clampf((slope - 0.6) * 2.0, 0.0, 0.9)
		if rng.randf() > keep:
			continue
		var sz := rng.randf_range(float(spec[1]), float(spec[2])) * SIZE_K
		if where in ["water", "lakebed"] and not kind.ends_with("stones"):
			# (Dec 26: what grows in the water ends below its surface - in the shallows of Aquora weed as tall as
			# a man stood a metre out of the sea)
			var fit := ((wl if where == "water" else tr.lake_surface(d2)) - h - 0.10) / maxf(float(k[6]), 0.05)
			if fit < sz * 0.3:
				continue
			sz = minf(sz, fit)
		var bas := SphereTerrain.surface_basis(d2, rng.randf() * TAU).scaled(Vector3.ONE * sz)
		if slope > 0.12 and where in ["rock", "any", "crack", "shore", "bed"]:
			# (Dec 24: stones lie ON a slope, they don't stick out of it as level shelves)
			var r0 := world.radius
			var p0 := _dir(f, (i + float(x0) / (g - 1)) / n, (j + float(y0) / (g - 1)) / n) * (r0 + h00)
			var p1 := _dir(f, (i + float(x0 + 1) / (g - 1)) / n, (j + float(y0) / (g - 1)) / n) * (r0 + h10)
			var p2 := _dir(f, (i + float(x0) / (g - 1)) / n, (j + float(y0 + 1) / (g - 1)) / n) * (r0 + h01)
			var nm := (p1 - p0).cross(p2 - p0).normalized()
			if nm.dot(d2) < 0.0:
				nm = -nm
			var ax := d2.cross(nm)
			if ax.length() > 0.01:
				bas = Basis(ax.normalized(), minf(d2.angle_to(nm), 1.1)) * bas
		var pos := d2 * (world.radius + h + lift - float(spec[4]) * sz * 3.0)
		var col := Flora._shade(rng, 0.15)
		col *= world._cover_tint(d2)
		list.append([Transform3D(bas, pos - centre), col])
	if list.is_empty():
		return
	var buf := PackedFloat32Array()
	buf.resize(list.size() * 16)
	var w := 0
	for e2: Array in list:
		var x: Transform3D = e2[0]
		var c: Color = e2[1]
		var bs := x.basis
		for v: float in [bs.x.x, bs.y.x, bs.z.x, x.origin.x, bs.x.y, bs.y.y, bs.z.y, x.origin.y, bs.x.z, bs.y.z, bs.z.z, x.origin.z, c.r, c.g, c.b, c.a]:
			buf[w] = v
			w += 1
	job.out.append([ki, list.size(), buf, seed_value])


## Puts one kind of a finished patch into the picture. One of the 3 variants per patch: few draw calls, but no
## two neighbouring patches alike
func _show_kind(job: Job, k: Array, count: int, buf: PackedFloat32Array, seed_value: int) -> void:
	var spec: Array = KINDS[k[0]]
	var centre := _dir(job.f, (job.i + 0.5) / n, (job.j + 0.5) / n) * world.radius
	for lod in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = ((k[3] if lod == 0 else k[5]) as Array)[absi(seed_value) % 3]
		mm.instance_count = count
		mm.buffer = buf
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.position = centre
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_begin = 0.0 if lod == 0 else LIGHT_FROM
		mmi.visibility_range_end = LIGHT_FROM if lod == 0 else float(spec[3])
		job.node.add_child(mmi)
