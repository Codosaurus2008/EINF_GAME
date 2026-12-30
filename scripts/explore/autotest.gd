class_name AutoTest
extends Node
## Automatic test run, for testing on the real computer without clicking through the menus.
## Started when user://autotest.txt exists and does not begin with "off": the game goes straight
## to the planet named on the first line, runs the tests listed below it, saves screenshots to
## user://autotest/ and writes its measurements to the log (lines starting with "AUTOTEST"),
## then quits. Nothing is saved to the save game (Game.autotest).
## Tests: crater, capybara, coast, tsunami_storm, tsunami_weapon, perf

var main: Node
var screen: ExploreScreen
var world: SphereWorld
var tests: Array = []
var planet := "aquora"
const DIR := "user://autotest"


static func wanted() -> bool:
	if not FileAccess.file_exists("user://autotest.txt"):
		return false
	var txt := FileAccess.get_file_as_string("user://autotest.txt").strip_edges()
	return txt != "" and not txt.begins_with("off")


func log_line(s: String) -> void:
	print("AUTOTEST ", s)


## A result line: PASS / FAIL with the measured values
func result(name: String, ok: bool, detail: String) -> void:
	print("AUTOTEST RESULT %s %s - %s" % [name, "PASS" if ok else "FAIL", detail])


var t_start := 0
const MAX_RUN_S := 2700          # the whole run never takes longer than this (then it quits)


func _process(_delta: float) -> void:
	if t_start > 0 and Time.get_ticks_msec() - t_start > MAX_RUN_S * 1000:
		log_line("watchdog: run took too long, quitting")
		get_tree().quit()


func start() -> void:
	t_start = Time.get_ticks_msec()
	var lines := FileAccess.get_file_as_string("user://autotest.txt").split("\n", false)
	planet = lines[0].strip_edges()
	for i in range(1, lines.size()):
		var l := lines[i].strip_edges()
		if l != "" and not l.begins_with("#"):
			tests.append(l)
	Game.autotest = true
	DirAccess.make_dir_recursive_absolute(DIR)
	log_line("start planet=%s tests=%s" % [planet, str(tests)])
	if not await open_planet(planet):
		get_tree().quit()
		return
	for tst: String in tests:
		var parts := tst.split(" ", false)
		log_line("---- test %s (on %s, %.0f s into the run)" % [tst, planet, (Time.get_ticks_msec() - t_start) / 1000.0])
		release_all()
		match parts[0]:
			"planet":
				planet = parts[1]
				await open_planet(parts[1])
			"occupied":
				planet = parts[1]
				await open_planet(parts[1], true)
			"crate":
				await test_crate()
			"economy":
				await test_economy()
			"beasts":
				await test_beasts()
			"crater":
				await test_crater()
			"capybara":
				await test_capybara()
			"coast":
				await test_coast()
			"tsunami_storm":
				await test_tsunami(false)
			"wave_ride":
				await test_wave_ride()
			"crowd":
				await test_crowd()
			"tsunami_weapon":
				await test_tsunami(true)
			"perf":
				await test_perf()
			"tour":
				await test_tour()
			"swim":
				await test_swim()
			"camera":
				await test_camera()
			"jump":
				await test_jump()
			"walls":
				await test_walls()
			"flight":
				await test_flight()
			"landing":
				await test_landing()
			"water_capsule":
				await test_water_capsule()
			"crash":
				await test_crash()
			"ride":
				await test_ride()
			"mushrooms":
				await test_mushrooms()
			"rainforest":
				await test_rainforest()
			"ice":
				await test_ice()
			"storm_natural":
				await test_storm_natural()
			"flood_react":
				await test_flood_react()
			"capy_swim":
				await test_capy_swim()
			"save":
				await test_save()
			"travel":
				await test_travel()
			"tempers":
				await test_tempers()
			"creatures":
				await test_creatures()
			"water":
				await test_water()
			"smooth":
				await test_smooth()
			"features":
				await test_features()
			"walk":
				await test_walk()
			"orbs":
				await test_orbs()
			"keys":
				await test_keys()
			"hazards":
				await test_hazards()
			"isle_ride":
				await test_isle_ride()
			"battle_perf":
				await test_battle_perf(int(parts[1]) if parts.size() > 1 else 3, parts[2] if parts.size() > 2 else "base")
			"shot":
				await shot(parts[1] if parts.size() > 1 else "shot")
			"wait":
				await _wait(float(parts[1]) if parts.size() > 1 else 1.0)
	release_all()
	log_line("done after %.0f s" % ((Time.get_ticks_msec() - t_start) / 1000.0))
	await _wait(0.5)
	get_tree().quit()


## Opens a planet's surface (the test view: no saving, no mouse capture)
func open_planet(id: String, occupy := false) -> bool:
	var n := -1
	for i in Game.PLANETS.size():
		if str(Game.PLANETS[i]["id"]) == id:
			n = i
	if occupy and n > 0:
		Game.conquered = n - 1
	# (the test may visit every planet that has a world, also ones not freed yet in the save;
	# nothing is saved during a test run)
	if not occupy and n >= 0 and not Game.can_develop(n) and PlanetDev.has_world(id):
		Game.conquered = maxi(Game.conquered, n)
	if n < 0 or not (Game.can_explore(n) or (occupy and PlanetDev.has_world(id))):
		log_line("planet %s can't be visited (n=%d)" % [id, n])
		return false
	planet = id
	screen = ExploreScreen.new()
	screen.main = main
	screen.planet_n = n
	screen.tour = true
	screen.test_input = true
	main.call("_set_screen", screen)
	var t0 := Time.get_ticks_msec()
	while not screen.ready_done and Time.get_ticks_msec() - t0 < 150000:
		await get_tree().create_timer(0.5).timeout
	world = screen.world
	log_line("planet %s ready after %d ms" % [id, Time.get_ticks_msec() - t0])
	await _wait(3.0)
	return screen.ready_done


# ================================================================== simulated keys
const KEYS := [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SHIFT, KEY_SPACE, KEY_C, KEY_CTRL, KEY_Z, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]


