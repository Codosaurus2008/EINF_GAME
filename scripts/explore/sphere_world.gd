class_name SphereWorld
extends Node3D
## One freed planet as a small round world (centre at 0,0,0): ground, atmosphere, sea / ice / lava,
## clouds, plants and rocks, native wildlife with their habitats, things to examine and
## building sites - all standing on the curved surface. The same code builds every planet;
## what it looks like comes from Biomes (data). Same planet = same world on every visit.

const SITE_COUNT := PlanetDev.SITE_COUNT

var pid := ""
var pl: Dictionary
var biome: Dictionary
var terrain: SphereTerrain
var radius := 110.0
var water_level := -999.0       # above the radius
var gravity := 9.8
var sun_dir := Vector3.UP       # towards the sun
var landing_dir := Vector3.UP   # where the capsule arrives (day side)
var player: Node3D = null
var env: Environment
var sun: DirectionalLight3D
var clouds_mat: ShaderMaterial = null
var sites: Array = []
var animals: Array = []
var objects: Array = []
var habitats: Array = []        # (unused now - animals live all over the planet)
var obstacles: Array = []       # [position, radius] the capsule can't fly through
var animated: Array = []
var rng := RandomNumberGenerator.new()
var t := 0.0
var lightning_wait := 6.0
var flash := 0.0
var bolt: Node3D = null
var bolt_light: OmniLight3D = null
var base_ambient := 0.6
var base_sun := 1.0

# day and night: the sun circles the planet. phase 0 = noon at the landing place.
var day_length := 600.0         # seconds for one full day (10 minutes; was 7)
var phase := -0.9               # start in the morning
var time_scale := 1.0           # F7 (test) makes time run faster
var sun_b := Vector3.RIGHT      # second axis of the sun's circle
var sun_tilt := 0.35
var viewer := Vector3.ZERO      # camera position (set by the ExploreScreen every frame)
var daylight := 1.0             # 0 = night .. 1 = day where the viewer is
var sun_height := 1.0           # sine of the sun's height above the viewer's horizon
var occupied := false           # held by the Umbra: dark and bad - a red-black sky, weak light, Umbra spires
var cur_ambient := 0.6
var amb_c := Color.WHITE         # the colour of the light from all sides, before the sky shapes it (SpaceSky)
var flash_k := 0.0               # lightning
var cloud_speed := 0.0
var cloud_r := 0.0               # radius of the clouds' shell (0: none here)
var cloud_x := 0.0               # how far they have drifted
var shade_here := 1.0            # 1 = in the sun .. less in the shadow of a cloud


## (Dec 26) The shadows of the clouds: how far these have drifted, and how much shade there is where you stand
## (the same numbers as Looks.CLOUDF). The shade here dims the sunlight itself, the ground and the plants know
## the difference between here and there.
var _cs_t := 0.0
var _cs_to := 1.0
func _cloud_shadows(delta: float, v: Vector3) -> void:
	cloud_x += delta * cloud_speed * 0.16
	var cv := 2.0
	var dark := 0.0
	if cloud_r > 0.0 and sun_height > 0.02:
		var wd := weather.dark if weather != null else 0.0
		var gl := smoothstep(0.35, 0.75, wd)
		cv = (cloud_cover - wd * 0.3 - gl * 0.10) * 0.82 + 0.06
		dark = 0.52 * smoothstep(0.02, 0.2, sun_height) * (1.0 - gl)
	_cs_t -= delta
	if _cs_t <= 0.0:
		_cs_t = 0.12
		_cs_to = 1.0
		if dark > 0.01 and v.length() < cloud_r - 4.0:
			var b := v.dot(sun_dir)
			var d := (v + sun_dir * (sqrt(maxf(b * b - v.length_squared() + cloud_r * cloud_r, 0.0)) - b)) / cloud_r
			var q := d * 0.83 + Vector3(cloud_x, cloud_x * 0.3, cloud_x * 0.7)
			var k := Looks.noise_at(q) * 0.68 + Looks.noise_at(q * 2.7 + Vector3.ONE * 0.31) * 0.32 - 0.09
			_cs_to = 1.0 - dark * smoothstep(cv - 0.03, cv + 0.13, k)
	shade_here = _cs_to if delta <= 0.0 else lerpf(shade_here, _cs_to, minf(1.0, delta * 4.0))
	cur_sun *= shade_here
	# the light from above and from below, for the plants
	var a := env.ambient_light_color.srgb_to_linear() * cur_ambient
	var sk := Color(biome["sky_top"]).srgb_to_linear().lerp(Color(biome["sky_horizon"]).srgb_to_linear(), 0.45)
	var m := maxf(sk.r * 0.30 + sk.g * 0.55 + sk.b * 0.15, 0.01)
	var al := a.r * 0.30 + a.g * 0.55 + a.b * 0.15
	var s := Vector3(a.r, a.g, a.b).lerp(Vector3(sk.r, sk.g, sk.b) / m * al, 0.45) * 1.06
	ExploreShaders.set_sky(Vector4(cloud_x, cv, dark, maxf(cloud_r, 10.0)), Vector4(sun_dir.x, sun_dir.y, sun_dir.z, maxf(shade_here, 0.2)), s, Vector3(a.r, a.g, a.b) * 0.5)
var cur_sun := 1.0
var terrain_mat: ShaderMaterial
var water_mat: ShaderMaterial = null   # (ice / lava only; the sea is `water`)
var ice_marks: IceScratches = null     # scratches the capsule's rods leave in frozen lakes
var water: WaterSurface = null
var flood: FloodSim = null       # water on the land (tsunamis, storm surge)
var storm: StormAir = null       # the air of a disaster (Disasters)
var storm_side := 1.0
var storm_from := Vector3.UP


## (Dec 26) The monsoon flood: a sea of its own over the whole planet (Verdis), hidden until it comes
var tide: WaterSurface = null
var tide_on := false
const TIDE_LOOK := [Color("#7f8c5e"), Color("#343d25"), Color("#5e6a48")]


func tide_r() -> float:
	return tide.water_r


## How much of the storm is at a place: 1 = in the middle of it (or there is none) .. 0 = below it
func in_storm(p: Vector3) -> float:
	if storm == null or not is_instance_valid(storm) or storm_side < 0.0:
		return 1.0
	return storm.at(p, storm_side, storm_from)
signal notice(text: String)        # a message for the player (tsunami warnings)
var terrain_lod: TerrainLOD = null
var rivers_node: Rivers = null
var atmo_mat: ShaderMaterial
var sky_body_mat: ShaderMaterial = null
var sun_disk: MeshInstance3D
var shafts: Array = []
var weather: Weather
var base_fog := 0.005
var cloud_cover := 0.5
var dry_at := Vector3.ZERO      # you sit in the closed capsule here: no water in there (ZERO: you don't)
var abyss: MeshInstance3D = null
var underwater := 0.0           # how deep the camera is under the sea (0 = above water)
var platforms: Array = []       # mushroom caps you can stand on: {pos (top centre), r, bounce, node, squash, base}
const PLANT_SCALE := 0.23       # final plant size: grown with the 60 cm explorer (was 0.1)
const COVER_SCALE := 0.2        # (old global ground cover - replaced by the streamed ground layer)
## ground surface per planet: [glint, ice, wet sheen, rock reflectivity]
const SURFACE := {"pebble": [0.25, 0.0, 0.0, 0.45], "glacia": [0.8, 0.75, 0.0, 0.6],
	"mycelia": [0.1, 0.0, 0.45, 0.4], "aquora": [0.3, 0.0, 0.2, 0.5], "verdis": [0.0, 0.0, 0.15, 0.4],
	"ferrum": [0.45, 0.0, 0.0, 0.65], "voltara": [0.6, 0.0, 0.0, 0.75], "solara": [0.9, 0.0, 0.0, 0.55]}
const PLANT_COUNT := 1.6        # more small plants (the streamed ground layer adds the rest)
## Performance switch (F4 in the planet view, for comparing): shadows only nearby, animals
## further away update less often, far particle effects pause
static var optimize := true
var aurora_mat: ShaderMaterial = null
var shaft_mat: ShaderMaterial = null
var mist_mat: ShaderMaterial = null


## Builds the whole planet. A coroutine: it pauses for a frame whenever a piece of work has
## taken a while, so the loading screen keeps moving (see load_k / load_text).
var load_k := 0.0               # 0 .. 1 while loading
var load_text := ""
var built := false
var _slice := 0                 # when the current frame's share of loading work started (µs)
const LOAD_SLICE := 26000       # µs of loading work per frame (the rest: the flight there, LoadingScreen)
var slice_us := LOAD_SLICE      # (less while the film of the landing is already running)
var busy_us := 0                # work so far, without the pictures in between
static var slices := false      # (test: which steps are longer than a picture?)


func build(planet_id: String) -> void:
	set_process(false)
	_slice = Time.get_ticks_usec()
	_part_done("terrain")
	await _step(0.02, "Shaping the ground")
	_b_terrain(planet_id)
	await _step(0.08, "Shaping the ground")
	_part_done("ground")
	_b_ground()
	for f in 6:
		terrain_lod.build_face(f)
		await _step(0.08 + 0.08 * (f + 1) / 6.0, "Shaping the ground")
	await _step(0.16, "Lighting the sky")
	_part_done("sky and water")
	_environment()
	await _breathe()
	_sun()
	_atmosphere()
	await _step(0.2, "Filling the seas")
	_water()
	await _breathe()
	await _b_rivers()
	await _breathe()
	_clouds()
	await _step(0.24, "Marking places")
	_part_done("places")
	_sites()
	_objects()
	if occupied:
		_umbra_spires()
	await _step(0.28, "Growing plants")
	var entries: Array = biome["props"]
	for i in entries.size():
		_part_done(str(entries[i][0]))
		await _props_entry(entries[i])
		await _step(0.28 + 0.42 * float(i + 1) / entries.size(), "Growing plants")
	_part_done("isles")
	isles = Isles.new()
	add_child(isles)
	await isles.setup(self)
	await _breathe()
	if terrain.has_valley:
		_valley_fungi()
	_part_done("instances")
	for key: Variant in _inst:
		_inst_build(key)
		await _breathe()
	_free_variants()
	await _breathe()
	_part_done("floaters")
	_floaters()
	await _breathe()
	_part_done("showcase")
	await _showcase()
	await _step(0.72, "Growing plants")
	_part_done("valley")
	_b_valley()
	await _step(0.76, "Waking the animals")
	_part_done("wildlife")
	await _wildlife()
	await _step(0.9, "Weather and stars")
	_part_done("tail")
	_b_tail()
	await _step(1.0, "Ready")
	_part_done("")
	build_log.sort_custom(func(x: Array, y: Array) -> bool: return x[1] > y[1])
	print("BUILD %s: " % pid + ", ".join(build_log.slice(0, 14).map(func(e: Array) -> String: return "%s %.1f" % [e[0], e[1] / 1000.0])))
	built = true
	set_process(true)


## Behind the loading screen: every kind of surface (material) on the planet and every animal
## species is drawn once, right in front of the camera, for a few frames. The graphics driver
## prepares its programs for them now - otherwise it does that the first time each one comes
## into view, which makes the game stop for a moment (the "hitches" while flying around).
func warm_up(cam: Camera3D) -> void:
	var holder := Node3D.new()
	holder.name = "WarmUp"
	add_child(holder)
	var seen := {}
	var items: Array = []
	for node in find_children("*", "GeometryInstance3D", true, false):
		if items.size() >= 600:
			break
		var gi := node as GeometryInstance3D
		var mesh: Mesh = null
		var multi := false
		if gi is MeshInstance3D:
			mesh = (gi as MeshInstance3D).mesh
		elif gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh:
			mesh = (gi as MultiMeshInstance3D).multimesh.mesh
			multi = true
		if mesh == null or mesh.get_surface_count() == 0:
			continue
		var mat: Material = gi.material_override
		if mat == null:
			mat = mesh.surface_get_material(0)
		var key := "%d|%s|%d" % [mat.get_instance_id() if mat else 0, "m" if multi else "s", int(gi.cast_shadow)]
		if seen.has(key):
			continue
		seen[key] = true
		items.append([mesh, gi.material_override, multi, gi.cast_shadow, (gi as MultiMeshInstance3D).multimesh.use_colors if multi else false])
	var fwd := -cam.global_basis.z
	var right := cam.global_basis.x
	var up := cam.global_basis.y
	var origin := cam.global_position + fwd * 2.5
	var cols := 24
	for i in items.size():
		var it: Array = items[i]
		var p := origin + right * ((i % cols) / float(cols) - 0.5) * 2.0 + up * ((i / cols) / 25.0 - 0.5) * 1.2
		var xf := Transform3D(Basis().scaled(Vector3.ONE * 0.02), p)
		var g: GeometryInstance3D
		if bool(it[2]):
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = bool(it[4])
			mm.mesh = it[0]
			mm.instance_count = 1
			mm.set_instance_transform(0, Transform3D.IDENTITY)
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			g = mmi
		else:
			var mi := MeshInstance3D.new()
			mi.mesh = it[0]
			g = mi
		g.material_override = it[1]
		g.cast_shadow = it[3]
		holder.add_child(g)
		g.global_transform = xf
	# one animal of every species
	var zoo: Array = []
	for i in species_ids.size():
		var w := Wildlife.new()
		w.process_mode = Node.PROCESS_MODE_DISABLED
		holder.add_child(w)
		w.setup(str(species_ids[i]), self, origin + right * ((i % 10) / 10.0 - 0.5) * 3.0 - up * 0.6 + fwd * 1.5, i)
		w.global_position = origin + right * ((i % 10) / 10.0 - 0.5) * 3.0 - up * 0.6 + fwd * 1.5
		zoo.append(w)
		if i % 4 == 3:
			await get_tree().process_frame
	for _f in 3:
		await get_tree().process_frame
	holder.queue_free()


## Progress for the loading screen; gives the screen a frame when this frame's work time is used up
## (Dec 25: only then - every picture in between costs a sixtieth of a second)
func _step(k: float, text: String) -> void:
	load_k = maxf(load_k, k)
	load_text = text
	await _breathe()


## Inside long loops: pause for a frame only if this frame's share of work is used up
func _breathe(force := false) -> void:
	if not is_inside_tree():
		return
	if force or Time.get_ticks_usec() - _slice > slice_us:
		var took := Time.get_ticks_usec() - _slice
		_work_us += took
		busy_us += took
		if slices and took > slice_us + 12000:
			print("SLICE %s %d ms %s" % [_part, took / 1000, str(get_stack().slice(1, 3).map(func(e: Dictionary) -> String: return "%s:%d" % [e["function"], e["line"]]))])
		var w0 := Time.get_ticks_usec()
		await get_tree().process_frame
		_slice = Time.get_ticks_usec()
		wait_us += _slice - w0


## Where the time of the build goes (written to the log): [part, ms of work without the waiting]
var _work_us := 0
var wait_us := 0                # time spent on the pictures of the loading screen in between
var _part := ""
var build_log: Array = []


func _part_done(next: String) -> void:
	_work_us += Time.get_ticks_usec() - _slice
	_slice = Time.get_ticks_usec()
	if _part != "" and _work_us > 60000:
		build_log.append([_part, _work_us / 1000])
	_part = next
	_work_us = 0


func _b_terrain(planet_id: String) -> void:
	pid = planet_id
	pl = Game.planet(Game.planet_index(pid))
	biome = Biomes.get_biome(pid)
	radius = float(biome.get("radius", 110.0)) * SphereTerrain.WORLD_SCALE
	Fauna.preload_ids(Biomes.planet_species(pid).map(func(e: Array) -> String: return str(e[0])))
	water_level = float(biome["water_level"])
	if water_level > -900.0:
		water_level *= SphereTerrain.FEATURE_SCALE
	gravity = float(biome["gravity"])
	rng.seed = hash(pid) + 77
	# the sun is up and a bit to the side of the landing place, so it is day where you arrive
	landing_dir = SolarSystem.LANDING.normalized()
	sun_b = landing_dir.cross(Vector3(0.3, 0, 1)).normalized()
	sun_tilt = SolarSystem.TILT
	day_length = float(biome.get("day_length", 600.0))
	_sun_from_phase()
	terrain = SphereTerrain.new(pid, biome["terrain"], radius, water_level, landing_dir)
	var tconf: Dictionary = biome["terrain"]
	var gp0 := Looks.ground_params(pid)
	gp0.merge({
		"rock_color": Color(tconf.get("steep", Color.DIM_GRAY)).lightened(0.15), "rock_mix": 0.55,
		"planet_r": radius, "water_h": water_level, "shore": 1.0 if str(biome["water"]) == "ocean" else 0.0,
		"roughness": 0.75 if pid == "glacia" else 0.92, "bump": float({"glacia": 0.30, "pebble": 0.64, "solara": 0.56, "ferrum": 0.52}.get(pid, 0.42)),
		"amb_color": Color(biome["ambient"]).lerp(Color.WHITE, 0.35), "amb_day": float(biome["ambient_energy"]) * 1.25, "amb_night": 0.20, "sun_dir": sun_dir})
	terrain_mat = ExploreShaders.material("terrain", gp0)
	var ms: Array = RockKit.moss_of(pid)
	WorldProps.moss_col = Color(Color(ms[0]), float(ms[1]))
	var mk0: Dictionary = Meadow.KIND.get(pid, {})
	if mk0.has("glow"):
		terrain_mat.set_shader_parameter("glow_color", Color(mk0["glow"]) * (0.5 if pid == "mycelia" else (0.8 if pid == "ferrum" else 0.25)))
	# what the ground is made of: soil matte, rock varied, crystals and ice glinting, wet sheen
	var surf: Array = SURFACE.get(pid, [0.0, 0.0, 0.0, 0.5])
	terrain_mat.set_shader_parameter("glint", surf[0])
	terrain_mat.set_shader_parameter("ice", surf[1])
	terrain_mat.set_shader_parameter("wet_sheen", surf[2])
	terrain_mat.set_shader_parameter("rock_spec", surf[3])


func _b_ground() -> void:
	terrain_lod = TerrainLOD.new()
	terrain_lod.name = "Ground"
	add_child(terrain_lod)
	terrain_lod.setup(terrain, terrain_mat, false)
	terrain_lod.gentle = late_spawn


func _b_rivers() -> void:
	if not terrain.rivers.is_empty() or not terrain.lakes.is_empty():
		rivers_node = Rivers.new()
		rivers_node.name = "Rivers"
		add_child(rivers_node)
		await rivers_node.setup(self)


func _b_valley() -> void:
	if terrain.has_valley:
		_valley()


func _b_tail() -> void:
	# small life around the player: insects, crawlers, drifting motes
	ambient = AmbientLife.new()
	ambient.name = "AmbientLife"
	ambient.setup(self)
	add_child(ambient)
	if biome.has("aurora"):
		_aurora()
	weather = Weather.new()
	add_child(weather)
	weather.setup(self, pid, hash(pid) + 5)
	# the neighbouring planets in the sky, the sun and the turning stars (cheap stand-ins)
	space = SpaceSky.new()
	space.name = "Space"
	add_child(space)
	space.setup(self)
	_update_sun(0.0)


func player_pos() -> Vector3:
	return player.global_position if player else Vector3(0, -10000, 0)


## How fast the player is moving (shy animals only run from fast or very close visitors)
## Can you see from p in direction d (no ground, rock or island in the way, up to `far` m)?
func ray_free(p: Vector3, d: Vector3, far: float) -> bool:
	for i in range(1, 13):
		var k := float(i) / 12.0
		var q := p + d * far * k * k
		if q.length() < radius + terrain.height(q.normalized()) - 0.1:
			return false
		if isles != null and isles.solid(q):
			return false
	for o: Array in obstacles_near(p + d * 3.0):
		if o.size() > 4:
			var c: Vector3 = o[0]
			var near := Geometry3D.get_closest_point_to_segment(c, p, p + d * 14.0)
			if near.distance_to(c) < float(o[1]) * 0.8:
				return false
	return true


## (Dec 24) between the animals and you: may they attack you now (on foot, not riding ...)?
var prey_ok := false
var mad_count := 0                # animals busy with you right now (never more than two)
signal warned(w: Wildlife)        # an animal warns you
signal struck(damage: float, dir: Vector3, w: Wildlife)
var fruits: Array = []            # thrown by baboons: [node, velocity, damage, age, who]


func player_velocity() -> Vector3:
	return player.vel if player is Explorer else Vector3.ZERO


## A baboon throws a fruit at you: a high arc, easy to dodge if you see it coming
func throw_fruit(from: Vector3, dmg: float, who: Wildlife) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = CMesh.ball(0.085, 14, 9)
	mi.material_override = WorldProps.std(Color("#d2452c").lerp(Color("#e8a02a"), randf()), 0.45, 0.0)
	add_child(mi)
	mi.global_position = from
	var to := player_pos() + player_pos().normalized() * 1.0 + player_velocity() * 0.35
	var u := from.normalized()
	var flat := to - from
	var rise := flat.dot(u)
	flat -= u * rise
	var tt := clampf(flat.length() / 7.5, 0.45, 1.3)
	fruits.append([mi, flat / tt + u * (rise / tt + 0.5 * 9.0 * tt), dmg, 0.0, who])
	play_sfx("orb_throw", 0.5, from)


