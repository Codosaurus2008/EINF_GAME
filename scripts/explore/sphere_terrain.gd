class_name SphereTerrain
extends RefCounted
## The ground of a round planet: a height for every direction from the planet's centre,
## built as a "cube sphere" mesh (6 curved grids). The planet centre is at (0, 0, 0).
## Same planet id = same planet every visit.

const GRID := 144                # (old single mesh - the TerrainLOD chunks are used now)
## Planet size (final values, applied once): planets are 1.8x the radius in Biomes and the
## landscape features (hills, mountains, terraces, craters, lake levels) 1.5x larger, so the tiny
## explorer stands in a vast landscape with a far horizon.
const WORLD_SCALE := 0.72          # (Dec 21: smaller still - fluent frames first; was 0.85, 1.0, 1.25, 1.8)
const FEATURE_SCALE := 1.2           # (Dec 18: lower hills and mountains on the smaller planets - natural proportions; was 1.5)
## Craters smashed by meteors, per planet, for the whole session (and in the save):
## [direction, radius, depth, height at the impact, seed]
static var DEFORM := {}
## true while far-away stand-in pictures are made (no rivers needed for those)
static var skip_rivers := false

var pid := ""
var conf: Dictionary
var radius := 110.0
var water := -999.0              # water / ice / lava height above the radius (-999 = none)
var noise := FastNoiseLite.new()
var noise2 := FastNoiseLite.new()
var low := FastNoiseLite.new()
var zone_noise := FastNoiseLite.new()
var mount_mask := FastNoiseLite.new()    # where the mountain ranges are
var mount := FastNoiseLite.new()         # sharp ridges and valleys of the ranges
var micro := FastNoiseLite.new()         # small bumps and hollows (a few metres)
var groove := FastNoiseLite.new()        # erosion grooves / cracks
var rough := 0.2                         # how bumpy and eroded the ground is (per planet)
const ROUGH := {"pebble": 0.5, "glacia": 0.26, "mycelia": 0.34, "aquora": 0.28, "verdis": 0.3,
	"ferrum": 0.58, "voltara": 0.46, "solara": 0.38}
var outcrop := FastNoiseLite.new()       # where bare rock breaks through the ground
var medium := FastNoiseLite.new()        # rolling unevenness (10 - 20 m)
var coast := FastNoiseLite.new()         # ragged shorelines: coves, points, rocky edges
var zones: Array = []            # colour zones: [[low, high, steep], ...] (first = the planet's main colours)
var craters: Array = []          # [direction, radius in metres, depth]
var flat_dir := Vector3.UP       # landing place (kept flat)
# a deep, narrow valley (Mycelia): centre, across and along directions, size
var has_valley := false
var v_c := Vector3.UP
var v_a := Vector3.RIGHT
var v_b := Vector3.FORWARD
var v_len := 110.0
var v_width := 13.0
var v_depth := 20.0
var dune_axis := Vector3.RIGHT
## (Dec 18) Every planet has ONE refuge: the place that is safe from its deadly hazard - and you
## have to get there. Aquora: a rocky island across a deep channel (ride a capybara or a goose
## over, then climb its ledges); Mycelia / Verdis: a mesa with stepped rock ledges to jump up
## (high above the spore clouds / the monsoon flood); the others: a deep sheltered hollow behind
## a rim (out of the lightning, the blizzard, the meteors, the sandstorm, the embers).
## kind, distance from the landing place, radius, height (island / mesa) or depth (hollow), rim
const REFUGES := {
	"aquora": ["island", 62.0, 15.0, 13.0, 0.0],
	"mycelia": ["mesa", 58.0, 14.0, 13.0, 0.0],
	"verdis": ["mesa", 66.0, 15.0, 12.0, 0.0],
	"voltara": ["hollow", 56.0, 15.0, 9.0, 4.0],
	"glacia": ["hollow", 56.0, 15.0, 8.5, 4.0],
	"pebble": ["hollow", 50.0, 14.0, 9.0, 3.0],
	"solara": ["hollow", 56.0, 14.0, 9.0, 4.0],
	"ferrum": ["hollow", 56.0, 14.0, 8.5, 3.0],
}
## (Dec 26) How far the disasters reach: a height over the planet's zero level. On the first list
## everything ABOVE it is hit (blowing snow, ash, sand, storm cloud, meteors) - only the bottom of the deep
## hollow lies lower; on the second everything BELOW it drowns (spore fog, monsoon flood) - only the top of
## the mesa and the highest peaks look out. The hollow is dug as deep as this needs.
const STORM_OVER := {"pebble": -3.4, "glacia": -3.5, "ferrum": -2.0, "voltara": -0.6, "solara": -5.0}
const STORM_UNDER := {"mycelia": 9.5, "verdis": 10.0}
const HOLLOW_LOW := 3.0           # the bottom of the hollow is this much lower than the storm
var refuge: Array = []            # [kind, centre dir, radius, height, rim, base height at the centre]
var _refuge_off := false


func _init(planet_id: String, terrain_conf: Dictionary, planet_radius: float, water_level: float, landing_dir: Vector3) -> void:
	if _blank:
		return
	pid = planet_id
	# landscape features are scaled once here (heights up, frequencies down = bigger shapes)
	conf = terrain_conf.duplicate(true)
	var fs := FEATURE_SCALE
	for key: String in ["amp", "mountains", "terraces"]:
		if conf.has(key):
			conf[key] = float(conf[key]) * fs
	conf["freq"] = float(conf.get("freq", 0.015)) / fs
	meadow = Meadow.Field.new(planet_id)
	radius = planet_radius
	water = water_level
	flat_dir = landing_dir.normalized()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(pid)
	noise.seed = rng.randi()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED if bool(conf.get("ridged", false)) else FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 5
	noise.frequency = float(conf.get("freq", 0.015))
	noise2.seed = rng.randi()
	noise2.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise2.frequency = 0.05
	low.seed = rng.randi()
	low.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	low.frequency = 0.011 / FEATURE_SCALE
	low.fractal_octaves = 2
	dune_axis = Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
	mount_mask.seed = rng.randi()
	mount_mask.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	mount_mask.frequency = 0.0075 / FEATURE_SCALE
	mount_mask.fractal_octaves = 2
	mount.seed = rng.randi()
	mount.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	mount.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	mount.fractal_octaves = 4
	mount.frequency = 0.028 / FEATURE_SCALE
	zone_noise.seed = rng.randi()
	zone_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	zone_noise.frequency = 0.016 / FEATURE_SCALE
	zone_noise.fractal_octaves = 2
	rough = float(conf.get("rough", ROUGH.get(planet_id, 0.2)))
	micro.seed = rng.randi()
	micro.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	micro.frequency = 0.28
	micro.fractal_octaves = 2
	groove.seed = rng.randi()
	groove.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	groove.frequency = 0.05
	groove.fractal_octaves = 2
	outcrop.seed = rng.randi()
	outcrop.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	outcrop.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	outcrop.fractal_octaves = 3
	outcrop.frequency = 0.045
	medium.seed = rng.randi()
	medium.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	medium.fractal_octaves = 2
	medium.frequency = 0.07
	coast.seed = rng.randi()
	coast.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	coast.fractal_octaves = 3
	coast.frequency = 0.09
	if conf.has("valley"):
		var vc: Dictionary = conf["valley"]
		has_valley = true
		v_len = float(vc.get("len", 110.0))
		v_width = float(vc.get("width", 13.0))
		v_depth = float(vc.get("depth", 20.0))
		var axis := flat_dir.cross(Vector3(0.3, 0.1, 1.0).normalized()).normalized()
		v_c = flat_dir.rotated(axis, float(vc.get("dist", 48.0)) / radius).normalized()
		var away := v_c - flat_dir
		v_a = (away - v_c * away.dot(v_c)).normalized()
		v_b = v_c.cross(v_a).normalized()
	if conf.has("rainforest"):
		# one region of very dense, misty rainforest (Verdis), not far from the landing place
		var rf: Dictionary = conf["rainforest"]
		var rax := flat_dir.cross(Vector3(-0.6, 0.2, 0.8).normalized()).normalized()
		rain_c = flat_dir.rotated(rax, float(rf.get("dist", 100.0)) / radius).normalized()
		rain_r = float(rf.get("r", 80.0))
	zones = [[conf.get("low", Color.GRAY), conf.get("high", Color.WHITE), conf.get("steep", Color.DIM_GRAY)]]
	for z in conf.get("zones", []):
		zones.append(z)
	for i in int(conf.get("craters", 0)) * 2:
		var d := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
		if d.angle_to(flat_dir) * radius < 30.0:
			continue
		var r := rng.randf_range(5.0, 18.0) * FEATURE_SCALE
		craters.append([d, r, r * rng.randf_range(0.25, 0.4)])
	# craters made earlier in this session / saved
	if not DEFORM.has(pid):
		DEFORM[pid] = Game.craters(pid)
	deform = DEFORM[pid]
	DEFORM[pid] = deform
	for ci in deform.size():
		_crater_index(ci)
	_place_refuge()
	# rivers (traced downhill over the finished landscape, then carved into it)
	_trace_rivers()