func hold(code: Key, on: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = on
	Input.parse_input_event(e)


func release_all() -> void:
	for k: Key in KEYS:
		if Input.is_physical_key_pressed(k):
			hold(k, false)


## On foot at p (on the ground), facing `face`; the capsule parked nearby
func on_foot(p: Vector3, face: Vector3) -> Explorer:
	free_cam()
	var u := p.normalized()
	var side := SphereTerrain.surface_basis(u, 0.0).x
	var cp := (p + side * 4.0).normalized()
	screen.capsule.place(cp * (world.floor_radius(cp * world.radius) + Capsule.HOVER), face)
	screen.capsule.landed = true
	var ex := screen.explorer
	ex.place(u * world.radius, face)
	ex.process_mode = Node.PROCESS_MODE_INHERIT
	if screen.pilot.inside:
		screen.pilot.set_inside(false)
	screen.call("_set_mode", "foot")
	# (after the mode: _set_mode only gives control when the mouse is captured)
	ex.visible = true
	ex.controls = true
	return ex


func in_capsule() -> Capsule:
	free_cam()
	screen.explorer.visible = false
	screen.pilot.set_inside(true)
	screen.call("_set_mode", "capsule")
	screen.capsule.controls = true
	return screen.capsule


## Average FPS and worst frame over `secs`
func measure(secs: float) -> Array:
	var frames := 0
	var t0 := Time.get_ticks_usec()
	var last := t0
	var worst := 0.0
	while Time.get_ticks_usec() - t0 < int(secs * 1000000.0):
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
		frames += 1
	return [frames / secs, worst]


## A dry, fairly flat land point near the landing place (dist m away)
func flat_land(dist: float) -> Vector3:
	var land := world.landing_dir
	for k in 48:
		var q := along(land, dist + float(k % 6) * 3.0, TAU * float(k) / 13.0)
		var h := world.terrain.height(q)
		if (world.water_level < -900.0 or h > world.water_level + 0.8) and world.terrain.slope(q) < 0.12 and world.terrain.is_dry(q) and world.obstacles_near(q * world.radius).size() < 3:
			return q
	return along(land, dist, 0.5)


## A beach: [last land point, first deep-water point] going out from the landing place
func beach() -> Array:
	var land := world.landing_dir
	for k in 24:
		var ang := TAU * k / 24.0
		var last := Vector3.ZERO
		for m in 120:
			var q := along(land, 8.0 + m * 1.5, ang)
			var dep := world.swim_depth(q * world.radius)
			if dep <= 0.0 and world.terrain.is_dry(q):
				last = q
			elif dep > 1.5 and last != Vector3.ZERO:
				return [last, q]
			elif dep > 0.0 and last == Vector3.ZERO:
				break
	return []


## Open sea: [a point at least 6 m deep, a direction along the surface that stays deeper than
## 3 m for 80 m] (for surfing and diving without running into a beach)
func open_sea() -> Array:
	var land := world.landing_dir
	for m in 60:
		for k in 16:
			var q := along(land, 20.0 + m * 6.0, TAU * k / 16.0 + m * 0.37)
			if world.terrain.sea_depth(q) < 6.0:
				continue
			var bs := SphereTerrain.surface_basis(q, 0.0)
			for a in 8:
				var ang := TAU * a / 8.0
				var ok := true
				for n2 in 16:
					if world.terrain.sea_depth(along(q, 5.0 + n2 * 5.0, ang)) < 3.0:
						ok = false
						break
				if ok:
					return [q, (bs.x * cos(ang) + bs.z * sin(ang)).normalized()]
	return []


## The planet was left or the game closed while a test was waiting (the world is freed):
## the test stops quietly instead of touching freed objects
func _gone(tag: String) -> bool:
	if is_instance_valid(world) and is_instance_valid(screen) and world.is_inside_tree():
		return false
	log_line("%s: stopped - the planet was left or the game closed during the test" % tag)
	return true


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		await get_tree().process_frame
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img.get_width() > 1280:
		img.resize(1280, int(1280.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_BILINEAR)
	img.save_png("%s/%s.png" % [DIR, name])
	log_line("shot %s fps=%d" % [name, Engine.get_frames_per_second()])


## Camera at `from`, looking at `at` (locked until free_cam)
func look(from: Vector3, at: Vector3) -> void:
	screen.cam_lock = true
	var up := from.normalized()
	screen.cam_fixed = Transform3D(Basis.looking_at(at - from, up), from)
	screen.cam.global_transform = screen.cam_fixed
	world.viewer = from


func free_cam() -> void:
	screen.cam_lock = false


## The capsule (= the player for streaming animals and the flood grid) hovering at p
func park_capsule(p: Vector3, alt: float) -> void:
	var u := p.normalized()
	var fwd := SphereTerrain.surface_basis(u, 0.0).z
	screen.capsule.place(u * (world.floor_radius(u * world.radius) + alt), fwd)
	screen.capsule.landed = false
	screen.capsule.vel = Vector3.ZERO


func along(d: Vector3, dist: float, ang: float) -> Vector3:
	var b := SphereTerrain.surface_basis(d, 0.0)
	var t := (b.x * cos(ang) + b.z * sin(ang))
	return d.rotated(d.cross(t).normalized(), dist / world.radius).normalized()


func surf(d: Vector3, lift: float) -> Vector3:
	return d.normalized() * (world.radius + maxf(world.terrain.height(d.normalized()), world.water_level) + lift)


# ================================================================== craters
func test_crater() -> void:
	var land := world.landing_dir
	# a flat land spot on the landing island, away from the capsule
	var p := along(land, 22.0, 0.7)
	for k in 12:
		var q := along(land, 18.0 + k * 1.5, 0.7 + k * 0.4)
		if world.terrain.height(q) > world.water_level + 0.8 and world.terrain.slope(q) < 0.2:
			p = q
			break
	park_capsule(along(p, 30.0, 2.5), 6.0)
	var eye := surf(along(p, 13.0, 2.0), 7.0)
	look(eye, surf(p, 0.0))
	await _wait(2.5)
	await shot("crater_0_before")
	# heights on a grid around the impact point (radius 14 m)
	var pts: Array = []
	for j in range(-14, 15):
		for i in range(-14, 15):
			pts.append(along(p, sqrt(float(i * i + j * j)), atan2(float(j), float(i))) if (i != 0 or j != 0) else p)
	var h0 := _heights(pts)
	var n0 := world.terrain.deform.size()
	world.blast(surf(p, 0.0), 1.8)
	var h1 := _heights(pts)
	var c1: Array = world.terrain.deform[n0]
	var r1 := float(c1[1])
	_report("shot 1", pts, p, h0, h1, r1)
	await _wait(2.0)
	await shot("crater_1_one_shot")
	# the same spot again: deeper, never filled in
	world.blast(surf(p, 0.0), 1.8)
	var h2 := _heights(pts)
	_report("shot 2 same spot", pts, p, h1, h2, r1)
	await _wait(1.5)
	await shot("crater_2_same_spot")
	# overlapping shots
	var p3 := along(p, r1 * 1.1, 0.3)
	world.blast(surf(p3, 0.0), 1.8)
	var h3 := _heights(pts)
	_report("shot 3 overlapping", pts, p3, h2, h3, r1)
	var p4 := along(p, r1 * 1.2, 2.4)
	world.blast(surf(p4, 0.0), 1.8 * 1.8)
	var h4 := _heights(pts)
	_report("shot 4 overlapping heavy", pts, p4, h3, h4, r1 * 1.8)
	await _wait(3.0)
	await shot("crater_3_overlapping")
	# the drawn ground (what you walk on) against the height function
	var md := 0.0
	var mdn := 0
	for q: Vector3 in pts:
		var sh := world.terrain_lod.surface_height(q)
		if sh > -INF:
			md = maxf(md, absf(sh - world.terrain.height(q)))
			mdn += 1
	log_line("crater drawn-vs-true max diff %.3f m over %d points (mesh grid interpolation)" % [md, mdn])
	# the craters survive rebuilding the terrain (same as leaving and coming back)
	var t2 := SphereTerrain.new(world.pid, world.biome["terrain"], world.radius, world.water_level, world.landing_dir)
	var dmax := 0.0
	for q: Vector3 in pts:
		dmax = maxf(dmax, absf(t2.height(q) - world.terrain.height(q)))
	log_line("crater rebuilt terrain identical: max diff %.5f m (craters %d)" % [dmax, t2.deform.size()])
	var saved := Game.craters(world.pid).size()
	log_line("crater saved list holds %d craters (world has %d)" % [saved, world.terrain.deform.size()])
	# walking over it: the explorer stands on the drawn ground in the crater
	screen.capsule.place(surf(along(p, 8.0, 1.0), Capsule.HOVER), Vector3.UP)
	screen.capsule.landed = true
	var ex := screen.explorer
	ex.place(surf(p, 0.0), along(p, 1.0, 0.0) - p)
	ex.visible = true
	screen.call("_set_mode", "foot")
	await _wait(1.0)
	var stand := ex.position.length() - (world.radius + world.terrain.height(ex.position.normalized()))
	var stand_d := ex.position.length() - world.floor_radius(ex.position)
	log_line("explorer in crater: above true ground %.3f m, above drawn ground %.3f m" % [stand, stand_d])
	look(surf(along(p, 6.0, 1.9), 2.5), ex.position)
	await _wait(0.6)
	await shot("crater_4_walking_in")
	# the same on the sea floor (the shallows)
	free_cam()
	screen.call("_set_mode", "capsule")
	ex.visible = false


func _heights(pts: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for q: Vector3 in pts:
		out.append(world.terrain.height(q))
	return out


func _report(label: String, pts: Array, c: Vector3, a: PackedFloat32Array, b: PackedFloat32Array, r: float) -> void:
	var raised := 0
	var max_up := 0.0
	var lowered := 0
	var max_down := 0.0
	var outside_changed := 0
	for i in pts.size():
		var dh := b[i] - a[i]
		if dh > 1e-6:
			raised += 1
			max_up = maxf(max_up, dh)
		if dh < -1e-6:
			lowered += 1
			max_down = maxf(max_down, -dh)
			var q: Vector3 = pts[i]
			if q.angle_to(c) * world.radius > r * 1.25 + 0.01:
				outside_changed += 1
	log_line("%s: lowered %d points (deepest %.2f m), RAISED %d points (max %.6f m), changed outside the crater reach %d" % [label, lowered, max_down, raised, max_up, outside_changed])


# ================================================================== capybaras
func test_capybara() -> void:
	# a group of capybaras near the landing place
	var home := Vector3.ZERO
	var best := INF
	for g: Dictionary in world.population:
		if str(g["id"]) == "capybara":
			var hp: Vector3 = g["home"]
			var d := hp.distance_to(world.landing_dir * world.radius)
			if d < best:
				best = d
				home = hp
	var groups := 0
	var total := 0
	for g: Dictionary in world.population:
		if str(g["id"]) == "capybara":
			groups += 1
			total += int(g["n"])
	log_line("capybara groups %d, animals %d (nearest group %.0f m from landing)" % [groups, total, best])
	if home == Vector3.ZERO:
		return
	park_capsule(along(home.normalized(), 9.0, 0.0), 2.0)
	look(surf(along(home.normalized(), 9.0, 0.3), 3.0), home)
	await _wait(4.0)
	var c: Wildlife = null
	var near := 0
	for a: Wildlife in world.animals:
		if a.species_id == "capybara":
			if a.position.distance_to(home) < 15.0:
				near += 1
			# (an animal standing still, near the group)
			var score := a.position.distance_to(home) + (0.0 if a.state == "idle" else 20.0)
			if c == null or score < c.position.distance_to(home) + (0.0 if c.state == "idle" else 20.0):
				c = a
	log_line("capybaras spawned near the group: %d" % near)
	if c == null:
		return
	await shot("capy_0_group")
	# (it holds still for the portraits)
	c.set_process(false)
	var u := c.position.normalized()
	var fwd := c.heading
	var right := fwd.cross(u).normalized()
	var s := c.size
	var mid := c.position + u * s * 0.3
	for v: Array in [["capy_1_front", fwd * s * 1.5 + u * s * 0.25], ["capy_2_side", right * s * 1.9 + u * s * 0.25],
			["capy_3_rear", -fwd * s * 1.7 + u * s * 0.45], ["capy_4_three_quarter", (fwd + right * 0.8).normalized() * s * 1.5 + u * s * 0.35]]:
		look(mid + (v[1] as Vector3), mid)
		await _wait(0.4)
		await shot(str(v[0]))
	c.set_process(true)
	# normal third-person gameplay distance (about 4 m behind and above)
	look(mid + (right * 0.4 - fwd).normalized() * 3.2 + u * 1.3, mid)
	await _wait(0.4)
	await shot("capy_5_gameplay_distance")
	# watch the group for a while: what are they doing?
	var modes := {}
	for k in 6:
		await _wait(2.0)
		for a: Wildlife in world.animals:
			if a.species_id == "capybara" and a.visible:
				var m := "%s/%s%s" % [a.state, a.idle_mode, "/swim" if a.swim_k > 0.5 else ""]
				modes[m] = int(modes.get(m, 0)) + 1
	log_line("capybara behaviour samples: %s" % str(modes))
	look(surf(along(home.normalized(), 14.0, 1.2), 7.0), home)
	await _wait(0.5)
	await shot("capy_6_group_later")
	free_cam()


# ================================================================== coast
func test_coast() -> void:
	var land := world.landing_dir
	# walk out from the landing place until the sea starts
	var shore := Vector3.ZERO
	for k in 80:
		var q := along(land, 10.0 + k * 1.5, 0.4)
		if world.terrain.height(q) < world.water_level:
			shore = q
			break
	if shore == Vector3.ZERO:
		log_line("coast: no shore found")
		return
	park_capsule(along(land, 6.0, 3.5), 2.0)
	look(surf(along(shore, 6.0, 0.4 + PI), 1.2), surf(along(shore, 12.0, 0.4), 0.0))
	await _wait(3.0)
	await shot("coast_0_ground_level")
	look(surf(along(shore, 4.0, 0.4 + PI), 30.0), surf(shore, 0.0))
	await _wait(1.5)
	await shot("coast_1_above")
	# under water near the shore (where it is at least 2.5 m deep), looking at the island
	var deep := along(shore, 10.0, 0.4)
	for k in 30:
		var q := along(shore, 6.0 + k * 2.0, 0.4)
		if world.terrain.sea_depth(q) > 2.5:
			deep = q
			break
	look(deep * (world.water_radius() - world.terrain.sea_depth(deep) * 0.5), surf(shore, 0.3))
	await _wait(1.0)
	await shot("coast_2_underwater")
	free_cam()


# ================================================================== tsunamis
func test_tsunami(weapon: bool) -> void:
	var land := world.landing_dir
	var tag := "tsu_weapon" if weapon else "tsu_storm"
	# where the wave will come from: deep water 150 m (weapon) or 220-300 m (storm) out
	var origin := Vector3.ZERO
	var best := 6.0
	for k in 24:
		var q := along(land, 150.0 if weapon else 260.0, TAU * k / 24.0)
		var dep := world.terrain.sea_depth(q)
		if dep > best:
			best = dep
			origin = q
	if origin == Vector3.ZERO:
		log_line("%s: no deep water in range" % tag)
		return
	var dirv := (origin - land * origin.dot(land)).normalized()
	var shore := Vector3.ZERO
	# the real coast towards the wave: where the open sea begins (not a pond on the island)
	for k in 160:
		var q := (land + dirv * (k * 1.5) / world.radius).normalized()
		if world.terrain.sea_depth(q) > 0.3:
			var open := true
			for m in range(1, 12):
				if world.terrain.sea_depth((land + dirv * ((k + m * 2) * 1.5) / world.radius).normalized()) < 0.3:
					open = false
					break
			if open:
				shore = q
				break
	if shore == Vector3.ZERO:
		shore = (land + dirv * 30.0 / world.radius).normalized()
	log_line("%s: coast towards the wave %.0f m from the landing place, wave starts %.0f m out (depth %.1f m)" % [tag, shore.angle_to(land) * world.radius, origin.angle_to(shore) * world.radius, best])
	# the player (capsule) waits on the land behind that coast: the flood grid lies around it
	park_capsule((shore - dirv * 30.0 / world.radius).normalized(), 1.5)
	var cam_p := surf((shore - dirv * 25.0 / world.radius).normalized(), 12.0)
	look(cam_p, surf((shore + dirv * 60.0 / world.radius).normalized(), 0.0))
	await _wait(5.0)
	await shot(tag + "_0_before")
	if _gone(tag):
		return
	if weapon:
		log_line("%s: (the cannon is gone)" % tag)
	else:
		world.weather.set_kind(2)
		# the storm's own start (as in the game), then aimed at the coast the camera watches
		var ok2 := world.storm_tsunami(8.0)
		log_line("%s: storm_tsunami() picked a start %.0f m from the player: %s" % [tag, world.tsunami_origin.normalized().angle_to(screen.capsule.position.normalized()) * world.radius, str(ok2)])
		world.tsunami_origin = origin * world.water_radius()
		log_line("%s: storm tsunami coming in 8 s" % tag)
	var t0 := Time.get_ticks_msec()
	var shots := [[20.0, "_1_building"], [40.0, "_2_approaching"], [0.0, ""], [5.0, "_4_flooding"], [10.0, "_5_flood_peak"], [20.0, "_6_spreading"], [45.0, "_7_receding"], [80.0, "_8_after"]]
	var arrived := false
	var arrive_t := 0.0
	var k := 0
	while k < shots.size() and Time.get_ticks_msec() - t0 < 240000:
		await _wait(0.5)
		if _gone(tag):
			return
		var now := (Time.get_ticks_msec() - t0) / 1000.0
		var eta := world.water.tsunami_eta(shore * world.water_radius())
		if not arrived and eta < 1.5 and world.water.tsunami_count() > 0:
			arrived = true
			arrive_t = now
			look(surf((shore - dirv * 30.0 / world.radius).normalized(), 10.0), surf((shore + dirv * 15.0 / world.radius).normalized(), 0.0))
			await shot(tag + "_3_arriving")
			if _gone(tag):
				return
			_flood_stats(tag + " arrival")
			if k == 2:
				k = 3
			continue
		var entry: Array = shots[k]
		if str(entry[1]) == "":
			if arrived:
				k += 1
			continue
		var due := float(entry[0]) + (arrive_t if k >= 3 else 0.0)
		if (k < 2 and now >= due) or (k >= 3 and arrived and now >= due):
			if k >= 3:
				# looking down over the flooded land (from the sea side, high up)
				var fc := _flood_centre()
				if fc == Vector3.ZERO:
					fc = (shore - dirv * 15.0 / world.radius).normalized()
				look(surf((fc + dirv * 28.0 / world.radius).normalized(), 22.0), surf(fc, 0.0))
				await _wait(0.2)
				if _gone(tag):
					return
			await shot(tag + str(entry[1]))
			if _gone(tag):
				return
			_flood_stats(tag + str(entry[1]))
			if k < 2:
				var fr: Array = world.water.tsunami_front(shore * world.water_radius())
				log_line("%s: front %.0f m from the coast, %.1f m high there" % [tag + str(entry[1]), float(fr[0]), float(fr[1])])
				var eye := surf((shore - dirv * 6.0 / world.radius).normalized(), 1.6)
				look(eye, surf((shore + dirv * 80.0 / world.radius).normalized(), 6.0))
				await _wait(0.3)
				if _gone(tag):
					return
				await shot(tag + str(entry[1]) + "_eye")
				if _gone(tag):
					return
				look(cam_p, surf((shore + dirv * 60.0 / world.radius).normalized(), 0.0))
			k += 1
	log_line("%s: finished after %.0f s, arrived=%s" % [tag, (Time.get_ticks_msec() - t0) / 1000.0, str(arrived)])
	world.weather.set_kind(0)
	free_cam()


## Middle of the flooded land (Vector3.ZERO if dry)
func _flood_centre() -> Vector3:
	var f := world.flood
	if f == null or not f.ready_k:
		return Vector3.ZERO
	var sum := Vector3.ZERO
	var n := 0
	for a in FloodSim.N * FloodSim.N:
		if f.sea[a] == 0 and f.w[a] > 0.05:
			sum += f._cell_dir(f.centre, f.t1, f.t2, a % FloodSim.N, a / FloodSim.N)
			n += 1
	return (sum / n).normalized() if n > 0 else Vector3.ZERO


## How much of the land is under water, by height of the ground (low land must go first)
func _flood_stats(label: String) -> void:
	var f := world.flood
	if f == null or not f.ready_k:
		log_line("%s: no flood grid" % label)
		return
	var bands := [0.0, 0.5, 1.0, 2.0, 3.0, 5.0, 99.0]
	var tot := []
	var wet := []
	for i in bands.size() - 1:
		tot.append(0)
		wet.append(0)
	for a in FloodSim.N * FloodSim.N:
		if f.sea[a] == 1:
			continue
		var hh := f.b[a] - world.water_level
		for i in bands.size() - 1:
			if hh >= float(bands[i]) and hh < float(bands[i + 1]):
				tot[i] = int(tot[i]) + 1
				if f.w[a] > 0.03:
					wet[i] = int(wet[i]) + 1
	var parts := []
	for i in bands.size() - 1:
		parts.append("%s-%sm: %d/%d" % [str(bands[i]), str(bands[i + 1]), int(wet[i]), int(tot[i])])
	var fleeing := 0
	for a2: Wildlife in world.animals:
		if a2.state == "flee":
			fleeing += 1
	log_line("%s: land water %.0f m3, deepest %.2f m, steps %d, flooded cells by ground height %s, animals fleeing %d, fps %d" % [label, f.land_water, f.max_depth, f.steps, " | ".join(parts), fleeing, Engine.get_frames_per_second()])


# ================================================================== performance
func test_perf() -> void:
	free_cam()
	park_capsule(world.landing_dir, 8.0)
	await _wait(3.0)
	var frames := 0
	var t0 := Time.get_ticks_msec()
	var worst := 0.0
	var last := Time.get_ticks_usec()
	while Time.get_ticks_msec() - t0 < 5000:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
		frames += 1
	log_line("perf: %.1f fps average, worst frame %.1f ms" % [frames / 5.0, worst])


# ================================================================== tour of a planet
## Views from above, low flight, on foot, an animal, storm, sunset, night; FPS with the
## optimisations on and off; what lives there
func test_tour() -> void:
	free_cam()
	for k: String in ["flight", "foot", "animal", "storm", "sunset", "night", "orbit"]:
		screen.tour_view(k)
		await _wait(2.0 if k != "orbit" else 3.0)
		await shot("%s_tour_%s" % [planet, k])
		if k == "storm":
			_sky_report()
			await _isolate_shots("%s_tour_storm" % planet)
		if k == "foot":
			# (the same view without shadows: are the little squares on the ground shadows?)
			world.sun.shadow_enabled = false
			await _wait(0.3)
			await shot("%s_tour_foot_noshadow" % planet)
			world.sun.shadow_enabled = true
	world.set_sun_height(35.0, true)
	world.weather.set_kind(0)
	screen.tour_view("flight")
	await _wait(3.0)
	var on: Array = await measure(4.0)
	var info_on := _render_info()
	world.set_optimize(false)
	await _wait(1.5)
	var off: Array = await measure(4.0)
	var info_off := _render_info()
	world.set_optimize(true)
	var species := {}
	for a: Wildlife in world.animals:
		species[a.species_id] = true
	log_line("%s tour: opt ON %.1f fps (worst %.0f ms, %s) | opt OFF %.1f fps (worst %.0f ms, %s) | animals alive %d of %d species here, groups on the planet %d" % [planet,
		float(on[0]), float(on[1]), info_on, float(off[0]), float(off[1]), info_off, world.animals.size(), species.size(), world.population.size()])
	result("%s_tour" % planet, float(on[0]) >= 20.0, "%.1f fps with the optimisations (%.1f without)" % [float(on[0]), float(off[0])])
	result("%s_optimise" % planet, float(on[0]) >= float(off[0]) * 0.97, "on %.1f vs off %.1f fps" % [float(on[0]), float(off[0])])


## What the draws and triangles of this view are spent on: the visible meshes grouped by the
## world's child node they hang under (terrain, water, flora cells, animals ...), each group
## hidden in turn and the difference measured
func _cost_breakdown() -> void:
	var groups := {}
	for n in world.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not g.is_visible_in_tree():
			continue
		var top: Node = g
		while top.get_parent() != world and top.get_parent() != null:
			top = top.get_parent()
		var key := str(top.name).rstrip("0123456789@").left(18)
		if top.get_script() != null:
			key = str(top.get_script().resource_path.get_file().get_basename())
		if not groups.has(key):
			groups[key] = []
		groups[key].append(g)
	await _wait(0.3)
	var base_d := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var base_t := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var rows: Array = []
	for key: String in groups:
		var gs: Array = groups[key].filter(func(g: Variant) -> bool: return is_instance_valid(g))
		for g: GeometryInstance3D in gs:
			g.visible = false
		await get_tree().process_frame
		await get_tree().process_frame
		var dd := base_d - RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var dt := base_t - RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		for g: Variant in gs:
			if is_instance_valid(g):
				(g as GeometryInstance3D).visible = true
		rows.append([dd, dt, key, (groups[key] as Array).size()])
	rows.sort_custom(func(x: Array, y: Array) -> bool: return int(x[0]) > int(y[0]))
	# the instanced plants by kind: triangles of every copy in view range (near/far version)
	var cam_p := get_viewport().get_camera_3d().global_position
	var kinds := {}
	for n in world.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := n as MultiMeshInstance3D
		if not mmi.is_visible_in_tree() or mmi.multimesh == null or mmi.multimesh.mesh == null:
			continue
		var dist := cam_p.distance_to(mmi.global_position)
		if dist > mmi.visibility_range_end + mmi.visibility_range_end_margin or (mmi.visibility_range_begin > 0.0 and dist < mmi.visibility_range_begin):
			continue
		var tri := 0
		var m := mmi.multimesh.mesh
		for si in m.get_surface_count():
			var ia: PackedInt32Array = m.surface_get_arrays(si)[Mesh.ARRAY_INDEX] if m is ArrayMesh else PackedInt32Array()
			tri += ia.size() / 3
		var k := str(mmi.get_meta("kind", "-"))
		kinds[k] = int(kinds.get(k, 0)) + tri * mmi.multimesh.instance_count
	var krows: Array = []
	for k: String in kinds:
		krows.append([kinds[k], k])
	krows.sort_custom(func(x: Array, y: Array) -> bool: return int(x[0]) > int(y[0]))
	var kparts: Array = []
	for r: Array in krows.slice(0, 10):
		kparts.append("%s %dk" % [r[1], int(r[0]) / 1000])
	if not kparts.is_empty():
		log_line("%s instanced plants in range (tris): %s" % [planet, ", ".join(kparts)])
	var parts: Array = []
	for r: Array in rows.slice(0, 14):
		parts.append("%s(%d nodes) %d draws %dk tris" % [r[2], r[3], r[0], int(r[1]) / 1000])
	log_line("%s cost at eye level (%d draws, %dk tris): %s" % [planet, base_d, base_t / 1000, " | ".join(parts)])


## The same view with parts of the scene hidden, one after the other (to find what draws
## something odd): the cloud shell, all particles, everything drawn far up
func _isolate_shots(base: String) -> void:
	var clouds: Array = []
	var parts: Array = []
	for n in screen.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not g.visible:
			continue
		if g is MeshInstance3D and (g as MeshInstance3D).mesh is SphereMesh:
			clouds.append(g)
		elif g is CPUParticles3D or g is GPUParticles3D:
			parts.append(g)
	# (the cloud shell alone, then every other big sphere alone: sky, atmosphere, planets)
	var shell: Array = []
	var big_spheres: Array = []
	for g: GeometryInstance3D in clouds:
		var sm := (g as MeshInstance3D).mesh as SphereMesh
		if g.material_override == world.clouds_mat:
			shell.append(g)
		elif sm.radius * g.global_basis.get_scale().x > world.radius * 0.5:
			big_spheres.append(g)
	for g: GeometryInstance3D in shell:
		g.visible = false
	await _wait(0.2)
	await shot(base + "_no_cloud_shell")
	for g: GeometryInstance3D in shell:
		g.visible = true
	for g: GeometryInstance3D in big_spheres:
		g.visible = false
	await _wait(0.2)
	await shot(base + "_no_big_spheres")
	for g: GeometryInstance3D in big_spheres:
		g.visible = true
	var names: Array = []
	for g: GeometryInstance3D in big_spheres:
		names.append("%s r%.0f %s" % [g.get_parent().name, ((g as MeshInstance3D).mesh as SphereMesh).radius * g.global_basis.get_scale().x, str((g.material_override as ShaderMaterial).shader.code.substr(0, 60).replace("\n", " ")) if g.material_override is ShaderMaterial else "-"])
	log_line("big spheres: %s" % str(names))
	for g: GeometryInstance3D in parts:
		g.visible = false
	await _wait(0.2)
	await shot(base + "_no_particles")
	for g: GeometryInstance3D in parts:
		g.visible = true
	var env: Environment = world.env if world.get("env") != null else null
	if env:
		var fog := env.fog_enabled
		env.fog_enabled = false
		await _wait(0.2)
		await shot(base + "_no_fog")
		env.fog_enabled = fog
	log_line("isolate %s: %d spheres, %d particle systems hidden in turn" % [base, clouds.size(), parts.size()])


## What is up in the sky in front of the camera (big things more than 15 m above the ground)
func _sky_report() -> void:
	var cam := screen.cam.global_transform
	var found := {}
	for n in world.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not g.is_visible_in_tree():
			continue
		var p := g.global_position
		if p.length() < 1.0:
			continue
		var above := p.length() - world.floor_radius(p)
		var to := p - cam.origin
		if above < 15.0 or to.length() > 600.0 or to.normalized().dot(-cam.basis.z) < 0.5:
			continue
		var par: Node = g
		while par != null and par != world and par.get_script() == null:
			par = par.get_parent()
		var owner_name := "-"
		if par != null and par != world:
			owner_name = str((par.get_script() as Script).get_global_name()) + ":" + str(par.get("species_id") if par.get("species_id") != null else par.name)
		else:
			owner_name = "world:" + str(g.get_parent().name)
		var key := "%s<%s>%.0fm" % [g.get_class(), owner_name, snappedf(above, 10.0)]
		found[key] = int(found.get(key, 0)) + 1
	log_line("sky over %s: %s" % [planet, str(found)])


func _render_info() -> String:
	return "%d draws, %dk tris" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000]


# ================================================================== swimming
## Walk from the beach into the sea, swim, dive, sink to the sea floor, rise, swim back and
## climb out
func test_swim() -> void:
	var b := beach()
	if b.is_empty():
		result("swim", false, "no beach found")
		return
	var lp: Vector3 = b[0]
	var sp: Vector3 = b[1]
	var ex := on_foot(lp, sp - lp)
	await _wait(1.0)
	var states: Array = ["land"]
	var max_depth := 0.0
	var tint := 0.0
	hold(KEY_W, true)
	var t := 0.0
	while t < 12.0 and ex.water_state != "swim":
		await get_tree().process_frame
		t += get_process_delta_time()
	# (swims on out until the water below is at least 3.5 m deep)
	t = 0.0
	while t < 25.0 and world.swim_depth(ex.position) < 3.5:
		await _wait(0.2)
		t += 0.2
	await _wait(0.5)
	hold(KEY_W, false)
	var sea_depth_here := world.swim_depth(ex.position)
	_note_state(states, ex.water_state)
	await shot("swim_0_surface")
	# dive: look down and swim
	ex.look(Vector2(0, 330))
	hold(KEY_W, true)
	for i in 40:
		await _wait(0.1)
		_note_state(states, ex.water_state)
		max_depth = maxf(max_depth, world.swim_surface(ex.position) - ex.position.length())
		tint = maxf(tint, world.underwater)
	hold(KEY_W, false)
	await shot("swim_1_under_water")
	# sink to the sea floor
	# (deep water: the explorer sinks to the bottom and hovers there; shallow: walks on it)
	var floor_touch := false
	hold(KEY_C, true)
	for i in 300:
		await _wait(0.1)
		_note_state(states, ex.water_state)
		max_depth = maxf(max_depth, world.swim_surface(ex.position) - ex.position.length())
		if ex.position.length() - world.terrain.surface_radius(ex.position) < 0.8:
			floor_touch = true
		if ex.water_state == "seabed" or floor_touch:
			break
	hold(KEY_C, false)
	await _wait(0.5)
	await shot("swim_2_sea_floor")
	# up again
	ex.look(Vector2(0, -330))
	hold(KEY_SPACE, true)
	for i in 250:
		await _wait(0.1)
		_note_state(states, ex.water_state)
		if ex.water_state == "swim" and world.swim_surface(ex.position) - ex.position.length() < 0.4:
			break
	hold(KEY_SPACE, false)
	# back to the beach and out
	ex.heading = ((lp - sp) - ex.up() * (lp - sp).dot(ex.up())).normalized()
	ex.pitch = 0.0
	hold(KEY_W, true)
	hold(KEY_CTRL, true)
	t = 0.0
	while t < 90.0 and ex.water_state != "land":
		await _wait(0.2)
		t += 0.2
		_note_state(states, ex.water_state)
	await _wait(1.0)
	hold(KEY_W, false)
	hold(KEY_CTRL, false)
	await shot("swim_3_back_on_land")
	var under_ground := ex.position.length() < world.terrain.surface_radius(ex.position) - 0.05
	log_line("swim: states %s, sea %.1f m deep where it dived, deepest %.2f m, underwater fog seen %.2f m, ends on land %s" % [str(states), sea_depth_here, max_depth, tint, str(ex.water_state == "land")])
	result("swim", states.has("swim") and max_depth > 1.0 and ex.water_state == "land" and not under_ground, "states %s, dived to %.1f m" % [str(states), max_depth])
	result("seabed", states.has("seabed") or floor_touch, "reached the sea floor: %s" % str(states.has("seabed") or floor_touch))


func _note_state(states: Array, s: String) -> void:
	if states.is_empty() or str(states[states.size() - 1]) != s:
		states.append(s)


# ================================================================== cameras
## Both cameras at four places around the planet (also on the far side = upside down),
## walking a bit in each; the camera must never be inside the ground
func test_camera() -> void:
	var land := world.landing_dir
	var bs := SphereTerrain.surface_basis(land, 0.0)
	var spots: Array = [land, land.rotated(bs.x, PI * 0.5), -land, land.rotated(bs.z, -PI * 0.5)]
	var worst := INF
	var moved_min := INF
	var head_ok := true
	var i := 0
	for d: Vector3 in spots:
		var p := d
		for k in 20:
			if world.terrain.is_dry(p) and world.terrain.slope(p) < 0.25:
				break
			p = along(d, 6.0 + k * 5.0, k * 1.3)
		# (faces a way that is open: dry, not steep, nothing standing in the way for 6 m)
		var bs0 := SphereTerrain.surface_basis(p, 0.0)
		var face := bs0.z
		for a in 12:
			var ang := TAU * a / 12.0
			var ok := true
			for m in 4:
				var q := along(p, 1.5 + m * 1.5, ang)
				if not world.terrain.is_dry(q) or world.terrain.slope(q) > 0.3 or world.walk_blocked(q * world.radius):
					ok = false
					break
				for o: Array in world.obstacles_near(q * world.radius):
					if (o[0] as Vector3).distance_to(world.ground_point(q * world.radius)) < float(o[1]) + 0.8:
						ok = false
				if not ok:
					break
			if ok:
				face = (bs0.x * cos(ang) + bs0.z * sin(ang)).normalized()
				break
		var ex := on_foot(p, face)
		var walked: Array = []
		for fp: bool in [false, true]:
			screen.first_person = fp
			await _wait(1.8)
			hold(KEY_W, true)
			var p0 := ex.position
			var tw := 0.0
			while tw < 1.2:
				await get_tree().process_frame
				tw += get_process_delta_time()
				var cp := screen.cam.global_position
				worst = minf(worst, cp.length() - world.floor_radius(cp))
			hold(KEY_W, false)
			var dm := ex.position.distance_to(p0)
			walked.append("%.1f" % dm)
			if dm < 1.0:
				var near: Array = []
				for o: Array in world.obstacles_near(ex.position):
					var od := (o[0] as Vector3).distance_to(ex.position)
					if od < float(o[1]) + 1.5:
						near.append("r%.2f d%.2f k%d" % [float(o[1]), od, int(o[2]) if o.size() > 2 else 0])
				var fw := ex.heading - ex.up() * ex.heading.dot(ex.up())
				var steps_h: Array = []
				for k3 in 6:
					var q3 := ex.position + fw.normalized() * (0.05 + k3 * 0.1)
					steps_h.append("%.3f/%.3f" % [world.walk_radius(q3) - world.walk_radius(ex.position), world.terrain.surface_radius(q3) - world.terrain.surface_radius(ex.position)])
				log_line("camera spot %d stuck: state %s, slope %.2f, dry %s, capsule %.1f m, obstacles %s, ground ahead drawn/true %s, on ground %s, platform %d" % [i, ex.water_state, world.terrain.slope(ex.position.normalized()), str(world.terrain.is_dry(ex.position.normalized())), ex.position.distance_to(screen.capsule.position), str(near), str(steps_h), str(ex.on_ground), ex.platform])
			moved_min = minf(moved_min, dm)
			if fp and not ex.suit.first:
				head_ok = false
			await shot("camera_%d_%s" % [i, "first" if fp else "third"])
		log_line("camera spot %d: walked %s m (third, first person)" % [i, ", ".join(walked)])
		i += 1
	screen.first_person = false
	log_line("camera: lowest camera above the ground %.2f m, least distance walked %.2f m, own head hidden in first person %s" % [worst, moved_min, str(head_ok)])
	result("camera", worst > 0.0 and moved_min > 0.5 and head_ok, "camera at least %.2f m above ground, walked >= %.1f m everywhere" % [worst, moved_min])


# ================================================================== jumping
func test_jump() -> void:
	var p := flat_land(14.0)
	var ex := on_foot(p, SphereTerrain.surface_basis(p, 0.0).z)
	await _wait(1.0)
	hold(KEY_W, true)
	hold(KEY_SHIFT, true)
	await _wait(1.2)
	var start := ex.position
	hold(KEY_SPACE, true)
	await get_tree().process_frame
	await get_tree().process_frame
	hold(KEY_SPACE, false)
	var top := 0.0
	var take := ex.position
	var left := false
	var t := 0.0
	while t < 4.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		var above := ex.position.length() - world.walk_radius(ex.position)
		top = maxf(top, above)
		if not ex.on_ground:
			left = true
		elif left:
			break
	hold(KEY_W, false)
	hold(KEY_SHIFT, false)
	var dist := (ex.position - take).length()
	log_line("jump (run): %.2f m far, %.2f m high, gravity %.1f (start %.1f m from the run-up)" % [dist, top, world.gravity, take.distance_to(start)])
	result("jump", left and dist > 2.5 and top > 0.4, "%.1f m far, %.2f m high" % [dist, top])


# ================================================================== walls and obstacles
## Runs into the nearest big obstacles: never into them, never on top of them
func test_walls() -> void:
	var land := world.landing_dir
	var tested := 0
	var worst_in := 0.0
	var worst_up := 0.0
	var seen := {}
	for k in 60:
		if tested >= 4:
			break
		var q := along(land, 10.0 + k * 2.0, k * 0.9)
		for o: Array in world.obstacles_near(q * world.radius):
			var c: Vector3 = o[0]
			var r := float(o[1])
			var key := str(c.snapped(Vector3.ONE))
			if seen.has(key) or r < 0.3 or r > 6.0 or (o.size() > 2 and int(o[2]) == 2):
				continue
			if o.size() > 4 and float(o[4]) - c.length() < 1.3:
				continue                      # (a low rock: you step up on it)
			seen[key] = true
			var cu := c.normalized()
			var start := along(cu, r + 3.0, k * 0.7)
			if not world.terrain.is_dry(start) or world.terrain.slope(start) > 0.3:
				continue
			var ex := on_foot(start, c - start * world.radius)
			var up0 := worst_up
			await _wait(0.6)
			hold(KEY_W, true)
			hold(KEY_SHIFT, true)
			for f in 150:
				await get_tree().process_frame
				var flat := ex.position - c
				var u := ex.position.normalized()
				flat -= u * flat.dot(u)
				worst_in = maxf(worst_in, (r + Explorer.BODY_R) - flat.length())
				worst_up = maxf(worst_up, ex.position.length() - world.walk_radius(ex.position))
			hold(KEY_W, false)
			hold(KEY_SHIFT, false)
			if worst_up > up0 and worst_up > 0.35:
				log_line("walls: lifted %.2f m at obstacle %s (r %.2f, %s), platform %d, on ground %s, valley %s" % [worst_up, c.snapped(Vector3.ONE * 0.1), r, o.slice(2), ex.platform, ex.on_ground, world.terrain.valley_coords(c.normalized()) if world.terrain.has_valley else ""])
			if tested == 0:
				await shot("walls_0")
			tested += 1
			break
	log_line("walls: %d obstacles run into, deepest overlap %.2f m, highest lifted %.2f m" % [tested, worst_in, worst_up])
	result("walls", tested > 0 and worst_in < 0.06 and worst_up < 0.35, "%d obstacles, overlap %.2f m, lifted %.2f m" % [tested, worst_in, worst_up])


# ================================================================== capsule
## Normal and boosted flight: speeds, the capsule's place on the screen, never into the ground
func test_flight() -> void:
	var cap := in_capsule()
	park_capsule(world.landing_dir, 25.0)
	await _wait(1.0)
	hold(KEY_W, true)
	await _wait(3.0)
	var v1 := cap.speed()
	var sp: Array = []
	hold(KEY_SHIFT, true)
	for f in 240:
		await get_tree().process_frame
		sp.append(screen.cam.unproject_position(cap.position))
		if cap.position.length() < world.floor_radius(cap.position) + 0.2:
			break
	var v2 := cap.speed()
	await shot("flight_boost")
	hold(KEY_SHIFT, false)
	hold(KEY_W, false)
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	for s: Vector2 in sp.slice(60):
		mn = mn.min(s)
		mx = mx.max(s)
	var drift := (mx - mn).length()
	await _wait(2.0)
	log_line("flight: %.1f m/s normal, %.1f m/s boosted (x%.1f), capsule moved on the screen by %.0f px during the boost" % [v1, v2, v2 / maxf(v1, 0.1), drift])
	result("boost", v2 > v1 * 2.5, "%.0f -> %.0f m/s" % [v1, v2])
	result("boost_camera", drift < 60.0, "capsule stays in place on the screen (%.0f px)" % drift)


## Waits until you are on foot / in the capsule (the door takes its time), 12 seconds at most
func _until(m: String) -> void:
	for k in 24:
		await _wait(0.5)
		if str(screen.mode) == m:
			return


## Landing on flat ground, getting out and back in
func test_landing() -> void:
	var p := flat_land(20.0)
	var cap := in_capsule()
	cap.place(p * (world.floor_radius(p * world.radius) + 3.0), SphereTerrain.surface_basis(p, 0.0).z)
	cap.landed = false
	await _wait(0.5)
	hold(KEY_C, true)
	var t := 0.0
	while t < 10.0 and not cap.landed:
		await _wait(0.1)
		t += 0.1
	hold(KEY_C, false)
	var landed := cap.landed
	await shot("landing_0_landed")
	screen.call("_get_out")
	await _until("foot")
	var out_ok := str(screen.mode) == "foot"
	await shot("landing_1_out")
	screen.call("_get_in")
	await _until("capsule")
	var in_ok := str(screen.mode) == "capsule"
	cap.controls = true
	# take off again
	hold(KEY_SPACE, true)
	await _wait(1.5)
	hold(KEY_SPACE, false)
	var up_ok := not cap.landed and cap.altitude() > 1.0
	log_line("landing: landed %s after %.1f s, got out %s, got in %s, took off %s" % [str(landed), t, str(out_ok), str(in_ok), str(up_ok)])
	result("landing", landed and out_ok and in_ok and up_ok, "land %s / out %s / in %s / take-off %s" % [str(landed), str(out_ok), str(in_ok), str(up_ok)])


## On the sea: touch down, surf, dive (Z), under water, surface (Z), take off
func test_water_capsule() -> void:
	var os := open_sea()
	if os.is_empty():
		result("water_capsule", false, "no open sea near the landing place")
		return
	var sea: Vector3 = os[0]
	var out: Vector3 = os[1]
	var cap := in_capsule()
	cap.place(sea * (world.water_radius() + 1.6), out)
	cap.landed = false
	var t := 0.0
	while t < 8.0 and not cap.surfing:
		cap.vel = -sea * 1.5
		await get_tree().process_frame
		t += get_process_delta_time()
	var touched := cap.surfing
	await _wait(1.0)
	await shot("water_0_floating")
	hold(KEY_W, true)
	await _wait(2.0)
	var surf_v := cap.speed()
	await shot("water_1_surfing")
	hold(KEY_W, false)
	# (slows down, then dives where it is at least 4 m deep)
	t = 0.0
	while t < 6.0 and (cap.speed() > 3.0 or world.swim_depth(cap.position) < 4.0):
		await _wait(0.1)
		t += 0.1
	var dive_depth := world.swim_depth(cap.position)
	hold(KEY_Z, true)
	await _wait(0.3)
	hold(KEY_Z, false)
	await _wait(0.5)
	var dived := cap.diving
	hold(KEY_C, true)
	var depth := 0.0
	t = 0.0
	while t < 4.0:
		await _wait(0.1)
		t += 0.1
		depth = maxf(depth, world.water_radius() - cap.position.length())
	hold(KEY_C, false)
	await _wait(0.5)
	await shot("water_2_diving")
	var lights := false
	for l: Variant in cap.headlights:
		if l is Light3D and (l as Light3D).light_energy > 0.1:
			lights = true
	hold(KEY_Z, true)
	await _wait(0.3)
	hold(KEY_Z, false)
	t = 0.0
	while t < 10.0 and not cap.surfing:
		await _wait(0.1)
		t += 0.1
	var surfaced := cap.surfing
	await shot("water_3_surfaced")
	# (the take-off run: towards the widest open water from where it surfaced)
	var cu := cap.position.normalized()
	var cbs := SphereTerrain.surface_basis(cu, 0.0)
	var best_room := -1.0
	for a in 16:
		var ang := TAU * a / 16.0
		var room := 0.0
		for m in 30:
			if world.terrain.sea_depth(along(cu, 5.0 + m * 5.0, ang)) < 2.0:
				break
			room += 5.0
		if room > best_room:
			best_room = room
			cap.heading = (cbs.x * cos(ang) + cbs.z * sin(ang)).normalized()
	hold(KEY_W, true)
	hold(KEY_SHIFT, true)
	t = 0.0
	while t < 5.0 and cap.speed() < Capsule.TAKEOFF_SPEED + 3.0:
		await _wait(0.1)
		t += 0.1
	hold(KEY_SPACE, true)
	await _wait(1.5)
	hold(KEY_SPACE, false)
	hold(KEY_W, false)
	hold(KEY_SHIFT, false)
	await _wait(1.0)
	var flying := not cap.surfing and not cap.diving and cap.altitude() > 1.0
	log_line("water take-off: speed %.1f, surfing %s, diving %s, landed %s, height %.1f m" % [cap.speed(), str(cap.surfing), str(cap.diving), str(cap.landed), cap.altitude()])
	log_line("water capsule: touched down %s, surf speed %.1f, dived %s (sea %.1f m deep) to %.1f m (lights %s), surfaced %s, took off %s" % [str(touched), surf_v, str(dived), dive_depth, depth, str(lights), str(surfaced), str(flying)])
	result("water_landing", touched and surf_v > 3.0, "floating %s, surfing %.0f m/s" % [str(touched), surf_v])
	result("dive", dived and depth > 1.0 and surfaced, "dived to %.1f m, surfaced %s" % [depth, str(surfaced)])
	result("water_takeoff", flying, "took off from the water: %s" % str(flying))


## A fast crash: never through the ground, wreck pieces, fire and smoke, everything cleared
## up again; then the capsule is repaired
func test_crash() -> void:
	var p := flat_land(30.0)
	var cap := in_capsule()
	cap.place(p * (world.floor_radius(p * world.radius) + 18.0), SphereTerrain.surface_basis(p, 0.0).z)
	cap.landed = false
	cap.pitch = -0.8
	cap.vel = -p * 35.0 + SphereTerrain.surface_basis(p, 0.0).z * 10.0
	var below := false
	var t := 0.0
	var view := surf(along(p, 22.0, 2.0), 9.0)
	var dive_v := cap.vel
	while t < 3.0 and not cap.crashed():
		cap.vel = dive_v                # (a full-speed dive into the ground, nothing slows it)
		await get_tree().process_frame
		t += get_process_delta_time()
		if cap.position.length() < world.terrain.surface_radius(cap.position) - 0.3:
			below = true
	var crashed := cap.crashed()
	var at := cap.position
	var au := at.normalized()
	view = at + au * 6.0 + SphereTerrain.surface_basis(au, 0.0).x * 11.0
	look(view, at)
	await _wait(0.4)
	await shot("crash_0_explosion")
	await _wait(2.5)
	await shot("crash_1_fire")
	var parts0 := _wreck_count()
	await _wait(9.0)
	await shot("crash_2_smoke")
	await _wait(14.0)
	var parts1 := _wreck_count()
	await shot("crash_3_cleared")
	free_cam()
	log_line("crash: crashed %s, went below the ground %s, pieces after 3 s %d, after 26 s %d" % [str(crashed), str(below), parts0, parts1])
	result("crash", crashed and not below, "crashed %s, under the ground %s" % [str(crashed), str(below)])
	result("crash_cleanup", parts1 < parts0 or parts0 == 0, "pieces %d -> %d" % [parts0, parts1])
	# repaired (only in this test run - nothing is saved)
	Game.capsule = {"hull": 100.0, "crashed": false, "repair_end": 0.0, "repair_total": 0.0}
	cap.restore()
	cap.place(p * (world.floor_radius(p * world.radius) + 6.0), SphereTerrain.surface_basis(p, 0.0).z)
	cap.landed = false


func _wreck_count() -> int:
	var n := 0
	for c in world.get_children():
		# (wreck pieces are Effects.Fragment nodes: they have a "stay" time)
		if c.get("stay") != null and c.get("mass") != null:
			n += 1
	return n


# ================================================================== riding
func test_ride() -> void:
	var best: Wildlife = null
	var pp := world.landing_dir * world.radius
	for a: Wildlife in world.animals:
		if a.rideable() and not a.flies() and (best == null or a.position.distance_to(pp) < best.position.distance_to(pp)):
			best = a
	if best == null:
		# walk to a group of big animals first
		for g: Dictionary in world.population:
			var sp := Biomes.species(str(g["id"]))
			if float(sp["size"]) * Wildlife.SCALE >= Wildlife.RIDE_SIZE and str(sp["plan"]) == "walker":
				var hp: Vector3 = g["home"]
				park_capsule(hp.normalized(), 3.0)
				await _wait(4.0)
				break
		for a2: Wildlife in world.animals:
			if a2.rideable() and not a2.flies():
				best = a2
				break
	if best == null:
		result("ride", false, "no rideable animal found")
		return
	var u := best.position.normalized()
	var ex := on_foot(along(u, 1.2, 0.0), best.position - along(u, 1.2, 0.0) * world.radius)
	await _wait(0.8)
	screen.call("_mount", best)
	await _wait(0.5)
	var on := screen.riding == best
	var p0 := best.position
	for q0 in 8:                          # (not straight up a cliff)
		if float(screen.call("_ride_floor", best.position + ex.heading * 1.5, best.position.length())) - best.position.length() < 0.7:
			break
		ex.heading = ex.heading.rotated(best.position.normalized(), PI / 4.0)
	hold(KEY_W, true)
	var ln := ""
	for q in 12:
		await _wait(0.25)
		ln += "%.1f(%.1f%s) " % [best.position.distance_to(p0), screen.ride_vel.length(), " blocked" if world.walk_blocked(best.position + best.heading * 0.4) else ""]
		if q == 3:
			var fwd3 := ex.heading
			for z: float in [0.1, 0.3, 0.6]:
				var to := best.position + fwd3 * z
				ln += "[%.1f m on: %.2f m higher, blocked %s] " % [z, float(screen.call("_ride_floor", to, best.position.length())) - best.position.length(), str(world.walk_blocked(to))]
	log_line("ride: metres (speed) every quarter of a second: %s, pushes %d" % [ln, world.crowd.shoved if world.crowd != null else -1])
	hold(KEY_W, false)
	var moved := best.position.distance_to(p0)
	await shot("ride_0_riding")
	screen.call("_dismount")
	await _wait(1.0)
	var off := screen.riding == null and ex.process_mode != Node.PROCESS_MODE_DISABLED
	log_line("ride: %s (size %.2f), mounted %s, moved %.1f m in 3 s, got off %s" % [best.title, best.size, str(on), moved, str(off)])
	result("ride", on and moved > 2.0 and off, "%s: on %s, %.1f m, off %s" % [best.title, str(on), moved, str(off)])


# ================================================================== Mycelia mushroom valley
## Drops onto every cap (bounce along the local "up"), then tries to hop from cap to cap
func test_mushrooms() -> void:
	if world.platforms.is_empty():
		result("mushrooms", false, "no mushroom caps on %s" % planet)
		return
	var bounces := 0
	var aligned := 1.0
	for i in mini(world.platforms.size(), 4):
		var pf: Dictionary = world.platforms[i]
		var top: Vector3 = pf["pos"]
		var ex := on_foot(top, SphereTerrain.surface_basis(top.normalized(), 0.0).z)
		ex.position = top + top.normalized() * 1.2
		ex.fall = 0.0
		ex.on_ground = false
		var best_up := 0.0
		for f in 90:
			await get_tree().process_frame
			if ex.fall > best_up:
				best_up = ex.fall
				var v := ex.vel + ex.up() * ex.fall
				aligned = minf(aligned, v.normalized().dot(ex.up()) if v.length() > 0.1 else 1.0)
		if best_up > 1.0:
			bounces += 1
		if i == 0:
			look(top + top.normalized() * 4.0 + SphereTerrain.surface_basis(top.normalized(), 0.0).x * 6.0, ex.position)
			await _wait(0.2)
			await shot("mushroom_0_bounce")
			free_cam()
	# hop from cap to cap (towards the next one, run and jump)
	var hops := 0
	var tries := 0
	for i in world.platforms.size():
		var pa: Vector3 = world.platforms[i]["pos"]
		# (the nearest cap a jump away: 2.5 - 6.5 m between the centres)
		var jn := -1
		for j in world.platforms.size():
			var dj: float = pa.distance_to(world.platforms[j]["pos"])
			if j != i and dj >= 2.5 and dj <= 6.5 and (jn < 0 or dj < pa.distance_to(world.platforms[jn]["pos"])):
				jn = j
		if jn < 0:
			continue
		var pb: Vector3 = world.platforms[jn]["pos"]
		tries += 1
		var ex2 := on_foot(pa, pb - pa)
		ex2.position = pa + pa.normalized() * 0.05
		ex2.platform = i
		ex2.on_ground = true
		await _wait(0.4)
		hold(KEY_W, true)
		hold(KEY_SPACE, true)
		var reached := false
		var tt := 0.0
		while tt < 5.0:
			await get_tree().process_frame
			tt += get_process_delta_time()
			# keep facing the next cap while bouncing (a player steers too)
			var to_b := pb - ex2.position
			to_b -= ex2.up() * to_b.dot(ex2.up())
			if to_b.length() > 0.05:
				ex2.heading = to_b.normalized()
			if ex2.platform == jn:
				reached = true
				break
		hold(KEY_W, false)
		hold(KEY_SPACE, false)
		if reached:
			hops += 1
		if tries >= 6:
			break
	await shot("mushroom_1_valley")
	log_line("mushrooms: %d caps, %d of 4 drops bounced (direction along local up >= %.2f), hops cap->cap %d of %d" % [world.platforms.size(), bounces, aligned, hops, tries])
	result("mushroom_bounce", bounces >= 3 and aligned > 0.8, "%d bounces, along local up %.2f" % [bounces, aligned])
	result("mushroom_hops", tries > 0 and hops * 2 >= tries, "%d of %d hops" % [hops, tries])


# ================================================================== Verdis rainforest
func test_rainforest() -> void:
	if world.terrain.rain_r <= 0.0:
		result("rainforest", false, "no rainforest on %s" % planet)
		return
	var c := world.terrain.rain_c
	park_capsule(along(c, world.terrain.rain_r * 0.4, 1.0), 2.0)
	await _wait(5.0)
	look(surf(along(c, world.terrain.rain_r * 1.3, 0.2), 14.0), surf(c, 3.0))
	await _wait(1.0)
	await shot("rain_0_from_outside")
	var ex := on_foot(along(c, 6.0, 0.4), c * world.radius - along(c, 6.0, 0.4) * world.radius)
	await _wait(2.0)
	await shot("rain_1_on_foot")
	var counts := {}
	for a: Wildlife in world.animals:
		if a.position.distance_to(ex.position) < 45.0:
			counts[a.species_id] = int(counts.get(a.species_id, 0)) + 1
	# walk through the forest: free paths between the trunks (not stuck behind invisible walls)
	hold(KEY_W, true)
	var p0 := ex.position
	var stuck := 0.0
	var last := ex.position
	for f in 50:
		await _wait(0.2)
		if ex.position.distance_to(last) < 0.12:
			stuck += 0.2
			ex.heading = ex.heading.rotated(ex.up(), 0.6)
		last = ex.position
	hold(KEY_W, false)
	var walked := ex.position.distance_to(p0)
	var pr: Array = await measure(4.0)
	await shot("rain_2_walking")
	log_line("rainforest: animals within 45 m %s; walked %.1f m in 10 s (stuck %.1f s); %.1f fps (worst %.0f ms) %s" % [str(counts), walked, stuck, float(pr[0]), float(pr[1]), _render_info()])
	result("rainforest_walk", walked > 8.0 and stuck < 4.0, "%.1f m walked, stuck %.1f s" % [walked, stuck])
	result("rainforest_life", counts.size() >= 3, "%d species near you" % counts.size())
	result("rainforest_fps", float(pr[0]) >= 25.0, "%.1f fps" % float(pr[0]))
	_tri_report(ex.position, 140.0)


## Which things draw the most triangles around p (instanced plants counted per copy)
var _faces := {}
func _tris(m: Mesh) -> int:
	if m == null:
		return 0
	var id := m.get_instance_id()
	if not _faces.has(id):
		var n := 0
		for si in m.get_surface_count():
			var arr := m.surface_get_arrays(si)
			var ix: Variant = arr[Mesh.ARRAY_INDEX]
			n += (ix as PackedInt32Array).size() / 3 if ix != null else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
		_faces[id] = n
	return int(_faces[id])


func _tri_report(p: Vector3, reach: float) -> void:
	var by := {}
	var by_mesh := {}
	for n in world.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not g.is_visible_in_tree():
			continue
		var d := g.global_position.distance_to(p)
		var t := 0
		if g is MultiMeshInstance3D:
			var mm := (g as MultiMeshInstance3D).multimesh
			if mm == null or d > reach + 40.0:
				continue
			if g.visibility_range_end > 0.0 and d > g.visibility_range_end + 20.0:
				continue
			if g.visibility_range_begin > 0.0 and d < g.visibility_range_begin - 20.0:
				continue
			var cnt := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
			t = _tris(mm.mesh) * cnt
			var mkind := "-"
			if g.material_override == null and mm.mesh != null and mm.mesh.get_surface_count() > 0:
				var parts: Array = []
				for si in mm.mesh.get_surface_count():
					var sm: Material = mm.mesh.surface_get_material(si)
					var bm := sm as BaseMaterial3D
					parts.append(("2s" if bm and bm.cull_mode == BaseMaterial3D.CULL_DISABLED else "1s") if bm else (sm.get_class() if sm else "none"))
				mkind = "/".join(parts)
			elif g.material_override is ShaderMaterial:
				var shd := (g.material_override as ShaderMaterial).shader
				mkind = "leaf" if shd == ExploreShaders.shader("foliage") else ("nature" if shd == ExploreShaders.shader("nature") else "shader")
			elif g.material_override != null:
				mkind = g.material_override.get_class()
			var mk := "%d tris x" % _tris(mm.mesh) + (" (far)" if g.visibility_range_begin > 0.0 else "") + " " + mkind
			by_mesh[mk] = int(by_mesh.get(mk, 0)) + cnt
		elif g is MeshInstance3D:
			if d > reach and g.global_position.length() > 1.0:
				continue
			if g.visibility_range_end > 0.0 and d > g.visibility_range_end:
				continue
			t = _tris((g as MeshInstance3D).mesh)
		else:
			continue
		var par: Node = g
		while par != null and par != world and par.get_script() == null:
			par = par.get_parent()
		var key := g.get_class()
		if par != null and par != world:
			key += "<" + str((par.get_script() as Script).get_global_name()) + ">"
		else:
			key += "<" + str(g.get_parent().name).left(14) + ">"
		by[key] = int(by.get(key, 0)) + t
	var keys := by.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return int(by[a]) > int(by[b]))
	var out: Array = []
	for k in keys.slice(0, 12):
		out.append("%s %dk" % [k, int(by[k]) / 1000])
	log_line("triangles near %s (within %.0f m): %s" % [planet, reach, ", ".join(out)])
	var mkeys := by_mesh.keys()
	mkeys.sort_custom(func(a: Variant, b: Variant) -> bool: return int(str(a).split(" ")[0]) * int(by_mesh[a]) > int(str(b).split(" ")[0]) * int(by_mesh[b]))
	var out2: Array = []
	for k in mkeys.slice(0, 10):
		out2.append("%s %d" % [k, int(by_mesh[k])])
	log_line("instanced meshes (triangles per copy x copies): %s" % ", ".join(out2))


# ================================================================== Glacia ice
func test_ice() -> void:
	var land := world.landing_dir
	var ice := Vector3.ZERO
	for k in 400:
		var q := along(land, 15.0 + (k / 24) * 8.0, TAU * (k % 24) / 24.0)
		if world.is_ice(q * world.radius):
			ice = q
			break
	if ice == Vector3.ZERO:
		result("ice", false, "no frozen lake found")
		return
	var cap := in_capsule()
	var fwd := SphereTerrain.surface_basis(ice, 0.0).z
	cap.place(ice * (world.floor_radius(ice * world.radius) + Capsule.HOVER + 0.05), fwd)
	cap.landed = false
	hold(KEY_W, true)
	hold(KEY_C, true)
	await _wait(2.5)
	hold(KEY_W, false)
	hold(KEY_C, false)
	await _wait(0.5)
	look(cap.position + ice * 5.0 - fwd * 3.0, cap.position - fwd * 4.0)
	await _wait(0.3)
	await shot("ice_0_scratches")
	free_cam()
	var marks := world.ice_marks != null
	log_line("ice: frozen lake found, scratch layer %s" % str(marks))
	result("ice_scratches", marks, "scratch layer present: %s (look at ice_0_scratches)" % str(marks))


# ================================================================== storms and floods
## A severe storm left alone: does it start a tsunami by itself?
func test_storm_natural() -> void:
	park_capsule(world.landing_dir, 6.0)
	var w0 := 0.0
	while (world.water.tsunami_count() > 0 or world.tsunami_warn >= 0.0) and w0 < 120.0:
		await _wait(1.0)
		w0 += 1.0
	world.weather.set_kind(2)
	world.tsunami_cool = 0.0
	var t := 0.0
	while t < 200.0 and world.tsunami_warn < 0.0 and world.water.tsunami_count() == 0:
		await _wait(1.0)
		t += 1.0
	var started := world.tsunami_warn >= 0.0 or world.water.tsunami_count() > 0
	log_line("storm: severe storm for %.0f s, tsunami started by itself %s (waves %.2f dark %.2f)" % [t, str(started), float(world.weather.waves), float(world.weather.dark)])
	result("storm_tsunami_natural", started, "started after %.0f s of storm" % t)
	await _wait(14.0)
	world.weather.set_kind(0)


## The player, the parked capsule, animals, plants and loose things in a tsunami flood
func test_flood_react() -> void:
	var b := beach()
	if b.is_empty():
		result("flood_react", false, "no beach")
		return
	var lp: Vector3 = b[0]
	var sp: Vector3 = b[1]
	var dirv := ((sp - lp) - lp * (sp - lp).dot(lp)).normalized()
	var stand := (lp - dirv * 6.0 / world.radius).normalized()
	var ex := on_foot(stand, dirv)
	var cap_p := screen.capsule.position
	var cap_ground := cap_p.length() - world.terrain.surface_radius(cap_p)
	await _wait(4.0)
	var origin := (lp + dirv * 120.0 / world.radius).normalized()
	world.water.add_tsunami(origin * world.water_radius(), 3.0, 11.0, 12.0)
	var p0 := ex.position
	var states: Array = ["land"]
	var max_fd := 0.0
	var cap_lift := 0.0
	var max_flow := 0.0
	var t := 0.0
	look(surf((stand - dirv * 14.0 / world.radius).normalized(), 7.0), ex.position)
	var shot_done := false
	while t < 40.0:
		await _wait(0.25)
		t += 0.25
		_note_state(states, ex.water_state)
		max_fd = maxf(max_fd, world.flood.depth_at(ex.position))
		max_flow = maxf(max_flow, world.flood.flow_at(ex.position).length())
		cap_lift = maxf(cap_lift, screen.capsule.position.length() - world.terrain.surface_radius(screen.capsule.position) - cap_ground)
		look(surf((ex.position.normalized() - dirv * 14.0 / world.radius).normalized(), 7.0), ex.position)
		if not shot_done and max_fd > 0.3:
			shot_done = true
			await shot("flood_0_player_in_water")
	var dragged := ex.position.distance_to(p0)
	await shot("flood_1_after")
	free_cam()
	log_line("flood reactions: water at the player up to %.2f m, current up to %.1f m/s, player states %s, carried %.1f m, parked capsule lifted %.2f m" % [max_fd, max_flow, str(states), dragged, cap_lift])
	result("flood_player", max_fd > 0.2 and dragged > 0.5, "water %.2f m, carried %.1f m, states %s" % [max_fd, dragged, str(states)])
	result("flood_capsule", max_fd < 0.25 or cap_lift > 0.1, "capsule lifted %.2f m" % cap_lift)


## (Dec 26) A tsunami comes while you swim on a capybara, and once more while you swim yourself: you are
## lifted over it, tilted and carried along - it does not run over your head
func test_wave_ride() -> void:
	var land := world.landing_dir
	var spot := Vector3.ZERO
	for k in 400:
		var q := along(land, 30.0 + (k / 24) * 8.0, TAU * (k % 24) / 24.0)
		if world.terrain.sea_depth(q) > 7.0 and world.terrain.sea_depth(q) < 16.0:
			spot = q
			break
	var from := Vector3.ZERO
	var best := 5.0
	for k in 24:
		var q := along(spot, 75.0, TAU * k / 24.0)
		var dep := world.terrain.sea_depth(q)
		if dep > best:
			best = dep
			from = q
	if spot == Vector3.ZERO or from == Vector3.ZERO:
		result("wave_ride", false, "no open sea found")
		return
	for turn in 2:
		var ex := on_foot(spot, from * world.radius - spot * world.radius)
		ex.place(spot * world.water_radius(), (from - spot).normalized())
		ex.position = spot * (world.water_radius() - 0.3)       # (place() puts him on the sea floor)
		ex.water_state = "swim"
		await _wait(0.5)
		var w: Wildlife = null
		if turn == 0:
			w = Wildlife.new()
			world.add_child(w)
			w.setup("capybara", world, spot * world.water_radius(), 5)
			world.animals.append(w)
			screen.call("_mount", w)
			await _wait(2.0)
		var who := "capybara" if turn == 0 else "swimmer"
		world.water.add_tsunami(from * world.water_radius(), 6.5, 8.5, 8.0)
		var t0 := world.t
		var high := 0.0
		var top := 0.0
		var off := 0.0
		var lean := 0.0
		var under := 0.0
		var p0 := ex.position
		var moved := 0.0
		var shots := 0
		var line := ""
		var tick := 0.0
		while world.t - t0 < 21.0:
			await get_tree().process_frame
			var dt := get_process_delta_time()
			var me: Vector3 = w.position if w != null else ex.position
			var wave := world.wave_at(me)
			var h := me.length() - world.water_radius()
			high = maxf(high, h)
			top = maxf(top, wave)
			off = maxf(off, wave - h)
			if w != null:
				lean = maxf(lean, w.basis.y.angle_to(me.normalized()))
			if world.underwater > 0.05:
				under += dt
			moved = maxf(moved, me.distance_to(p0))
			tick -= dt
			if tick <= 0.0 and wave > 0.8:
				tick = 0.5
				line += "%.1f/%.1f " % [h, wave]
			var want := [1.2, 3.5, 5.0]
			if shots < 3 and wave > want[shots]:
				await shot("wave_%s_%d" % [who, shots])
				shots += 1
		log_line("wave under the %s: own height / water: %s" % [who, line])
		result("wave_%s" % who, top > 3.0 and high > top - 1.3 and off < 2.4 and under < 1.0, "wave %.1f m, lifted to %.1f m, deepest %.1f m under it, tilted %.0f deg, carried %.0f m, %.1f s under water" % [top, high, off, rad_to_deg(lean), moved, under])
		if w != null:
			screen.call("_dismount")
			world.animals.erase(w)
			w.queue_free()
			await _wait(1.0)
			var at := ex.position.length() - world.water_radius()
			result("off_into_the_sea", ex.water_state == "swim" and at > -1.5, "%s, %.1f m from the surface" % [ex.water_state, at])
		await _wait(18.0)


## (Dec 26) Nobody walks through anybody: the herds are watched for a while, then six animals are sent
## through each other's places
func test_crowd() -> void:
	var g0: Dictionary = {}
	for g: Dictionary in world.population:
		if str(Biomes.species(str(g["id"]))["plan"]) in ["walker", "hopper", "crawler"] and float(Biomes.species(str(g["id"]))["size"]) > 0.3 and (g0.is_empty() or (g["home"] as Vector3).distance_to(world.landing_dir * world.radius) < (g0["home"] as Vector3).distance_to(world.landing_dir * world.radius)):
			g0 = g
	if g0.is_empty():
		result("crowd", false, "no herd")
		return
	var c := (g0["home"] as Vector3).normalized()
	on_foot(along(c, 7.0, 0.0), c * world.radius)
	await _wait(3.0)
	var team: Array = []
	for k in 6:
		var w := Wildlife.new()
		world.add_child(w)
		w.setup(str(g0["id"]), world, world.ground_point(along(c, 3.2, TAU * k / 6.0) * world.radius), 11 + k)
		world.animals.append(w)
		team.append(w)
	await _wait(1.0)
	var deep := 0.0
	var secs := 0.0
	var bad := 0.0
	var n0 := world.crowd.shoved
	while secs < 16.0:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		secs += dt
		for k in team.size():
			var w: Wildlife = team[k]
			if not is_instance_valid(w):
				continue
			if w.state != "move" or fmod(secs, 4.0) < dt:
				w.state = "move"
				w.partner = null
				w.target = world.ground_point(along(c, 3.2, TAU * ((k + 3 * (1 + int(secs / 4.0))) % 6) / 6.0) * world.radius)
		var worst := 0.0
		for i in team.size():
			for j in range(i + 1, team.size()):
				var a: Wildlife = team[i]
				var b: Wildlife = team[j]
				var sa := Crowd.shape(a)
				var sb := Crowd.shape(b)
				var need := float(sa[1]) + float(sb[1])
				for x: float in [-1.0, 1.0]:
					for y: float in [-1.0, 1.0]:
						worst = maxf(worst, (need - (a.position + a.heading * float(sa[0]) * x).distance_to(b.position + b.heading * float(sb[0]) * y)) / need)
		if secs > 1.0:
			deep = maxf(deep, worst)
			if worst > 0.35:
				bad += dt
	log_line("crowd: %s, shape %s, %d pushes, deepest overlap %.0f %%, %.1f s more than a third" % [g0["id"], str(Crowd.shape(team[0])), world.crowd.shoved - n0, deep * 100.0, bad])
	result("crowd", world.crowd.shoved > n0 and bad < 0.6, "deepest %.0f %%, %.1f s too close" % [deep * 100.0, bad])
	for w: Wildlife in team:
		world.animals.erase(w)
		w.queue_free()


## A capybara sent into the water swims (body low, head up)
func test_capy_swim() -> void:
	var b := beach()
	var best: Wildlife = null
	for g: Dictionary in world.population:
		if str(g["id"]) == "capybara" and not b.is_empty():
			var hp: Vector3 = g["home"]
			if best == null and hp.distance_to((b[0] as Vector3) * world.radius) < 60.0:
				park_capsule(hp.normalized(), 3.0)
				await _wait(4.0)
				for a: Wildlife in world.animals:
					if a.species_id == "capybara" and a.position.distance_to(hp) < 20.0:
						# (the leader: the others follow it, it decides where the group goes)
						best = a.leader if a.leader != null and is_instance_valid(a.leader) else a
						break
	if best == null:
		result("capy_swim", false, "no capybara near a beach")
		return
	# the nearest water deeper than its legs
	var wp := Vector3.ZERO
	for k in 360:
		var q := along(best.position.normalized(), 2.0 + (k / 12) * 2.0, TAU * (k % 12) / 12.0)
		if world.swim_depth(q * world.radius) > 1.1 and world.swim_depth(q * world.radius) < 2.6:
			wp = q
			break
	if wp == Vector3.ZERO:
		result("capy_swim", false, "no shallow water near the capybara")
		return
	# (start it on the shore right next to the water)
	for k2 in 30:
		var sq := along(wp, 1.0 + k2 * 0.5, 0.3)
		if world.swim_depth(sq * world.radius) <= 0.0 and world.terrain.is_dry(sq):
			best.position = world.ground_point(sq * world.radius)
			break
	# (the viewer close by: animals far from the player are paused)
	park_capsule((best.position.normalized() + wp) .normalized(), 6.0)
	await _wait(1.0)
	best.target = world.ground_point(wp * world.radius)
	best.state = "move"
	var max_k := 0.0
	for i in 120:
		await _wait(0.25)
		if best.state != "move" and best.swim_k < 0.5:
			best.target = world.ground_point(wp * world.radius)
			best.state = "move"
		max_k = maxf(max_k, best.swim_k)
		if i % 8 == 0:
			log_line("capybara: state %s, %.1f m from the target, water %.2f m, swim %.2f, visible %s" % [best.state, best.position.distance_to(best.target), world.swim_depth(best.position), best.swim_k, str(best.visible)])
		if best.swim_k > 0.9:
			break
	var u := best.position.normalized()
	look(best.position + u * 1.2 + best.heading.cross(u).normalized() * 2.2, best.position)
	await _wait(0.3)
	await shot("capy_swim")
	free_cam()
	log_line("capybara swim: swim level %.2f, water depth there %.2f m" % [max_k, world.swim_depth(best.position)])
	result("capy_swim", max_k > 0.8, "swims %.2f" % max_k)


# ================================================================== saving
## Writes the game to a separate test file and reads it back (craters, progress, capsule)
func test_save() -> void:
	var real := Game.save_path
	Game.save_path = "user://autotest_save.json"
	Game.autotest = false
	var craters := Game.craters(world.pid).size()
	var conquered := int(Game.conquered)
	Game.save_craters(world.pid, world.terrain.deform)
	Game.save_game()
	var ok_file := FileAccess.file_exists(Game.save_path)
	Game.load_game()
	var craters2 := Game.craters(world.pid).size()
	var conquered2 := int(Game.conquered)
	Game.save_path = real
	Game.autotest = true
	Game.load_game()
	log_line("save: test file written %s, craters %d -> %d after loading, planets freed %d -> %d" % [str(ok_file), world.terrain.deform.size(), craters2, conquered, conquered2])
	result("save", ok_file and craters2 == world.terrain.deform.size() and conquered2 == conquered, "craters %d saved and loaded, freed planets %d" % [craters2, conquered2])
	result("save_untouched", Game.save_path == real, "the real save game was not written (Game.autotest)")


# ================================================================== travel to another planet
func test_travel() -> void:
	var to := -1
	for i in Game.PLANETS.size():
		if i != screen.planet_n and Game.can_develop(i):
			to = i
			break
	if to < 0:
		result("travel", false, "no other planet")
		return
	var t0 := Time.get_ticks_msec()
	Game.capsule["hull"] = 100.0
	on_foot(along(world.landing_dir, 3.0, 0.5), world.landing_dir * world.radius)
	await _wait(0.5)
	screen.pilot.board()
	screen.pilot.dest = to
	screen.pilot.launch()
	log_line("travel: inside %s, phase %s" % [str(screen.pilot.inside), screen.pilot.phase])
	var arrived: ExploreScreen = null
	while Time.get_ticks_msec() - t0 < 400000:
		await _wait(0.5)
		var s: Variant = main.get("screen")
		if s is ExploreScreen and s != screen and (s as ExploreScreen).ready_done:
			arrived = s
			break
	if arrived:
		await _wait(2.0)
		await shot("travel_arrived")
	log_line("travel: to %s, arrived %s after %d ms" % [str(Game.PLANETS[to]["id"]), str(arrived != null), Time.get_ticks_msec() - t0])
	result("travel", arrived != null, "arrived on %s" % str(Game.PLANETS[to]["id"]))
	# back to the test view
	if arrived:
		await open_planet(str(Game.PLANETS[to]["id"]))


# ================================================================== 3D creature colours
func test_creatures() -> void:
	main.call("show_creature_gallery")
	await _wait(4.0)
	await shot("creatures_0_gallery")
	var g: Variant = main.get("screen")
	# the gallery's own photo set: battle board, every element and hybrids from three sides
	# and in four moves (user://screenshots/creatures)
	var made := false
	if g is Node and (g as Node).has_method("_save_photos"):
		var gn: Node = g
		gn.call("_save_photos")
		var t0 := Time.get_ticks_msec()
		await _wait(1.0)
		while bool(gn.get("busy")) and Time.get_ticks_msec() - t0 < 240000:
			await _wait(1.0)
		made = not bool(gn.get("busy"))
	log_line("creatures: gallery photos made %s" % str(made))
	result("creatures_gallery", made, "photos in user://screenshots/creatures - colours checked there")


## The shard economy without the UI: samples -> creature, level up, breeding gate, mine kit,
## build, stock, protection, hazard damage and repair
func test_economy() -> void:
	var pid := planet
	var n := Game.planet_index(pid)
	Game.shards = 500
	var before := Game.units.size()
	var animals := AnimalTraits.animals_of(pid)
	for i in 3:
		Game.board_animal(pid, str(animals[(i * 5) % animals.size()]))
	log_line("economy: cargo=%d unloaded=%d" % [Game.cargo.size(), Game.unload_cargo()])
	log_line("economy: samples=%d can_transform='%s'" % [Game.sample_count(pid), Game.can_transform(pid)])
	var u := Game.transform_samples(pid)
	log_line("economy: genmod dna=%s -> %s" % [str(u.get("dna", [])), AnimalTraits.names(u.get("dna", []))])
	log_line("economy: transformed=%s units %d->%d shards=%d" % [str(not u.is_empty()), before, Game.units.size(), Game.shards])
	if not u.is_empty():
		var w := u.duplicate(true)
		Game.units.append(w)
		log_line("economy: breed lvl1 -> '%s'" % Game.can_breed(u, w))
		for k in 3:
			Game.buy_level(u)
			Game.buy_level(w)
		log_line("economy: levels %d/%d shards=%d breed lvl4 -> '%s'" % [Game.level(u), Game.level(w), Game.shards, Game.can_breed(u, w)])
	log_line("economy: kit price=%d can_buy='%s'" % [Game.mine_kit_price(n), Game.can_buy_kit(n)])
	var old := Game.mine_of(pid)
	if not old.is_empty():
		Game.dismantle_mine(pid)
		world.remove_mine_site()
	else:
		Game.buy_kit(n)
	# the best and the worst spot near the landing place for this planet's danger
	var best_d := Vector3.ZERO
	var best_s := -1.0
	var worst_d := Vector3.ZERO
	var worst_s := 2.0
	for i in 60:
		var d := (world.landing_dir + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * (120.0 / world.radius)).normalized()
		if not world.terrain.is_dry(d):
			continue
		var sf := world.mine_safety(world.ground_point(d))
		if sf > best_s:
			best_s = sf
			best_d = d
		if sf < worst_s:
			worst_s = sf
			worst_d = d
	world.mine_safety(world.ground_point(best_d))
	log_line("economy: best spot %s" % world.last_safety_info)
	world.mine_safety(world.ground_point(worst_d))
	log_line("economy: worst spot %s" % world.last_safety_info)
	log_line("economy: build -> '%s'" % Game.build_mine_at(pid, world.ground_point(worst_d), worst_s))
	world.place_mine_site(world.ground_point(worst_d))
	var hits := 0
	for i in 40:
		if Game.hazard_hits_mine(pid):
			hits += 1
			var mb: Dictionary = Game.mine_of(pid)[1]
			mb["damaged"] = false
	log_line("economy: worst spot chance %.2f hits %d/40" % [Game.mine_hit_chance(pid), hits])
	Game.dismantle_mine(pid)
	world.remove_mine_site()
	log_line("economy: kits after dismantle=%d" % int(Game.mine_kits.get(pid, 0)))
	Game.build_mine_at(pid, world.ground_point(best_d), best_s)
	world.place_mine_site(world.ground_point(best_d))
	hits = 0
	for i in 40:
		if Game.hazard_hits_mine(pid):
			hits += 1
			var mb: Dictionary = Game.mine_of(pid)[1]
			mb["damaged"] = false
	log_line("economy: best spot chance %.2f hits %d/40" % [Game.mine_hit_chance(pid), hits])
	var m := Game.mine_of(pid)
	m[1]["collected"] = Game.now() - 3600.0
	log_line("economy: stock after 60 min=%d cap=%d (rate %.1f/min)" % [Game.mine_stock(pid), Game.mine_cap(n), Game.mine_rate(n)])
	log_line("economy: collected %d shards=%d" % [Game.collect_mine(pid), Game.shards])
	m[1]["checked"] = Game.now() - 3600.0
	log_line("economy: catch-up after 60 min away -> %s" % str(Game.hazard_catch_up(pid)))
	# a meteor shower to look at (Pebble)
	if planet == "pebble":
		var me := world.ground_point(best_d)
		on_foot(world.ground_point((me + SphereTerrain.surface_basis(best_d, 0.0).x * 12.0).normalized()), -SphereTerrain.surface_basis(best_d, 0.0).x)
		screen.call("_meteor_shower")
		await get_tree().create_timer(2.5).timeout
		look(surf(best_d, 25.0) + SphereTerrain.surface_basis(best_d, 0.0).x * 40.0, me)
		await get_tree().create_timer(1.5).timeout
		shot("economy_meteors")
		await get_tree().create_timer(3.0).timeout
		shot("economy_meteors2")
		look(me + SphereTerrain.surface_basis(best_d, 0.0).x * 14.0 + best_d * 6.0, me)
		await get_tree().create_timer(0.5).timeout
		shot("economy_mine")
		free_cam()


## Screenshots of the planet's fable beasts: walk next to a group of each, wait until the
## animals are built, then a camera shot from the side
func test_beasts() -> void:
	var want: Array = Biomes.BEASTS_ON.get(planet, [])
	for e: Array in want:
		var id := str(e[0])
		var g: Dictionary = {}
		for pg: Dictionary in world.population:
			if str(pg["id"]) == id:
				g = pg
				break
		if g.is_empty():
			log_line("beasts: %s FAIL no group on %s" % [id, planet])
			continue
		var home: Vector3 = g["home"]
		var up := home.normalized()
		var side := SphereTerrain.surface_basis(up, 0.0).x
		on_foot(surf((home + side * 9.0).normalized(), 0.0), -side)
		var node: Wildlife = null
		for k in 60:
			await get_tree().create_timer(0.1).timeout
			var nodes: Array = g["nodes"]
			if not nodes.is_empty() and is_instance_valid(nodes[0]):
				node = nodes[0] as Wildlife
				break
		if node == null:
			log_line("beasts: %s FAIL not built" % id)
			continue
		await get_tree().create_timer(0.5).timeout
		var p := node.global_position
		var u := p.normalized()
		var sd := SphereTerrain.surface_basis(u, 0.0).x
		var sz := float(Biomes.species(id)["size"]) * Wildlife.SCALE
		look(p + sd * (2.0 + sz * 2.2) + u * (0.6 + sz * 0.5), p + u * sz * 0.4)
		await get_tree().create_timer(0.4).timeout
		look(node.global_position + sd * (2.0 + sz * 2.2) + u * (0.6 + sz * 0.5), node.global_position + u * sz * 0.4)
		await get_tree().process_frame
		shot("beast_%s_%s" % [planet, id])
		log_line("beasts: %s ok size %.2f carry='%s' occupied=%s" % [id, sz, node.carry_reason(), str(world.occupied)])
	free_cam()


## The mine crate dropped by the supply pod: where it lands, is it visible, what it looks like
func test_crate() -> void:
	var d: Vector3 = world.landing_dir
	var me := on_foot(surf(d, 0.0), SphereTerrain.surface_basis(d, 0.0).z)
	await get_tree().create_timer(1.0).timeout
	screen.call("_spawn_crate", true)
	await get_tree().create_timer(3.0).timeout
	var c: Node3D = screen.get("crate")
	if c == null or not is_instance_valid(c):
		log_line("crate: FAIL no crate")
		return
	var gp := world.ground_point(c.global_position.normalized())
	log_line("crate: at %s ground %s height-above-ground %.2f dist-to-player %.1f visible=%s in_tree=%s children=%d" % [str(c.global_position.round()), str(gp.round()), c.global_position.length() - gp.length(), c.global_position.distance_to(me.global_position), str(c.is_visible_in_tree()), str(c.is_inside_tree()), c.get_child_count()])
	var u := c.global_position.normalized()
	var side := SphereTerrain.surface_basis(u, 0.0).x
	look(c.global_position + side * 3.0 + u * 1.5, c.global_position + u * 0.3)
	await get_tree().create_timer(0.5).timeout
	shot("crate_close")
	free_cam()


# ================================================================== battle benchmark
## The same autochess battle every time (fixed creatures, fixed seed): 8 of yours against 8 of
## the Umbra, 4 more on the bench, several fights in a row. Logs per fight: average FPS, worst
## frame, 1% low, draw calls, objects drawn, triangles, nodes, objects, memory, video / texture
## memory; at the end the growth over the fights (things that pile up). `tag` names the run
## (base / after ...) in the log and the screenshots.
const BENCH_TEAM := [["pebble"], ["glacia"], ["mycelia"], ["aquora"], ["verdis", "ferrum"], ["voltara"], ["solara", "glacia"], ["ferrum", "voltara", "aquora"]]
const BENCH_FOES := [["pebble"], ["glacia", "mycelia"], ["aquora"], ["verdis"], ["ferrum"], ["voltara", "solara"], ["solara"], ["mycelia", "verdis"]]
const BENCH_SPARE := [["glacia", "aquora"], ["pebble", "solara"], ["mycelia"], ["voltara", "verdis", "glacia"]]


func _bench_unit(species: Array, id: int, umbra: bool) -> Dictionary:
	var u: Dictionary = Game.temp_unit(species, ("Umbra %d" % -id) if umbra else ("Test %d" % id), 3, id)
	if umbra:
		u["umbra"] = true
	return u


func _mon(m: Performance.Monitor) -> float:
	return Performance.get_monitor(m)


func test_battle_perf(rounds: int, tag: String) -> void:
	seed(4242)
	# "2d": the old presentation (pictures over the floor), anything else: the 3D one
	BattleScreen.use_3d = tag != "2d" and not tag.begins_with("2d")
	var n := 4                      # Verdis: a planet with props around the board
	for i in Game.PLANETS.size():
		if str(Game.PLANETS[i]["id"]) == planet:
			n = i
	if screen:
		screen = null
		world = null
	main.call("show_battle", n)
	await _wait(1.0)
	var bs = main.get("screen")
	if not (bs is BattleScreen):
		result("battle_perf", false, "no battle screen")
		return
	bs.set("speed", 1.0)
	var start_nodes := _mon(Performance.OBJECT_NODE_COUNT)
	var start_objs := _mon(Performance.OBJECT_COUNT)
	var start_mem := _mon(Performance.MEMORY_STATIC) / 1048576.0
	var lines: Array = []
	for r in rounds:
		# the same armies every fight
		var mine: Array = []
		for i in BENCH_TEAM.size():
			mine.append(_bench_unit(BENCH_TEAM[i], 900 + i, false))
		bs.owned.clear()
		bs.board.clear()
		for i in bs.bench.size():
			bs.bench[i] = null
		bs.places = Game.MAX_PLACES
		for u in mine:
			bs.owned.append(u)
			bs.board[u["id"]] = bs.call("_free_cell_for", u)
		for i in BENCH_SPARE.size():
			var su := _bench_unit(BENCH_SPARE[i], 950 + i, false)
			bs.owned.append(su)
			bs.bench[i] = su
		var foes: Array = []
		var cells := [Vector2i(1, 3), Vector2i(3, 3), Vector2i(5, 3), Vector2i(7, 3), Vector2i(0, 1), Vector2i(2, 1), Vector2i(4, 1), Vector2i(6, 1)]
		for i in BENCH_FOES.size():
			foes.append([_bench_unit(BENCH_FOES[i], -1000 - i, true), cells[i]])
		bs.wave = foes
		bs.wins = 0
		bs.losses = 0
		bs.timer = 999.0
		bs.call("_refresh")
		await _wait(2.5)                 # pictures / models built
		if r == 0:
			await shot("battle_%s_prep" % tag)
			if BattleScreen.use_3d:
				await _battle_closeups(bs, tag)
		bs.call("_start_fight")
		var frames: Array = []
		var draws := 0.0
		var objs3 := 0.0
		var prims := 0.0
		var samples := 0
		var t0 := Time.get_ticks_usec()
		var last := t0
		var shot_done := false
		while bs.phase == "fight" and Time.get_ticks_usec() - t0 < 40000000:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			frames.append((now - last) / 1000.0)
			last = now
			draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			objs3 += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
			prims += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
			samples += 1
			if r == 0 and not shot_done and (now - t0) > 3500000:
				shot_done = true
				await shot("battle_%s_fight" % tag)
				last = Time.get_ticks_usec()
		var secs := (Time.get_ticks_usec() - t0) / 1000000.0
		frames.sort()
		var worst: float = frames[-1] if not frames.is_empty() else 0.0
		var low1: float = frames[int(frames.size() * 0.99)] if frames.size() > 10 else worst
		var avg_ms := secs * 1000.0 / maxf(1.0, frames.size())
		var line := "battle_perf %s fight %d: %.1f s, %.1f fps avg (%.1f ms), 1%% low %.1f ms, worst %.1f ms | %.0f draws, %.0f objects, %.0fk tris | nodes %d, objects %d, mem %.1f MB, video %.1f MB, tex %.1f MB, fx %d, sprites %d" % [
			tag, r + 1, secs, frames.size() / maxf(secs, 0.001), avg_ms, low1, worst,
			draws / maxf(1, samples), objs3 / maxf(1, samples), prims / maxf(1, samples) / 1000.0,
			int(_mon(Performance.OBJECT_NODE_COUNT)), int(_mon(Performance.OBJECT_COUNT)),
			_mon(Performance.MEMORY_STATIC) / 1048576.0, _mon(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
			_mon(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, bs.fx.size(), CreatureSprites.inst().entries.size()]
		if bs.actors != null:
			line += ", 3d models %d, 3d fx busy %d" % [bs.actors.actors.size(), bs.bfx.active_count()]
		log_line(line)
		lines.append(line)
		# straight to the next fight (no result pause)
		if bs.phase == "fight":
			bs.sim.winner = 0
		bs.call("_flush_presentation")
		bs.phase = "prep"
		bs.sim = null
		bs.fx.clear()
		bs.call("_reset_presentation")
	await _wait(3.0)
	log_line("battle_perf %s growth over %d fights: nodes %+d, objects %+d, mem %+.1f MB" % [tag, rounds,
		int(_mon(Performance.OBJECT_NODE_COUNT) - start_nodes), int(_mon(Performance.OBJECT_COUNT) - start_objs),
		_mon(Performance.MEMORY_STATIC) / 1048576.0 - start_mem])
	result("battle_perf_%s" % tag, true, "%d fights measured" % rounds)
	BattleScreen.use_3d = true


## Close views of a few creatures on the field (their equipment and weapons), then the normal view
func _battle_closeups(bs, tag: String) -> void:
	var cam: Camera3D = bs.cam3
	var keep := cam.global_transform
	var keep_fov := cam.fov
	var i := 0
	for id in bs.board:
		var u: Variant = bs.call("_unit_by_id", id)
		if u == null:
			continue
		var w: Vector3 = bs.call("_world", Hex.center(bs.board[id]))
		var h: float = bs.actors.top(u)
		var at := w + Vector3(0, h * 0.45, 0)
		cam.fov = 38.0
		# (your creatures look along +x): front three-quarter, side, back three-quarter
		for v: Array in [["front", Vector3(2.3, 0.9, 1.3)], ["side", Vector3(0.2, 0.7, 2.7)], ["back", Vector3(-2.2, 1.1, -1.2)]]:
			var off: Vector3 = v[1]
			cam.global_position = at + off * h
			cam.look_at(at, Vector3.UP)
			await _wait(0.4)
			await shot("costume_%d_%s_%s" % [i, "_".join(u["species"]), v[0]])
		i += 1
	cam.global_transform = keep
	cam.fov = keep_fov
	await _wait(0.3)


# ================================================================== water close-ups
## The sea from four views (low towards the sun's road, low away from the sun, straight down,
## the normal gameplay distance) in four weathers; FPS over the open water
func test_water() -> void:
	# a point on open, deep water not far from the landing place
	var sea := Vector3.ZERO
	for k in 36:
		var ang := TAU * k / 36.0
		for m in 60:
			var q := along(world.landing_dir, 20.0 + m * 4.0, ang)
			if world.swim_depth(q * world.radius) > 6.0:
				sea = q
				break
		if sea != Vector3.ZERO:
			break
	if sea == Vector3.ZERO:
		result("water", false, "no open water found")
		return
	park_capsule(along(sea, 60.0, 0.0), 30.0)
	world.set_sun_height(28.0, true)
	var u := sea.normalized()
	var wr: float = world.water_radius()
	var base := u * wr
	var sun_w: Vector3 = world.sun.global_basis.z
	var to_sun := (sun_w - u * sun_w.dot(u)).normalized()
	if to_sun.length() < 0.5:
		to_sun = SphereTerrain.surface_basis(u, 0.0).z
	var side := u.cross(to_sun).normalized()
	for wk: Array in [[0, "calm"], [3, "overcast"], [1, "rain"], [2, "storm"]]:
		world.weather.set_kind(int(wk[0]))
		await _wait(4.0)
		var views := [
			["low_sun", base - to_sun * 6.0 + u * 1.2, base + to_sun * 30.0],
			["low_away", base + to_sun * 6.0 + u * 1.2, base - to_sun * 30.0 + side * 4.0],
			["above", base + u * 9.0 + side * 0.5, base],
			["normal", base - side * 8.0 + u * 4.5, base + side * 4.0],
			["close", base - to_sun * 3.0 + u * 2.5, base + to_sun * 5.0 + side * 2.0]]
		for v: Array in views:
			look(v[1], v[2])
			world.viewer = v[1]
			await _wait(1.2)
			await shot("water_%s_%s" % [wk[1], v[0]])
		if int(wk[0]) == 0:
			look(views[3][1], views[3][2])
			await _wait(1.0)
			var m2: Array = await measure(4.0)
			log_line("water: %.1f fps over open water (worst %.0f ms, %s)" % [float(m2[0]), float(m2[1]), _render_info()])
	world.weather.set_kind(0)
	free_cam()
	result("water", true, "20 views")


# ================================================================== smoothness
## Flies across the planet (fast, turning: new ground, animals and plants keep appearing), then
## walks: logs every stutter (HITCH lines from Prof) and the spread of frame times
func test_smooth() -> void:
	var cap := in_capsule()
	park_capsule(world.landing_dir, 14.0)
	await _wait(2.0)
	Prof.reset()
	hold(KEY_W, true)
	hold(KEY_SHIFT, true)
	var t0 := Time.get_ticks_msec()
	var times: Array = []
	var last := Time.get_ticks_usec()
	while Time.get_ticks_msec() - t0 < 30000:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
		# a slow turn now and then
		var sec := (Time.get_ticks_msec() - t0) / 1000.0
		if int(sec) % 8 < 2:
			cap.heading = cap.heading.rotated(cap.up(), 0.012)
		cap.pitch = 0.0
		var alt := cap.altitude()
		if alt > 16.0:
			cap.position -= cap.up() * 0.05
		elif alt < 8.0:
			cap.position += cap.up() * 0.05
	hold(KEY_SHIFT, false)
	hold(KEY_W, false)
	log_line("smooth flight: " + Prof.summary() + "  " + _spread(times))
	Prof.reset()
	await shot("smooth_flight")
	var ex := on_foot(cap.position.normalized() * world.radius, cap.heading)
	await _wait(1.5)
	hold(KEY_W, true)
	times = []
	t0 = Time.get_ticks_msec()
	last = Time.get_ticks_usec()
	while Time.get_ticks_msec() - t0 < 12000:
		await get_tree().process_frame
		var now2 := Time.get_ticks_usec()
		times.append((now2 - last) / 1000.0)
		last = now2
	hold(KEY_W, false)
	log_line("smooth walk: " + Prof.summary() + "  " + _spread(times))
	result("smooth", Prof.hitches <= 2, Prof.summary())
	if ex:
		pass


func _spread(times: Array) -> String:
	if times.is_empty():
		return ""
	var a := times.duplicate()
	a.sort()
	var n := a.size()
	var sum := 0.0
	for x: float in a:
		sum += x
	return "avg %.1f ms (%.0f fps), median %.1f, 95%% %.1f, 99%% %.1f, worst %.1f ms" % [sum / n, 1000.0 * n / sum, a[n / 2], a[int(n * 0.95)], a[int(n * 0.99)], a[n - 1]]


# ================================================================== new features (Dec 2026)
## Catch traits, team bonuses, the battlefield, the field guide and legend recipe, the Sun
## finale and the first-time guides - each checked and photographed
func test_features() -> void:
	Game.shards = 100000
	var n_here := Game.planet_index(planet)
	# ---- 1. catch traits
	var wt: Weather = world.weather
	var storm_i := -1
	for i in wt.kinds.size():
		if BattleField.category(wt.kinds[i]) == "storm":
			storm_i = i
	var a: Variant = world.animals[0] if not world.animals.is_empty() else null
	if storm_i >= 0:
		wt.set_kind(storm_i)
		await _wait(1.0)
		var tr := CatchTraits.on_planet(world, a, false)
		log_line("caught in '%s': trait %s" % [wt.current_name(), tr])
		result("trait_storm", tr == "storm", CatchTraits.label(tr))
	wt.set_kind(0)
	await _wait(0.5)
	var calm := CatchTraits.on_planet(world, a, false)
	var deep := CatchTraits.on_planet(world, a, true)
	log_line("caught in '%s' (daylight %.2f): trait '%s', in deep water: '%s'" % [wt.current_name(), world.daylight, calm, deep])
	var ids: Array = world.species_ids
	Game.cargo.clear()
	Game.board_animal(planet, str(ids[0]), "storm")
	Game.board_animal(planet, str(ids[1 % ids.size()]), "night")
	Game.board_animal(planet, str(ids[2 % ids.size()]), "")
	Game.unload_cargo()
	var pool: Array = Game.samples_of(planet)
	var picks: Array = pool.slice(pool.size() - 3)
	log_line("lab entries: %s" % str(picks))
	var u: Dictionary = Game.genmod(planet, picks)
	var plain := Game.temp_unit([planet], "plain", 1, 7001)
	var st0 := Game.unit_stats(plain)
	var st1 := Game.unit_stats(u)
	var sim0 := BattleSim.new()
	sim0.setup([[u, Vector2i(1, 6)]], [[Game.temp_unit(["pebble"], "foe", 1, -7002), Vector2i(1, 1)]], {})
	var haste := float(sim0.fighters[0]["fx"].get("haste", 0.0))
	var dodge := float(sim0.fighters[0]["fx"].get("dodge", 0.0))
	log_line("creature traits %s: hp %.0f vs %.0f, haste %.2f, dodge %.2f" % [str(u.get("traits", [])), st1["hp"], st0["hp"], haste, dodge])
	result("trait_creature", u.get("traits", []) == ["storm", "night"] and haste >= 0.15 and dodge >= 0.1, str(u.get("traits", [])))
	# ---- 2. team bonuses
	var g1 := Game.temp_unit(["glacia"], "g1", 1, 7010)
	var g2 := Game.temp_unit(["glacia"], "g2", 1, 7011)
	var v1 := Game.temp_unit(["verdis"], "v1", 1, 7012)
	var foe := Game.temp_unit(["pebble"], "foe", 1, -7013)
	var s1 := BattleSim.new()
	s1.setup([[g1, Vector2i(0, 6)], [v1, Vector2i(2, 6)]], [[foe, Vector2i(0, 1)]], {})
	var s2 := BattleSim.new()
	s2.setup([[g1, Vector2i(0, 6)], [g2, Vector2i(1, 6)], [v1, Vector2i(2, 6)]], [[foe, Vector2i(0, 1)]], {})
	var arm1 := float(s1.fighters[0]["fx"].get("armor", 0.0))
	var arm2 := float(s2.fighters[0]["fx"].get("armor", 0.0))
	log_line("team bonus: 1 Glacia armor %.2f, 2 Glacia armor %.2f; %s" % [arm1, arm2, str(BattleField.synergies([g1, g2, v1]))])
	result("synergy", absf(arm2 - arm1 - 0.10) < 0.001, "Ice wall +%.2f" % (arm2 - arm1))
	# ---- 3. the battlefield
	var aq := Game.temp_unit(["aquora"], "aq", 1, 7020)
	var um := Game.temp_unit(["aquora"], "um", 1, -7021)
	um["umbra"] = true
	var fd := {"weather": "rain", "wname": "Rain", "time": "night"}
	var s3 := BattleSim.new()
	s3.setup([[aq, Vector2i(0, 6)]], [[um, Vector2i(0, 1)]], fd)
	var s4 := BattleSim.new()
	s4.setup([[aq, Vector2i(0, 6)]], [[um, Vector2i(0, 1)]], {})
	var k_me := float(s3.fighters[0]["atk"]) / float(s4.fighters[0]["atk"])
	var k_umbra := float(s3.fighters[1]["atk"]) / float(s4.fighters[1]["atk"])
	var lines: Array = []
	for ln: Array in BattleField.describe(fd):
		lines.append(str(ln[0]))
	log_line("battlefield rain + night: Aquora attack x%.2f, Umbra (Aquora) x%.2f | %s" % [k_me, k_umbra, " / ".join(lines)])
	result("battlefield", absf(k_me - 1.15) < 0.01 and absf(k_umbra - 1.15 * 1.08) < 0.01, "x%.2f / x%.2f" % [k_me, k_umbra])
	var rolls := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 40:
		var f := BattleField.roll(n_here, rng)
		rolls["%s/%s" % [f["weather"], f["time"]]] = int(rolls.get("%s/%s" % [f["weather"], f["time"]], 0)) + 1
	log_line("40 forecasts on %s: %s" % [planet, str(rolls)])
	# ---- 4. field guide and legend recipe
	var recipe := Game.legend_recipe(planet)
	var need := Game.guide_needed(planet)
	log_line("field guide %s: %s discovered, %d needed, recipe %s (%s)" % [planet, str(Game.guide_progress(planet)), need, str(recipe), Game.legend_name(planet)])
	for id: String in recipe:
		Game.mark_found(planet, "animal:" + id)
	for id: String in Game.guide_species(planet):
		if int(Game.guide_progress(planet)[0]) >= need:
			break
		Game.mark_found(planet, "animal:" + id)
	result("legend_unlocked", Game.legend_unlocked(planet), str(Game.guide_progress(planet)))
	Game.cargo.clear()
	Game.board_animal(planet, str(recipe[0]), "deep")
	Game.board_animal(planet, str(recipe[1]), "")
	Game.board_animal(planet, str(recipe[2]), "")
	Game.unload_cargo()
	pool = Game.samples_of(planet)
	var lp: Array = pool.slice(pool.size() - 3)
	var ch := Game.fuse_chance(lp, planet)
	var lu: Dictionary = Game.genmod(planet, lp)
	log_line("legend fusion: chance %.2f -> %s legend=%s traits=%s hp %.0f" % [ch, lu.get("name", "?"), str(lu.get("legend", false)), str(lu.get("traits", [])), Game.unit_stats(lu)["hp"]])
	result("legend", ch >= 0.999 and lu.get("legend", false) and str(lu["name"]) == Game.legend_name(planet), str(lu.get("name", "")))
	var fg := FieldGuide.open(screen, planet)
	await _wait(2.0)
	await shot("feature_field_guide")
	fg.queue_free()
	await _wait(0.3)
	# ---- 5. the planet guide box and a trait toast
	screen.toggle_guide()
	screen.show_toast("Caught: %s" % CatchTraits.label("storm"), CatchTraits.color("storm"))
	await _wait(1.0)
	await shot("feature_explore_guide")
	# ---- 6. the Sun finale, simulated: a strong team against the last wave
	var team: Array = []
	var sp_list := [["solara"], ["solara", "ferrum"], ["voltara"], ["glacia"], ["aquora"], ["verdis"], ["ferrum"], ["solara", "voltara"]]
	for i in sp_list.size():
		var tu := Game.temp_unit(sp_list[i], "T%d" % i, 9, 7100 + i)
		team.append([tu, Vector2i(i, 6 + (i % 2))])
	var finale := Game.enemy_wave(Game.SUN, Game.WIN_ROUNDS)
	var boss_ok := false
	for e: Array in finale:
		if (e[0] as Dictionary).get("boss", false):
			boss_ok = true
	var fs := BattleSim.new()
	fs.setup(team, finale, BattleField.roll(Game.SUN, rng))
	var phases: Array = []
	var burns := 0
	while fs.winner == -1 and fs.time < 60.0:
		fs.step(0.05)
		for e: Dictionary in fs.events:
			if e["type"] == "phase":
				phases.append(str(e["text"]))
			elif e["type"] == "text" and str(e.get("text", "")) == "burn":
				burns += 1
		fs.events.clear()
	log_line("Sun finale (simulated): boss in wave %s, winner %d after %.1f s, phases %s, burn ticks %d" % [str(boss_ok), fs.winner, fs.time, str(phases), burns])
	result("finale", boss_ok and (phases.size() >= 1 or fs.winner == 1) and burns > 0, "%d phases" % phases.size())
	# ---- 7. the battle screen: storm at night, team bonuses, the guide box
	screen = null
	world = null
	main.call("show_battle", n_here)
	await _wait(1.0)
	var bs = main.get("screen")
	if bs is BattleScreen:
		bs.timer = 999.0
		var mine: Array = [["glacia"], ["glacia"], ["aquora"], ["aquora", "voltara"], ["voltara"]]
		bs.places = Game.MAX_PLACES
		for i in mine.size():
			var mu := _bench_unit(mine[i], 990 + i, false)
			if i == 0:
				mu["traits"] = ["storm", "night"]
			bs.owned.append(mu)
			bs.board[mu["id"]] = bs.call("_free_cell_for", mu)
		bs.field = {"weather": "storm", "wname": "Storm", "time": "night"}
		bs.call("_field_look")
		bs.call("_refresh")
		await _wait(2.5)
		await shot("feature_battle_storm_night")
		bs.field = {"weather": "clear", "wname": "Sunny", "time": "dusk"}
		bs.call("_field_look")
		bs.call("_refresh")
		await _wait(1.0)
		await shot("feature_battle_dusk")
	# ---- 8. the Sun's battle: the last combat with the Overlord
	main.call("show_battle", Game.SUN)
	await _wait(1.0)
	bs = main.get("screen")
	if bs is BattleScreen:
		bs.timer = 999.0
		bs.wins = Game.WIN_ROUNDS - 1
		bs.call("_new_wave")
		bs.call("_refresh")
		await _wait(3.0)
		await shot("feature_sun_finale")
	# ---- 9. the galaxy map with its first guide
	main.call("show_map")
	await _wait(2.0)
	await shot("feature_map")
	var ms = main.get("screen")
	if ms != null and ms.get("map_guide") != null:
		(ms.get("map_guide") as Button).pressed.emit()
		await _wait(0.5)
		await shot("feature_map_guide_open")


# ================================================================== walking (Dec 2026: no flying)
## On foot from the landing place: how it looks at eye height in four directions (and from a bit
## above), then a walk with frame times, draw calls and triangles
func test_walk() -> void:
	var d: Vector3 = world.landing_dir
	var fwd := SphereTerrain.surface_basis(d, 0.0).z
	var ex := on_foot(along(d, 5.0, 0.0) * world.radius, fwd)
	await _wait(2.5)
	log_line("%s: radius %.0f m, landing at %s, capsule landed %s, mode %s" % [planet, world.radius, str(d), str(screen.capsule.landed), screen.mode])
	for i in 4:
		var dir := fwd.rotated(d, i * PI * 0.5)
		var e := ex.position + d * 1.5
		look(e, e + dir * 20.0 - d * 1.0)
		await _wait(1.5)
		await shot("%s_walk_eye_%d" % [planet, i])
	var e0 := ex.position + d * 1.6
	look(e0, e0 + fwd * 20.0 - d * 0.5)
	await _wait(1.0)
	await _cost_breakdown()
	look(ex.position + d * 14.0 - fwd * 18.0, ex.position + fwd * 10.0)
	await _wait(1.5)
	await shot("%s_walk_above" % planet)
	if world.terrain.rain_r > 0.0:
		# inside the tropical forest: eye height in three directions, and from above the canopy
		var rc: Vector3 = world.terrain.rain_c
		var rb := SphereTerrain.surface_basis(rc, 0.0)
		ex.place(rc * world.floor_radius(rc), rb.z)
		await _wait(3.0)
		for j in 3:
			var dj := rb.z.rotated(rc, j * TAU / 3.0)
			var e2 := rc * (world.floor_radius(rc) + 1.4)
			look(e2, e2 + dj * 15.0 + rc * 1.5)
			await _wait(2.0)
			await shot("%s_rainforest_eye_%d" % [planet, j])
		log_line("%s rainforest view: %s" % [planet, _render_info()])
		await _cost_breakdown()
		look(rc * (world.floor_radius(rc) + 30.0) - rb.z * 25.0, rc * world.floor_radius(rc))
		await _wait(2.0)
		await shot("%s_rainforest_above" % planet)
		ex.place(along(d, 5.0, 0.0) * world.radius, fwd)
		await _wait(1.0)
	log_line("%s above view: %s" % [planet, _render_info()])
	free_cam()
	screen.call("_set_mode", "foot")
	ex.visible = true
	ex.controls = true
	await _wait(1.0)
	Prof.reset()
	hold(KEY_W, true)
	var times: Array = []
	var draws := 0.0
	var tris := 0.0
	var t0 := Time.get_ticks_msec()
	var last := Time.get_ticks_usec()
	while Time.get_ticks_msec() - t0 < 15000:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
		draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		tris += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		if int((Time.get_ticks_msec() - t0) / 3000) % 2 == 1:
			ex.heading = ex.heading.rotated(ex.position.normalized(), 0.01)
	hold(KEY_W, false)
	var n := maxf(1.0, times.size())
	log_line("%s walk: %s  ·  %.0f draws, %.0fk tris on average  ·  %s  ·  walked %.0f m" % [planet, _spread(times), draws / n, tris / n / 1000.0, Prof.summary(), ex.position.distance_to(along(d, 5.0, 0.0) * world.radius)])
	await shot("%s_walk_end" % planet)
	result("%s_walk" % planet, Prof.hitches <= 3, Prof.summary())


# ================================================================== orbs and islands (Dec 23)
func tap(code: Key) -> void:
	hold(code, true)
	await get_tree().process_frame
	await get_tree().process_frame
	hold(code, false)


## Catches three animals with the real key (1), walks to the capsule and waits until all orbs are home
func test_orbs() -> void:
	var got := 0
	var before := Game.cargo.size()
	var tried: Array = []
	for k in 6:
		if got >= 3:
			break
		var w: Wildlife = null
		var from := screen.explorer.position if k > 0 else world.landing_dir * world.radius
		for a: Wildlife in world.animals:
			if a.held or tried.has(a) or Nature.orbs_needed(a.species_id) > 1 or screen.orbs.why_not(a) != "" or a.flies() or not world.terrain.is_dry(a.position.normalized()):
				continue
			if w == null or a.position.distance_to(from) < w.position.distance_to(from):
				w = a
		if w == null:
			break
		tried.append(w)
		var u := w.position.normalized()
		var at := along(u, 5.0, float(k))
		on_foot(at, w.position - at * world.radius)
		await _wait(0.6)
		if _gone("orbs") or not is_instance_valid(w):
			return
		var ex := screen.explorer
		for q0 in 6:
			aim_at(w)
			await _wait(0.08)
		log_line("orbs: %s %.1f m away, aim %s" % [w.title, w.position.distance_to(ex.position), screen.orbs.aim.title if is_instance_valid(screen.orbs.aim) else "-"])
		var n0 := Game.cargo.size()
		await tap(KEY_1)
		await _wait(0.3)
		await shot("orb_%d_a" % k)
		var close := 99.0
		var held := false
		for q in 24:
			for q2 in 15:
				await get_tree().process_frame
				if not is_instance_valid(w):
					break
				held = held or w.held
				for o: Dictionary in screen.orbs.list:
					if o["w"] == null:
						close = minf(close, (o["pos"] as Vector3).distance_to(Orbs.mid_of(w)))
			if Game.cargo.size() > n0:
				break
		if Game.cargo.size() > n0:
			got += 1
		else:
			log_line("orbs: missed, %.2f m past it (%.2f m big, %d orbs needed, in an orb %s, moving %.1f m/s)" % [close, w.size if is_instance_valid(w) else 0.0, Nature.orbs_needed(w.species_id) if is_instance_valid(w) else 0, held, w.vel_now.length() if is_instance_valid(w) else 0.0])
		await shot("orb_%d_b" % k)
	result("orb_catch", got >= 3, "%d caught of %d tries, cargo %d -> %d, following %d" % [got, tried.size(), before, Game.cargo.size(), screen.orbs.list.size()])
	# along with the player
	var ex2 := screen.explorer
	hold(KEY_W, true)
	await _wait(3.0)
	hold(KEY_W, false)
	await shot("orb_chain")
	var far := 0.0
	for o: Dictionary in screen.orbs.list:
		far = maxf(far, (o["pos"] as Vector3).distance_to(ex2.position))
	result("orb_follow", far < 8.0, "the last orb is %.1f m behind" % far)
	var cd := screen.capsule.position.normalized()
	ex2.place(along(cd, 3.0, 1.0) * world.radius, cd)
	var t := 0.0
	while t < 12.0 and not screen.orbs.list.is_empty():
		await _wait(0.5)
		t += 0.5
	result("orb_home", screen.orbs.list.is_empty(), "%d orbs left after %.1f s, cargo %d" % [screen.orbs.list.size(), t, Game.cargo.size()])
	await shot("orb_home")


## Both disasters of the planet from the warning to the end, while you stand next to the capsule
func test_hazards() -> void:
	for i in 2:
		var u := world.landing_dir
		var ex := on_foot(u * world.radius, SphereTerrain.surface_basis(u, 0.0).z)
		await _wait(1.0)
		screen.hp = 100.0
		screen.test_hazard = true
		screen.start_hazard(i)
		var id := str(screen.hz()[0])
		Engine.time_scale = 2.0
		var rows: Array = []
		var top := 0.0
		var ko := 0
		var t := 0.0
		var next := 0.0
		var at := ex.position
		var slid := 0.0
		while screen.hz_state != "calm" and t < 200.0:
			await get_tree().process_frame
			t += get_process_delta_time()
			top = maxf(top, screen.exposure)
			if ex.position.distance_to(at) > 6.0:
				ko += 1                        # (you woke up somewhere else, or were carried away)
			elif not ex.swimming:
				slid += ex.position.distance_to(at)
			at = ex.position
			if t >= next:
				next += 12.0
				rows.append("%.0f s %s: safe %.1f, out %.2f, hp %.0f, height %.1f%s, lift %.1f, wind %.1f" % [t, screen.hz_state, screen.disasters.safety(ex.position), screen.exposure, screen.hp, ex.position.length() - world.radius, " swims" if ex.swimming else "", screen.capsule.lift_h, float(world.weather.wind)])
				if rows.size() % 2 == 0:
					await shot("hz_%s_%d" % [id, rows.size()])
		Engine.time_scale = 1.0
		screen.test_hazard = false
		for r: String in rows:
			log_line("hazard %s  %s" % [id, r])
		result("hazard_%s" % id, screen.hz_state == "calm" and (top > 0.9 or str(id) in ["stampede", "eruption", "ball", "geyser", "spout", "quake", "bats", "flare"]), "over after %.0f s, worst exposure %.2f, moved while standing %.1f m, jumps %d" % [t, top, slid, ko])
		await _wait(4.0)


func _button(b: MouseButton, on: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.pressed = on
	e.position = Vector2(200, 200)
	Input.parse_input_event(e)


## The zoom (L held, L tapped, wheel), K = 1, and the door of the capsule with an animal behind it
func test_keys() -> void:
	var u := world.landing_dir
	var ex := on_foot(u * world.radius, SphereTerrain.surface_basis(u, 0.0).z)
	await _wait(1.0)
	hold(KEY_L, true)
	await _wait(1.5)
	var z1 := ex.zoom
	var fov1 := screen.cam.fov
	await shot("zoom_l")
	_button(MOUSE_BUTTON_WHEEL_UP, true)
	_button(MOUSE_BUTTON_WHEEL_UP, false)
	_button(MOUSE_BUTTON_WHEEL_UP, true)
	_button(MOUSE_BUTTON_WHEEL_UP, false)
	await _wait(1.0)
	var z2 := ex.zoom
	hold(KEY_L, false)
	await _wait(1.5)
	var z3 := ex.zoom
	screen._zoom_t = 0.0
	hold(KEY_L, true)
	Input.flush_buffered_events()
	screen._zoom(0.01)
	hold(KEY_L, false)
	Input.flush_buffered_events()
	screen._zoom(0.01)
	await _wait(1.5)
	var z4 := ex.zoom
	hold(KEY_L, true)
	await _wait(0.3)
	hold(KEY_L, false)
	await _wait(1.5)
	var z5 := ex.zoom
	result("zoom", z1 > 2.5 and z2 > z1 * 1.4 and z3 < 1.01 and z4 > 2.5 and z5 < 1.01, "held %.1f (fov %.0f), wheel %.1f, let go %.1f, tapped %.1f, again %.1f" % [z1, fov1, z2, z3, z4, z5])
	# an animal right behind the capsule, the capsule in front of you
	var w: Wildlife = null
	for a: Wildlife in world.animals:
		if not a.held and screen.orbs.why_not(a) == "" and not a.flies() and (w == null or a.size < w.size):
			w = a
	if w == null:
		return
	var cap := screen.capsule
	var cu := cap.position.normalized()
	var side := SphereTerrain.surface_basis(cu, 0.0).x
	for key: Key in [KEY_1, KEY_K]:
		on_foot(u * world.radius, side)
		cu = cap.position.normalized()
		var from := along(cu, 3.4, PI * 0.5)
		var away := (cap.position - from * world.radius)
		ex.place(from * world.radius, away)
		var bp := (cu * world.radius + away.normalized() * 3.0).normalized()
		w.position = bp * world.floor_radius(bp * world.radius)
		w.process_mode = Node.PROCESS_MODE_DISABLED
		await _wait(0.6)
		var to := cap.position + cu * 0.15 - screen.cam.global_position
		var uu := ex.up()
		ex.heading = (to - uu * to.dot(uu)).normalized()
		ex.pitch = asin(clampf(to.normalized().dot(uu), -1.0, 1.0))
		await _wait(0.6)
		var n0 := Game.cargo.size()
		var orb0: Variant = screen.orbs.aim
		await shot("door_%d" % key)
		var where := "capsule %.1f m, animal %.1f m, cap_aim %.2f, target %s, orb aims at %s, can enter %s" % [ex.position.distance_to(cap.position), ex.position.distance_to(w.position), screen.cap_aim, str(screen.target), "an animal" if is_instance_valid(orb0) else "-", str(screen.can_enter)]
		await tap(key)
		await _until("capsule")
		result("door_first_%s" % ("k" if key == KEY_K else "1"), str(screen.mode) == "capsule" and Game.cargo.size() == n0, "%s -> mode %s" % [where, screen.mode])
		screen.call("_get_out")
		await _until("foot")
	# the same animal beside the capsule: then the orb flies
	on_foot(u * world.radius, side)
	w.position = along(u, 5.0, 2.6)
	w.position = w.position.normalized() * world.floor_radius(w.position.normalized() * world.radius)
	await _wait(0.4)
	for q0 in 6:
		aim_at(w)
		await _wait(0.1)
	var n1 := Game.cargo.size()
	await tap(KEY_K)
	await _wait(4.0)
	result("k_catches", Game.cargo.size() > n1 or not is_instance_valid(w), "cargo %d -> %d" % [n1, Game.cargo.size()])
	if is_instance_valid(w):
		w.process_mode = Node.PROCESS_MODE_INHERIT


## Looks exactly where an orb has to be thrown to hit w
func aim_at(w: Wildlife) -> void:
	var ex := screen.explorer
	var to := screen.orbs._lead(w) - screen.cam.global_position
	var u := ex.up()
	ex.heading = (to - u * to.dot(u)).normalized()
	ex.pitch = asin(clampf(to.normalized().dot(u), -1.0, 1.0))


## The tempers: a shy animal runs, a dangerous one warns, charges and hits; the whistle; a scan
func test_tempers() -> void:
	var ex := screen.explorer
	var shy: Wildlife = null
	var mad: Wildlife = null
	for a: Wildlife in world.animals:
		if a.held or not world.terrain.is_dry(a.position.normalized()):
			continue
		if a.temper == "shy" and a.plan == "walker" or (a.temper == "shy" and a.loc in ["legs", "radial"]):
			if shy == null: shy = a
		if a.temper == "danger" and a.plan == "walker" and mad == null:
			mad = a
	if shy:
		on_foot(along(shy.position.normalized(), 6.0, 1.0), shy.position)
		await _wait(0.4)
		var d0 := shy.position.distance_to(ex.position)
		hold(KEY_W, true)
		hold(KEY_SHIFT, true)
		var fled := false
		for i in 40:
			await _wait(0.2)
			if is_instance_valid(shy) and shy.state == "flee":
				fled = true
			if fled and i > 15:
				break
		hold(KEY_W, false)
		hold(KEY_SHIFT, false)
		await shot("temper_shy")
		result("temper_shy", fled, "%s: %.1f m -> %.1f m, fled %s" % [shy.title, d0, shy.position.distance_to(ex.position), str(fled)])
	if mad == null or mad.size < 0.6:
		var id := ""
		for q: String in world.species_ids:
			if Nature.DANGER.has(q) and str(Biomes.species(q)["plan"]) == "walker" and str(Nature.DANGER[q][0]) == "charge":
				id = q
				break
		if id != "":
			mad = Wildlife.new()
			world.add_child(mad)
			mad.setup(id, world, world.ground_point(along(world.landing_dir, 14.0, 2.0) * world.radius), 3)
			world.animals.append(mad)
	if mad:
		on_foot(along(mad.position.normalized(), 2.2 + mad.size, 0.5), mad.position)
		screen.hp = 100.0
		var seen := {}
		var t := 0.0
		while t < 9.0 and is_instance_valid(mad):
			await _wait(0.1)
			t += 0.1
			if not seen.has(mad.mad):
				seen[mad.mad] = snappedf(t, 0.1)
				if mad.mad in ["warn", "go"]:
					await _wait(0.35)
					await shot("temper_mad_" + mad.mad)
			if screen.hp < 99.0:
				break
		await shot("temper_mad_hit")
		result("temper_mad", screen.hp < 99.0 and seen.has("warn"), "%s: %s, health %.0f, prey %s mads %d d %.1f state %s rest %s" % [mad.title, str(seen), screen.hp, str(world.prey_ok), world.mad_count, mad.position.distance_to(ex.position), mad.state, str(mad._resting())])
	await _wait(1.0)
	# the whistle
	screen._use_tool_named("whistle")
	await _wait(5.0)
	var near := 1e9
	var who := "-"
	for w: Wildlife in screen._my_animals():
		if w.position.distance_to(ex.position) < near:
			near = w.position.distance_to(ex.position)
			who = w.title
	await shot("whistle")
	result("whistle", near < 9.0, "%s is %.1f m away" % [who, near])
	# a scan
	var best: Wildlife = null
	for a: Wildlife in world.animals:
		if a.visible and not a.held and (best == null or a.position.distance_to(ex.position) < best.position.distance_to(ex.position)):
			best = a
	if best:
		aim_at(best)
		await _wait(0.3)
		aim_at(best)
		await tap(KEY_2)
		await _wait(0.7)
		await shot("scan_0")
		await _wait(1.6)
		await shot("scan_1")
		result("scan", screen.scanner.card != null, best.title)


## Rides under and over the stepping islands, and jumps while riding
func test_isle_ride() -> void:
	var best: Wildlife = null
	for a: Wildlife in world.animals:
		if a.rideable() and not a.flies() and (best == null or a.position.distance_to(world.landing_dir * world.radius) < best.position.distance_to(world.landing_dir * world.radius)):
			best = a
	if best == null or world.isles == null or world.isles.list.is_empty():
		result("isle_ride", false, "no animal or no island")
		return
	var u := best.position.normalized()
	on_foot(along(u, 1.2, 0.0), best.position)
	await _wait(0.6)
	screen.call("_mount", best)
	await _wait(0.5)
	# jump on the plain
	var top := 0.0
	var r0 := best.position.length() - world.walk_radius(best.position)
	hold(KEY_SPACE, true)
	var t := 0.0
	while t < 1.6:
		await get_tree().process_frame
		t += get_process_delta_time()
		if t > 0.1:
			hold(KEY_SPACE, false)
		top = maxf(top, best.position.length() - world.walk_radius(best.position) - r0)
	hold(KEY_SPACE, false)
	result("ride_jump", top > 0.4, "%s rose %.2f m" % [best.title, top])
	await shot("isle_ride")