func _fly_fruits(delta: float) -> void:
	for f: Array in fruits.duplicate():
		var n: Node3D = f[0]
		var u := n.global_position.normalized()
		f[1] = (f[1] as Vector3) - u * 9.0 * delta
		n.global_position += (f[1] as Vector3) * delta
		n.rotate(Vector3(0.3, 1.0, 0.2).normalized(), delta * 9.0)
		f[3] = float(f[3]) + delta
		var head := player_pos() + player_pos().normalized() * 0.9
		var hit := n.global_position.distance_to(head) < 0.55 and prey_ok
		if hit:
			struck.emit(float(f[2]), (f[1] as Vector3).normalized(), f[4] if is_instance_valid(f[4]) else null)
		if hit or n.global_position.length() < walk_radius(n.global_position) + 0.06 or float(f[3]) > 5.0:
			Effects.dust(self, n.global_position, u, Color("#c8502c"), 0.35)
			play_sfx("splash", 0.3, n.global_position)
			n.queue_free()
			fruits.erase(f)


## Somebody always hears your whistle: a calm animal that can carry you comes from over the hill
func spawn_mount(near_p: Vector3) -> Wildlife:
	var ids: Array = []
	for id: String in species_ids:
		var sp := Biomes.species(id)
		if float(sp["size"]) * Wildlife.SCALE >= Wildlife.RIDE_SIZE and str(sp["plan"]) in ["walker", "hopper", "xeno"] and Nature.temper(id, sp) != "danger" \
				and str(sp.get("genes", {}).get("loc", "legs")) in ["legs", "radial", "crawl"]:
			ids.append(id)
	if ids.is_empty():
		for id: String in species_ids:
			var sp2 := Biomes.species(id)
			if float(sp2["size"]) * Wildlife.SCALE >= Wildlife.RIDE_SIZE and str(sp2["plan"]) == "walker":
				ids.append(id)
	if ids.is_empty():
		return null
	var pick: String = "capybara" if ids.has("capybara") else ids[randi() % ids.size()]
	var u := near_p.normalized()
	for k in 40:
		var b := SphereTerrain.surface_basis(u, randf() * TAU)
		var p := ground_point(near_p + b.x * randf_range(26.0, 40.0))
		if terrain.is_dry(p.normalized()) and not walk_blocked(p) and terrain.slope(p.normalized()) < 0.35:
			var w := Wildlife.new()
			add_child(w)
			w.setup(pick, self, p, randi() % 1000)
			animals.append(w)
			return w
	return null


func player_speed() -> float:
	return float(player.call("speed")) if player and player.has_method("speed") else 0.0


# ================================================================== water and sounds
## Open water (deep enough to land on / swim in), not ice or lava
func is_water(p: Vector3) -> bool:
	if str(biome["water"]) != "ocean":
		return false
	var u := p.normalized()
	var h := terrain.height(u)
	return h < water_level - 0.4 and terrain.is_sea(u, h)


func water_radius() -> float:
	return radius + water_level


## A frozen lake / frozen sea under p (Glacia): the ice sheet, not snow-covered ground
func is_ice(p: Vector3) -> bool:
	return str(biome["water"]) == "ice" and terrain.height(p.normalized()) < water_level and not terrain.in_hollow(p)


## Distance from the centre of the surface of liquid water under / over p - the moving sea
## (with its waves), a lake, a river or a stream - or -INF where there is none
func liquid_surface(p: Vector3) -> float:
	var u := p.normalized()
	if str(biome["water"]) == "ocean" and terrain.is_sea(u):
		return water_radius() + wave_at(p)
	if tide_on and tide_r() > ground_r(p):
		return tide_r() + tide.wave_height(p)
	if flood and flood.depth_at(p) > 0.02:
		return radius + terrain.height(u) + flood.depth_at(p)
	if terrain.river_liquid == "water" and (not terrain.rivers.is_empty() or not terrain.lakes.is_empty()):
		var ws := terrain.water_surface(u)
		if ws > -INF:
			return radius + ws
	return -INF


## Something cuts through the sea surface at p (a rod, the capsule's hull): it pushes the water
## (the real simulated waves - a moving push draws the V-shaped wake) and leaves white foam
## behind. push: metres per step (0.01 .. 0.1), foam 0..1, size: width in metres
func water_wake(p: Vector3, push: float, foam: float, size: float) -> void:
	if water == null or str(biome["water"]) != "ocean":
		return
	water.wake(p, push, foam, size)


## Colour of what lies on the ground at p (for dust and powder thrown up): the ground's own
## colour, white powder on ice and snow, spray on water
func ground_color(p: Vector3) -> Color:
	var u := p.normalized()
	var h := terrain.height(u)
	if water_level > -900.0 and h < water_level:
		match str(biome["water"]):
			"ice", "ocean":
				return Color(0.9, 0.95, 1.0)
			"lava":
				return Color(0.4, 0.25, 0.2)
	var c := terrain.vertex_color(u, h, 1.0 - terrain.normal_at(u).dot(u)).linear_to_srgb()
	return Color(c.r, c.g, c.b, 1.0).lightened(0.1)


## Distance from the centre to the surface of water you can swim in here - the sea or a lake -
## or -INF where there is none (streams and small pools are too shallow to swim)
func swim_surface(p: Vector3) -> float:
	var u := p.normalized()
	if str(biome["water"]) == "ocean" and terrain.is_sea(u):
		return water_radius()
	if tide_on and tide_r() > radius + terrain.height(u) + 0.2:
		return tide_r()
	# flood water on the land (a tsunami): deep enough to swim in from about half a metre
	if flood:
		var fd := flood.depth_at(p)
		if fd > 0.25:
			return radius + terrain.height(u) + fd
	if not terrain.lakes.is_empty():
		var ls := terrain.lake_surface(u)
		if ls > -INF:
			return radius + ls
	return -INF


## ... with its waves: the sea and a tsunami lift what floats, a lake lies still
func water_top(p: Vector3) -> float:
	var s := swim_surface(p)
	if s > -INF and (absf(s - water_radius()) < 0.01 or (tide_on and absf(s - tide_r()) < 0.01)):
		s += wave_at(p)
	return s


## Depth of the sea or lake at p (0 = none)
func swim_depth(p: Vector3) -> float:
	var s := swim_surface(p)
	if s == -INF:
		return 0.0
	return maxf(0.0, s - terrain.surface_radius(p))


## How the water looks on each planet: [shallow, deep, far away / under water fog]
const WATER_LOOK := {
	"aquora": [Color("#4a8a84"), Color("#163448"), Color("#2a4a5e")],   # clear, muted green-blue over the sand of the shallows, deep blue-grey out at sea
	"verdis": [Color("#8cbb8a"), Color("#286049"), Color("#4a7c60")],   # (Dec 26) the water of Aquora, a little lighter and greener: rainforest
	"mycelia": [Color("#7a8aa8"), Color("#2a2a4a"), Color("#5a5a78")],
	"glacia": [Color("#8ab4bc"), Color("#2a5470"), Color("#7896a4")],
	"voltara": [Color("#6a7a9a"), Color("#1a2236"), Color("#5a6278")],
}


func water_look() -> Array:
	return WATER_LOOK.get(pid, [Color("#4a8684"), Color("#1a3a50"), Color("#3a5a6a")])

## Height of the moving sea surface (waves) above the calm sea level at p (0 without a sea)
func wave_at(p: Vector3) -> float:
	if tide_on:
		return tide.wave_height(p)
	return water.wave_height(p) if water != null else 0.0


## A ring wave on the sea starting at p. strength 0.05 .. 2.5; size = width of the rings
## (0.15 a hand or a small animal, 0.4 the explorer, 1 the capsule, 3 a crash)
func add_ripple(p: Vector3, strength: float, size := -1.0) -> void:
	if size < 0.0:
		size = clampf(strength * 1.2, 0.15, 3.0)
	if tide_on:
		tide.add_ripple(p, strength, size)
	elif water != null:
		water.add_ripple(p, strength, size)
	if rivers_node != null:
		rivers_node.add_ripple(p, strength, size)


## Splash with droplets, spray, ring waves and sound. size: 0.05 a hand .. 0.3 the explorer
## jumping in .. 1 the capsule landing .. 4 a crash. The rings and drops grow with it.
func splash(p: Vector3, size: float) -> void:
	var u := p.normalized()
	# on the sea, a lake, a stream or a pool: the drops fly up from its surface
	var sr := swim_surface(p)
	if sr == -INF:
		var ws := terrain.water_surface(u)
		sr = radius + ws if ws > -INF else p.length()
	Effects.splash(self, u * sr, u, size)
	if str(biome["water"]) == "ocean" and absf(sr - water_radius()) < 0.01:
		add_ripple(p, clampf(0.25 + size * 0.5, 0.2, 2.5), clampf(0.2 + size * 0.7, 0.15, 3.5))
	make_noise(p, clampf(size * 2.0, 0.3, 3.0))
	if size > 0.6 and str(biome["water"]) == "ocean" and absf(sr - water_radius()) < 0.01:
		add_ripple(p, clampf(size * 0.3, 0.2, 1.5), clampf(size * 1.4, 0.3, 4.0))
	play_sfx("splash" if size > 0.45 else "swim", clampf(0.2 + size * 0.35, 0.15, 1.0), p, 9.0, clampf(1.25 - size * 0.18, 0.75, 1.2))


## A sound of this planet (Ears); at: where it comes from, near: up to there at full strength (0: the
## volume already counts the distance)
var ears: Ears = null
func play_sfx(sound: String, volume := 1.0, at: Variant = null, near := 7.0, pitch := 1.0) -> void:
	if ears != null:
		ears.play(sound, volume, at, near, pitch)


# ================================================================== walking helpers
## Distance from the centre of the ground a walker stands on (frozen lakes can be walked on)
func walk_radius(p: Vector3) -> float:
	var g := ground_r(p)
	if str(biome["water"]) == "ice" and g < radius + water_level and not terrain.in_hollow(p):
		return radius + water_level
	return g


## Deep water and lava can't be walked into
func walk_blocked(p: Vector3) -> bool:
	var kind := str(biome["water"])
	var h := terrain.height(p.normalized())
	# lava rivers can't be waded through
	if terrain.river_liquid == "lava" and not terrain.rivers.is_empty() and terrain.river_surface(p.normalized()) > -INF:
		return true
	if kind == "ocean":
		return h < water_level - 0.9 and terrain.is_sea(p.normalized(), h)
	if kind == "lava":
		return h < water_level + 0.25 and not terrain.in_hollow(p)
	return false


## Distance from the centre of whatever is below p: ground or the sea / ice / lava
func floor_radius(p: Vector3) -> float:
	var g := ground_r(p)
	if water_level < -900.0 or g >= radius + water_level:
		return g
	if str(biome["water"]) != "ocean":
		return g if terrain.in_hollow(p) else radius + water_level
	return radius + water_level if terrain.is_sea(p.normalized()) else g


func ground_point(p: Vector3, lift := 0.0) -> Vector3:
	return terrain.ground_point(p, lift)


## Distance of the ground from the centre exactly as it is DRAWN (the same triangles as the
## visible mesh at its current detail). Everything that walks or lands uses this, so what you
## see is what you stand on - no sinking into the ground or floating above it.
func ground_r(p: Vector3) -> float:
	if terrain_lod:
		var h := terrain_lod.surface_height(p.normalized())
		if h > -INF:
			return radius + h
	return terrain.surface_radius(p)


# ================================================================== solid obstacles
## Obstacles are [position, radius, who] (who: 0 everyone, 1 walkers only (detailed outlines
## of rocks and cliffs), 2 the capsule only (one rough sphere around a big landform)).
## A grid of 6 m cells finds the few near ones quickly.
const OB_CELL := 6.0
const OB_MARGIN := 1.5
var obstacle_grid := {}
var _grid_count := -1


func _okey(p: Vector3) -> Vector3i:
	return Vector3i(floori(p.x / OB_CELL), floori(p.y / OB_CELL), floori(p.z / OB_CELL))


## The obstacles that can touch something at p (within OB_MARGIN of their edge)
func obstacles_near(p: Vector3) -> Array:
	_sync_grid()
	return obstacle_grid.get(_okey(p), [])


## The grid follows the obstacle list: new ones (appended) are added on their own, a new list
## (after a blast) is sorted in completely
var _grid_src: Array = []


func _sync_grid() -> void:
	if not is_same(_grid_src, obstacles) or obstacles.size() < _grid_count:
		_rebuild_obstacle_grid()
	elif obstacles.size() > _grid_count:
		_grid_insert(_grid_count)
		_grid_count = obstacles.size()


func _rebuild_obstacle_grid() -> void:
	obstacle_grid.clear()
	_grid_src = obstacles
	_grid_insert(0)
	_grid_count = obstacles.size()


func _grid_insert(from: int) -> void:
	for oi in range(from, obstacles.size()):
		var o: Array = obstacles[oi]
		var c: Vector3 = o[0]
		var r := float(o[1]) + OB_MARGIN
		var lo := _okey(c - Vector3.ONE * r)
		var hi := _okey(c + Vector3.ONE * r)
		for x in range(lo.x, hi.x + 1):
			for y in range(lo.y, hi.y + 1):
				for z in range(lo.z, hi.z + 1):
					var key := Vector3i(x, y, z)
					if not obstacle_grid.has(key):
						obstacle_grid[key] = []
					var lst: Array = obstacle_grid[key]
					lst.append(o)


## Outline of a solid prop at the height where you walk into it: its triangles between 2 cm and
## 2.4 m above its base are sampled onto a 0.5 m grid; every filled cell becomes a small round
## obstacle (walkers only). Arches stay open underneath, long cliffs are solid along their whole
## length, a boulder is as wide as it looks.
## The part of a prop at body height (0..2.2 m above its base): [centre (planet space), radius],
## or [] when nothing of it is that low
func _low_outline(n: Node3D, d: Vector3) -> Array:
	var base := n.position
	var pts := PackedVector3Array()
	var top := 0.0
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var xf := mi.transform
		var par := mi.get_parent()
		while par != null and par != self:
			var p3 := par as Node3D
			if p3:
				xf = p3.transform * xf
			par = par.get_parent()
		for si in mi.mesh.get_surface_count():
			var vs: PackedVector3Array = Geo.arrays(mi.mesh, si)[Mesh.ARRAY_VERTEX]
			var stp := maxi(1, vs.size() / 500)
			for vi in range(0, vs.size(), stp):
				var w := xf * vs[vi]
				var hgt := (w - base).dot(d)
				top = maxf(top, hgt)
				if hgt < 2.2:
					pts.append(w)
	if pts.is_empty():
		return []
	var cen := Vector3.ZERO
	for q in pts:
		cen += q
	cen /= pts.size()
	var r := 0.0
	for q in pts:
		var rel := q - cen
		rel -= d * rel.dot(d)
		r = maxf(r, rel.length())
	cen -= d * (cen - base).dot(d)
	return [cen, r, top]


func _footprint(n: Node3D, d: Vector3) -> void:
	var cell := 0.5
	var base := n.position
	var t1 := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
	var t2 := d.cross(t1)
	var cells := {}
	var tops := {}
	var lands := {}
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		# transform of the mesh relative to the planet (the prop is not in the tree yet maybe)
		var xf := mi.transform
		var par := mi.get_parent()
		while par != null and par != self:
			var p3 := par as Node3D
			if p3:
				xf = p3.transform * xf
			par = par.get_parent()
		for si in mi.mesh.get_surface_count():
			var arr := Geo.arrays(mi.mesh, si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ids: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var pts: Array = []
			if ids.size() >= 3:
				var tri_n := ids.size() / 3
				var stp := maxi(1, tri_n / 1800)
				for ti in range(0, tri_n, stp):
					var a := vs[ids[ti * 3]]
					var b := vs[ids[ti * 3 + 1]]
					var cc := vs[ids[ti * 3 + 2]]
					pts.append_array([a, b, cc, (a + b + cc) / 3.0, (a + b) * 0.5, (b + cc) * 0.5, (cc + a) * 0.5])
			else:
				var stp2 := maxi(1, vs.size() / 4000)
				for vi in range(0, vs.size(), stp2):
					pts.append(vs[vi])
			for q: Vector3 in pts:
				var w := xf * q
				var rel := w - base
				var key0 := Vector2i(roundi(rel.dot(t1) / cell), roundi(rel.dot(t2) / cell))
				# (Dec 26: how high above the ground right there, not above the middle of the rock: on a slope the
				# lower side of a cliff was open and the way into a cave was closed)
				if not lands.has(key0):
					lands[key0] = radius + terrain.height((base + (t1 * key0.x + t2 * key0.y) * cell).normalized())
				var hgt := w.length() - float(lands[key0])
				if hgt < 0.02:
					continue
				tops[key0] = maxf(float(tops.get(key0, 0.0)), w.length())
				# (Dec 23) only what is lower than your head is a wall: under an overhang or an arch
				# you walk through
				if hgt > 1.45:
					continue
				cells[key0] = true
	# (Dec 16) every cell also knows how high the rock is there: you can climb and stand on
	# rocks and cliffs (cells with nothing at body height - under an arch - only carry you)
	for key: Vector2i in tops:
		var cp := base + (t1 * key.x + t2 * key.y) * cell
		obstacles.append([cp.normalized() * (float(lands[key]) + 0.3), cell * 0.75, 1 if cells.has(key) else 3, null, float(tops[key])])


## Landing is allowed on fairly flat, dry ground (frozen lakes count as ground)
func can_land(p: Vector3) -> bool:
	if str(biome["water"]) == "ice":
		return terrain.slope(p) < 0.3 or terrain.height(p.normalized()) < water_level
	return terrain.is_dry(p) and terrain.slope(p) < 0.3


func up_at(p: Vector3) -> Vector3:
	return p.normalized()


# ================================================================== sky, light, atmosphere
func _environment() -> void:
	var we := WorldEnvironment.new()
	env = air()
	(env.sky.sky_material as ShaderMaterial).set_shader_parameter("stars", _star_texture())
	env.ambient_light_color = Color(biome["ambient"]).lerp(Color.WHITE, 0.35)
	base_ambient = float(biome["ambient_energy"]) * 1.25
	env.ambient_light_energy = base_ambient
	env.fog_light_color = biome["fog"]
	base_fog = float(biome["fog_density"]) * 0.58
	env.fog_density = base_fog
	we.environment = env
	add_child(we)


## The kind of air every planet has (Commission prepares the graphics in the same one)
static func air() -> Environment:
	var e := Environment.new()
	var sky := Sky.new()
	# (Dec 27: from the beginning the sky and the light of SpaceSky. The page that prepares the programs after an
	# update uses this air: with the old light it prepared 106 programs that no planet ever used, and all of
	# them were made again while you were landing - half a minute)
	var sm := ShaderMaterial.new()
	sm.shader = ShaderStore.of(SpaceSky.SKY_SHADER)
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_sky_contribution = 0.75
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# (Dec 23) a film-like curve: bright sun without burnt-out whites, deep but open shadows
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_white = 3.2
	# a gentle, natural grade over everything (props and animals have their own colours too)
	# (Dec 24: the colours of old film, see Retro)
	Retro.grade(e)
	e.tonemap_exposure = 1.15
	e.glow_enabled = not optimize    # (Dec 21: the glow passes cost the graphics chip several ms)
	e.glow_intensity = 0.7
	e.glow_bloom = 0.08
	e.glow_hdr_threshold = 0.9
	e.fog_enabled = true
	e.fog_density = 0.005
	e.fog_sky_affect = 0.0
	# (Dec 26) distant hills take on the colour of the sky behind them (from the soft sky of SpaceSky), and the
	# haze glows towards the sun
	e.fog_aerial_perspective = 0.65
	e.fog_sun_scatter = 0.12
	return e


## Sunlight with shadows, the same kind everywhere
static func sunlight() -> DirectionalLight3D:
	var s := DirectionalLight3D.new()
	s.shadow_enabled = true
	# (Dec 16: one shadow pass, not two: every shadow split draws the scene again - on the small
	# planets 35 m of shadows is enough)
	s.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if optimize else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	s.directional_shadow_max_distance = 26.0 if optimize else 120.0
	s.directional_shadow_blend_splits = false
	# a smaller shadow map with a light soft filter: sharp enough within 40 m, much cheaper
	RenderingServer.directional_shadow_atlas_set_size((2048 if Gfx.sharp() else 1024) if optimize else 4096, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW if optimize else RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
	return s


func _sun() -> void:
	sun = sunlight()
	sun.light_color = biome["sun_color"]
	base_sun = float(biome["sun_energy"]) * 1.22      # (the ground is darker now - real soil and grass - and gets real sunlight)
	sun.light_energy = base_sun
	# a light shines along its -Z: point it from the sun towards the planet
	sun.basis = Basis.looking_at(-sun_dir, Vector3.UP if absf(sun_dir.y) < 0.95 else Vector3.RIGHT)
	add_child(sun)
	# the sun itself, bigger the closer the planet is
	var disk := MeshInstance3D.new()
	sun_disk = disk
	disk.mesh = WorldProps.sphere(1.0, 24, 12)
	disk.material_override = _sky_body_mat(Color(biome["sun_color"]).lerp(Color.WHITE, 0.5), true)
	disk.scale = Vector3.ONE * 2000.0 * tan(deg_to_rad(float(biome["sun_size"]) * 0.3))
	disk.position = sun_dir * 2000.0
	disk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(disk)
	# (the other planets are now real: SpaceSky draws them at their system positions)
	var body: Array = biome["sky_body"]
	if false and str(body[0]) != "":
		var other := Game.planet(Game.planet_index(str(body[0])))
		var m := MeshInstance3D.new()
		m.mesh = WorldProps.sphere(1.0, 32, 16)
		var mat := _sky_body_mat(other["color"], false)
		mat.set_shader_parameter("sun_dir", sun_dir)
		sky_body_mat = mat
		m.material_override = mat
		var dir: Vector3 = body[1]
		dir = dir.normalized()
		m.position = dir * 1900.0
		m.scale = Vector3.ONE * 1900.0 * float(body[2])
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)


func _sky_body_mat(col: Color, emissive: bool) -> ShaderMaterial:
	var s := ShaderStore.of("""
shader_type spatial;
render_mode unshaded, fog_disabled;
uniform vec4 col : source_color;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform float emissive = 0.0;
varying vec3 wn;
void vertex() { wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz); }
void fragment() {
	float l = clamp(dot(wn, normalize(sun_dir)), 0.0, 1.0);
	ALBEDO = mix(col.rgb * (0.06 + 0.94 * l), col.rgb * 3.0, emissive);
}
""")
	var m := ShaderMaterial.new()
	m.shader = s
	m.set_shader_parameter("col", col)
	m.set_shader_parameter("emissive", 1.0 if emissive else 0.0)
	return m


## (Dec 23) the night sky: a painted star field with the Milky Way, dust lanes and nebulae
func _star_texture() -> Texture2D:
	return load("res://art/nature/stars.jpg") as Texture2D


## The moon: it stands opposite the sun, so it lights the night (see _update_sun)
var moon: MeshInstance3D = null
var moon_dir := Vector3.UP
var moon_mat: ShaderMaterial = null
const MOON := """
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
uniform sampler3D noise3 : filter_linear, repeat_enable;
uniform vec4 tint : source_color = vec4(0.8, 0.82, 0.88, 1.0);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
varying vec3 p;
varying vec3 wn;
void vertex() { p = VERTEX; wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz); }
void fragment() {
	float m = texture(noise3, p * 0.42 + 0.2).r;
	float f = texture(noise3, p * 1.7).g;
	float g = texture(noise3, p * 5.0).b;
	// dark plains, bright highlands, small craters with bright rims
	float sea = smoothstep(0.42, 0.56, m * 0.75 + f * 0.25);
	float cr = smoothstep(0.60, 0.66, g) - smoothstep(0.68, 0.76, g) * 1.4;
	vec3 c = tint.rgb * (mix(0.30, 0.86, sea) + (f - 0.5) * 0.35 + cr * 0.12);
	float l = smoothstep(-0.05, 0.55, dot(normalize(wn), normalize(sun_dir)));
	float rim = pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 0.45);
	ALBEDO = c * (0.03 + 2.3 * l) * mix(0.55, 1.0, rim);
}
"""


func _make_moon() -> void:
	moon_dir = (-sun_dir).rotated(Vector3(0.6, 0.2, -0.77).normalized(), 0.55).normalized()
	moon = MeshInstance3D.new()
	moon.mesh = WorldProps.sphere(1.0, 32, 16)
	moon_mat = ShaderMaterial.new()
	moon_mat.shader = ShaderStore.of(MOON)
	moon_mat.set_shader_parameter("noise3", Looks.noise3())
	moon_mat.set_shader_parameter("tint", Color("#dfe4f2").lerp(Color(biome["sky_horizon"]), 0.18))
	moon.material_override = moon_mat
	moon.scale = Vector3.ONE * 1500.0 * tan(deg_to_rad(2.6))
	moon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(moon)


func _atmosphere() -> void:
	var thin := pid == "pebble"           # an asteroid has almost no air
	var top := radius + (18.0 if thin else 55.0) * SphereTerrain.FEATURE_SCALE * 1.2
	var m := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = top
	sm.height = top * 2.0
	sm.radial_segments = 64
	sm.rings = 32
	m.mesh = sm
	atmo_mat = ExploreShaders.material("atmosphere", {
		"sky_color": biome["sky_top"], "horizon_color": Color(biome["sky_horizon"]).lerp(Color(biome["sky_top"]), 0.3), "sun_dir": sun_dir,
		"planet_r": radius - 2.0, "atmo_r": top, "density": 0.12 if thin else 1.0})
	# (Dec 24) always first the air, then the clouds: both shells have the same middle, so their order was
	# left to chance - and sometimes the sky was painted over the clouds
	atmo_mat.render_priority = -3
	m.material_override = atmo_mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)