## (Dec 26) A second mind for the same ground: it knows the same mountains, rivers and craters (the very same
## lists), but has its own scratch paper (which water is near, how grown over it is here). With it another
## processor core can work out heights and colours while the game goes on with this one. The lists must not
## change meanwhile: see TerrainLOD.hold().
static var _blank := false
var twins: Array = []
func twin() -> SphereTerrain:
	_landing_height()
	_blank = true
	var w := SphereTerrain.new("", {}, 0.0, 0.0, Vector3.UP)
	_blank = false
	for e: Dictionary in (get_script() as Script).get_script_property_list():
		var k := str(e["name"])
		if int(e["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE and k not in ["q1", "q2", "_aw", "_al", "_crater_wet", "twins", "_blank", "DEFORM", "skip_rivers"]:
			w.set(k, get(k))
	twins.append(w)
	return w


## Height of the ground above the planet radius in a direction (metres): the landscape minus
## whatever the craters have taken away (never more ground, see _carve)
func height(dir: Vector3) -> float:
	if deform.is_empty():
		return base_height(dir)
	return base_height(dir) - _carve(dir)


## The landscape without the craters
func base_height(dir: Vector3) -> float:
	var p := dir * radius
	var amp := float(conf.get("amp", 8.0))
	var h := noise.get_noise_3dv(p) * amp
	if bool(conf.get("ridged", false)):
		h = (noise.get_noise_3dv(p) * 0.5 + 0.1) * amp * 1.4
	if bool(conf.get("island", false)):
		# continents and islands in the ocean
		h = low.get_noise_3dv(p) * 22.0 * FEATURE_SCALE - 1.5 - float(conf.get("sea_bias", 0.0)) + noise.get_noise_3dv(p) * amp * 0.45
		var land_k := float(conf.get("land_k", 1.0))
		if h > 0.0 and land_k < 1.0:
			h *= land_k                      # (flat land: the islands only rise a few metres)
		if conf.has("home_island"):
			# the landing place always lies on a flat island (even in a sea with little land)
			var isl := 1.0 - smoothstep(30.0, 110.0, dir.angle_to(flat_dir) * radius)
			if isl > 0.0:
				h = maxf(h, lerpf(-2.5, minf(1.2, float(conf.get("landing_above", 1.2))), isl))
	if bool(conf.get("dunes", false)):
		h += sin(dir.dot(dune_axis) * radius * 0.08 / FEATURE_SCALE + noise2.get_noise_3dv(p * 0.4) * 4.0) * 2.2 * FEATURE_SCALE
	for c: Array in craters:
		var cd: Vector3 = c[0]
		var d := dir.angle_to(cd) * radius / float(c[1])
		if d < 1.0:
			h -= float(c[2]) * (1.0 - d * d)
		elif d < 1.7:
			var k := 1.0 - (d - 1.0) / 0.7
			h += float(c[2]) * 0.4 * k * k
	# mountain ranges: long ridged chains in some regions, valleys between them
	var mh := float(conf.get("mountains", 0.0))
	if mh > 0.0:
		var m := smoothstep(0.05, 0.45, mount_mask.get_noise_3dv(p))
		if m > 0.0:
			var r := mount.get_noise_3dv(p) * 0.5 + 0.5
			var land := 1.0 if water < -900.0 else smoothstep(water - 1.0, water + 4.0, h)
			h += r * r * mh * m * land
	# wide flat plains in some colour zones (Verdis savanna): the land only rolls gently there
	if conf.has("flat_zones"):
		var fk := flat_k(dir)
		if fk > 0.0:
			h = lerpf(h, h * 0.18 + 0.4, fk)
	# terraces / mesas: layered rock that breaks into cliffs (Ferrum, Solara ...)
	var tz := float(conf.get("terraces", 0.0))
	if tz > 0.0 and h > 1.0:
		var f := h / tz
		var stepped := (floorf(f) + smoothstep(0.3, 0.7, f - floorf(f))) * tz
		h = lerpf(h, stepped, 0.75)
	if has_valley:
		h = _valley(dir, p, h)
	h += noise2.get_noise_3dv(p) * 0.35
	# surface detail: little bumps everywhere, and erosion grooves (narrow channels that
	# run down the land like dried rivulets / cracks) - stronger on rocky planets
	if rough > 0.0:
		h += micro.get_noise_3dv(p) * rough * 0.7
		var gv := absf(groove.get_noise_3dv(p + Vector3(0.0, micro.get_noise_3dv(p * 0.3) * 6.0, 0.0)))
		var gk := 1.0 - smoothstep(0.0, 0.12, gv)
		h -= gk * gk * rough * 0.7
		# rolling unevenness, and rocky outcrops: ledges of bare rock with steep edges
		h += medium.get_noise_3dv(p) * rough * 1.8
		var ok := _outcrop_k(p)
		if ok > 0.0:
			h += ok * rough * 5.0
		# ragged coasts: coves, points and rocky edges instead of smooth contour lines
		if water > -900.0:
			var dw := absf(h - water)
			if dw < 4.0:
				# (on flat island worlds the coast stays low too: smaller bumps)
				var ck := clampf(float(conf.get("land_k", 1.0)) * 3.0, 0.3, 1.0)
				h += coast.get_noise_3dv(p) * 1.3 * ck * (1.0 - dw / 4.0)
	if not refuge.is_empty() and not _refuge_off:
		h = _refuge_h(dir, h)
	# the landing place stays flat (and dry)
	var fd := dir.angle_to(flat_dir) * radius
	if fd < 14.0:
		var target := maxf(_landing_height(), water + float(conf.get("landing_above", 1.6))) if water > -900.0 else _landing_height()
		h = lerpf(target, h, smoothstep(6.0, 14.0, fd))
	if not lakes.is_empty() or not rivers.is_empty():
		h = _water_carve(p, h)
	# rocky reefs and boulders on the sandy sea floor
	if bool(conf.get("island", false)) and h < water - 0.6:
		var rk2 := _sea_rock_k(p)
		if rk2 > 0.0:
			h += rk2 * (1.0 + micro.get_noise_3dv(p * 2.0) * 0.6) * 1.3 * smoothstep(water - 0.6, water - 2.5, h)
	return h


## Chooses the refuge's place: at its distance from the landing place, in the direction where it
## fits best (Aquora: out in the sea; elsewhere: on fairly level, dry ground)
func _place_refuge() -> void:
	if not REFUGES.has(pid):
		return
	var rf: Array = REFUGES[pid]
	var dist := float(rf[1])
	var best := Vector3.ZERO
	var best_s := -INF
	_refuge_off = true
	var ref := Vector3.UP if absf(flat_dir.y) < 0.9 else Vector3.RIGHT
	var ax0 := flat_dir.cross(ref).normalized()
	for i in 12:
		var ax := ax0.rotated(flat_dir, i * TAU / 12.0)
		var c := flat_dir.rotated(ax, dist / radius).normalized()
		var h := base_height(c)
		var sc := 0.0
		if str(rf[0]) == "island":
			sc = water - h                       # the deeper the sea there, the better
		else:
			var h2 := base_height(c.rotated(ax, 8.0 / radius))
			sc = -absf(h - h2) - (20.0 if water > -900.0 and h < water + 2.0 else 0.0)
			if str(rf[0]) == "hollow":
				sc -= maxf(0.0, h) * 0.3          # (rather on low ground: the way down is long enough)
		if sc > best_s:
			best_s = sc
			best = c
	var h0 := base_height(best)
	_refuge_off = false
	var rr := float(rf[2])
	var hh := float(rf[3])
	if str(rf[0]) == "hollow":
		hh = maxf(hh, h0 - float(STORM_OVER.get(pid, 0.0)) + HOLLOW_LOW)
		rr = maxf(rr, hh / 0.66)              # (never steeper than you can climb out of)
	refuge = [str(rf[0]), best, rr, hh, float(rf[4]), h0]


## Down in the hollow: no ice and no lava reaches in there, even where it is deeper than they are
func in_hollow(dir: Vector3) -> bool:
	return not refuge.is_empty() and str(refuge[0]) == "hollow" and dir.normalized().angle_to(refuge[1]) * radius < float(refuge[2]) * 0.92


## The refuge's shape added to the landscape
func _refuge_h(dir: Vector3, h: float) -> float:
	var c: Vector3 = refuge[1]
	var r := float(refuge[2])
	var d := dir.angle_to(c) * radius / r
	if d > 3.0:
		return h
	var kind: String = refuge[0]
	var hh := float(refuge[3])
	if kind == "island" or kind == "mesa":
		# a flat top (d < 0.5) and stepped rock ledges down the sides, ~2 m each (jump up them)
		var x := 1.0 - smoothstep(0.5, 1.25, d)
		var steps := 6.0
		var f := x * steps
		var stepped := (floorf(f) + smoothstep(0.8, 1.0, f - floorf(f))) / steps
		var base := water if kind == "island" else float(refuge[5])
		var top := base + hh * stepped
		if kind == "island":
			# a shallow rocky shelf around it (you can get off your animal there), and a deep
			# channel all round further out: no walking across
			if d < 1.25:
				return maxf(h, top) if top > water - 0.3 else maxf(h, water - 0.35)
			if d < 1.6:
				return water - 0.35
			if d < 2.6:
				var ch := smoothstep(1.6, 1.85, d) * (1.0 - smoothstep(2.35, 2.6, d))
				return lerpf(h, minf(h, water - 4.5), ch)
			return h
		return maxf(h, lerpf(h, top, 1.0 - smoothstep(1.2, 1.45, d))) if d < 1.45 else h
	# a hollow: a bowl hhm deep, a raised rim around it
	var h0 := float(refuge[5])
	var rim := float(refuge[4])
	var rim_t := 0.0
	if d > 0.8 and d < 1.6:
		var rk := clampf(1.0 - absf(d - 1.15) / (0.35 if d < 1.15 else 0.45), 0.0, 1.0)
		rim_t = rim * rk * rk * (3.0 - 2.0 * rk)
	if d < 1.0:
		var bowl := h0 - hh * pow(1.0 - d * d, 0.8)
		return lerpf(h, bowl, 1.0 - smoothstep(0.75, 1.0, d)) + rim_t
	return h + rim_t


## The refuge's centre on the ground (for the navigator); ZERO when the planet has none
func refuge_point() -> Vector3:
	if refuge.is_empty():
		return Vector3.ZERO
	var c: Vector3 = refuge[1]
	return c * (radius + height(c))


## Where rock comes through the sand of the sea floor (0 = sand, 1 = rock)
func _sea_rock_k(p: Vector3) -> float:
	return smoothstep(0.18, 0.42, noise2.get_noise_3dv(p * 0.35))


# ================================================================== craters (real deformation)
## STRICTLY SUBTRACTIVE: a crater is a depth of ground REMOVED from whatever surface is there
## (the natural landscape and earlier craters). The removed depth is >= 0 at every point, so a
## crater can only lower the ground, never raise it: no rim, no regenerated surface, no fixed
## floor height (a floor height cut steps into slopes and dug odd pits when the landscape under
## a saved crater changed). It is 0 at the ragged edge and grows smoothly to the full depth in
## the middle, so there is no step where the crater meets untouched ground. Craters overlap by
## adding their depths; none is ever removed (that would make the ground grow back). This is
## the one crater function for every planet. Format: [dir, radius, depth, (height then), seed]
var deform: Array = []           # see DEFORM
var _crater_t1: Array = []       # per crater: two axes across it (for the ragged outline)
var _crater_t2: Array = []
var _crater_cells := {}          # grid cell -> indices of the craters that reach into it
const CRATER_CELL := 12.0
const MAX_CUT := 40.0            # (the most ground all craters together take away at one point)


func _ckey(p: Vector3) -> Vector3i:
	return Vector3i(floori(p.x / CRATER_CELL), floori(p.y / CRATER_CELL), floori(p.z / CRATER_CELL))


## Axes and grid cells of crater ci (the cells around everything it can reach)
func _crater_index(ci: int) -> void:
	var c: Array = deform[ci]
	var d: Vector3 = c[0]
	var t1 := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
	_crater_t1.append(t1)
	_crater_t2.append(d.cross(t1))
	var ext := float(c[1]) * 1.3 + 0.5
	var cp := d * radius
	var lo := _ckey(cp - Vector3.ONE * ext)
	var hi := _ckey(cp + Vector3.ONE * ext)
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1):
				var key := Vector3i(x, y, z)
				if not _crater_cells.has(key):
					_crater_cells[key] = []
				var lst: Array = _crater_cells[key]
				lst.append(ci)


## Blasts a crater into the ground at dir: radius r, depth in the middle (both > 0).
## The height function itself changes, so walking, the capsule, animals and the mesh all see it.
func add_crater(dir: Vector3, r: float, depth: float) -> Array:
	var d := dir.normalized()
	var c: Array = [d, maxf(r, 0.3), maxf(depth, 0.0), height(d), randf() * 100.0]
	deform.append(c)
	_crater_index(deform.size() - 1)
	_crater_wet.clear()          # (a new crater can open an older one to the sea)
	for w: SphereTerrain in twins:
		w._crater_wet.clear()
	return c


## Sea water reaches dir: the natural sea, or a crater that opens to the sea. A crater dug
## below sea level inland stays dry - water does not appear out of nowhere inside the ground;
## only a flood (FloodSim) can pour into it.
func is_sea(dir: Vector3, h := INF) -> bool:
	if water < -900.0:
		return false
	var d := dir.normalized()
	if h == INF:
		h = height(d)
	if h >= water:
		return false
	if deform.is_empty() or _carve(d) <= 0.0:
		return true
	if base_height(d) < water:
		return true
	for ci: int in _crater_cells.get(_ckey(d * radius), []):
		var c: Array = deform[ci]
		var cdir: Vector3 = c[0]
		if d.angle_to(cdir) * radius < float(c[1]) * 1.25 and _crater_open(ci):
			return true
	return false


## Ground inside a crater that the sea can't reach (it must not look like sea floor or beach)
func dry_hollow(dir: Vector3, h: float) -> bool:
	if deform.is_empty() or water < -900.0 or h > water + 1.6:
		return false
	var d := dir.normalized()
	if _carve(d) <= 0.0 or base_height(d) < water:
		return false
	return not is_sea(d, minf(h, water - 0.01))


## Depth of sea water at dir (negative on land and in dry hollows below sea level)
func sea_depth(dir: Vector3) -> float:
	var d := dir.normalized()
	var h := height(d)
	if h < water and not is_sea(d, h):
		return -3.0
	return water - h


var _crater_wet := {}
## Does crater ci open to the sea? (its rim reaches natural sea floor somewhere)
func _crater_open(ci: int) -> bool:
	if _crater_wet.has(ci):
		return bool(_crater_wet[ci])
	var c: Array = deform[ci]
	var cd: Vector3 = c[0]
	var t1: Vector3 = _crater_t1[ci]
	var t2: Vector3 = _crater_t2[ci]
	var open := false
	for k in 16:
		var a := TAU * k / 16.0
		for rk: float in [0.9, 1.25]:
			var q := cd.rotated((t1 * cos(a) + t2 * sin(a)).cross(cd).normalized(), float(c[1]) * rk / radius)
			if base_height(q) < water:
				open = true
				break
		if open:
			break
	_crater_wet[ci] = open
	return open


## How much ground the craters take away at dir (metres, always >= 0)
func _carve(dir: Vector3) -> float:
	var key := _ckey(dir * radius)
	if not _crater_cells.has(key):
		return 0.0
	var lst: Array = _crater_cells[key]
	var cut := 0.0
	for ci: int in lst:
		var c: Array = deform[ci]
		var cd: Vector3 = c[0]
		var r := float(c[1])
		var cosd := dir.dot(cd)
		if cosd < cos(r * 1.25 / radius):
			continue
		var dist := acos(clampf(cosd, -1.0, 1.0)) * radius
		var t1: Vector3 = _crater_t1[ci]
		var t2: Vector3 = _crater_t2[ci]
		var ang := atan2(dir.dot(t2), dir.dot(t1))
		var sd := float(c[4])
		# ragged outline (0.77 .. 1.23 x the radius, never a perfect circle)
		var rr := r * (1.0 + 0.12 * sin(ang * 3.0 + sd) + 0.07 * sin(ang * 7.0 + sd * 2.3) + 0.04 * sin(ang * 13.0 + sd * 0.7))
		var k := dist / rr
		if k >= 1.0:
			continue
		# bowl: full depth in the middle, steeper walls, 0 at the edge
		var b := 1.0 - k * k
		var prof := b * (0.55 + 0.45 * b)
		# a rough, rubbly floor and an uneven depth around the bowl (all factors positive)
		var rubble := 0.5 + 0.5 * micro.get_noise_3dv(dir * radius * 3.0)
		cut += maxf(float(c[2]) * prof * (0.88 + 0.12 * sin(ang * 5.0 + sd)) * (0.9 + 0.2 * rubble), 0.0)
	return clampf(cut, 0.0, MAX_CUT)


## How much bare rock breaks through here (0 none .. 1 a rock ledge); stepped, so ledges
## have edges instead of soft humps
func _outcrop_k(p: Vector3) -> float:
	var oc := outcrop.get_noise_3dv(p)
	if oc < 0.42:
		return 0.0
	var e := (oc - 0.42) / 0.58
	var step := floorf(e * 3.0) / 3.0
	return lerpf(e, step + smoothstep(0.0, 0.25, e * 3.0 - floorf(e * 3.0)) / 3.0, 0.6) * e


## 0 outside any crater, up to 1 in the middle (for freshly exposed rock colours)
func crater_k(dir: Vector3) -> float:
	var best := 0.0
	for ci: int in _crater_cells.get(_ckey(dir * radius), []):
		var c: Array = deform[ci]
		var cd: Vector3 = c[0]
		var r := float(c[1]) * 1.25
		var cosd := dir.dot(cd)
		if cosd < cos(r / radius):
			continue
		best = maxf(best, 1.0 - acos(clampf(cosd, -1.0, 1.0)) * radius / r)
	return best


# ================================================================== rivers and streams
## [rivers, liquid, small streams, lakes] per planet: water on the wet planets, lava on Ferrum.
## Streams are narrow and shallow with a weak current and a stony bed; lakes are deep enough to
## swim and dive in (the little pools at the end of some rivers are not).
## (Dec 26: rebuilt. A river used to wander on for half a kilometre, over its own bed and those of
## others: several sheets of water hung over each other. Now every river runs down to a lake, the sea, a
## bigger river or a pool of its own, smoothly curved, and at every place there is exactly ONE water
## level - _water_q works it out for the ground, the picture, the current and whoever wades in it.)
const RIVERS := {"aquora": [7, "water", 9, 2], "verdis": [5, "water", 8, 5], "ferrum": [4, "lava", 0, 0], "glacia": [3, "water", 5, 0],
	"mycelia": [4, "water", 7, 2]}
var lakes: Array = []            # {c: centre direction, r: radius (m), surf: water height, depth}
const LAKE_DEPTH := 3.4
const RIVER_CELL := 8.0
const POOL_DEPTH := 0.55
const LAKE_ID := 1000            # bodies of water: 0.. = rivers (with their pool), 1000.. = lakes
var rivers: Array = []           # {pts: dirs, surf: water surface heights, w: half widths, along: metres, liquid, pool}
var river_hash := {}             # cell -> [[river, segment], ...]  (segment -1: the pool at its end)
var river_liquid := "water"
var _pt_map := {}                # (while tracing) 4 m cell -> [river, point]


func _rkey(p: Vector3) -> Vector3i:
	return Vector3i(floori(p.x / RIVER_CELL), floori(p.y / RIVER_CELL), floori(p.z / RIVER_CELL))


func _pkey(p: Vector3) -> Vector3i:
	return Vector3i(floori(p.x * 0.25), floori(p.y * 0.25), floori(p.z * 0.25))


## Follows the land downhill from high places to the sea (or into a pool), then carves the bed.
## The water surface only ever goes down, so the water always flows; where the land drops
## suddenly (cliffs, terraces) the river falls as a waterfall.
func _trace_rivers() -> void:
	if skip_rivers or not RIVERS.has(pid):
		return
	var cfg: Array = RIVERS[pid]
	river_liquid = str(cfg[1])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(pid) + 1717
	_make_lakes(rng, int(cfg[3]) if cfg.size() > 3 else 0)
	var n_rivers := int(cfg[0])
	var n_streams := int(cfg[2]) if cfg.size() > 2 else 0
	var tries := 0
	_pt_map.clear()
	var found: Array = []        # (the hash stays empty while tracing: the land is still untouched)
	while found.size() < n_rivers + n_streams and tries < 900:
		tries += 1
		var d := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		if d.angle_to(flat_dir) * radius < 40.0:
			continue
		if has_valley and absf(valley_coords(d).y) < v_len * 0.6 + 25.0 and absf(valley_coords(d).x) < 40.0:
			continue
		var stream := found.size() >= n_rivers
		var h := height(d)
		var high := (water + 5.0) if water > -900.0 else float(conf.get("amp", 8.0)) * 0.35
		if stream:
			high = (water + 2.5) if water > -900.0 else float(conf.get("amp", 8.0)) * 0.1
		if h < high or slope(d) > 0.5 or lake_surface(d) > -INF or _met(d * radius, 9.0, found).size() > 0:
			continue
		var riv := _trace_one(d, rng, stream, found)
		if riv.is_empty():
			continue
		riv["stream"] = stream
		var ps: Array = riv["pts"]
		for k in ps.size():
			var key0 := _pkey((ps[k] as Vector3) * radius)
			if not _pt_map.has(key0):
				_pt_map[key0] = [found.size(), k]
		found.append(riv)
	_pt_map.clear()
	rivers = found
	# spatial hash: which river segments are near each 8 m cell
	for ri in rivers.size():
		var rv: Dictionary = rivers[ri]
		var pts: Array = rv["pts"]
		var ws: Array = rv["w"]
		for si in pts.size() - 1:
			var a: Vector3 = pts[si] * radius
			var b: Vector3 = pts[si + 1] * radius
			_hash_box(a.min(b), a.max(b), float(ws[si + 1]) + float(ws[ws.size() - 1]) + 3.2, [ri, si])
		if bool(rv["pool"]):
			var e: Vector3 = pts[pts.size() - 1] * radius
			_hash_box(e, e, float(rv["pool_r"]) + float(ws[ws.size() - 1]) + 3.2, [ri, -1])


func _hash_box(lo0: Vector3, hi0: Vector3, reach: float, what: Array) -> void:
	var lo := _rkey(lo0 - Vector3.ONE * reach)
	var hi := _rkey(hi0 + Vector3.ONE * reach)
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1):
				var key := Vector3i(x, y, z)
				if not river_hash.has(key):
					river_hash[key] = []
				(river_hash[key] as Array).append(what)