# ================================================================== water, ice, lava, clouds
func _water() -> void:
	var kind := str(biome["water"])
	if pid == "verdis":
		tide = WaterSurface.new()
		tide.name = "Tide"
		add_child(tide)
		tide.setup(self, float(SphereTerrain.STORM_UNDER[pid]), TIDE_LOOK)
		tide.set_param("silt", 1.0)
		tide.visible = false
		tide.process_mode = Node.PROCESS_MODE_DISABLED
	if kind == "":
		return
	var m := MeshInstance3D.new()
	var sm := SphereMesh.new()
	var r := radius + water_level
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 160
	sm.rings = 80
	m.mesh = sm if kind == "ocean" else _holed(sm)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	match kind:
		"ocean":
			# the sea: fine moving patch around you + simple far sphere (WaterSurface)
			m.queue_free()
			water = WaterSurface.new()
			water.name = "Sea"
			add_child(water)
			water.setup(self)
			flood = FloodSim.new()
			add_child(flood)
			flood.setup(self)
			return
		"ice":
			# clear ice with dark blue depth below it
			m.material_override = WorldProps.std(Color("#8fd0ff"), 0.02, 0.35, Color("#2f6fd0"), 0.3, 0.7)
			var deep := MeshInstance3D.new()
			var dm := SphereMesh.new()
			dm.radius = r - 1.2
			dm.height = dm.radius * 2.0
			dm.radial_segments = 96
			dm.rings = 48
			deep.mesh = _holed(dm)
			deep.material_override = WorldProps.std(Color("#0a2a6a"), 0.3, 0.0, Color("#0a3a8a"), 0.4)
			deep.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(deep)
			ice_marks = IceScratches.new()
			ice_marks.name = "IceScratches"
			add_child(ice_marks)
		"lava":
			m.material_override = ExploreShaders.material("lava_sphere")
	add_child(m)


## A sphere of ice or lava with a hole where the deep hollow goes down through it
func _holed(sm: SphereMesh) -> Mesh:
	if terrain.refuge.is_empty() or str(terrain.refuge[0]) != "hollow":
		return sm
	var a := sm.get_mesh_arrays()
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var out := PackedInt32Array()
	var c: Vector3 = terrain.refuge[1]
	var near := cos(float(terrain.refuge[2]) * 0.86 / radius)
	for i in range(0, ix.size(), 3):
		var m := (v[ix[i]] + v[ix[i + 1]] + v[ix[i + 2]]).normalized()
		if m.dot(c) < near:
			out.append_array(PackedInt32Array([ix[i], ix[i + 1], ix[i + 2]]))
	a[Mesh.ARRAY_INDEX] = out
	var o := ArrayMesh.new()
	o.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return o


func _clouds() -> void:
	var cfg := {"voltara": [Color(0.16, 0.15, 0.3, 0.95), 0.42, 0.02], "aquora": [Color(1, 1, 1, 0.85), 0.55, 0.006],
		"verdis": [Color(1, 1, 1, 0.8), 0.56, 0.005], "glacia": [Color(0.92, 0.95, 1.0, 0.7), 0.55, 0.008],
		"mycelia": [Color(0.45, 0.32, 0.55, 0.8), 0.5, 0.004], "ferrum": [Color(0.25, 0.12, 0.08, 0.85), 0.5, 0.01]}
	if not cfg.has(pid):
		return
	var c: Array = cfg[pid]
	var m := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius + 42.0 * SphereTerrain.FEATURE_SCALE * 1.2
	sm.height = sm.radius * 2.0
	sm.radial_segments = 64
	sm.rings = 32
	m.mesh = sm
	cloud_cover = float(c[1])
	cloud_speed = float(c[2])
	cloud_r = sm.radius
	clouds_mat = ExploreShaders.material("cloud_shell", {"color": c[0], "cover": c[1], "speed": c[2], "sun_dir": sun_dir, "shell_r": sm.radius})
	clouds_mat.render_priority = -2
	m.material_override = clouds_mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)


# ================================================================== placing things on the sphere
func _random_dir() -> Vector3:
	return Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()


## A direction about `dist` metres (along the ground) away from `from`
func _dir_near(from: Vector3, dist: float) -> Vector3:
	var f := from.normalized() if from.length_squared() > 1.0 else landing_dir
	var b := SphereTerrain.surface_basis(f, rng.randf() * TAU)
	return f.rotated(b.x, dist / radius).normalized()


func _free(p: Vector3, r: float) -> bool:
	# (through the grid: only obstacles in the cells around p - fast with thousands of plants)
	_sync_grid()
	var lo := _okey(p - Vector3.ONE * maxf(r - OB_MARGIN, 0.0))
	var hi := _okey(p + Vector3.ONE * maxf(r - OB_MARGIN, 0.0))
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1):
				for o: Array in obstacle_grid.get(Vector3i(x, y, z), []):
					var q: Vector3 = o[0]
					if p.distance_to(q) < r + float(o[1]):
						return false
	return true


## Stands n on the ground in direction d (turned randomly around "up")
func _stand(n: Node3D, d: Vector3, sink := 0.08) -> Vector3:
	var p := ground_point(d, -sink)
	n.basis = SphereTerrain.surface_basis(d, rng.randf() * TAU)
	n.position = p
	return p


## Is there no river, pool, lake or sea within r metres?
func _dry_round(d: Vector3, r: float) -> bool:
	if water_level < -900.0 and terrain.rivers.is_empty() and terrain.lakes.is_empty():
		return true
	var b := SphereTerrain.surface_basis(d, 0.0)
	for i in 8:
		var a := TAU * i / 8.0
		if not terrain.is_dry((d * radius + (b.x * cos(a) + b.z * sin(a)) * r).normalized()):
			return false
	return true


## The way down from here (m per m), 0 on flat ground
func _downhill(d: Vector3, r := 5.0) -> Vector3:
	var b := SphereTerrain.surface_basis(d, 0.0)
	var hx := terrain.height((d * radius + b.x * r).normalized()) - terrain.height((d * radius - b.x * r).normalized())
	var hz := terrain.height((d * radius + b.z * r).normalized()) - terrain.height((d * radius - b.z * r).normalized())
	return -(b.x * hx + b.z * hz) / (2.0 * r)


## Is the ground r metres around here an even slope (no edge, no hole deeper than most metres)?
func _even_round(d: Vector3, r: float, most: float) -> bool:
	var b := SphereTerrain.surface_basis(d, 0.0)
	var dn := _downhill(d, r)
	var h0 := terrain.height(d)
	for i in 8:
		var a := TAU * i / 8.0
		var o := (b.x * cos(a) + b.z * sin(a)) * r
		if absf(terrain.height((d * radius + o).normalized()) - (h0 - dn.dot(o))) > most:
			return false
	return true


## (Dec 26) What stands on a slope used to be put down with its middle on the ground: the downhill side of cliffs,
## caves, basalt and spires hung up to three metres in the air, and flat stones lay under the earth. Now every
## thing knows its feet (the lowest point in each of eight directions). Wide rocks lean with the slope a little,
## then it sinks until its highest foot touches - and what is hidden completely comes up again.
const LEANS := ["cliff", "cave", "rock_arch", "ice_arch", "glacier", "boulder", "dark_rock", "snow_rock", "beach_rock", "mossy_rock", "jungle_rock", "savanna_rock", "bank_rock", "moss_mound", "obsidian", "sulfur", "glass_rock", "debris", "geyser", "fumarole", "penitente"]

static func _feet_of(mesh: Mesh) -> Dictionary:
	if mesh.has_meta("feet"):
		return mesh.get_meta("feet")
	var pts: Array = []
	pts.resize(8)
	pts.fill(Vector3.INF)
	var top := Vector3(0.0, -INF, 0.0)
	for s in mesh.get_surface_count():
		var arr := Geo.arrays(mesh, s)
		if arr.is_empty() or arr[Mesh.ARRAY_VERTEX] == null:
			continue
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var c := mesh.get_aabb().get_center()
		var step := maxi(1, v.size() / 1800)
		for i in range(0, v.size(), step):
			var p := v[i]
			var k := int(fposmod(atan2(p.z - c.z, p.x - c.x), TAU) / TAU * 7.9999)
			if p.y < (pts[k] as Vector3).y:
				pts[k] = p
			if p.y > top.y:
				top = p
	var out := {"feet": pts.filter(func(p: Vector3) -> bool: return p != Vector3.INF), "top": top}
	mesh.set_meta("feet", out)
	return out


## parts = [[mesh, where it is], ...] of one thing that stands at p. Returns how it has to move: [turn, shift
## along up]. wide = how far from its middle a foot may be (a tree stands on its trunk, not on its lianas)
func _settle_by(parts: Array, p: Vector3, kind: String, wide := INF) -> Array:
	var up := p.normalized()
	var feet := PackedVector3Array()
	var low := INF
	var high := -INF
	# (a rock stands on its body, not on a stalactite or the dark back wall of a cave)
	var body := 0.0
	if kind in LEANS:
		for e: Array in parts:
			body = maxf(body, ((e[1] as Transform3D).basis.get_scale() * (e[0] as Mesh).get_aabb().size).length())
	for e: Array in parts:
		var f := _feet_of(e[0])
		var xf: Transform3D = e[1]
		if body > 0.0 and (xf.basis.get_scale() * (e[0] as Mesh).get_aabb().size).length() < body * 0.5:
			continue
		for q: Vector3 in f["feet"]:
			var w := xf * q
			var r := w - p
			if (r - up * r.dot(up)).length() > wide:
				continue
			feet.append(w)
			low = minf(low, r.dot(up))
		if not (f["feet"] as Array).is_empty():
			high = maxf(high, (xf * (f["top"] as Vector3) - p).dot(up))
	if feet.is_empty() or high <= low:
		return [Basis.IDENTITY, 0.0]
	var tall := high - low
	var ring := clampf(tall * 0.12, 0.08, 0.35)
	var stand := PackedVector3Array()
	for w: Vector3 in feet:
		if (w - p).dot(up) < low + ring:
			stand.append(w)
	var turn := Basis.IDENTITY
	if kind in LEANS and stand.size() >= 3:
		# the slope under its feet (least squares: how much higher the ground is per metre in two directions)
		var b := SphereTerrain.surface_basis(up, 0.0)
		var sxx := 0.02
		var syy := 0.02
		var sxh := 0.0
		var syh := 0.0
		var mid := terrain.height(up)
		for w: Vector3 in stand:
			var r := w - p
			var x := r.dot(b.x)
			var y := r.dot(b.z)
			var h := terrain.height(w.normalized()) - mid
			sxx += x * x
			syy += y * y
			sxh += x * h
			syh += y * h
		var nrm := (up - b.x * (sxh / sxx) - b.z * (syh / syy)).normalized()
		var ang := minf(up.angle_to(nrm), 0.26)
		var ax := up.cross(nrm)
		if ang > 0.02 and ax.length() > 0.001:
			turn = Basis(ax.normalized(), ang)
	var gap := -INF
	for w: Vector3 in stand:
		var q := p + turn * (w - p)
		gap = maxf(gap, q.length() - radius - terrain.height(q.normalized()))
	var shift := 0.0
	if gap > 0.06:
		shift = -minf(gap - 0.03, tall * 0.42)
	# is anything of it left above the ground?
	var over := high + shift + (p.length() - radius - terrain.height(up))
	if tall < 1.6 and over < tall * 0.4:
		shift += minf(tall * 0.45 - over, tall)
	return [turn, shift]


## ... for a thing of its own (n stands at d already)
func _settle_down(n: Node3D, kind := "", wide := INF) -> void:
	var parts: Array = []
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf := mi.transform
		var par := mi.get_parent()
		while par != null and par != n:
			if par is Node3D:
				xf = (par as Node3D).transform * xf
			par = par.get_parent()
		parts.append([mi.mesh, n.transform * xf])
	if parts.is_empty():
		return
	var s := _settle_by(parts, n.position, kind, wide)
	n.basis = (s[0] as Basis) * n.basis
	n.position += n.position.normalized() * float(s[1])


## ... and for one of many copies
func _settle_xf(tmpl: Node3D, xf: Transform3D, kind: String, wide := INF) -> Transform3D:
	var parts: Array = []
	for e: Array in _template_parts(tmpl):
		parts.append([(e[0] as MeshInstance3D).mesh, xf * (e[1] as Transform3D)])
	var s := _settle_by(parts, xf.origin, kind, wide)
	return Transform3D((s[0] as Basis) * xf.basis, xf.origin + xf.origin.normalized() * float(s[1]))


func _find_dir(around: Vector3, dist: float, max_slope := 0.25) -> Vector3:
	for i in 60:
		var d := _dir_near(around, dist + i * 0.6)
		if terrain.is_dry(d) and terrain.slope(d) < max_slope and _free(ground_point(d), 4.0):
			return d
	return _dir_near(around, dist)


## Umbra spires on an occupied planet: black, jagged towers with glowing red veins and a red
## light at the top, around the landing place and scattered over the planet
var spires: Array = []
func _umbra_spires() -> void:
	var black := StandardMaterial3D.new()
	black.albedo_color = Color(0.05, 0.04, 0.06)
	black.metallic = 0.7
	black.roughness = 0.35
	var vein := StandardMaterial3D.new()
	vein.albedo_color = Color(0.4, 0.02, 0.04)
	vein.emission_enabled = true
	vein.emission = Color(1.0, 0.1, 0.15)
	vein.emission_energy_multiplier = 3.0
	var r2 := RandomNumberGenerator.new()
	r2.seed = hash(pid + "umbra")
	for i in 14:
		var d := _find_dir(landing_dir, 30.0 + i * 26.0 + r2.randf() * 20.0, 0.3)
		var n := Node3D.new()
		add_child(n)
		_stand(n, d, -0.3)
		var hgt := r2.randf_range(9.0, 22.0)
		# a twisted, jagged tower of black shards
		for k in 5:
			var seg := MeshInstance3D.new()
			var w := (1.0 - k / 6.0) * r2.randf_range(1.1, 1.6)
			seg.mesh = WorldProps.cyl(w * 0.5, w, hgt / 5.0, 5)
			seg.material_override = black
			seg.position = Vector3(r2.randf_range(-0.2, 0.2) * k, hgt / 5.0 * (k + 0.5), 0)
			seg.rotation = Vector3(r2.randf_range(-0.12, 0.12), r2.randf() * TAU, r2.randf_range(-0.12, 0.12))
			n.add_child(seg)
			var vn := MeshInstance3D.new()
			vn.mesh = WorldProps.cyl(w * 0.53, w * 1.03, hgt / 5.0 * 0.12, 5)
			vn.material_override = vein
			vn.position = seg.position + Vector3(0, hgt / 10.0 - 0.1, 0)
			vn.rotation = seg.rotation
			n.add_child(vn)
		var top := OmniLight3D.new()
		top.light_color = Color(1.0, 0.12, 0.15)
		top.light_energy = 2.5
		top.omni_range = 14.0
		top.position = Vector3(0, hgt + 0.5, 0)
		n.add_child(top)
		obstacles.append([n.position, 1.6])
		spires.append(n)


## The shard mine (if it was built): it stands where the player set it up. There are no fixed
## building sites any more - the player chooses the place (M), and the place decides how well
## the mine survives the planet's danger (mine_safety).
func _sites() -> void:
	var mp := Game.mine_pos(pid)
	if mp != Vector3.ZERO:
		place_mine_site(mp)


func place_mine_site(p: Vector3) -> BuildSite:
	var s := BuildSite.new()
	add_child(s)
	# (on the surface you walk on - also on snow, ice and frozen lakes)
	var d := p.normalized()
	s.basis = SphereTerrain.surface_basis(d, rng.randf() * TAU)
	var gp := d * (floor_radius(d * radius) - 0.1)
	s.position = gp
	s.setup(pid, 0, pl["accent"])
	sites.append(s)
	obstacles.append([gp, 2.4])
	return s


func remove_mine_site() -> void:
	for s: BuildSite in sites:
		for i in range(obstacles.size() - 1, -1, -1):
			var o: Array = obstacles[i]
			var op: Vector3 = o[0]
			if op.distance_to(s.position) < 0.5:
				obstacles.remove_at(i)
		s.queue_free()
	sites.clear()