## (while tracing) The point of an earlier river closest to p, within `reach` metres: [river, point]
func _met(p: Vector3, reach: float, found: Array) -> Array:
	var best := []
	var bd := reach
	var c := _pkey(p)
	var n := ceili(reach * 0.25)
	for x in range(-n, n + 1):
		for y in range(-n, n + 1):
			for z in range(-n, n + 1):
				var e: Array = _pt_map.get(c + Vector3i(x, y, z), [])
				if e.is_empty():
					continue
				var o: Vector3 = ((found[int(e[0])] as Dictionary)["pts"] as Array)[int(e[1])]
				var d := p.distance_to(o * radius)
				if d < bd:
					bd = d
					best = e
	return best


func _trace_one(start: Vector3, rng: RandomNumberGenerator, stream: bool, found: Array) -> Dictionary:
	var step := 2.0
	var max_w := 1.0 if stream else 3.3
	var d := start
	var flow := Vector3.ZERO
	var pts: Array = [d]
	var h := height(d)
	var low := h
	var stuck := 0
	var pool := true
	var base := -INF             # the level of the water it runs into
	for i in (70 if stream else 115):
		var b := surface_basis(d, 0.0)
		var best := Vector3.ZERO
		var best_s := INF
		var best_h := 0.0
		for k in 16:
			var a := k * TAU / 16.0
			var dirv := b.x * cos(a) + b.z * sin(a)
			var turn := 1.0 if flow == Vector3.ZERO else dirv.dot(flow)
			if turn < 0.5:
				continue                       # rivers don't turn sharply
			var nd := (d + dirv * step / radius).normalized()
			var nh := height(nd)
			var sc := nh + (1.0 - turn) * 0.45 + rng.randf() * 0.04
			if sc < best_s:
				best_s = sc
				best_h = nh
				best = nd
		if best == Vector3.ZERO:
			break
		flow = (best - d).normalized()
		d = best
		if d.angle_to(flat_dir) * radius < 20.0:
			return {}                          # never through the landing place
		if not refuge.is_empty() and d.angle_to(refuge[1]) * radius < float(refuge[2]) * 1.7:
			return {}                          # nor through the refuge
		h = best_h
		stuck = stuck + 1 if h > low + 0.02 else 0
		low = minf(low, h)
		if stuck > (6 if stream else 12) or h > low + (0.9 if stream else 1.25):
			for q in mini(stuck, pts.size() - 2):
				pts.pop_back()                 # a basin: the river ends in a pool at its lowest place
			break
		# its own bed again: it ends here
		var again := false
		for q in range(0, pts.size() - 9):
			if (pts[q] as Vector3).distance_to(d) * radius < 7.0:
				again = true
				break
		if again:
			break
		pts.append(d)
		if water > -900.0 and h < water - 0.6:
			pool = false                       # the sea
			base = water - 0.35
			break
		var ls := lake_surface(d)
		if ls > -INF:
			pool = false                       # it flows into a lake
			base = ls
			break
		var m := _met(d * radius, 5.0, found)
		if not m.is_empty():
			var o: Dictionary = found[int(m[0])]
			pts.append((o["pts"] as Array)[int(m[1])])
			pool = false                       # it flows into another river
			base = float((o["surf"] as Array)[int(m[1])])
			break
	if pts.size() < (12 if stream else 24):
		return {}
	# soft curves instead of corners
	for it in 5:
		var was := pts.duplicate()
		for i in range(1, pts.size() - 1):
			pts[i] = ((was[i - 1] as Vector3) + (was[i] as Vector3) * 2.0 + (was[i + 1] as Vector3)).normalized()
	# the water only goes down; where it would have to cut deep into rising land, it ends in a pool
	var surfs: Array = []
	var ws: Array = []
	var along: Array = []
	var s := INF
	for i in pts.size():
		var hi := height(pts[i])
		s = minf(s - 0.012, hi - 0.25)
		if hi - s > 1.5 and i > (10 if stream else 20) and base == -INF:
			pts = pts.slice(0, i)
			break
		surfs.append(s)
		ws.append(minf((0.45 + i * 0.016) if stream else (0.7 + i * 0.045), max_w))
		along.append(0.0 if i == 0 else float(along[i - 1]) + (pts[i] as Vector3).distance_to(pts[i - 1]) * radius)
	if base > -INF:
		if float(surfs[0]) < base + 0.3:
			return {}
		for i in surfs.size():
			surfs[i] = maxf(float(surfs[i]), base + 0.004 * (surfs.size() - 1 - i))
	return {"pts": pts, "surf": surfs, "w": ws, "along": along, "liquid": river_liquid, "pool": pool,
		"pool_r": (2.6 if stream else 4.5) + rng.randf() * 2.5}


# ================================================================== lakes
## Lakes: round basins in fairly flat, low places, deep enough to swim (up to LAKE_DEPTH). The
## water level is just under the lowest point of the land around, so the lake never spills.
func _make_lakes(rng: RandomNumberGenerator, count: int) -> void:
	var tries := 0
	while lakes.size() < count and tries < 400:
		tries += 1
		var d := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		var r := rng.randf_range(11.0, 19.0)
		if d.angle_to(flat_dir) * radius < 32.0 + r:
			continue
		if not refuge.is_empty() and d.angle_to(refuge[1]) * radius < float(refuge[2]) * 1.6 + r + 4.0:
			continue
		if has_valley and absf(valley_coords(d).y) < v_len * 0.6 + 30.0 and absf(valley_coords(d).x) < 45.0:
			continue
		var h := height(d)
		if water > -900.0 and h < water + 3.0:
			continue
		if slope(d) > 0.18:
			continue
		var clash := false
		for lk: Dictionary in lakes:
			if d.angle_to(lk["c"]) * radius < r + float(lk["r"]) + 25.0:
				clash = true
		if clash:
			continue
		# the rim: the lowest ground in a ring around the lake sets the water level
		var b := surface_basis(d, 0.0)
		var lowest := INF
		var highest := -INF
		for k in 20:
			var a := TAU * k / 20.0
			var q := (d * radius + (b.x * cos(a) + b.z * sin(a)) * (r + 2.5)).normalized()
			var hq := height(q)
			lowest = minf(lowest, hq)
			highest = maxf(highest, hq)
		if highest - lowest > 5.0:
			continue                           # too steep around: it would be a wall on one side
		lakes.append({"c": d, "r": r, "surf": lowest - 0.3, "depth": LAKE_DEPTH * rng.randf_range(0.8, 1.1), "seed": rng.randf() * TAU})