## How well a spot shields a shard mine from this planet's danger: 0 (it will be wrecked
## often) .. 1 (never). The player is not told - they find out by experience:
##  Pebble   meteors come in low and flat: deep in a crater the walls catch them
##  Glacia   blizzards sweep the open snow: a deep hollow is out of the wind
##  Mycelia  spore clouds pool in the low places: high ground stays clear
##  Aquora   tsunamis flood the low land: high above the sea is safe
##  Verdis   the jungle overgrows everything near trees: open ground is safe
##  Ferrum   ember storms: big rocks close by (or a deep hollow) catch the embers
##  Voltara  lightning strikes high points: a hollow is safe
##  Solara   blazing heat: shade from big rocks or a deep crater
func mine_safety(p: Vector3) -> float:
	var u := p.normalized()
	var h := terrain.height(u)
	var bs := SphereTerrain.surface_basis(u, 0.0)
	var ring_max := -INF
	var ring_avg := 0.0
	for dist: float in [10.0, 20.0, 30.0]:
		var sum := 0.0
		for i in 8:
			var a := i * TAU / 8.0
			var q := (u * radius + (bs.x * cos(a) + bs.z * sin(a)) * dist).normalized()
			sum += terrain.height(q)
		ring_max = maxf(ring_max, sum / 8.0)
		ring_avg += sum / 24.0
	var depth := ring_max - h          # > 0: lies in a crater / hollow
	var rise := h - ring_avg           # > 0: stands on a hill
	var cover := 0                     # big rocks and trees close by
	for o: Array in obstacles:
		var op: Vector3 = o[0]
		if float(o[1]) > 0.8 and op.distance_to(p) < 14.0 and op.distance_to(p) > 2.6:
			cover += 1
	var safe := 0.0
	match pid:
		"pebble":
			safe = smoothstep(1.5, 6.0, depth)
		"glacia", "voltara":
			safe = smoothstep(0.5, 4.0, depth)
		"mycelia":
			safe = smoothstep(0.5, 4.0, rise)
		"aquora":
			safe = smoothstep(1.5, 8.0, h - water_level)
		"verdis":
			safe = clampf(1.0 - cover / 3.0, 0.0, 1.0)
		"ferrum":
			safe = maxf(clampf(cover / 3.0, 0.0, 1.0), smoothstep(2.0, 8.0, depth) * 0.8)
		"solara":
			safe = maxf(clampf(cover / 3.0, 0.0, 1.0), smoothstep(3.0, 8.0, depth))
		_:
			safe = 0.5
	last_safety_info = "depth %.1f m, rise %.1f m, above sea %.1f m, cover %d -> safety %.2f" % [depth, rise, h - water_level, cover, safe]
	return safe

var last_safety_info := ""


## (Dec 18) How safe YOU are here from the planet's deadly hazard (0 .. 1): the same rules as for
## the mine, except Verdis (the monsoon flood: high ground) - and the refuge is always safe
func player_safety(p: Vector3) -> float:
	# (Dec 26: one height for the whole planet - see SphereTerrain.STORM_OVER; no more half safe dents and
	# vague hills)
	var h := p.length() - radius
	if SphereTerrain.STORM_OVER.has(pid):
		var lv := float(SphereTerrain.STORM_OVER[pid])
		return 1.0 - smoothstep(lv - 0.5, lv + 0.4, h)
	if SphereTerrain.STORM_UNDER.has(pid):
		var lv2 := float(SphereTerrain.STORM_UNDER[pid])
		return smoothstep(lv2 - 0.3, lv2 + 0.3, h)
	return mine_safety(p)


func _objects() -> void:
	var ids: Array = biome["objects"].duplicate()
	ids.append("umbra_ruin")
	var k := 0
	for id: String in ids:
		k += 1
		# spread around the whole planet: some near, some on the far side
		var d := _find_dir(landing_dir, radius * (0.35 + 0.9 * k), 0.35)
		var o := FieldObject.new()
		add_child(o)
		var p := _stand(o, d)
		o.setup(id)
		_settle_down(o)
		objects.append(o)
		obstacles.append([p, 1.4])


## How many of each prop: the Biomes counts are for 200 x 200 m, scaled to this planet's surface
func _density() -> float:
	# more things on bigger planets (the same density), within limits for load time / memory
	return clampf(4.0 * PI * radius * radius / 40000.0 * 0.55, 1.0, 6.5)


func _props() -> void:
	for entry: Array in biome["props"]:
		await _props_entry(entry)


## (Dec 23) Mycelia is a mushroom FOREST: many more, much bigger fungi, standing together in
## groves (with clearings between), drawn instanced like the rainforest. [how many times more,
## how many times bigger]
const FUNGI := {"giant_mushroom": [3.4, 2.5], "tiered_cap": [3.6, 2.1], "trumpet_fungus": [3.4, 2.1], "veil_fungus": [3.6, 2.1], "puffball": [2.6, 1.8],
	"coral_fungus": [2.6, 1.8], "small_mushrooms": [2.6, 1.7], "glow_bulb": [2.0, 1.4], "tube_coral": [1.6, 1.5], "spore_tree": [1.6, 1.7]}
var _grove: FastNoiseLite = null


func _props_entry(entry: Array) -> void:
	var dens := _density()
	var fun: Array = FUNGI.get(str(entry[0]), []) if pid == "mycelia" else []
	if not fun.is_empty():
		dens *= float(fun[0])
		if _grove == null:
			_grove = FastNoiseLite.new()
			_grove.seed = 77
			_grove.frequency = 0.034
			_grove.fractal_octaves = 2
	if true:
		var kind: String = entry[0]
		var count := int(int(entry[1]) * dens)
		# optional 3rd entry: only in these colour zones (Verdis: jungle or savanna)
		var only: Array = entry[2] if entry.size() > 2 else []
		var rain_only := only.has("rain")
		var aqua := kind.begins_with("aq_")
		var place: String = "water" if aqua else WorldProps.PLACE.get(kind, "land")
		var big := kind in WorldProps.BIG
		var small := aqua or kind in ["pebbles", "small_mushrooms", "fern", "glow_bulb", "bulb_plant", "coral", "kelp", "sea_fan", "tube_sponge", "reef_rock"]
		if small and kind != "reef_rock":
			count = int(count * PLANT_COUNT)    # small plants: more of them, they are tiny now
		var placed := 0
		var home_n := 0
		var tries := 0
		while placed < count and tries < count * 10:
			tries += 1
			if tries % 8 == 0:
				await _breathe()
			var d := _water_dir(place) if place in ["lake", "bank"] else (_rain_dir() if rain_only else _random_dir())
			if d == Vector3.ZERO:
				break
			# (Dec 25) Mycelia: you land in a clearing of a mushroom wood, not on bare ground
			var home := not fun.is_empty() and home_n < count * 0.2 and rng.randf() < 0.3
			if home:
				d = landing_dir.rotated(SphereTerrain.surface_basis(landing_dir, rng.randf() * TAU).x, sqrt(rng.randf_range(0.03, 1.0)) * 78.0 / radius).normalized()
			var h := terrain.height(d)
			var ok := true
			match place:
				"lake":
					ok = terrain.lake_surface(d) > h + 0.8
				"bank":
					var ed := terrain.water_edge(d)
					ok = ed > 0.2 and ed < 3.0 and terrain.slope(d) < 0.5
				"water":
					ok = h < water_level - 1.0
				"shore":
					ok = h > water_level + 0.2 and h < water_level + 3.5
				_:
					ok = (water_level < -900.0 or h > water_level + 0.3) and terrain.slope(d) < (0.3 if big else 0.42)
			if ok and kind in ["cliff", "cave", "rock_arch", "ice_arch", "glacier", "basalt"] and not (_dry_round(d, 9.0) and _even_round(d, 6.5, 1.7)):
				ok = false                    # (Dec 26: some caves stood across a pond, others half in the air)
			if ok and kind in ["geyser", "fumarole"] and not _even_round(d, 3.0, 0.5):
				ok = false                    # (not on the tip of a mountain)
			if not ok:
				continue
			if rain_only:
				if terrain.rain_k(d) < 0.55:
					continue
			elif not only.is_empty() and not only.has(terrain.zone_at(d)):
				continue
			if not fun.is_empty() and _grove.get_noise_3dv(d * radius) < (rng.randf_range(-0.3, 0.02) if home else rng.randf_range(-0.12, 0.2)):
				continue
			if home:
				home_n += 1
			# keep the landing place free
			if d.angle_to(landing_dir) * radius < (16.0 if big else 9.0):
				continue
			var gp := ground_point(d)
			if not _free(gp, (1.6 if rain_only or not fun.is_empty() else 5.0) if big else (0.0 if small else (0.35 if rain_only or not fun.is_empty() else 1.2))):
				continue
			WorldProps.palette = _palette(d)
			if (rain_only or not fun.is_empty()) and not aqua:
				# the dense rainforest: drawn instanced (one draw call for many plants of a shape)
				var tmpl := _shape_for(kind, _prop_template(kind), d)
				if tmpl != null:
					# rainforest giants: much taller than the same trees elsewhere
					var ps2 := prop_scale(kind) * (float(RAIN_TALL.get(kind, 1.0)) if fun.is_empty() else float(fun[1]) * pow(rng.randf_range(0.62, 1.2), 1.4)) * rng.randf_range(0.85, 1.25)
					var xf := Transform3D(SphereTerrain.surface_basis(d, rng.randf() * TAU).scaled(Vector3.ONE * ps2), ground_point(d, -0.08))
					if big or kind in LEANS or kind == "tree_fern":
						xf = _settle_xf(tmpl, xf, kind, (float(tmpl.get_meta("trunk_r")) + 0.5) * ps2 if tmpl.has_meta("trunk_r") and not kind in LEANS else (0.6 * ps2 if kind == "tree_fern" else INF))
						gp = xf.origin + d * 0.08
					_inst_add(tmpl, xf, (95.0 if big else (30.0 if small else 46.0)), big)   # (shorter view ranges: 6.6 M triangles in the forest)
					# solid parts are as wide as the real trunk (no invisible walls); shrubs, vines
					# and bulbs are soft: you walk through them
					if big or kind == "tree_fern":
						var tr_r := float(tmpl.get_meta("trunk_r", 0.0))
						obstacles.append([gp + d * 0.5 * ps2, maxf((tr_r + 0.2) * ps2, 0.3)])
					elif kind == "mossy_rock":
						obstacles.append([gp, _template_radius(tmpl) * ps2 * 0.9, 0, null, gp.length() + _template_top(tmpl) * ps2 * 0.9])
					elif kind == "thorn_bush":
						obstacles.append([gp, 0.3 * ps2])
					if feed_points.size() < 900 and not big:
						feed_points.append(gp)
					placed += 1
					continue
			var n := _prop_node(kind, aqua)
			add_child(n)
			n.add_to_group("prop")
			n.set_meta("pk", kind)
			_stand(n, d)
			if kind == "cave":
				var down := _downhill(d)
				if down.length() > 0.03:              # its back in the hill, its mouth towards the valley
					n.basis = Basis(d.cross(down).normalized(), d, down.normalized())
			var ps := prop_scale(kind)
			if aqua:
				# sea plants are built in metres; tall ones must stay under the surface
				var room := water_level - h - 0.3
				ps = minf(1.0, room / maxf(float(n.get_meta("h", 1.0)), 0.1))
				if ps < 0.35:
					n.queue_free()
					continue
			n.basis = n.basis.scaled(Vector3.ONE * ps)
			if not n.has_meta("anim") and not n.has_meta("merged"):
				CMesh.merge_deep(n)                       # far fewer draw calls
			if not aqua or kind == "aq_pillar":
				_settle_down(n, kind, (float(n.get_meta("trunk_r")) + 0.5) * ps if n.has_meta("trunk_r") and not kind in LEANS else INF)
				gp = n.position + d * 0.08
			_limit_distance(n, (90.0 if kind in ["aq_kelp", "aq_tree"] else 55.0) if small else (150.0 if big else 100.0))
			# solid things: rocks, cliffs, arches, crystals get their real outline for walkers;
			# trees keep their trunk; the capsule uses one rough sphere
			var solid := ps != PLANT_SCALE and not n.has_meta("trunk_r") and not aqua
			if solid and big:
				_footprint(n, d)
				obstacles.append([gp + d * 3.0 * ps, 3.0 * ps, 2])
				if n.has_meta("room"):
					var rm: Vector2 = n.get_meta("room") * ps
					terrain.caves.append([n.position.normalized(), cos((rm.length() + 1.0) / radius), n.basis.z.normalized(), rm.y, rm.x])
			elif solid:
				# rocks and crystals: one round obstacle as wide as the rock really is
				# (measured at body height: an overhanging rock blocks where its foot is, not
				# where its widest part hangs above; a rock that only hangs high up blocks nothing)
				var lo := _low_outline(n, d)
				if not lo.is_empty() and float(lo[1]) > 2.5:
					# a big rock, cave or overhang: its real outline in small cells (one circle
					# round it was an invisible wall many metres in front of it)
					_footprint(n, d)
				elif not lo.is_empty():
					var cw: Vector3 = lo[0]
					var cpos := cw.normalized() * (radius + terrain.height(cw.normalized()) + 0.2)
					# (with its top: you can step or jump up and stand on the rock)
					obstacles.append([cpos, maxf(float(lo[1]) * 0.92, 0.08), 0, null, n.position.length() + float(lo[2])])
			elif big:
				# big trees: solid only as wide as the real trunk (it was a circle of 3 x the
				# tree's scale - an invisible wall up to 13 m round a palm or mangrove)
				var tr := float(n.get_meta("trunk_r", 0.0))
				obstacles.append([gp + d * 0.5 * ps, maxf((tr + 0.2) * ps, 0.3) if tr > 0.0 else 0.6 * ps])
			elif not small:
				obstacles.append([gp, 0.6 * ps])
			if n.has_meta("anim"):
				animated.append(n)
			if not big and feed_points.size() < 900:
				feed_points.append(gp)
			placed += 1


## Every kind of plant / rock is built in a few different shapes only (8 for big ones, 6 for
## small ones, per colour zone); every further one is a copy of one of them, turned and sized
## differently. The copies share their meshes: much faster loading, much less memory, and the
## graphics card keeps fewer different meshes. (Animated props are always built new.)
var _variants := {}


func _prop_node(kind: String, aqua: bool) -> Node3D:
	var vkey := "%s|%d" % [kind, WorldProps.palette.hash()]
	var pool: Array = _variants.get(vkey, [])
	var want := 8 if kind in WorldProps.BIG else 6
	if pool.size() >= want:
		var src: Node3D = pool[rng.randi() % pool.size()]
		return src.duplicate()
	var n: Node3D = AquaFlora.make(kind, rng) if aqua else WorldProps.make(kind, rng, pl["accent"])
	if not n.has_meta("anim"):
		CMesh.merge_deep(n)
		n.set_meta("merged", true)
		pool.append(n.duplicate())
		_variants[vkey] = pool
	return n


var isles: Isles                 # the floating islands (sky gardens)

## Places that must stay free: [point, reach]
func site_marks() -> Array:
	var out: Array = []
	for s in sites:
		out.append([(s as Node3D).position, 6.0])
	return out


## Plants and rocks make room for a floating island (centre of its top p, reach r, depth deep)
func clear_for_isle(p: Vector3, r: float, deep: float) -> void:
	var u := p.normalized()
	var keep: Array = []
	for o: Array in obstacles:
		var d: Vector3 = (o[0] as Vector3) - p
		var up := d.dot(u)
		var flat := (d - u * up).length()
		var top := float(o[4]) if o.size() > 4 else (o[0] as Vector3).length() + 6.0
		# only what would reach up into the island
		if flat < r + float(o[1]) * 0.5 and top > p.length() - deep - 0.3:
			var n: Node3D = o[3] if o.size() > 3 and o[3] is Node3D else null
			if n:
				n.queue_free()
			continue
		keep.append(o)
	if keep.size() != obstacles.size():
		obstacles = keep
	for key in _inst:
		var c := (Vector3(key) + Vector3.ONE * 0.5) * INST_CELL
		if c.distance_to(p) > r + INST_CELL + 12.0:
			continue
		for mk in _inst[key]:
			var ent: Dictionary = _inst[key][mk]
			var bb := (ent["mesh"] as Mesh).get_aabb()
			var left: Array = []
			for t3: Transform3D in ent["xf"]:
				var d2 := t3.origin - p
				var fl := (d2 - u * d2.dot(u)).length()
				var tip := (t3 * Vector3(0, bb.end.y, 0)).length()
				if fl > r or tip < p.length() - deep - 0.2:
					left.append(t3)
			ent["xf"] = left


func _free_variants() -> void:
	for k in _variants:
		for tn in _variants[k]:
			(tn as Node).free()
	_variants.clear()
	_tmpl_meshes.clear()


## A shape of this kind to copy (instanced plants): 4 shapes per kind; null for animated ones
func _prop_template(kind: String) -> Node3D:
	var vkey := "%s|%d|t" % [kind, WorldProps.palette.hash()]
	var pool: Array = _variants.get(vkey, [])
	if pool.size() < (12 if FUNGI.has(kind) and not (kind in ["glow_bulb", "spore_tree"]) else 4):
		var n: Node3D = WorldProps.make(kind, rng, pl["accent"])
		if n.has_meta("anim"):
			n.free()
			return null
		if not n.has_meta("grown"):
			CMesh.merge_deep(n)
		n.set_meta("kind", kind)
		pool.append(n)
		_variants[vkey] = pool
		return n
	return pool[rng.randi() % pool.size()]


## (Dec 26) Every part of the forest uses two of the shapes of a tree and one of a small plant, the next part
## others: standing in it you never see that, but the graphics driver gets one order for many trees instead of one for each (the
## rainforest took 1500 orders per picture, 17 ms of the processor)
func _shape_for(kind: String, tmpl: Node3D, d: Vector3) -> Node3D:
	if tmpl == null:
		return null
	var pool: Array = _variants.get("%s|%d|t" % [kind, WorldProps.palette.hash()], [])
	if pool.size() < 3:
		return tmpl
	var p := d * radius / INST_CELL
	return pool[(absi(hash("%s%d,%d,%d" % [kind, floori(p.x), floori(p.y), floori(p.z)])) % 997 + (pool.find(tmpl) & 1 if kind in WorldProps.BIG else 0)) % pool.size()]


## How wide a template is (a round obstacle for rocks)
func _template_radius(tmpl: Node3D) -> float:
	var r := 0.3
	for e: Array in _template_parts(tmpl):
		var mi: MeshInstance3D = e[0]
		var xf: Transform3D = e[1]
		var bb := xf * mi.get_aabb()
		r = maxf(r, maxf(bb.size.x, bb.size.z) * 0.45)
	return r


## How high a template is above its base (for standing on it)
func _template_top(tmpl: Node3D) -> float:
	var t := 0.3
	for e: Array in _template_parts(tmpl):
		var mi: MeshInstance3D = e[0]
		var xf: Transform3D = e[1]
		var bb := xf * mi.get_aabb()
		t = maxf(t, bb.end.y)
	return t


## The highest rock / cliff top under p that someone whose feet are at radius `feet` can
## stand on (stepped up to, or come down onto from above); -INF when none
func top_under(p: Vector3, feet: float, step_up: float) -> float:
	var u := p.normalized()
	var best := -INF
	for o: Array in obstacles_near(p):
		if o.size() < 5:
			continue
		var top := float(o[4])
		if top > feet + step_up or top <= best:
			continue
		var c: Vector3 = o[0]
		var dd := p - c
		dd -= u * dd.dot(u)
		if dd.length() <= float(o[1]):
			best = top
	return best


# ================================================================== instanced plants
## Many copies of the same plant shape are drawn with one MultiMesh per area (40 m cells) and
## per mesh: a whole dense forest costs a few hundred draw calls instead of thousands of nodes.
const INST_CELL := 30.0
const RAIN_TALL := {"jungle_tree_hd": 2.1, "palm_tree": 1.6, "tree_fern": 1.5, "jungle_shrub": 1.3}
## (the planets are small now: at eye height the horizon is only 20-40 m away, and hills hide
## the rest - things further than this would be drawn behind the curve of the ground)
const VIEW_K := 0.5
const LOD_NEAR := 14.0          # instanced plants: full detail up to here, a light version beyond (the rainforest drew 7-10 M triangles)
## The world's detail (1 = full): lowered by the ExploreScreen when even a lower render
## resolution doesn't keep the game smooth (ground detail and animals are then drawn less far)
var detail_k := 1.0
## Less detail when the computer can't keep up: thinner grass, shadows only close to you
func set_detail(k: float) -> void:
	detail_k = k
	if meadow:
		meadow.set_quality(k)
	if sun and optimize:
		sun.directional_shadow_max_distance = lerpf(15.0, 26.0, clampf((k - 0.45) / 0.35, 0.0, 1.0))
var _inst := {}                 # cell -> {mesh key -> {mesh, mat, shadow, range, xf: [], node}}
var _tmpl_meshes := {}          # template id -> [[MeshInstance3D, transform inside the template]]


func _template_parts(tmpl: Node3D) -> Array:
	var id := tmpl.get_instance_id()
	if _tmpl_meshes.has(id):
		return _tmpl_meshes[id]
	var out: Array = []
	for c in tmpl.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var xf := mi.transform
		var par := mi.get_parent()
		while par != null and par != tmpl:
			var p3 := par as Node3D
			if p3:
				xf = p3.transform * xf
			par = par.get_parent()
		out.append([mi, xf])
	_tmpl_meshes[id] = out
	return out


func _inst_add(tmpl: Node3D, xf: Transform3D, view: float, shadow: bool) -> void:
	var key := Vector3i(floori(xf.origin.x / INST_CELL), floori(xf.origin.y / INST_CELL), floori(xf.origin.z / INST_CELL))
	if not _inst.has(key):
		_inst[key] = {}
	var cell: Dictionary = _inst[key]
	for e: Array in _template_parts(tmpl):
		var mi: MeshInstance3D = e[0]
		var lx: Transform3D = e[1]
		var mk := "%d|%d" % [mi.mesh.get_instance_id(), mi.material_override.get_instance_id() if mi.material_override else 0]
		if not cell.has(mk):
			cell[mk] = {"mesh": mi.mesh, "mat": mi.material_override, "shadow": shadow, "range": view, "xf": [], "node": null, "kind": str(tmpl.get_meta("kind", tmpl.name))}
		var ent: Dictionary = cell[mk]
		var lst: Array = ent["xf"]
		lst.append(xf * lx)


## Turns the collected copies into MultiMeshes (after all plants are placed, and after a blast)
func _inst_build(key: Vector3i) -> void:
	var cell: Dictionary = _inst[key]
	var centre := (Vector3(key) + Vector3.ONE * 0.5) * INST_CELL
	for mk in cell:
		var ent: Dictionary = cell[mk]
		var old: Variant = ent["node"]
		if is_instance_valid(old):
			(old as Node).queue_free()
		ent["node"] = null
		var lst: Array = ent["xf"]
		if lst.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = ent["mesh"]
		mm.instance_count = lst.size()
		for i in lst.size():
			var t3: Transform3D = lst[i]
			mm.set_instance_transform(i, Transform3D(t3.basis, t3.origin - centre))
		var far_range := float(ent["range"]) * VIEW_K + INST_CELL * 0.7
		var lod := far_range > LOD_NEAR * 1.6
		var holder := Node3D.new()
		holder.position = centre
		add_child(holder)
		for level in (2 if lod else 1):
			var mmi := MultiMeshInstance3D.new()
			if level == 0:
				mmi.multimesh = mm
			else:
				# far away: the light version (a fifth of the leaves, bigger), no shadow
				var mm2 := MultiMesh.new()
				mm2.transform_format = MultiMesh.TRANSFORM_3D
				mm2.mesh = _lod_mesh(ent["mesh"], ent["mat"])
				mm2.instance_count = mm.instance_count
				mm2.buffer = mm.buffer
				mmi.multimesh = mm2
			mmi.material_override = ent["mat"]
			mmi.set_meta("kind", ent.get("kind", "?"))
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(ent["shadow"]) and level == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if lod and level == 0:
				mmi.visibility_range_end = LOD_NEAR + INST_CELL * 0.6
			else:
				mmi.visibility_range_end = far_range
				mmi.visibility_range_end_margin = 10.0
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED  # (Dec 16: fading drew it see-through - a separate shader the driver compiled mid-game, a freeze)
			if lod and level == 1:
				mmi.visibility_range_begin = LOD_NEAR + INST_CELL * 0.6
			holder.add_child(mmi)
			# (Dec 25) grown mushrooms: their light version throws the shadow (a tenth of the triangles)
			if level == 0 and bool(ent["shadow"]) and (ent["mesh"] as Mesh).has_meta("far"):
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var mm3 := MultiMesh.new()
				mm3.transform_format = MultiMesh.TRANSFORM_3D
				mm3.mesh = (ent["mesh"] as Mesh).get_meta("far")
				mm3.instance_count = mm.instance_count
				mm3.buffer = mm.buffer
				var ms := MultiMeshInstance3D.new()
				ms.multimesh = mm3
				ms.material_override = ent["mat"]
				ms.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				ms.visibility_range_end = mmi.visibility_range_end
				holder.add_child(ms)
		ent["node"] = holder


## A light version of a plant mesh for far away: on leaf-card surfaces only every third card
## is kept (and made 50 % bigger, so the crown doesn't look thin); trunks stay as they are.
## Made once per mesh.
var _lod_cache := {}