# ---- one answer for everybody: the nearest body of water and the next one beside it
class Wet:
	var id := -1                 # river, or 1000 + lake
	var e := INF                 # how far outside its edge (m; < 0 = in the water)
	var w := 1.0                 # half width / radius
	var lvl := 0.0               # height of the water
	var deep := 0.0              # depth in the middle
	var drop := 0.0              # how steeply it runs (m per m)
	var along := 0.0             # metres from the spring
	var side := 0.0              # metres to the right of the middle
	var tang := Vector3.ZERO     # which way it runs
	var bank := 3.0              # how wide the slope down to it is

var _aw := {}
var _al := {}
var q1 := Wet.new()
var q2 := Wet.new()
var q_lvl := 0.0                 # the water level here (both together, without a step between them)


## Shore of a lake: no perfect circle
func lake_edge(lk: Dictionary, d: Vector3) -> float:
	var c: Vector3 = lk["c"]
	var r := float(lk["r"])
	var dist := acos(clampf(d.dot(c), -1.0, 1.0)) * radius
	if dist > r * 1.2 + 8.0:
		return INF
	var b := surface_basis(c, 0.0)
	var a := atan2(d.dot(b.z), d.dot(b.x)) + float(lk.get("seed", 0.0))
	return dist - r * (0.93 + 0.055 * sin(a * 2.0) + 0.045 * sin(a * 3.0 + 1.7) + 0.02 * sin(a * 7.0 + 0.6))