func _lod_mesh(src: Mesh, over: Material = null) -> Mesh:
	if src.has_meta("lightest"):
		return src
	if src.has_meta("far"):
		return src.get_meta("far")            # (grown mushrooms bring their own light version)
	var id := src.get_instance_id()
	if _lod_cache.has(id):
		return _lod_cache[id]
	var out: Mesh = src
	var am := src as ArrayMesh
	if am != null:
		var nm := ArrayMesh.new()
		var any := false
		for si in am.get_surface_count():
			var arr := Geo.arrays(am, si)
			var mat := am.surface_get_material(si)
			var idx: Variant = arr[Mesh.ARRAY_INDEX]
			# (the leaf material usually sits on the instance, not on the mesh surface: before,
			# the light version was never made and far trees had all their leaves)
			var leaf_sh := ExploreShaders.shader("foliage")
			var leafy := (mat is ShaderMaterial and (mat as ShaderMaterial).shader == leaf_sh) or (mat == null and over is ShaderMaterial and (over as ShaderMaterial).shader == leaf_sh)
			# (plain two-sided or see-through materials are leaves and fronds too; bark is one-sided)
			if mat is BaseMaterial3D and ((mat as BaseMaterial3D).cull_mode == BaseMaterial3D.CULL_DISABLED or (mat as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED):
				leafy = true
			# (Dec 23: only real leaf cards - mushroom caps were torn to pieces by this)
			var cards := leafy and (mat is ShaderMaterial or over is ShaderMaterial) and idx is PackedInt32Array and (idx as PackedInt32Array).size() % 6 == 0 and (idx as PackedInt32Array).size() >= 60
			if cards:
				var ip: PackedInt32Array = idx
				var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var keep := PackedInt32Array()
				for q in range(0, ip.size(), 30):
					var corner := [ip[q], ip[q + 1], ip[q + 2], ip[q + 5]]
					var c := Vector3.ZERO
					for v in corner:
						c += verts[int(v)]
					c /= 4.0
					for v2 in corner:
						verts[int(v2)] = c + (verts[int(v2)] - c) * 1.75
					keep.append_array(ip.slice(q, q + 6))
				arr[Mesh.ARRAY_VERTEX] = verts
				arr[Mesh.ARRAY_INDEX] = keep
				any = true
			elif leafy and idx is PackedInt32Array and (idx as PackedInt32Array).size() >= 900:
				# leaves that are not flat cards (blobs, fronds): far away every second triangle
				var ip2: PackedInt32Array = idx
				var keep2 := PackedInt32Array()
				for q2 in range(0, ip2.size() - 2, 6):
					keep2.append_array(ip2.slice(q2, q2 + 3))
				arr[Mesh.ARRAY_INDEX] = keep2
				any = true
			nm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			nm.surface_set_material(nm.get_surface_count() - 1, mat)
		if any:
			out = nm
		else:
			out = Simplify.light(src, 0.25)          # mushrooms, trunks, rocks
	_lod_cache[id] = out
	return out


func _inst_build_all() -> void:
	for key in _inst:
		_inst_build(key)


## A blast destroys the instanced plants it hits
func _inst_remove(p: Vector3, r: float) -> void:
	for key in _inst:
		var c := (Vector3(key) + Vector3.ONE * 0.5) * INST_CELL
		if c.distance_to(p) > r + INST_CELL:
			continue
		var changed := false
		var cell: Dictionary = _inst[key]
		for mk in cell:
			var ent: Dictionary = cell[mk]
			var keep: Array = []
			var had: Array = ent["xf"]
			for t3: Transform3D in had:
				if t3.origin.distance_to(p) > r:
					keep.append(t3)
			if keep.size() != had.size():
				changed = true
			ent["xf"] = keep
		if changed:
			_inst_build(key)


## How big a prop is compared to before: plants and animals half, small rocks a bit smaller,
## crystals a bit smaller, big landforms (cliffs, caves, arches, glaciers, spires) unchanged
func prop_scale(kind: String) -> float:
	if kind in ["lake_log", "driftwood", "bank_rock", "mossy_rock"]:
		return 1.0                                  # (built in metres)
	if kind in ["cliff", "cave", "rock_arch", "ice_arch", "glacier", "basalt", "metal_spire", "rock_spire", "light_pillar", "geyser", "floater_rock"]:
		return SphereTerrain.FEATURE_SCALE * 0.7    # landforms grow with the landscape (smaller planets: smaller)
	if kind == "savanna_rock":
		return 0.45
	if kind in ["boulder", "snow_rock", "beach_rock", "jungle_rock", "dark_rock", "glass_rock", "debris", "ore_deposit", "mineral", "reef_rock"]:
		return 0.3
	if kind in ["ice_spike", "crystal_field", "glow_ice", "sun_crystal", "charged_crystal"] or WorldProps.MINERAL.has(kind) or kind == "fumarole":
		return 0.3
	return PLANT_SCALE


# ================================================================== floating rocks
## Big rocks hovering a few metres above the ground on some planets - high enough to fly the
## capsule underneath, and solid: the capsule bumps into them, shells burst on them (the heavy
## shell knocks one down: it falls and smashes a crater). [count, rock colour, glow colour or
## transparent, crystals on top]
const FLOATERS := {
	"pebble": [16, Color("#857a70"), Color(0, 0, 0, 0)],
	"glacia": [12, Color("#a9c8e0"), Color("#6fe3ff")],
	"voltara": [14, Color("#3a3648"), Color("#7af0ff")],
	"solara": [12, Color("#d8c8a0"), Color("#ffd040")],
	"mycelia": [8, Color("#5a4a58"), Color("#ff7ae8")],
}
const FLOATERS_ON := false
var floaters: Array = []        # {holder, rock, h, r, ob (its obstacle entry)}


func _floaters() -> void:
	# (Dec 2026: off - they were there to fly the capsule under, and the capsule no longer flies;
	# rocks hanging in the air broke the natural look of the planets)
	if not FLOATERS_ON or not FLOATERS.has(pid):
		return
	var cfg: Array = FLOATERS[pid]
	var fr := RandomNumberGenerator.new()
	fr.seed = hash(pid + "floaters")
	var glow_c: Color = cfg[2]
	var made := 0
	var tries := 0
	while made < int(cfg[0]) and tries < 600:
		tries += 1
		# half of them within reach of the landing place, the rest anywhere
		var d: Vector3
		if made < int(cfg[0]) / 2:
			var f := landing_dir.normalized()
			var b := SphereTerrain.surface_basis(f, fr.randf() * TAU)
			d = f.rotated(b.x, fr.randf_range(35.0, 220.0) / radius).normalized()
		else:
			d = Vector3(fr.randfn(), fr.randfn(), fr.randfn()).normalized()
		if not terrain.is_dry(d) or terrain.slope(d) > 0.5:
			continue
		var s := fr.randf_range(1.8, 4.2)
		var h := s + fr.randf_range(6.5, 11.0)          # (at least 6.5 m clear underneath)
		var gp := ground_point(d)
		var holder := Node3D.new()
		add_child(holder)
		_stand(holder, d, 0.0)
		var rk := WorldProps.rock(fr, Color(cfg[1]), s)
		rk.position.y = h
		holder.add_child(rk)
		if glow_c.a > 0.0:
			# glowing crystals growing out of the top and the bottom
			var cm := WorldProps.std(glow_c.lerp(Color.WHITE, 0.3), 0.15, 0.2, glow_c, 2.2)
			for k in fr.randi_range(3, 6):
				var c := MeshInstance3D.new()
				c.mesh = CMesh.crystal(s * fr.randf_range(0.5, 1.0), s * 0.12, 5)
				c.material_override = cm
				var up := 1.0 if k % 2 == 0 else -1.0
				c.position = Vector3(fr.randf_range(-0.4, 0.4) * s, up * s * 0.45, fr.randf_range(-0.4, 0.4) * s)
				c.rotation = Vector3(0.0 if up > 0.0 else PI, fr.randf() * TAU, fr.randf_range(-0.4, 0.4))
				rk.add_child(c)
		WorldProps.anim(holder, {"type": "float", "node": rk, "speed": fr.randf_range(0.15, 0.4), "base": h})
		animated.append(holder)
		holder.set_meta("floating", true)
		var ob: Array = [gp + d * h, s * 1.15, 0, holder]
		obstacles.append(ob)
		floaters.append({"holder": holder, "rock": rk, "h": h, "r": s, "ob": ob})
		made += 1


## A shell hit a floating rock: it bursts on the rock. The heavy shell knocks the rock out of
## the air - it drops, smashes a crater and stays there as a boulder.
func floater_hit(holder: Node3D, at: Vector3, heavy: bool) -> void:
	var fl: Dictionary = {}
	for e: Dictionary in floaters:
		if e["holder"] == holder:
			fl = e
	if fl.is_empty():
		return
	var u := holder.position.normalized()
	Effects.impact(self, at, (at - (holder.position + u * float(fl["h"]))).normalized(), 1.0, Color("#857a70"))
	play_sfx("thud", 0.9, at)
	if not heavy or bool(fl.get("falling", false)):
		return
	fl["falling"] = true
	animated.erase(holder)
	var rk: Node3D = fl["rock"]
	var s := float(fl["r"])
	var tw := rk.create_tween()
	tw.tween_property(rk, "position:y", s * 0.25, 1.3).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(func():
		var gp := holder.position
		blast(gp, 2.5)
		Effects.impact(self, gp + u * 0.5, u, 2.0, terrain.zone_colors(u)[2])
		make_noise(gp, 8.0)
		play_sfx("crash", 1.0, gp, 12.0)
		# it now lies on the ground: a boulder you walk / fly around
		var nd := holder.position.normalized()
		holder.position = nd * (radius + terrain.height(nd))
		var ob: Array = fl["ob"]
		obstacles.erase(ob)
		ob[0] = holder.position + nd * s * 0.4
		ob[1] = s * 0.9
		obstacles.append(ob)
		_rebuild_obstacle_grid())


# ================================================================== tsunamis
## A severe storm over the sea can send a tsunami: the swell offshore builds up for a while, the
## sea draws back from the beaches, then a big wave comes in from far out and floods the low
## land.
var storm_t := 0.0
var tsunami_cool := 60.0
var tsunami_warn := -1.0        # seconds until the storm's tsunami starts (-1 = none coming)
var tsunami_origin := Vector3.ZERO
var tsunami_amp := 0.0
var swell_boost := 0.0
var flood_t := 0.0


func _tsunami_watch(delta: float) -> void:
	tsunami_cool -= delta
	var severe := weather != null and float(weather.waves) >= 0.85 and float(weather.dark) >= 0.6
	storm_t = storm_t + delta if severe else 0.0
	if tsunami_warn < 0.0 and severe and storm_t > 25.0 and tsunami_cool <= 0.0 and randf() < delta / 20.0:
		storm_tsunami()
	if tsunami_warn >= 0.0:
		tsunami_warn -= delta
		swell_boost = minf(swell_boost + delta * 0.08, 0.9)
		if tsunami_warn < 0.0:
			# (Dec 2026) a slow, towering wall of water: you see it coming from far away
			water.add_tsunami(tsunami_origin, tsunami_amp, MEGA_SPEED, MEGA_WIDTH)
			make_noise(player_pos(), 6.0)
			notice.emit("TSUNAMI! A wall of water is rising on the horizon - run to the highest ground you can find!")
	else:
		swell_boost = maxf(swell_boost - delta * 0.03, 0.0)


## The storm's tsunami: it starts far out at sea (deep water 200-300 m away) and runs towards
## the player's coast. delay: seconds of warning (the swell builds up first).
## (Dec 2026: like the wave in Interstellar - slow, very high, frightening) height at the start,
## speed (m/s) and width of the wave front
## (Dec 16: smaller and faster - a steep 8 m wave that comes in quickly, after the sea has
## drawn back from the beach)
const MEGA_AMP := 6.5
const MEGA_SPEED := 8.5
const MEGA_WIDTH := 8.0


func storm_tsunami(delay := 25.0, amp := -1.0) -> bool:
	var pp := player_pos()
	if pp.length() < 1.0:
		return false
	var u := pp.normalized()
	var best := Vector3.ZERO
	var best_d := 6.0
	var b := SphereTerrain.surface_basis(u, 0.0)
	for k in 32:
		var a := TAU * k / 32.0
		var dist := 220.0 + 80.0 * float(k % 3) / 2.0
		var d := u.rotated((b.x * cos(a) + b.z * sin(a)).cross(u).normalized(), -dist / radius)
		var dep := terrain.sea_depth(d)
		if dep > best_d:
			best_d = dep
			best = d
	if best == Vector3.ZERO:
		return false
	tsunami_origin = best * water_radius()
	tsunami_amp = amp if amp > 0.0 else randf_range(MEGA_AMP * 0.9, MEGA_AMP * 1.1)
	tsunami_warn = delay
	tsunami_cool = 150.0
	notice.emit("The storm is building huge waves far out at sea... the water is drawing back from the beach.")
	return true


## A shell exploded in the sea at p (depth: sea depth there): it sends out a tsunami at once -
## the heavy shell a huge one that floods a whole low island, a normal shell a smaller one (a
## new normal-shell tsunami at most every 5 s). Very shallow water: only the ring wave.
var _shot_tsu_t := -100.0
func blast_tsunami(p: Vector3, depth: float, heavy := true) -> bool:
	if water == null or depth < 1.5:
		return false
	if not heavy and t - _shot_tsu_t < 5.0:
		return false
	_shot_tsu_t = t
	var amp := clampf(3.0 + depth * 0.12, 3.6, 5.0) if heavy else clampf(1.6 + depth * 0.08, 2.0, 3.0)
	water.add_tsunami(p, amp, 11.0, 12.0 if heavy else 10.0)
	make_noise(p, 6.0)
	notice.emit("The blast has set off a TSUNAMI - it will flood the nearby land!" if heavy else "The shell has set off a tsunami - it is running to the coast!")
	return true


## The flood's current carries loose things away (and moves on the animals in Wildlife)
func _flood_push(delta: float) -> void:
	flood_t -= delta
	if flood_t > 0.0 or not flood.busy():
		return
	flood_t = 0.15
	for o in objects:
		var n := o as Node3D
		if n == null or not is_instance_valid(n) or not n.visible:
			continue
		var fd := flood.depth_at(n.position)
		if fd > 0.12:
			var fl := flood.flow_at(n.position)
			if fl.length() > 0.4:
				n.position = ground_point(n.position + fl * 0.15 * 0.6)


## A meteor hit the ground at p: a real crater is blasted out (on a steep rock
## wall it cuts a deep cavity into the rock). The ground's height function changes, then only
## the few terrain chunks and ground-detail patches it touches are rebuilt. Plants and rocks in
## the blast are destroyed, things around it settle on the new ground. Kept for the session and
## in the save game.
func blast(p: Vector3, power: float) -> Array:
	var d := p.normalized()
	var sl := terrain.slope(d)
	var r := (2.0 + power * 1.5) * randf_range(0.85, 1.15)
	var depth := r * (0.5 if sl < 0.45 else 0.95)
	terrain_lod.hold()
	if meadow:
		meadow.hold()
	if ground_layer:
		ground_layer.hold()
	var c := terrain.add_crater(d, r, depth)
	make_noise(p, 3.0)
	# (no crater is ever dropped: that would make the ground grow back. They are found through
	# a grid, so many craters stay cheap.)
	terrain_lod.refresh(d, r * 1.4)
	if ground_layer:
		ground_layer.refresh(d, r * 1.6)
	if meadow:
		meadow.refresh(d, r * 1.6)
	if water:
		water.refresh_depth()
	if flood:
		flood.ground_changed(p, r * 1.4)
	# destroyed plants / rocks, the rest settles on the new ground
	if not _inst.is_empty():
		_inst_remove(p, r * 1.15)
	for n in get_tree().get_nodes_in_group("prop"):
		var n3 := n as Node3D
		if n3 == null or n3.has_meta("floating"):
			continue
		var pd := n3.position.distance_to(p)
		if pd < r * 1.15:
			n3.queue_free()
		elif pd < r * 2.0:
			var nd := n3.position.normalized()
			n3.position = nd * (radius + terrain.height(nd) - 0.05)
	var keep: Array = []
	for o: Array in obstacles:
		var op: Vector3 = o[0]
		if op.distance_to(p) > r * 1.15:
			keep.append(o)
	obstacles = keep
	Game.save_craters(pid, terrain.deform)
	return c




## The prop colours of the zone at d (Biomes "palettes")
func _palette(d: Vector3) -> Dictionary:
	var pals: Array = biome.get("palettes", [])
	if pals.is_empty():
		return {}
	return pals[mini(terrain.zone_at(d), pals.size() - 1)]


## A random place inside the rainforest region
func _rain_dir() -> Vector3:
	var b := SphereTerrain.surface_basis(terrain.rain_c, rng.randf() * TAU)
	return (terrain.rain_c * radius + b.x * sqrt(rng.randf()) * terrain.rain_r * 1.05).normalized()


## A random place in or next to a lake or a river / stream (ZERO if the planet has none)
func _water_dir(place: String) -> Vector3:
	var lks := terrain.lakes
	var rvs := terrain.rivers
	if (place == "lake" or rvs.is_empty() or rng.randf() < 0.3) and not lks.is_empty():
		var lk: Dictionary = lks[rng.randi() % lks.size()]
		var c: Vector3 = lk["c"]
		var r := float(lk["r"])
		var dist := rng.randf_range(0.0, r * 0.85) if place == "lake" else r + rng.randf_range(0.5, 3.0)
		var b := SphereTerrain.surface_basis(c, rng.randf() * TAU)
		return (c * radius + b.x * dist).normalized()
	if place == "lake" or rvs.is_empty():
		return Vector3.ZERO
	var rv: Dictionary = rvs[rng.randi() % rvs.size()]
	var pts: Array = rv["pts"]
	var ws: Array = rv["w"]
	var i := rng.randi() % pts.size()
	var p: Vector3 = pts[i]
	var b2 := SphereTerrain.surface_basis(p, rng.randf() * TAU)
	return (p * radius + b2.x * (float(ws[i]) + rng.randf_range(0.4, 2.5))).normalized()


## Far away things are not drawn (faster on laptops)
func _limit_distance(n: Node, dist: float) -> void:
	var gi := n as GeometryInstance3D
	if gi:
		gi.visibility_range_end = dist * VIEW_K
		gi.visibility_range_end_margin = 10.0
		gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED  # (Dec 16: fading drew it see-through - a separate shader the driver compiled mid-game, a freeze)   
		if dist <= 80.0:
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF          # small things: no shadow
	for c in n.get_children():
		_limit_distance(c, dist)


# ================================================================== wildlife over the whole planet
## Every group of animals has a home somewhere on the sphere, chosen by what its species
## needs (water, shore, height, slope, plants, colour zone). Only groups near the player
## exist as nodes - they appear when you come within SPAWN_DIST and are removed beyond
## DESPAWN_DIST (except an animal you are holding).
const SPAWN_DIST := 38.0
const DESPAWN_DIST := 46.0
const MAX_ALIVE := 40             # never more animals at once than this (performance)
## The last loud noise: [position, time, loudness 0.3 .. 3] - animals react to it
var last_noise: Array = []


func make_noise(p: Vector3, loud: float) -> void:
	last_noise = [p, t, loud]
var population: Array = []      # {id, home, n, seed, nodes: Array}
var species_ids: Array = []     # every species that lives on this planet
var feed_points: Array = []     # plants, crusts and shore spots animals walk to (eat / drink)
var stream_t := 0.0


func _suits(sp: Dictionary, d: Vector3) -> float:
	var h := terrain.height(d)
	var amp := float(biome["terrain"].get("amp", 8.0))
	var loc := str(sp.get("genes", {}).get("loc", ""))
	var plan := str(sp["plan"])
	var zone := str(sp.get("zone", "any"))
	var ok := false
	if plan == "swimmer" or plan == "jelly" or loc == "swim":
		ok = h < water_level - 2.5
	elif bool(sp.get("sideways", false)) or zone == "shore":
		ok = water_level > -900.0 and h > water_level - 0.2 and h < water_level + 2.0
	elif plan in ["flyer", "floater", "gasbag", "skimmer"] or loc in ["wing", "hover"]:
		ok = terrain.is_dry(d) and h > water_level + 0.3
	else:
		ok = terrain.is_dry(d) and h > water_level + 0.3 and terrain.slope(d) < (0.6 if loc == "climb" else 0.32)
	if not ok:
		return 0.0
	var w := 1.0
	match zone:
		"high": w = 3.0 if h > amp * 0.25 else 0.1
		"low": w = 3.0 if h < 0.0 else 0.15
		"forest": w = 3.0 if not _free(ground_point(d), 12.0) else 0.2
	if sp.has("home_zone"):
		w *= 3.0 if terrain.zone_at(d) == int(sp["home_zone"]) else 0.35
	if sp.has("home_region"):
		# (rainforest animals: only in the rainforest, and many of them there)
		w *= 5.0 if terrain.rain_k(d) > 0.5 else 0.0
	if bool(sp.get("near_water", false)):
		# (capybaras: low grassy shores of the sea and the lakes)
		var hw := terrain.height(d)
		var by_water := water_level > -900.0 and hw < water_level + 2.2
		if not by_water and not terrain.lakes.is_empty():
			by_water = terrain.water_edge(d) < 4.0
		w *= 4.0 if by_water else 0.1
	if sp.has("home_zones"):
		# (savanna animals: only in the savanna)
		var hz: Array = sp["home_zones"]
		w *= 3.0 if hz.has(terrain.zone_at(d)) else 0.0
	return w


func _add_group(id: String, sp: Dictionary, d: Vector3) -> void:
	var n := 1
	if sp.has("swarm_min"):
		# groups of very different sizes (and animals on their own)
		n = int(round(lerpf(float(sp["swarm_min"]), float(sp["swarm"]), pow(rng.randf(), 1.3))))
	elif sp.has("swarm"):
		n = int(sp["swarm"])
	elif bool(sp.get("predator", false)) or str(sp.get("genes", {}).get("loc", "")) == "sessile":
		n = 1
	elif float(sp["size"]) < 0.7:
		n = rng.randi_range(1, 4)
	else:
		n = rng.randi_range(1, 2)
	population.append({"id": id, "home": ground_point(d), "n": n, "seed": rng.randi(), "nodes": []})


## (Dec 25) Nothing that charges lives right beside the landing place: such a group changes homes
## with a harmless one further away (three hits knock you out - and you have just opened the door)
func _calm_landing() -> void:
	var here := ground_point(landing_dir)
	for g: Dictionary in population:
		if not Nature.DANGER.has(g["id"]) or (g["home"] as Vector3).distance_to(here) > 28.0:
			continue
		var gd := (g["home"] as Vector3).normalized()
		var sp := Biomes.species(str(g["id"]))
		var moved := false
		for o: Dictionary in population:
			var od := (o["home"] as Vector3).normalized()
			if Nature.DANGER.has(o["id"]) or (o["home"] as Vector3).distance_to(here) < 40.0:
				continue
			if _suits(sp, od) > 0.0 and _suits(Biomes.species(str(o["id"])), gd) > 0.0:
				var hm: Vector3 = g["home"]
				g["home"] = o["home"]
				o["home"] = hm
				moved = true
				break
		if not moved:
			g["home"] = ground_point(-landing_dir)


func _wildlife() -> void:
	feed_from = feed_points.size()
	var kept := Baked.of(pid, terrain)
	if kept.is_empty():
		await _settle()
	else:
		for e0: Array in Biomes.planet_species(pid):
			species_ids.append(str(e0[0]))
		for q: Array in kept["pop"]:
			population.append({"id": q[0], "home": q[1], "n": q[2], "seed": q[3], "nodes": []})
		feed_points.append_array(kept["feed"])
	if only_far:
		return
	_calm_landing()
	_stream(9999)
	# (Dec 25: while a film shows the landing, the first animals are built behind it)
	while not late_spawn and not spawn_queue.is_empty():
		_spawn_work(LOAD_SLICE)
		await _breathe(true)
	# every species of the planet built once now, behind the loading screen: the first animal of
	# a species took 30-45 ms to build (a stutter when it appeared) - all later ones are copies
	var seen := {}
	for g2: Dictionary in population:
		var sid := str(g2["id"])
		if seen.has(sid):
			continue
		seen[sid] = true
		var spd := Biomes.species(sid)
		for v in int(spd.get("variants", 1)):
			if Wildlife._protos.has("%s|%d" % [sid, v]):
				continue
			var tw := Wildlife.new()
			tw.visible = false
			tw.process_mode = Node.PROCESS_MODE_DISABLED
			add_child(tw)
			tw.setup(sid, self, landing_dir * (radius - 50.0), v)
			tw.queue_free()
		await _breathe()


var feed_from := 0               # feeding places from here on belong to the animals (kept in Baked)
var only_far := false            # (tools/planet_bake.gd)
var late_spawn := false


## Finds a home for every group of animals (seconds of work - normally kept in Baked)
func _settle() -> void:
	var list := Biomes.planet_species(pid)
	# drinking places at the water's edge
	if water_level > -900.0 and str(biome["water"]) == "ocean":
		for i in 3000:
			var d := _random_dir()
			var h := terrain.height(d)
			if h > water_level - 0.1 and h < water_level + 0.6:
				feed_points.append(ground_point(d))
	var area := 4.0 * PI * radius * radius
	# the same number of animals per area on the bigger planets (they are only built near you)
	var total := clampi(int(area / 260.0), 300, 1600)
	var weights: Array = []
	for entry: Array in list:
		var id: String = entry[0]
		species_ids.append(id)
		var sp := Biomes.species(id)
		weights.append(float(entry[1]) * (0.25 if bool(sp.get("rare", false)) else 1.0))
	# 1. at least one group of every species (rare ones far from the landing place)
	for entry: Array in list:
		var id: String = entry[0]
		var sp := Biomes.species(id)
		var rare := bool(sp.get("rare", false))
		var best := Vector3.ZERO
		for tries in 300:
			var d := _random_dir()
			if rare and d.angle_to(landing_dir) < 1.4:
				continue
			if not _free(ground_point(d), 2.0):
				continue
			if _suits(sp, d) >= 1.0 or (tries > 200 and _suits(sp, d) > 0.0):
				best = d
				break
		if best != Vector3.ZERO:
			_add_group(id, sp, best)
		await _breathe()
	# 1b. the rainforest is full of animals: troops of baboons, groups of frogs
	if terrain.rain_r > 0.0:
		var rain_mix: Array = [["gloom_baboon", 10], ["mask_monkey", 6], ["ember_tamarin", 6], ["ember_frog", 12], ["lantern_frog", 4], ["stilt_frog", 4], ["frill_frog", 4], ["jungle_toucan", 7], ["sky_parrot", 6]]
		for rm: Array in rain_mix:
			var rsp := Biomes.species(str(rm[0]))
			var made := 0
			var rtries := 0
			while made < int(rm[1]) and rtries < 200:
				rtries += 1
				var rd := _rain_dir()
				if terrain.rain_k(rd) < 0.45 or _suits(rsp, rd) <= 0.0 or rd.angle_to(landing_dir) * radius < 10.0:
					continue
				_add_group(str(rm[0]), rsp, rd)
				made += 1
			await _breathe()
	# 1c. capybaras everywhere along the shores (many groups and some loners)
	if list.any(func(e: Array) -> bool: return str(e[0]) == "capybara"):
		var csp := Biomes.species("capybara")
		var made_c := 0
		var ctries := 0
		while made_c < 24 and ctries < 3000:
			ctries += 1
			var cd := _random_dir() if made_c > 10 else _dir_near(landing_dir, rng.randf_range(20.0, 160.0))
			if cd.angle_to(landing_dir) * radius < 12.0 or _suits(csp, cd) < 2.0 or not _free(ground_point(cd), 1.0):
				continue
			_add_group("capybara", csp, cd)
			made_c += 1
			if made_c % 6 == 0:
				await _breathe()
	# 1d. (Dec 26) somebody big is there when you step out of the capsule: two different kinds that you can ride
	var big_ones: Array = []
	for entry: Array in list:
		var bsp := Biomes.species(str(entry[0]))
		if str(bsp["plan"]) == "walker" and float(bsp["size"]) * Wildlife.SCALE >= Wildlife.RIDE_SIZE and not bool(bsp.get("rare", false)) and not bsp.has("home_region"):
			big_ones.append([-float(bsp["size"]), str(entry[0]), bsp])
	big_ones.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for e: Array in big_ones.slice(0, 2):
		for tries in 260:
			var wd := _dir_near(landing_dir, rng.randf_range(12.0, 21.0))
			if wd.angle_to(landing_dir) * radius < 11.0 or _suits(e[2], wd) < (0.5 if tries < 180 else 0.1) or not _free(ground_point(wd), 1.6):
				continue
			_add_group(e[1], e[2], wd)
			break
	# 2. the rest: random places all over the sphere, a species that likes the spot
	var attempts := 0
	while population.size() < total and attempts < total * 12:
		attempts += 1
		if attempts % 40 == 0:
			await _breathe()
		var d := _random_dir()
		if d.angle_to(landing_dir) * radius < 10.0 or not _free(ground_point(d), 2.0):
			continue
		var cands: Array = []
		var sum := 0.0
		for i in list.size():
			var id: String = list[i][0]
			var sp := Biomes.species(id)
			var wgt := float(weights[i]) * _suits(sp, d)
			if bool(sp.get("rare", false)) and d.angle_to(landing_dir) < 1.0:
				wgt = 0.0
			if wgt > 0.0:
				cands.append([id, wgt])
				sum += wgt
		if cands.is_empty():
			continue
		var r := rng.randf() * sum
		for c: Array in cands:
			r -= float(c[1])
			if r <= 0.0:
				_add_group(str(c[0]), Biomes.species(str(c[0])), d)
				break


## Creates the animals of groups that came close, removes far ones. At most `budget` new
## groups per call so walking around never stutters.
func _stream(budget: int) -> void:
	var pp := player.global_position if player and player.is_inside_tree() else landing_dir * radius
	for g: Dictionary in population:
		var home: Vector3 = g["home"]
		var dist := home.distance_to(pp)
		var nodes: Array = g["nodes"]
		if nodes.is_empty() and not g.has("k") and dist < SPAWN_DIST and budget > 0 and animals.size() < MAX_ALIVE:
			budget -= 1
			_spawn_group(g)
		elif not nodes.is_empty() and dist > DESPAWN_DIST and not g.has("k"):
			# keep the group while you hold one of them or one of them is still close to you
			var keep := false
			for w in nodes:
				if is_instance_valid(w) and (w.held or w.tame != "" or w.position.distance_to(pp) < DESPAWN_DIST):
					keep = true
			if keep:
				continue
			for w in nodes:
				if is_instance_valid(w):
					animals.erase(w)
					w.queue_free()
			g["nodes"] = []


## A group that came close is queued; its animals are built one at a time (a few per frame, by
## time), so flying fast over new land never stalls the game
var spawn_queue: Array = []
const SPAWN_US := 2500          # µs per frame for building animals


func _spawn_group(g: Dictionary) -> void:
	var local := RandomNumberGenerator.new()
	local.seed = int(g["seed"])
	g["k"] = 0
	g["rng"] = local
	g["building"] = []
	spawn_queue.append(g)


func _spawn_work(budget_us: int) -> void:
	var t0 := Time.get_ticks_usec()
	while not spawn_queue.is_empty() and Time.get_ticks_usec() - t0 < budget_us:
		var g: Dictionary = spawn_queue[0]
		var i := int(g["k"])
		if i >= int(g["n"]):
			spawn_queue.pop_front()
			g["nodes"] = g["building"]
			g.erase("k")
			g.erase("rng")
			g.erase("building")
			continue
		g["k"] = i + 1
		var ts := Time.get_ticks_usec()
		_spawn_one(g, i)
		var us := Time.get_ticks_usec() - ts
		Prof.add("spawn_animals", ts)
		if us > 8000:
			Prof.note("animal %s built in %.0f ms" % [str(g["id"]), us / 1000.0])


func _spawn_one(g: Dictionary, i: int) -> void:
	var id: String = g["id"]
	var sp := Biomes.species(id)
	var centre: Vector3 = g["home"]
	var local: RandomNumberGenerator = g["rng"]
	var nodes: Array = g["building"]
	var leader: Wildlife = null
	if not nodes.is_empty():
		leader = nodes[0]
	if true:
		var home := centre
		if i > 0:
			var u := centre.normalized()
			var b := SphereTerrain.surface_basis(u, local.randf() * TAU)
			var dist := local.randf_range(0.6, 2.0) if sp.has("swarm") else local.randf_range(2.0, 6.0)
			home = ground_point(u.rotated(b.x, dist / radius))
			if not _free(home, 0.8):
				home = centre
		var w := Wildlife.new()
		add_child(w)
		w.setup(id, self, home, int(g["seed"]) + i * 31)
		if sp.has("swarm") and leader != null and is_instance_valid(leader):
			w.leader = leader
			w.swarm_off = (home - leader.home).normalized() * local.randf_range(0.4, 1.5) if (home - leader.home).length() > 0.01 else Vector3(0.5, 0, 0)
		animals.append(w)
		nodes.append(w)


## The nearest food / water spot within `r` metres of p (Vector3.ZERO if none)
func feed_near(p: Vector3, r: float) -> Vector3:
	var best := Vector3.ZERO
	var bd := r * r
	for f: Vector3 in feed_points:
		var dd := f.distance_squared_to(p)
		if dd < bd:
			bd = dd
			best = f
	return best


## Curtains of coloured light high in the sky (seen at night)
func _aurora() -> void:
	var cols: Array = biome["aurora"]
	aurora_mat = ExploreShaders.material("aurora", {"col_a": cols[0], "col_b": cols[1], "strength": 0.0})
	for band in 3:
		var axis := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		var ref := axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized()
		var segs := 160
		var verts := PackedVector3Array()
		var uvs := PackedVector2Array()
		var idx := PackedInt32Array()
		var r0 := radius + 48.0 + band * 6.0
		var hgt := 22.0 + band * 4.0
		for i in segs + 1:
			var a := TAU * i / segs
			var d := ref.rotated(axis, a)
			d = (d + axis * sin(a * 3.0 + band) * 0.12).normalized()
			verts.append(d * r0)
			verts.append(d * (r0 + hgt))
			uvs.append(Vector2(float(i) / segs * 4.0, 1.0))
			uvs.append(Vector2(float(i) / segs * 4.0, 0.0))
		for i in segs:
			var k := i * 2
			idx.append_array(PackedInt32Array([k, k + 1, k + 2, k + 1, k + 3, k + 2]))
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_TEX_UV] = uvs
		arr[Mesh.ARRAY_INDEX] = idx
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = aurora_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


# ================================================================== day and night
func _sun_from_phase() -> void:
	var a := sun_b.cross(landing_dir).normalized()
	sun_dir = ((landing_dir * cos(phase) + sun_b * sin(phase)) * cos(sun_tilt) + a * sin(sun_tilt)).normalized()


## Sets the time of day so that the sun stands `deg` degrees above the landing place's horizon
## (morning side if rising, evening side otherwise). Used by the test tour.
func set_sun_height(deg: float, rising: bool) -> void:
	var e := sin(deg_to_rad(deg)) / cos(sun_tilt)
	var p := acos(clampf(e, -1.0, 1.0))
	phase = -p if rising else p
	_update_sun(0.0)


func time_name() -> String:
	var e := sun_height
	if e > 0.25:
		return "Day"
	if e > -0.12:
		return "Sunrise" if phase < 0.0 else "Sunset"
	return "Night"