## Finds them for a point p on the planet's zero sphere. False: no water within a few metres
func _water_q(p: Vector3) -> bool:
	q1.e = INF
	q2.e = INF
	q1.id = -1
	q2.id = -1
	if not lakes.is_empty():
		var d := p / radius
		for li in lakes.size():
			var lk: Dictionary = lakes[li]
			if d.dot(lk["c"]) < 0.9:
				continue
			var le := lake_edge(lk, d)
			if le < 6.0:
				var q := _slot(LAKE_ID + li, le)
				if q != null:
					q.w = float(lk["r"])
					q.lvl = float(lk["surf"])
					q.deep = float(lk["depth"])
					q.drop = 0.0
					var c: Vector3 = lk["c"]
					var b := surface_basis(c, 0.0)
					q.along = p.dot(b.x)
					q.side = p.dot(b.z)
					q.tang = b.x
					q.bank = 6.0
	var list: Array = river_hash.get(_rkey(p), [])
	_aw.clear()
	_al.clear()
	for e: Array in list:
		var ri: int = e[0]
		var si: int = e[1]
		var rv: Dictionary = rivers[ri]
		var pts: Array = rv["pts"]
		var surfs: Array = rv["surf"]
		var ws: Array = rv["w"]
		var bank := 2.5 + float(ws[ws.size() - 1])      # (the same along the whole river: no step in its banks)
		if si < 0:
			var ce: Vector3 = pts[pts.size() - 1]
			var pr := float(rv["pool_r"])
			var pe := p.distance_to(ce * radius) - pr
			if pe < bank:
				var pw := exp(-4.0 * pe)
				_aw[ri] = float(_aw.get(ri, 0.0)) + pw
				_al[ri] = float(_al.get(ri, 0.0)) + pw * float(surfs[surfs.size() - 1])
				var q := _slot(ri, pe)
				if q != null:
					q.w = pr
					q.lvl = float(surfs[surfs.size() - 1])
					q.deep = POOL_DEPTH
					q.drop = 0.0
					q.tang = ((ce - (pts[pts.size() - 2] as Vector3)) as Vector3).normalized()
					var off := p - ce * radius
					q.along = float((rv["along"] as Array)[pts.size() - 1]) + off.dot(q.tang)
					q.side = off.dot(ce.cross(q.tang))
					q.bank = bank
			continue
		var a: Vector3 = pts[si] * radius
		var ab: Vector3 = (pts[si + 1] as Vector3) * radius - a
		var l2 := maxf(ab.length_squared(), 0.0001)
		var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
		var w := lerpf(float(ws[si]), float(ws[si + 1]), t)
		var off2 := p - a - ab * t
		var ed := off2.length() - w
		if ed > bank:
			continue
		# (inside a bend, or where it runs into its pool, several parts of it are equally near: their levels
		# flow together)
		var here := lerpf(float(surfs[si]), float(surfs[si + 1]), t)
		var ow := exp(-4.0 * ed)
		_aw[ri] = float(_aw.get(ri, 0.0)) + ow
		_al[ri] = float(_al.get(ri, 0.0)) + ow * here
		var q3 := _slot(ri, ed)
		if q3 != null:
			var l := sqrt(l2)
			q3.w = w
			q3.lvl = here
			q3.deep = 0.18 + w * 0.13
			q3.drop = (float(surfs[si]) - float(surfs[si + 1])) / l
			q3.along = float((rv["along"] as Array)[si]) + t * l
			q3.tang = ab / l
			q3.side = off2.dot((pts[si] as Vector3).cross(q3.tang))
			q3.bank = bank
	if q1.id < 0:
		return false
	if _aw.has(q1.id):
		q1.lvl = float(_al[q1.id]) / float(_aw[q1.id])
	if q2.id >= 0 and _aw.has(q2.id):
		q2.lvl = float(_al[q2.id]) / float(_aw[q2.id])
	q_lvl = q1.lvl
	_dry = smoothstep(0.0, q1.bank, q1.e)
	if q2.id >= 0:
		# (each counts as much as it still shapes the land here: no step where one of them ends)
		var s2 := smoothstep(0.0, q2.bank, q2.e)
		var c2 := 0.5 * clampf(1.0 - (q2.e - q1.e) / 1.8, 0.0, 1.0)
		var g2 := c2 * (1.0 - s2)
		var g1 := (1.0 - c2) * (1.0 - _dry) + 0.00001
		q_lvl = lerpf(q1.lvl, q2.lvl, g2 / (g1 + g2))
		_dry *= s2
	return true


var _dry := 1.0                  # 0 = at the water's edge .. 1 = the land as it is


## The place for body `id` at edge distance e: it is the nearest, the second or not interesting (null)
func _slot(id: int, e: float) -> Wet:
	if id == q1.id:
		if e >= q1.e:
			return null
		q1.e = e
		return q1
	if id == q2.id:
		if e >= q2.e:
			return null
		if e >= q1.e:
			q2.e = e
			return q2
	elif e >= q2.e:
		return null
	if e < q1.e:
		var x := q2
		q2 = q1
		q1 = x
		q1.id = id
		q1.e = e
		return q1
	q2.id = id
	q2.e = e
	return q2


## How deep the bed lies under the water level inside one of them
static func _bed(q: Wet) -> float:
	if q.id < 0 or q.e >= 0.0:
		return 0.0
	var x := clampf(1.0 + q.e / q.w, 0.0, 1.0)
	return q.deep * (pow(1.0 - x * x, 0.7) if q.id >= LAKE_ID else 1.0 - x * x)


## Lowers the ground into the bed, with banks: the land always comes down (or up) to the water's edge,
## so the water nowhere hangs in the air
func _water_carve(p: Vector3, h: float) -> float:
	if not _water_q(p):
		return h
	if q1.e < 0.0:
		return q_lvl - maxf(_bed(q1), _bed(q2)) + 0.07 * smoothstep(-0.5, 0.0, q1.e)
	return lerpf(q_lvl + 0.07, h, _dry)


## Water level of a lake at dir, or -INF outside the lakes
func lake_surface(dir: Vector3) -> float:
	var d := dir.normalized()
	for lk: Dictionary in lakes:
		if d.dot(lk["c"]) > 0.9 and lake_edge(lk, d) < 0.0:
			return float(lk["surf"])
	return -INF


## Any open water surface here: river, stream, pool or lake (not the sea). -INF if none.
func water_surface(dir: Vector3) -> float:
	return q_lvl if _water_q(dir.normalized() * radius) and q1.e < 0.0 else -INF


## How far the nearest river / stream / pool / lake edge is (m): < 0 inside the water,
## > 0 on land. INF when no water is near (within about 6 m).
func water_edge(dir: Vector3) -> float:
	return q1.e if _water_q(dir.normalized() * radius) else INF


## The current of a river / stream at dir (m/s, along the ground). Streams flow gently,
## faster where they run steeply; pools and lakes are still.
func river_flow(dir: Vector3) -> Vector3:
	var u := dir.normalized()
	if rivers.is_empty() or not _water_q(u * radius) or q1.e >= 0.0 or q1.id >= LAKE_ID or q1.drop <= 0.0:
		return Vector3.ZERO
	var spd := (0.35 if bool((rivers[q1.id] as Dictionary).get("stream", false)) else 0.6) + clampf(q1.drop * 4.0, 0.0, 1.4)
	var x := 1.0 + q1.e / q1.w
	spd *= 1.0 - x * x * 0.6                   # slower near the banks
	return (q1.tang - u * q1.tang.dot(u)).normalized() * spd


## Water surface height of a river / pool at dir, or -INF when not in one
func river_surface(dir: Vector3) -> float:
	if rivers.is_empty() or not _water_q(dir.normalized() * radius) or q1.e >= 0.0 or q1.id >= LAKE_ID:
		return -INF
	return q_lvl


## Cuts the narrow valley: nearly vertical walls, a bumpy floor, closed ends
func _valley(dir: Vector3, p: Vector3, h: float) -> float:
	var across := asin(clampf(dir.dot(v_a), -1.0, 1.0)) * radius
	var along := atan2(dir.dot(v_b), dir.dot(v_c)) * radius
	var half := v_width * 0.5
	# the walls wind a little, so the valley looks natural
	across += sin(along * 0.07) * 1.6 + noise2.get_noise_3dv(p * 0.5) * 0.8
	if absf(along) > v_len * 0.5 + 3.0 or absf(across) > half + 2.0:
		return h
	var wall := 1.0 - smoothstep(half - 1.0, half + 0.4, absf(across))
	var ends := 1.0 - smoothstep(v_len * 0.5 - 1.5, v_len * 0.5 + 1.0, absf(along))
	var floor_h := h - v_depth + noise2.get_noise_3dv(p * 2.2) * 1.2 + absf(across) * 0.15
	return lerpf(h, floor_h, wall * ends)


## The valley's middle line winds a little: its sideways offset at `along`
func valley_center(along: float) -> float:
	var d := valley_dir(0.0, along)
	return -(sin(along * 0.07) * 1.6 + noise2.get_noise_3dv(d * radius * 0.5) * 0.8)