## Moves the sun and changes the light of the whole world (sun, ambient light, fog, sky, water)
## for the place where the viewer is.
func _update_sun(delta: float) -> void:
	phase = wrapf(phase + TAU * delta / day_length * time_scale, -PI, PI)
	_sun_from_phase()
	sun.basis = Basis.looking_at(-sun_dir, Vector3.UP if absf(sun_dir.y) < 0.95 else Vector3.RIGHT)
	if space == null:
		sun_disk.position = sun_dir * 2000.0      # (otherwise SpaceSky places it, at its real distance)
	var v := viewer if viewer.length() > 1.0 else landing_dir * radius
	sun_height = v.normalized().dot(sun_dir)
	var high := clampf((v.length() - radius - 50.0) / 110.0, 0.0, 1.0)     # seen from high above: whole planet
	daylight = smoothstep(-0.14, 0.22, sun_height)
	var direct := smoothstep(-0.05, 0.1, sun_height)
	var warm := smoothstep(0.02, 0.35, sun_height)
	cur_sun = base_sun * lerpf(direct, 1.0, high)
	sun.light_color = Color(1.0, 0.55, 0.3).lerp(Color(biome["sun_color"]), lerpf(warm, 1.0, high))
	# (Dec 23) moonlight: when the sun is down the same lamp shines from the moon, silver-blue
	if moon == null:
		_make_moon()
	moon_dir = (-sun_dir).rotated(Vector3(0.6, 0.2, -0.77).normalized(), 0.55).normalized()
	moon.position = v + moon_dir * 1500.0
	moon_mat.set_shader_parameter("sun_dir", sun_dir)
	var lit_moon := smoothstep(-0.06, -0.24, sun_height) * (1.0 - high)
	if lit_moon > 0.0:
		sun.basis = Basis.looking_at(-moon_dir, Vector3.UP if absf(moon_dir.y) < 0.95 else Vector3.RIGHT)
		cur_sun = 0.60 * lit_moon * smoothstep(-0.06, 0.16, v.normalized().dot(moon_dir))
		sun.light_color = Color(0.62, 0.74, 1.0)
	cur_ambient = lerpf(0.42, base_ambient, lerpf(daylight, 1.0, high * 0.6))
	env.ambient_light_color = Color(0.36, 0.46, 0.80).lerp(Color(biome["ambient"]).lerp(Color.WHITE, 0.35), daylight)
	env.fog_light_color = (Color(biome["fog"]) * 0.14 + Color(0.020, 0.032, 0.070)).lerp(Color(biome["fog"]), daylight)
	# weather: clouds hide the sun, fog thickens, wind moves plants and water
	if weather:
		var gloom := smoothstep(0.35, 0.75, weather.dark) * (1.0 - high)       # (a storm closes the sky)
		cur_sun *= 1.0 - weather.dark * 0.65 * (1.0 - high)
		cur_ambient *= 1.0 - weather.dark * 0.3
		env.fog_density = base_fog * weather.fog
		env.fog_light_color = env.fog_light_color.darkened(weather.dark * 0.35)
		ExploreShaders.set_wind(weather.wind, weather.wind_dir)
		ExploreShaders.set_surface(weather.wet, weather.snow)
		if clouds_mat:
			clouds_mat.set_shader_parameter("cover", cloud_cover - weather.dark * 0.3 - gloom * 0.10)
			clouds_mat.set_shader_parameter("gloom", gloom)
		atmo_mat.set_shader_parameter("gloom", gloom)
		if water:
			water.set_param("wave", weather.waves + swell_boost)
			water.set_param("chop", weather.chop)
			water.set_param("rain", weather.rain)
		if tide_on:
			tide.set_param("wave", 0.80)
			tide.set_param("chop", 0.85)
			tide.set_param("rain", weather.rain)
	# under the sea: blue-green, thick fog, less light the deeper you are
	var was_under := underwater > 0.0
	underwater = 0.0
	var ws := water_top(v) if v.length() > 1.0 else -INF
	if ws > -INF and dry_at == Vector3.ZERO:
		var depth := ws - v.length()
		if depth > 0.02 and terrain.surface_radius(v) < ws - 0.05:
			underwater = depth
			var dk := clampf(depth / 25.0, 0.0, 1.0)
			var look := water_look()
			var fog_c: Color = (look[0] as Color).lerp(look[2], 0.25)          # (sunlit water, not grey haze)
			fog_c.s = minf(fog_c.s * 1.7, 0.9)
			fog_c.v *= 1.12
			var deep_c: Color = look[1]
			# you see about 8-15 m under water (lakes are murkier than the sea)
			var murk := 1.0 if terrain.lake_surface(v) == -INF else 1.5
			env.fog_density = lerpf(0.06, 0.13, dk) * murk
			env.fog_light_color = fog_c.lerp(deep_c.darkened(0.5), dk) * lerpf(0.2, 1.0, daylight)
			env.ambient_light_color = Color(0.35, 0.7, 0.85)
			cur_sun *= lerpf(0.6, 0.12, dk)
			cur_ambient *= lerpf(0.95, 0.45, dk)
			# water swallows red light first: sunlight turns blue-green and dims with depth
			sun.light_color = sun.light_color.lerp(Color(0.35, 0.78, 0.85), clampf(0.45 + dk, 0.0, 0.9))
			env.fog_sun_scatter = 0.30
	if underwater > 0.0:
		# (Dec 26) nothing but water as far as you can see: the sky, the clouds and the far coast used to stand
		# clear and sharp behind 40 m of sea
		if abyss == null:
			abyss = MeshInstance3D.new()
			var ball := SphereMesh.new()
			ball.radius = 44.0
			ball.height = 88.0
			ball.radial_segments = 24
			ball.rings = 12
			ball.flip_faces = true
			abyss.mesh = ball
			abyss.material_override = WorldProps.std(Color("#1f5a68"), 1.0)
			abyss.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(abyss)
		abyss.position = v
		abyss.visible = true
	elif was_under:
		env.fog_sun_scatter = 0.12
		if abyss != null:
			abyss.visible = false
	# under the rainforest canopy: dim, green, humid - little sky light reaches the floor, the air
	# is hazy with moisture (smoothly as you walk in)
	if terrain.rain_r > 0.0 and v.length() > 1.0 and underwater <= 0.0:
		var fk := terrain.rain_k(v) * (1.0 - high)
		if fk > 0.0:
			cur_ambient *= lerpf(1.0, 0.5, fk)
			cur_sun *= lerpf(1.0, 0.75, fk)
			env.ambient_light_color = env.ambient_light_color.lerp(Color(0.42, 0.55, 0.36), fk * 0.6)
			env.fog_density = lerpf(env.fog_density, maxf(env.fog_density, 0.016), fk)
			env.fog_light_color = env.fog_light_color.lerp(Color(0.40, 0.52, 0.38) * lerpf(0.15, 1.0, daylight), fk * 0.7)
	if occupied:
		# the Umbra's grip: the sun is a dull red disc, everything lies in a murky dark haze
		cur_sun *= 0.32
		cur_ambient *= 0.45
		sun.light_color = sun.light_color.lerp(Color(1.0, 0.35, 0.25), 0.55)
		env.fog_light_color = env.fog_light_color.lerp(Color(0.22, 0.04, 0.08), 0.75)
		env.fog_density = maxf(env.fog_density, base_fog * 2.2)
		env.ambient_light_color = Color(biome["ambient"]).lerp(Color(0.55, 0.2, 0.35), 0.6)
	if terrain_lod and viewer.length() > 1.0:
		terrain_lod.update_viewer(viewer)
	_cloud_shadows(delta, v)
	env.ambient_light_energy = cur_ambient
	amb_c = env.ambient_light_color
	flash_k = 0.0
	sun.light_energy = cur_sun * flare_k
	terrain_mat.set_shader_parameter("sun_dir", sun_dir)
	atmo_mat.set_shader_parameter("sun_dir", sun_dir)
	if clouds_mat:
		clouds_mat.set_shader_parameter("sun_dir", sun_dir)
	if sky_body_mat:
		sky_body_mat.set_shader_parameter("sun_dir", sun_dir)
	if water:
		water.set_param("day", daylight * (1.0 - (weather.dark if weather else 0.0) * 0.3))
		water.set_param("sun_dir", sun_dir)
	if rivers_node != null and weather != null:
		rivers_node.light(daylight, sun_dir, clampf(weather.wind * 0.35, 0.05, 0.8), weather.rain)
	if tide_on:
		tide.set_param("day", daylight * (1.0 - weather.dark * 0.35))
		tide.set_param("sun_dir", sun_dir)
	if mist_mat:
		mist_mat.set_shader_parameter("light", daylight)
	if aurora_mat:
		aurora_mat.set_shader_parameter("strength", (1.0 - daylight) * (1.0 - (weather.dark if weather else 0.0) * 0.7))
	Xeno.set_night(1.0 - daylight)
	if shaft_mat:
		shaft_mat.set_shader_parameter("strength", 0.13 * smoothstep(0.15, 0.55, sun_height))
		_aim_shafts(v)


# ================================================================== representative area (visual upgrade)
## Detailed vegetation, ground cover, mist and light shafts. Planets with a "cover" entry in
## Biomes get it (first: Verdis). Dense around the landing place, lighter elsewhere.
func _showcase() -> void:
	if not biome.has("cover"):
		return
	var tint: Color = biome.get("leaf_tint", Color.WHITE)
	var land_ok := func(d: Vector3) -> bool:
		return terrain.is_dry(d) and terrain.slope(d) < 0.45 and d.angle_to(landing_dir) * radius > 4.0
	var shore_ok := func(d: Vector3) -> bool:
		var h := terrain.height(d)
		return h > water_level + 0.1 and h < water_level + 2.5 and terrain.slope(d) < 0.5
	var water_ok := func(d: Vector3) -> bool:
		var h := terrain.height(d)
		return h < water_level - 0.8 and h > water_level - 7.0
	var any_ok := func(d: Vector3) -> bool:
		return terrain.slope(d) < 0.7 and d.angle_to(landing_dir) * radius > 3.0
	if biome.has("ground"):
		# streamed, GPU-instanced ground life (grass, plants, stones ...) around the player
		ground_layer = GroundLayer.new()
		ground_layer.name = "GroundLayer"
		ground_layer.setup(self, biome["ground"])
		add_child(ground_layer)
		await _breathe()
		meadow = Meadow.new()
		meadow.setup(self)
		add_child(meadow)
		if isles:
			await _breathe()
			await isles.grow()
	for entry: Array in ([] if biome.has("ground") else biome["cover"]):
		var kind: String = entry[0]
		var col: Color = entry[3] if entry.size() > 3 else tint
		var variants := 3
		for vi in variants:
			var cv: Array = Flora.cover(kind, rng, col)
			var mesh: Mesh = cv[0]
			var where: String = cv[1]
			var sz: Vector2 = cv[2] * COVER_SCALE
			var ok: Callable = land_ok
			if where == "shore":
				ok = shore_ok
			elif where == "water":
				ok = water_ok
			elif where == "any":
				ok = any_ok
			# natural patches: dense in fertile flat places, sparse on rocky slopes (pebbles: the
			# other way round), never in an even pattern
			var rocky := kind in ["pebbles", "gravel", "cinders", "glass_pebble", "scrap"]
			ok = _patchy.bind(ok, rocky)
			var vd := 70.0 if kind in ["grass", "frost_grass", "storm_grass", "gravel", "cinders", "glass_pebble", "lichen"] else 120.0
			# dense around the landing place, spread over the whole planet as well
			var tint_fn := Callable(self, "_cover_tint")
			add_child(Flora.scatter(self, mesh, landing_dir, 80.0, int(int(entry[1]) * 1.4) / variants, sz.x, sz.y, ok, rng, vd * 0.8, tint_fn))
			add_child(Flora.scatter(self, mesh, -landing_dir, radius * 2.6, int(int(entry[2]) * 1.3) / variants, sz.x, sz.y, ok, rng, vd * 0.8, tint_fn))
	# extra detailed trees around the landing place: a dense patch of forest
	for i in int(biome.get("showcase_trees", 0)):
		var d := _find_dir(landing_dir, rng.randf_range(22.0, 70.0), 0.3)
		var gp := ground_point(d)
		if not _free(gp, 4.0):
			continue
		# (in a savanna: a flat-topped acacia instead of a jungle giant)
		var sav_zones: Array = biome.get("savanna_zones", [])
		var savanna := sav_zones.has(terrain.zone_at(d))
		var tr: Array = Flora.acacia(rng, Color(1.1, 1.15, 0.85)) if savanna else Flora.jungle_tree(rng, tint)
		var n: Node3D = tr[0]
		CMesh.merge_deep(n)                    # (Dec 26: one tree was up to 57 separate branches)
		add_child(n)
		_stand(n, d, 0.15)
		n.basis = n.basis.scaled(Vector3.ONE * PLANT_SCALE)
		_limit_distance(n, 190.0)
		obstacles.append([gp + d * 1.5, (float(tr[1]) + 0.6) * PLANT_SCALE])
	# light shafts under the canopy and low mist
	shaft_mat = ExploreShaders.material("shaft", {"color": Color(1.0, 0.95, 0.75), "strength": 0.13})
	for i in int(biome.get("shafts", 0)):
		var d := _dir_near(landing_dir, rng.randf_range(14.0, 60.0))
		var sh := Flora.light_shaft(shaft_mat, 26.0, rng.randf_range(2.0, 4.0))
		add_child(sh)
		shafts.append([sh, ground_point(d)])
	var mist_col: Color = biome.get("mist", Color(0.8, 0.9, 0.8, 0.0))
	if mist_col.a > 0.0:
		mist_mat = ExploreShaders.material("mist", {"tex": Particles.dot_texture(), "color": mist_col})
		for i in 34:
			var d := _dir_near(landing_dir, rng.randf_range(6.0, 75.0))
			var m := Flora.mist_patch(mist_mat, rng.randf_range(9.0, 16.0))
			m.position = ground_point(d, rng.randf_range(0.6, 1.8))
			add_child(m)


var _patch_noise: FastNoiseLite = null
var ground_layer: GroundLayer = null
var meadow: Meadow = null           # (Dec 23) the real grass and flowers
var flare_k := 1.0               # a solar flare: how many times brighter the Sun is now
var space: SpaceSky = null
var ambient: AmbientLife = null


## Keeps or skips a ground-cover spot so that cover grows in natural patches
func _patchy(d: Vector3, ok: Callable, rocky: bool) -> bool:
	if not bool(ok.call(d)):
		return false
	if _patch_noise == null:
		_patch_noise = FastNoiseLite.new()
		_patch_noise.seed = hash(pid) + 99
		_patch_noise.frequency = 0.06
		_patch_noise.fractal_octaves = 3
	var n := _patch_noise.get_noise_3dv(d * radius) * 0.5 + 0.5
	var sl := clampf(terrain.slope(d) * 2.5, 0.0, 1.0)
	var keep := n * (1.0 - sl * 0.7) if not rocky else (1.0 - n) * 0.6 + sl * 0.6
	return rng.randf() < clampf(keep * 1.3 - 0.15, 0.03, 1.0)


## Ground cover takes on the colours of its zone (Mycelia caps, Glacia ice ...)
func _cover_tint(d: Vector3) -> Color:
	var p := _palette(d)
	for key: String in ["caps", "ice"]:
		if p.has(key):
			var arr: Array = p[key]
			var c: Color = arr[0]
			return c.lightened(0.45)
	return Color.WHITE


## Light shafts lean along the sun and turn towards the camera
func _aim_shafts(v: Vector3) -> void:
	for s: Array in shafts:
		var mi: MeshInstance3D = s[0]
		var g: Vector3 = s[1]
		var y := sun_dir
		if sun_height < 0.0:
			mi.visible = false
			continue
		mi.visible = true
		var c := g + y * 13.0
		var z := v - c
		z -= y * z.dot(y)
		if z.length() < 0.01:
			continue
		z = z.normalized()
		mi.basis = Basis(y.cross(z).normalized(), y, z)
		mi.position = c


# ================================================================== the mushroom valley (Mycelia)
var rings: Array[Vector3] = []   # where the fairy rings of Mycelia are

## (Dec 25) The glowing fungi of the valley, all real species: a trail of them from the landing
## place to the first crossing, tufts along both rims (pink on one side, blue on the other: you
## always know which one you are on) and shelves on the walls. Instanced like the other plants.
func _valley_fungi() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 77123
	var half := terrain.v_width * 0.5
	var made := {}
	var put := func(kind: String, v: int, glow: Color, power: float, xf: Transform3D, view: float, big := false) -> void:
		var k := "%s|%d|%s|%s" % [kind, v, glow.to_html(), big]
		if not made.has(k):
			var t := Node3D.new()
			var mi := MeshInstance3D.new()
			mi.mesh = Fungi.grown(kind, v, 0 if big else 1)
			mi.material_override = Fungi.skin(kind, glow, power)
			t.add_child(mi)
			t.set_meta("kind", "valley_fungus")
			made[k] = t
		var tmpl: Node3D = made[k]
		_inst_add(tmpl, xf, view, big)
	var pink := Color("#ff6fb7")
	var blue := Color("#4ff2ff")
	var al := -terrain.v_len * 0.5 + 4.0
	while al < terrain.v_len * 0.5 - 4.0:
		var mid := terrain.valley_center(al)
		for side: float in [-1.0, 1.0]:
			var d := terrain.valley_dir(mid + side * (half + 1.8 + r.randf() * 1.5), al)
			var kind: String = ["amethyst", "agaric", "honey"][r.randi() % 3] if side < 0.0 else ["verdigris", "inkcap", "horn"][r.randi() % 3]
			var b := SphereTerrain.surface_basis(d, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(0.7, 1.35))
			put.call(kind, r.randi() % 3, pink if side < 0.0 else blue, 2.4, Transform3D(b, terrain.ground_point(d, -0.05)), 60.0)
		al += r.randf_range(4.0, 8.0)
	var to := terrain.valley_dir(terrain.valley_center(0.0) - half - 4.0, 0.0)
	var steps := int(landing_dir.angle_to(to) * radius / 6.0)
	for i in range(2, steps):
		var dt := landing_dir.slerp(to, (float(i) + r.randf_range(-0.25, 0.25)) / steps).normalized()
		var bt := SphereTerrain.surface_basis(dt, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(0.42, 0.75))
		put.call(["verdigris", "inkcap", "verdigris"][r.randi() % 3], r.randi() % 3, blue, 2.4, Transform3D(bt, terrain.ground_point(dt, -0.04)), 50.0)
	for j in 110:
		var al4 := r.randf_range(-terrain.v_len * 0.5 + 3.0, terrain.v_len * 0.5 - 3.0)
		var side4 := -1.0 if r.randf() < 0.5 else 1.0
		var mid4 := terrain.valley_center(al4)
		var low := terrain.surface_radius(terrain.valley_dir(mid4, al4))
		var rim := terrain.surface_radius(terrain.valley_dir(mid4 + side4 * (half + 1.5), al4))
		if rim - low < 3.0:
			continue
		var hgt := r.randf_range(low + 1.0, rim - 1.0)
		# where the wall really is at this height
		var lo := 0.0
		var hi := half + 1.5
		for k2 in 12:
			var m := (lo + hi) * 0.5
			if terrain.surface_radius(terrain.valley_dir(mid4 + side4 * m, al4)) < hgt:
				lo = m
			else:
				hi = m
		var dw := terrain.valley_dir(mid4 + side4 * lo, al4)
		var inward := terrain.valley_dir(mid4 + side4 * (lo - 1.0), al4) - dw
		inward = (inward - dw * inward.dot(dw)).normalized()
		var bw := Basis(dw.cross(inward).normalized(), dw, inward).scaled(Vector3.ONE * r.randf_range(0.8, 2.2))
		var glow4: Color = [Color("#7dffcf"), pink, Color("#9f8bff"), Color("#ffc84a")][r.randi() % 4]
		put.call("oyster" if r.randf() < 0.65 else "bracket", r.randi() % 5, glow4, 0.45, Transform3D(bw, dw * hgt - inward * 0.06), 60.0)
	# shelves on every steep rock round the landing place
	var hung := 0
	for j2 in 900:
		if hung >= 95:
			break
		var ds := landing_dir.rotated(SphereTerrain.surface_basis(landing_dir, r.randf() * TAU).x, (r.randf_range(8.5, 13.0) if j2 % 3 == 0 else sqrt(r.randf_range(0.02, 1.0)) * 85.0) / radius).normalized()
		if terrain.slope(ds) < 0.36:
			continue
		var nn := terrain.normal_at(ds)
		var fw := nn - ds * nn.dot(ds)
		if fw.length() < 0.5:
			continue
		fw = fw.normalized()
		var sz := r.randf_range(0.6, 1.7)
		var bs := Basis(ds.cross(fw).normalized(), ds, fw).scaled(Vector3.ONE * sz)
		put.call("oyster" if r.randf() < 0.6 else "bracket", r.randi() % 5, [pink, Color("#7dffcf"), Color("#ffc84a")][r.randi() % 3], 0.45, Transform3D(bs, terrain.ground_point(ds, -0.3 * sz) - fw * 0.1 * sz), 55.0)
		hung += 1
	# at the foot of the walls round the landing place: small ones, one kind beside the other
	for f in 22:
		var df := landing_dir.rotated(SphereTerrain.surface_basis(landing_dir, TAU * (f + r.randf_range(-0.3, 0.3)) / 22.0).x, r.randf_range(6.6, 9.2) / radius).normalized()
		if terrain.slope(df) > 0.45:
			continue
		var kf: String = ["chanterelle", "honey", "agaric", "morel", "verdigris", "amethyst", "horn", "inkcap"][(f / 2) % 8]
		var bf := SphereTerrain.surface_basis(df, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(0.4, 1.25))
		put.call(kf, r.randi() % 4, [pink, Color("#ffc84a"), blue, Color("#9f8bff")][r.randi() % 4], 1.3, Transform3D(bf, terrain.ground_point(df, -0.05)), 50.0)
	# the first thing you see here: groups of big mushrooms round the landing place, one species each
	var kinds := ["agaric", "chanterelle", "amethyst", "deathcap", "honey", "verdigris", "parasol"]
	var a0 := r.randf() * TAU
	for g in 7:
		var gl: Color = [pink, Color("#ffc84a"), Color("#9f8bff"), Color("#c8ff7d"), Color("#ff9a4a"), blue, Color("#ffc84a")][g]
		for tr2 in 30:
			var cg := landing_dir.rotated(SphereTerrain.surface_basis(landing_dir, a0 + TAU * (g + r.randf_range(-0.3, 0.3)) / 7.0).x, r.randf_range(9.0, 15.0 + tr2 * 0.2) / radius).normalized()
			if not terrain.is_dry(cg) or terrain.slope(cg) > 0.35 or not _free(ground_point(cg), 1.0):
				continue
			var hb := r.randf_range(2.0, 3.6)
			var bb := SphereTerrain.surface_basis(cg, r.randf() * TAU).scaled(Vector3.ONE * hb)
			put.call(kinds[g], r.randi() % 4, gl, 1.3, Transform3D(bb, terrain.ground_point(cg, -0.08)), 80.0, true)
			obstacles.append([ground_point(cg) + cg * 0.5, 0.13 * hb])
			rings.append(cg)
			for q3 in r.randi_range(4, 7):
				var dk := cg.rotated(SphereTerrain.surface_basis(cg, r.randf() * TAU).x, r.randf_range(0.9, 3.2) / radius).normalized()
				if terrain.is_dry(dk) and terrain.slope(dk) < 0.5:
					var bk := SphereTerrain.surface_basis(dk, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(0.3, 1.1))
					put.call(kinds[g], r.randi() % 4, gl, 1.3, Transform3D(bk, terrain.ground_point(dk, -0.05)), 55.0)
			break
	# fairy rings: one species in a ring, as it really grows - outwards from one spore, a bit more
	# every year. The old ones have gaps.
	for i2 in 16:
		var c := Vector3.ZERO
		for tr in 80:
			var ct := Vector3(r.randfn(), r.randfn(), r.randfn()).normalized()
			if i2 < 4:
				ct = landing_dir.rotated(SphereTerrain.surface_basis(landing_dir, r.randf() * TAU).x, r.randf_range(13.0, 62.0) / radius).normalized()
			var gt := ground_point(ct)
			if terrain.is_dry(ct) and terrain.slope(ct) < 0.22 and _free(gt, 2.5) and rings.all(func(o: Vector3) -> bool: return o.angle_to(ct) * radius > 17.0):
				c = ct
				break
		if c == Vector3.ZERO:
			continue
		var kind2: String = ["agaric", "deathcap", "amethyst", "parasol", "chanterelle", "agaric"][i2 % 6]
		var g2: Color = [pink, Color("#c8ff7d"), Color("#9f8bff"), Color("#ffc84a")][r.randi() % 4]
		var rr := r.randf_range(2.2, 4.6)
		var n2 := int(rr * 6.5)
		var bc := SphereTerrain.surface_basis(c, r.randf() * TAU)
		var gap := r.randf() * TAU
		for q in n2:
			var an := TAU * (q + r.randf_range(-0.25, 0.25)) / n2
			if absf(wrapf(an - gap, -PI, PI)) < 0.35:
				continue
			var off := (bc.x * cos(an) + bc.z * sin(an)) * rr * r.randf_range(0.92, 1.08)
			var dq := (c * radius + off).normalized()
			if not terrain.is_dry(dq):
				continue
			var bq := SphereTerrain.surface_basis(dq, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(0.35, 0.85))
			put.call(kind2, r.randi() % 4, g2, 1.4, Transform3D(bq, terrain.ground_point(dq, -0.04)), 55.0)
		rings.append(c)
	for t2: Node3D in made.values():
		t2.free()