## Where a point is relative to the valley: [across (m from the middle line), along (m)]
func valley_coords(dir: Vector3) -> Vector2:
	var d := dir.normalized()
	return Vector2(asin(clampf(d.dot(v_a), -1.0, 1.0)) * radius, atan2(d.dot(v_b), d.dot(v_c)) * radius)


## Direction of a point given in valley coordinates (inverse of valley_coords)
func valley_dir(across: float, along: float) -> Vector3:
	# first along the valley's middle line, then sideways
	var d := v_c.rotated(v_c.cross(v_b).normalized(), along / radius)
	var side := (v_a - d * v_a.dot(d)).normalized()
	return d.rotated(d.cross(side).normalized(), across / radius).normalized()


var _landing_h := -INF
func _landing_height() -> float:
	if _landing_h == -INF:
		_landing_h = 0.0
		var p := flat_dir * radius
		_landing_h = noise.get_noise_3dv(p) * float(conf.get("amp", 8.0)) * 0.5
	return _landing_h


## Distance of the ground from the planet centre
func surface_radius(dir: Vector3) -> float:
	return radius + height(dir.normalized())


## Point on the ground below/above p (plus lift along "up")
func ground_point(p: Vector3, lift := 0.0) -> Vector3:
	var d := p.normalized()
	return d * (radius + height(d) + lift)


## Ground normal (from 4 nearby heights)
func normal_at(dir: Vector3) -> Vector3:
	var d := dir.normalized()
	var t1 := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
	var t2 := d.cross(t1)
	var e := 1.0 / radius
	var a := (d + t1 * e).normalized()
	var b := (d - t1 * e).normalized()
	var c := (d + t2 * e).normalized()
	var f := (d - t2 * e).normalized()
	var pa := a * (radius + height(a))
	var pb := b * (radius + height(b))
	var pc := c * (radius + height(c))
	var pf := f * (radius + height(f))
	var n := (pa - pb).cross(pc - pf).normalized()
	return n if n.dot(d) > 0.0 else -n


## Which colour zone a place belongs to (0 = main zone). Areas of a planet look different.
func zone_at(dir: Vector3) -> int:
	if zones.size() <= 1:
		return 0
	return clampi(int(zone_f(dir)), 0, zones.size() - 1)


## The dense rainforest region: 1 inside, 0 outside, a ragged soft edge
var rain_c := Vector3.ZERO
var rain_r := 0.0


func rain_k(dir: Vector3) -> float:
	if rain_r <= 0.0:
		return 0.0
	var d := dir.normalized()
	var dist := acos(clampf(d.dot(rain_c), -1.0, 1.0)) * radius
	if dist > rain_r * 1.35:
		return 0.0
	var ragged := zone_noise.get_noise_3dv(d * radius * 3.0) * rain_r * 0.18
	return 1.0 - smoothstep(rain_r * 0.85, rain_r * 1.1, dist + ragged)


## How much a place lies in a flat-plain zone (0 .. 1, soft borders)
func flat_k(dir: Vector3) -> float:
	var fz: Array = conf.get("flat_zones", [])
	if fz.is_empty() or zones.size() <= 1:
		return 0.0
	var z := zone_f(dir)
	var k := 0.0
	for zi in fz:
		var c := float(zi) + 0.5
		k = maxf(k, 1.0 - smoothstep(0.35, 0.95, absf(z - c)))
	return k


## The zone as a smooth number (0 .. zones - 1): for soft, ragged borders between zones
func zone_f(dir: Vector3) -> float:
	if zones.size() <= 1:
		return 0.0
	var z := clampf((zone_noise.get_noise_3dv(dir.normalized() * radius) * 0.5 + 0.5) * zones.size() * 1.15 - 0.07, 0.0, zones.size() - 0.001)
	if rain_r > 0.0:
		z = lerpf(z, 0.3, rain_k(dir))         # the rainforest is jungle (zone 0)
	return z


## Blend of the zone colours at a place (soft borders between zones)
func zone_colors(dir: Vector3) -> Array:
	if zones.size() <= 1:
		return zones[0]
	var z := minf(zone_f(dir), zones.size() - 1.0)
	var i := int(z)
	var j := mini(i + 1, zones.size() - 1)
	var k := smoothstep(0.65, 1.0, z - i)
	var a: Array = zones[i]
	var b: Array = zones[j]
	return [Color(a[0]).lerp(b[0], k), Color(a[1]).lerp(b[1], k), Color(a[2]).lerp(b[2], k)]


## Steepness 0 (flat) .. 1 (wall)
func slope(dir: Vector3) -> float:
	return 1.0 - normal_at(dir).dot(dir.normalized())


func is_dry(dir: Vector3) -> bool:
	if not rivers.is_empty() and river_surface(dir) > -INF:
		return false
	if not lakes.is_empty() and lake_surface(dir) > -INF:
		return false
	return water < -900.0 or height(dir.normalized()) > water + 0.3 or not is_sea(dir)


# ================================================================== mesh
func _cube_dir(face: int, u: float, v: float) -> Vector3:
	# u, v from -1 to 1 on the cube face
	var p: Vector3
	match face:
		0: p = Vector3(1, v, -u)
		1: p = Vector3(-1, v, u)
		2: p = Vector3(u, 1, -v)
		3: p = Vector3(u, -1, v)
		4: p = Vector3(u, v, 1)
		_: p = Vector3(-u, v, -1)
	# spread the grid more evenly over the sphere
	var x2 := p.x * p.x
	var y2 := p.y * p.y
	var z2 := p.z * p.z
	return Vector3(p.x * sqrt(1.0 - y2 / 2.0 - z2 / 2.0 + y2 * z2 / 3.0),
		p.y * sqrt(1.0 - z2 / 2.0 - x2 / 2.0 + z2 * x2 / 3.0),
		p.z * sqrt(1.0 - x2 / 2.0 - y2 / 2.0 + x2 * y2 / 3.0)).normalized()