## Giant mushrooms grow out of the deep valley; their caps are springy platforms.
## Three crossings (easy, medium, hard), springs on the valley floor to climb back out,
## hanging roots, glowing fungi on the walls and mist at the bottom.
func _valley() -> void:
	var half := terrain.v_width * 0.5
	# many small decorations are merged into a few big meshes (cheap to draw)
	var deco := Node3D.new()
	add_child(deco)
	# [along, [[offset from the middle, height of the cap top above (+) / below (-) the rim, bounce, cap radius]...]]
	var crossings := [
		# the first and last caps stand right at the cliff edges, a little above the rim (step or
		# hop onto them), the ones in between are higher and closer together than before
		[0.0, [[-7.4, 0.3, 7.5, 1.9], [-3.2, -2.0, 8.5, 1.7], [1.2, -1.5, 8.5, 1.6], [7.4, 0.3, 7.0, 1.9]]],
		[-55.0, [[-7.4, 0.2, 8.0, 1.6], [-3.8, -2.5, 9.0, 1.4], [-0.2, -1.8, 9.0, 1.3], [3.4, -2.6, 9.0, 1.3], [7.4, 0.2, 7.5, 1.6]]],
		[55.0, [[-7.5, -0.5, 9.0, 1.3], [-2.5, -4.0, 10.0, 1.15], [2.6, -2.5, 9.5, 1.15], [7.5, -0.4, 8.0, 1.3]]],
	]
	# (positions and bounces checked with the explorer's running speed (Shift), air control and this
	# planet's gravity - walking is not enough for some hops)
	var pal: Array = biome.get("palettes", [{}])
	for cr: Array in crossings:
		var along := float(cr[0])
		var mid := terrain.valley_center(along)
		var rim := (terrain.surface_radius(terrain.valley_dir(mid - half - 2.5, along)) + terrain.surface_radius(terrain.valley_dir(mid + half + 2.5, along))) * 0.5
		for m: Array in cr[1]:
			var d := terrain.valley_dir(mid + float(m[0]), along)
			_giant_mushroom(d, rim + float(m[1]), float(m[3]), float(m[2]), pal[rng.randi() % pal.size()])
	# springs on the floor near both walls: they throw you back up to the rim
	for along2: float in [-90.0, -30.0, 30.0, 90.0]:
		var mid2 := terrain.valley_center(along2)
		for sx: float in [-1.0, 1.0]:
			var d2 := terrain.valley_dir(mid2 + sx * (half - 2.8), along2)
			var floor_r := terrain.surface_radius(d2)
			var rim2 := terrain.surface_radius(terrain.valley_dir(mid2 + sx * (half + 2.5), along2))
			var need := sqrt(2.0 * gravity * (rim2 - floor_r + 2.0)) + 1.0
			_giant_mushroom(d2, floor_r + 1.3, 1.2, need, {"caps": [Color("#ffb13b")]}, true)
	# landmarks seen from far away: two towering glowing mushrooms at the ends of the valley
	# (the glowing fungi along the rims, on the walls and the trail: _valley_fungi)
	for along6: float in [-terrain.v_len * 0.5 + 8.0, terrain.v_len * 0.5 - 8.0]:
		var mid6 := terrain.valley_center(along6)
		var db := terrain.valley_dir(mid6 + half + 9.0, along6)
		_giant_mushroom(db, terrain.surface_radius(db) + 30.0, 7.0, 0.0, {"caps": [Color("#ff4fa8")]}, true)
		var beam := MeshInstance3D.new()
		beam.mesh = CMesh.cyl(1.2, 2.5, 90.0, 12)
		var bm := StandardMaterial3D.new()
		bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		bm.albedo_color = Color(1.0, 0.45, 0.8, 0.18)
		bm.cull_mode = BaseMaterial3D.CULL_DISABLED
		beam.material_override = bm
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(beam)
		beam.position = db * (terrain.surface_radius(db) + 45.0)
		beam.basis = SphereTerrain.surface_basis(db, 0.0)
	# roots hanging down the walls, mist on the floor
	var root_mat := WorldProps.std(Color("#4a3a2a"), 0.9)
	for i in 150:
		var along3 := rng.randf_range(-terrain.v_len * 0.5 + 3.0, terrain.v_len * 0.5 - 3.0)
		var sx2 := -1.0 if rng.randf() < 0.5 else 1.0
		var mid3 := terrain.valley_center(along3)
		var top := terrain.valley_dir(mid3 + sx2 * (half + 0.3), along3)
		var tp := terrain.ground_point(top, -0.2)
		var u := top
		var lng := rng.randf_range(5.0, 20.0)
		var inward := (terrain.valley_dir(mid3, along3) * tp.length() - tp).normalized()
		var mi := MeshInstance3D.new()
		# (Dec 25) crooked, as roots are: they feel their way down the wall and thin out
		var along_w := u.cross(inward).normalized()
		var rp: Array = [tp - inward * 0.3]
		var rr2: Array = []
		var r_r := rng.randf_range(0.05, 0.13)
		rr2.append(Vector2(r_r, r_r) * 1.25)
		var off := Vector2.ZERO
		for q in range(1, 9):
			var kq := q / 8.0
			off += Vector2(rng.randf_range(-0.42, 0.42), rng.randf_range(-0.10, 0.20))
			off.y = clampf(off.y, 0.05, 0.7)
			rp.append(tp - u * lng * kq + along_w * off.x + inward * (off.y + 0.12))
			rr2.append(Vector2.ONE * r_r * lerpf(1.0, 0.12, pow(kq, 0.8)) * rng.randf_range(0.8, 1.2))
		mi.mesh = CMesh.tube(rp, rr2, 5)
		mi.material_override = root_mat
		deco.add_child(mi)
	CMesh.merge_deep(deco)
	if mist_mat == null:
		mist_mat = ExploreShaders.material("mist", {"tex": Particles.dot_texture(), "color": Color(0.75, 0.55, 0.9, 0.22)})
	for k in 50:
		var along5 := rng.randf_range(-terrain.v_len * 0.5 + 3.0, terrain.v_len * 0.5 - 3.0)
		var dm := terrain.valley_dir(terrain.valley_center(along5), along5)
		var m2 := Flora.mist_patch(mist_mat, rng.randf_range(6.0, 11.0))
		m2.position = terrain.ground_point(dm, rng.randf_range(0.8, 3.5))
		add_child(m2)


## A giant mushroom: stem from the ground at d up to a springy cap (top at radius top_r)
func _giant_mushroom(d: Vector3, top_r: float, cap_r: float, bounce: float, pal: Dictionary, spring := false) -> void:
	var base_r := terrain.surface_radius(d) - 0.3
	var u := d.normalized()
	var root := Node3D.new()
	add_child(root)
	root.position = u * base_r
	root.basis = SphereTerrain.surface_basis(u, rng.randf() * TAU)
	var h := maxf(0.6, top_r - base_r - cap_r * 0.35)
	var caps: Array = pal.get("caps", [Color("#c46fd8")])
	var cap_col: Color = caps[rng.randi() % caps.size()]
	# (Dec 23) a real giant mushroom: stem with a skirt, a wavy cap you stand on, gills below
	var glow: Color = [Color("#7dffcf"), Color("#4ff2ff"), Color("#ffc84a")][rng.randi() % 3]
	if spring:
		glow = cap_col.lightened(0.25)
	var sway := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * h * 0.06
	var sf := MeshInstance3D.new()
	sf.mesh = Fungi.grown("trunk", rng.randi() % 6)
	sf.material_override = Fungi.skin("trunk", glow)
	# (a real stem: thick at the foot, a torn skirt under the cap; it leans the way the cap sways)
	sf.transform = Transform3D(Basis(Vector3(cap_r * 2.1, 0, 0), Vector3(sway.x, h + 0.05, sway.z), Vector3(0, 0, cap_r * 2.1)), Vector3.ZERO)
	root.add_child(sf)
	# (Dec 25) shelves of oyster mushrooms live on the tall ones
	if h > 6.0:
		var sa := rng.randf() * TAU
		for i in rng.randi_range(2, 4):
			var k := rng.randf_range(0.14, 0.72)
			var sm := MeshInstance3D.new()
			var sk := "oyster" if i % 2 == 0 else "bracket"
			sm.mesh = Fungi.grown(sk, rng.randi() % 5, 1)
			sm.material_override = Fungi.skin(sk, glow, 0.5)
			var out := Vector3(cos(sa), 0, sin(sa))
			sm.transform = Transform3D(Basis(Vector3.UP, PI * 0.5 - sa).scaled(Vector3.ONE * cap_r * rng.randf_range(0.5, 0.95)), sway * k + Vector3(0, h * k, 0) + out * cap_r * 0.2)
			sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(sm)
			sm.visibility_range_end = 60.0
			sa += rng.randf_range(1.5, 2.9)
	# the cap (its own node: it squashes and springs back)
	var cap := Node3D.new()
	cap.position = Vector3(0, h, 0) + sway
	root.add_child(cap)
	# (a level cap: you stand on it)
	var cf := MeshInstance3D.new()
	cf.mesh = Fungi.grown("slab", rng.randi() % 12)
	cf.material_override = Fungi.skin("slab", glow) if not spring else Fungi.skin("slab", glow, 1.9)
	cf.scale = Vector3.ONE * cap_r
	cf.rotation.y = rng.randf() * TAU
	cap.add_child(cf)
	_limit_distance(root, 170.0)
	var top := root.position + root.basis * (cap.position + Vector3(0, cap_r * 0.36, 0))
	platforms.append({"pos": top, "r": cap_r * 0.92, "bounce": bounce, "node": cap, "t": 9.0, "hit": 0.0})
	if h > 3.0:
		# (the stem is solid; not for someone who stands on the cap)
		obstacles.append([root.position + u, cap_r * 0.26, 0, null, base_r + h - 0.6])


## The cap the player landed on squashes, springs back and puffs out spores
func mushroom_bounce(i: int, landing_speed: float) -> void:
	var pf: Dictionary = platforms[i]
	pf["t"] = 0.0
	pf["hit"] = clampf(landing_speed / 8.0, 0.35, 1.0)
	var p: Vector3 = pf["pos"]
	var sp := CPUParticles3D.new()
	sp.one_shot = true
	sp.explosiveness = 0.9
	sp.amount = 40
	sp.lifetime = 1.6
	sp.local_coords = false
	sp.direction = p.normalized()
	sp.spread = 70.0
	sp.initial_velocity_min = 1.5
	sp.initial_velocity_max = 4.0
	sp.gravity = p.normalized() * 0.3
	sp.damping_min = 1.5
	sp.damping_max = 2.5
	sp.mesh = Particles.soft_quad(0.08)
	sp.material_override = Particles.material(Color(0.6, 1.0, 0.85, 0.9), true)
	add_child(sp)
	sp.position = p
	sp.emitting = true
	get_tree().create_timer(2.0).timeout.connect(sp.queue_free)
	play_sfx("jump", 0.8)
	play_sfx("land", 0.25 + float(pf["hit"]) * 0.2, null, 7.0, 1.5)


func _animate_platforms(delta: float) -> void:
	var stand := -1
	if player is Explorer:
		stand = (player as Explorer).platform
	for i in platforms.size():
		var pf: Dictionary = platforms[i]
		var cap: Node3D = pf["node"]
		pf["t"] = float(pf["t"]) + delta
		var tt := float(pf["t"])
		# squash: flatter and wider, then a few damped wobbles
		var k := float(pf["hit"]) * exp(-tt * 5.0) * cos(tt * 16.0)
		if i == stand:
			k += 0.08                                 # bends a little under your weight
		if absf(k) < 0.002 and i != stand:
			if cap.scale != Vector3.ONE:
				cap.scale = Vector3.ONE
			continue
		cap.scale = Vector3(1.0 + k * 0.25, 1.0 - k * 0.45, 1.0 + k * 0.25)


# ================================================================== animation, lightning
## F4: switch the optimisations on / off (to compare speed)
func set_optimize(on: bool) -> void:
	optimize = on
	sun.directional_shadow_max_distance = 26.0 if on else 120.0
	RenderingServer.directional_shadow_atlas_set_size((2048 if Gfx.sharp() else 1024) if on else 4096, true)
	if env:
		env.glow_enabled = not on


## (Dec 26) The nearest small animals throw a shadow too (all of them would be drawn twice otherwise);
## the one you ride or hold always does
var crowd: Crowd = null          # (Dec 26) nobody walks through anybody
const SHADES := 8
const SHADE_DIST := 13.0
var _shade_t := 0.0
func _shades(delta: float) -> void:
	_shade_t -= delta
	if _shade_t > 0.0:
		return
	_shade_t = 0.3
	var pp := player_pos()
	var near: Array = []
	for w: Wildlife in animals:
		if not is_instance_valid(w) or not w.small_one() or w.ridden or w.held:
			continue
		var d := w.position.distance_to(pp) - (2.0 if w.shade else 0.0)      # (no coming and going at the edge)
		if w.visible and d < SHADE_DIST:
			near.append([d, w])
		else:
			w.set_shade(false)
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var most := int(SHADES * clampf(detail_k, 0.4, 1.0))
	for i in near.size():
		(near[i][1] as Wildlife).set_shade(i < most)


## The grass lies down around the animals next to you - in a meadow taller than a mouse you
## would never see one. [animal or null, 0..1 how far trodden down, last place, radius]
var _spots: Array = []
var _spot_t := 0.0
func _trample(delta: float) -> void:
	if meadow == null:
		return
	if _spots.is_empty():
		for i in ExploreShaders.BEASTS:
			_spots.append([null, 0.0, Vector3.ZERO, 0.0])
			ExploreShaders.set_beast(i, Vector3.ZERO, 0.0)
	_spot_t -= delta
	if _spot_t <= 0.0:
		_spot_t = 0.25
		var pp := player_pos()
		var near: Array = []
		for w: Wildlife in animals:
			if is_instance_valid(w) and w.visible and w.on_ground():
				var d := w.position.distance_squared_to(pp)
				if d < 169.0:
					near.append([d, w])
		near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		near.resize(mini(near.size(), _spots.size()))
		var want: Array = near.map(func(e: Array) -> Wildlife: return e[1])
		for s: Array in _spots:
			if s[0] != null and (not is_instance_valid(s[0]) or not want.has(s[0])):
				s[0] = null
			elif s[0] != null:
				want.erase(s[0])
		for s: Array in _spots:
			if s[0] == null and float(s[1]) <= 0.0 and not want.is_empty():
				s[0] = want.pop_front()
	for i in _spots.size():
		var s: Array = _spots[i]
		var on: bool = s[0] != null and is_instance_valid(s[0])
		if not on and float(s[1]) <= 0.0:
			continue
		if on:
			var w: Wildlife = s[0]
			s[2] = w.position
			s[3] = 0.24 + w.size * 0.95
		s[1] = move_toward(float(s[1]), 1.0 if on else 0.0, delta * 1.6)
		ExploreShaders.set_beast(i, s[2], float(s[3]) * smoothstep(0.0, 1.0, float(s[1])))


func _process(delta: float) -> void:
	var _pt := Time.get_ticks_usec()
	_update_frame(delta)
	Prof.add("sphere_world", _pt)


func _update_frame(delta: float) -> void:
	t += delta
	_update_sun(delta)
	if not platforms.is_empty():
		_animate_platforms(delta)
	if player:
		ExploreShaders.set_player(player.global_position if player is Explorer else Vector3(0, -9999, 0))
		_trample(delta)
		_shades(delta)
		if crowd == null:
			crowd = Crowd.new(self)
		crowd.step(delta)
	if not fruits.is_empty():
		_fly_fruits(delta)
	stream_t -= delta
	if stream_t <= 0.0:
		stream_t = 0.25
		_stream(3)
	if not spawn_queue.is_empty():
		_spawn_work(SPAWN_US)
	for n: Node3D in animated:
		var a: Dictionary = n.get_meta("anim")
		match str(a["type"]):
			"float":
				var r: Node3D = a["node"]
				r.rotation.y += delta * float(a["speed"]) * 0.4
				r.rotation.x += delta * float(a["speed"]) * 0.15
				r.position.y = float(a["base"]) + sin(t * float(a["speed"]) + n.position.x) * 0.35
			"geyser":
				var p: CPUParticles3D = a["particles"]
				var c := fmod(t + float(a["phase"]), float(a["period"]))
				p.emitting = c < 3.0 and (not optimize or n.position.distance_squared_to(viewer) < 90.0 * 90.0)
				p.gravity = -n.position.normalized() * 3.0
	if water and flood:
		_tsunami_watch(delta)
		_flood_push(delta)
	if weather and weather.lightning > 0.0:
		_lightning(delta)
	elif flash > 0.0:
		flash = 0.0
		if bolt:
			bolt.queue_free()
			bolt = null


func _lightning(delta: float) -> void:
	lightning_wait -= delta
	if lightning_wait <= 0.0:
		lightning_wait = rng.randf_range(5.0, 12.0) / maxf(weather.lightning, 0.3)
		_strike()
	flash = maxf(0.0, flash - delta * 2.5)
	var f := flash * (0.6 + 0.4 * sin(t * 60.0))
	flash_k = f * 2.5
	env.ambient_light_energy = cur_ambient + flash_k
	sun.light_energy = cur_sun + f * 1.5
	if clouds_mat:
		clouds_mat.set_shader_parameter("flash", f)
	if bolt and flash < 0.55:
		bolt.queue_free()
		bolt = null
	if bolt_light:
		bolt_light.light_energy = f * 8.0


func _strike() -> void:
	var pp := player_pos()
	var d := _dir_near(pp, rng.randf_range(30.0, 90.0))
	var ground := ground_point(d)
	var u := d
	if bolt:
		bolt.queue_free()
	bolt = Node3D.new()
	add_child(bolt)
	var mat := WorldProps.std(Color("#e8e8ff"), 1.0, 0.0, Color("#b8c0ff"), 6.0)
	var b := SphereTerrain.surface_basis(u, 0.0)
	var p := ground + u * 42.0
	var segs := 12
	for i in segs:
		var q := p.lerp(ground, 1.0 / (segs - i))
		if i < segs - 1:
			q += b.x * rng.randf_range(-4, 4) + b.z * rng.randf_range(-4, 4)
		_bolt_segment(p, q, mat, 0.25)
		if rng.randf() < 0.3:
			_bolt_segment(q, q - u * rng.randf_range(4, 10) + b.x * rng.randf_range(-8, 8), mat, 0.12)
		p = q
	if bolt_light == null:
		bolt_light = OmniLight3D.new()
		bolt_light.omni_range = 70.0
		bolt_light.light_color = Color("#c8ccff")
		add_child(bolt_light)
	bolt_light.position = ground + u * 15.0
	flash = 1.0
	if ears:
		var dist := pp.distance_to(ground)
		get_tree().create_timer(dist / 340.0 * 2.0, false).timeout.connect(_thunder_at.bind(dist, ground))


func _bolt_segment(a: Vector3, b: Vector3, mat: Material, r: float) -> void:
	var seg := a.distance_to(b)
	if seg < 0.01:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = WorldProps.cyl(r, r, seg, 5)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bolt.add_child(mi)
	mi.position = (a + b) * 0.5
	var dir := (b - a).normalized()
	var axis := Vector3.UP.cross(dir)
	if axis.length() > 0.001:
		mi.basis = Basis(axis.normalized(), Vector3.UP.angle_to(dir))


## The thunder of a lightning strike, a moment later (bound to the world: no lambda that
## outlives it)
func _thunder_at(dist: float, from: Vector3) -> void:
	play_sfx("thunder" if dist < 70.0 else "thunder_far", clampf(1.4 - dist / 120.0, 0.35, 1.0), from, 0.0)