## Colour of the ground at a point (zone colours, height, steepness, scorched lava shores,
## freshly exposed rock layers in craters, wet river banks)
func vertex_color(d: Vector3, h: float, sl: float) -> Color:
	var amp := float(conf.get("amp", 8.0))
	var detail := float(conf.get("detail", 0.25))
	var zc := zone_colors(d)
	var c_low: Color = zc[0]
	var c_high: Color = zc[1]
	var c_steep: Color = zc[2]
	var col: Color
	if bool(conf.get("island", false)):
		col = c_low if h < water + 1.3 else c_high.lerp(c_high.darkened(0.25), clampf((h - 4.0) / 8.0, 0.0, 1.0))
		if h < water:
			# the sea floor: pale sand, a little darker deeper down, with patches of rock
			var dep := water - h
			col = Color("#d6c294").lerp(Color("#a8987a"), clampf(dep / 10.0, 0.0, 1.0))
			var sea_rock := _sea_rock_k(d * radius)
			col = col.lerp(Color("#6e6c64"), sea_rock)
	else:
		col = c_low.lerp(c_high, clampf((h + amp) / (2.0 * amp), 0.0, 1.0))
	col = col.lerp(c_steep, smoothstep(0.12, 0.4, sl))
	var p := d * radius
	col = col.darkened(detail * 0.5 * (0.5 + 0.5 * noise2.get_noise_3dv(p * 3.0)))
	if pid == "ferrum" and water > -900.0 and h < water + 0.9:
		col = col.lerp(Color("#5a1a08"), 0.7)      # scorched shore of the lava lakes
	# bare rock on the outcrops (alpha carries "rock" to the ground shader: 1 = soil, 0 = rock)
	var rk := 0.0
	if rough > 0.0:
		rk = clampf(_outcrop_k(p) * 3.0, 0.0, 1.0)
		if rk > 0.0:
			var band := 0.5 + 0.5 * sin(h * 4.0 + noise2.get_noise_3dv(p * 1.5) * 2.0)
			col = col.lerp(c_steep.lerp(c_high, 0.2 + 0.25 * band), rk * 0.85)
		col.a = 1.0 - rk
	if bool(conf.get("island", false)) and h < water:
		col.a = minf(col.a, 1.0 - _sea_rock_k(p) * 0.9)
	if rain_r > 0.0:
		var rk3 := rain_k(d)
		if rk3 > 0.0:
			# rainforest floor: dark, damp, mossy
			col = col.lerp(Color("#2c4a1e").lerp(Color("#3e3424"), 0.5 + 0.5 * noise2.get_noise_3dv(p * 0.8)), rk3 * 0.7)
	if not lakes.is_empty():
		var ls := lake_surface(d)
		if ls > -INF:
			# lake bed: fine grey-brown sand and mud, darker in the deep middle
			col = Color("#9a8a68").lerp(Color("#4a4636"), clampf((ls - h) / 3.0, 0.0, 1.0))
	if not rivers.is_empty():
		var rs := river_surface(d)
		if rs > -INF:
			# river bed: wet dark stones (or cooled black rock under lava)
			col = col.darkened(0.45).lerp(Color("#3a2a20") if river_liquid == "lava" else Color("#5a6258"), 0.45)
			col.a = 0.25                         # (stony: the ground shader draws rock detail)
	if not deform.is_empty():
		var ck := crater_k(d)
		if ck > 0.0:
			# freshly exposed layers: bands of lighter and darker rock, scorched in the middle
			var band := 0.5 + 0.5 * sin(h * 3.2 + noise2.get_noise_3dv(p * 2.0) * 2.0)
			var fresh := c_steep.lerp(c_high, 0.25).lerp(c_steep.darkened(0.45), band)
			col = col.lerp(fresh, smoothstep(0.0, 0.25, ck))
			col = col.darkened(smoothstep(0.55, 0.95, ck) * 0.15)
			col.a = minf(col.a, 1.0 - smoothstep(0.0, 0.3, ck))
	# (Dec 23) real light: these colours are what you see on a screen, the ground needs them as
	# light (before, sand and rock were far too bright - a washed-out planet)
	var out := col.srgb_to_linear()
	out.a = col.a
	veg_out = 0.0
	if meadow.on:
		var mk := meadow_k(d, p, h, sl)
		if mk > 0.0 and not rivers.is_empty() and water_surface(d) > -INF:
			mk = 0.0
		if mk > 0.0:
			var zz := zone_f(d)
			var mc := meadow.colour(p, zz, meadow_zone_col(d, zz))
			# from above you look between the blades: the ground under a meadow is darker than its tips
			out = Color(out.r, out.g, out.b).lerp(Color(mc.r, mc.g, mc.b) * 0.80, mk)
			out.a = lerpf(col.a, 1.0, mk)
			veg_out = mk
	return out


## (Dec 23) The meadow: where it grows and its colour (see Meadow.Field). veg_out = how much of
## the ground is grown over at the place of the last vertex_color()
var meadow: Meadow.Field
var veg_out := 0.0


## (Dec 26) Nothing grows on the floor of a cave: [its middle (direction), cos of its size, the way out, half
## its length, half its width (m)]
var caves: Array = []


## How thick the meadow is here (0 .. 1): not on steep ground, bare rock, beaches, in craters
func meadow_k(d: Vector3, p: Vector3, h: float, sl: float) -> float:
	var k := meadow.grow(p, sl)
	if k <= 0.0:
		return 0.0
	for e: Array in caves:
		if d.dot(e[0]) > float(e[1]):
			var o: Vector3 = (d - e[0]) * radius
			var z := o.dot(e[2])
			var x2 := o.length_squared() - z * z
			k *= smoothstep(0.75, 1.1, sqrt(x2 / (float(e[4]) * float(e[4])) + pow(absf(z / float(e[3])), 4.0)))
			if k <= 0.0:
				return 0.0
	if water > -900.0:
		if bool(conf.get("island", false)):
			k *= smoothstep(water + 0.35, water + 0.85, h)
		else:
			k *= smoothstep(water + 0.1, water + 0.6, h)
		if k <= 0.0:
			return 0.0
	if rough > 0.0:
		k *= 1.0 - smoothstep(0.25, 0.6, _outcrop_k(p) * 3.0)
	if k > 0.0 and not deform.is_empty():
		k *= 1.0 - smoothstep(0.0, 0.2, crater_k(d))
	return k


func meadow_zone_col(d: Vector3, _z: float) -> Color:
	if meadow.zone_k <= 0.0:
		return Color.BLACK
	return Color(zone_colors(d)[1]).srgb_to_linear()



func build_mesh() -> MeshInstance3D:
	var amp := float(conf.get("amp", 8.0))
	var c_low: Color = conf.get("low", Color.GRAY)
	var c_high: Color = conf.get("high", Color.WHITE)
	var c_steep: Color = conf.get("steep", Color.DIM_GRAY)
	var detail := float(conf.get("detail", 0.25))
	var island := bool(conf.get("island", false))
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var n1 := GRID + 1
	var base := 0
	for face in 6:
		var pos := PackedVector3Array()
		var hs := PackedFloat32Array()
		pos.resize(n1 * n1)
		hs.resize(n1 * n1)
		for j in n1:
			for i in n1:
				var d := _cube_dir(face, -1.0 + 2.0 * i / GRID, -1.0 + 2.0 * j / GRID)
				var h := height(d)
				hs[j * n1 + i] = h
				pos[j * n1 + i] = d * (radius + h)
		for j in n1:
			for i in n1:
				var k := j * n1 + i
				var p := pos[k]
				var d := p.normalized()
				var px := pos[j * n1 + mini(i + 1, GRID)] - pos[j * n1 + maxi(i - 1, 0)]
				var pz := pos[mini(j + 1, GRID) * n1 + i] - pos[maxi(j - 1, 0) * n1 + i]
				var nrm := px.cross(pz).normalized()
				if nrm.dot(d) < 0.0:
					nrm = -nrm
				var h := hs[k]
				var sl := 1.0 - nrm.dot(d)
				var zc := zone_colors(d)
				c_low = zc[0]
				c_high = zc[1]
				c_steep = zc[2]
				var col: Color
				if island:
					col = c_low if h < water + 1.3 else c_high.lerp(c_high.darkened(0.25), clampf((h - 4.0) / 8.0, 0.0, 1.0))
					if h < water:
						col = c_low.darkened(0.35).lerp(Color("#3d6b70"), clampf((water - h) / 6.0, 0.0, 1.0))
				else:
					col = c_low.lerp(c_high, clampf((h + amp) / (2.0 * amp), 0.0, 1.0))
				col = col.lerp(c_steep, smoothstep(0.12, 0.4, sl))
				col = col.darkened(detail * 0.5 * (0.5 + 0.5 * noise2.get_noise_3dv(p * 3.0)))
				if pid == "ferrum" and water > -900.0 and h < water + 0.9:
					col = col.lerp(Color("#5a1a08"), 0.7)      # scorched shore of the lava lakes
				cols.append(col)
				norms.append(nrm)
				verts.append(p)
		for j in GRID:
			for i in GRID:
				var a := base + j * n1 + i
				var b := a + 1
				var c := a + n1
				var dd := c + 1
				idx.append_array(PackedInt32Array([a, c, b, b, c, dd]))
		base += n1 * n1
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.35 if pid == "glacia" else 0.9
	mat.albedo_texture = detail_texture(detail)
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3(0.09, 0.09, 0.09)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.name = "Planet"
	return mi


## Small grey noise that makes the ground look rough up close
static func detail_texture(amount: float) -> NoiseTexture2D:
	var t := NoiseTexture2D.new()
	t.width = 256
	t.height = 256
	t.seamless = true
	var n := FastNoiseLite.new()
	# (soft natural noise: the cellular noise made hard-edged blotches like big pixels)
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.03
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = 4
	t.noise = n
	var g := Gradient.new()
	g.set_color(0, Color(1.0 - amount, 1.0 - amount, 1.0 - amount))
	g.set_color(1, Color.WHITE)
	t.color_ramp = g
	return t


## Orientation for something standing on the ground at dir, turned by yaw around "up"
static func surface_basis(up: Vector3, yaw: float) -> Basis:
	var u := up.normalized()
	var ref := Vector3.FORWARD if absf(u.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT
	var fwd := (ref - u * ref.dot(u)).normalized().rotated(u, yaw)
	return Basis(u.cross(fwd).normalized(), u, fwd)
