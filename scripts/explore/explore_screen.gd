class_name ExploreScreen
extends Control
## Exploring a freed planet: fly the capsule around the round world, land, get out and walk
## around on foot (first person), then get back in and take off again.
## Holds the SphereWorld, the Capsule, the Explorer (on foot), one camera that is either behind the
## capsule or at the explorer's eyes, and the interface: flight / time info, markers for points of
## interest, the "E" prompt, windows for animals / objects / sites, the quest log, back to the ship.

const REACH := 2.7                  # on foot: how close you must be to use something
const ENTER_REACH := 4.0            # on foot: how close to the capsule to get in
const SWITCH_TIME := 0.8            # seconds for the camera to move between capsule and eyes

var main: Node
var planet_n := 0
var pl: Dictionary
var pid := ""
var occupied := false           # still held by the Umbra: dark, no building - you come for samples
var _hz_t := 0.0                # (the planet's danger: how long a severe event has lasted)
var _hz_done := false
var biome: Dictionary
var world: SphereWorld
var capsule: Capsule
var explorer: Explorer
var cam: Camera3D
var lamp: SpotLight3D
var mode := "capsule"               # capsule, foot, getting_out, getting_in
var switch_t := 0.0
var switch_from := Transform3D()
var target: Interactable = null
var near_unlanded: Interactable = null
var can_enter := false
var t := 0.0
var leaving := false
var from_id := ""                  # the planet you come from ("" = from the ship)
var leave_t := 0.0
var deep_hint_cd := 0.0             # (the "too deep to wade" hint, not too often)
var arriving := 0.0                 # > 0 while the capsule flies down after arriving
var tour := false                   # test photo tour (main.gd F10): no saving, no mouse capture

var prompt_label: Label
var flight_label: Label
var gem_label: Label
var shard_label: Label
var coin_label: Label
var found_label: Label
var toast: Label
var markers: Control
var chase_off := Vector3(0, 1, -3)    # camera position relative to the capsule (flight)
var lamp_fill: OmniLight3D
var plankton: CPUParticles3D
var window: Control = null          # open interaction window (mouse is free while it is open)
var quests: Control = null
var fade: ColorRect
var fade_text: Label
var fx_holder: Node3D                # weather particles follow the player (capsule or on foot)
var fx: Dictionary = {}             # particle kind -> [CPUParticles3D, fall speed]
var flashlight := "auto"            # auto (on at night), on, off  - key F
var held: Wildlife = null           # animal in your hands
var held_trait := ""                # where / when it was caught (CatchTraits): "" = an ordinary catch
var crate: MineCrate = null         # the shard mine equipment (a crate you carry to the mine's place)
var crate_held := false
var crate_in_capsule := false       # the mine crate rides in the capsule (getting out sets it down)
var crate_pending := false          # equipment on board: the crate is set down when the capsule has landed
var hold_yaw := PI * 0.5        # (side view: the animal lies across your arms)
var hold_pitch := 0.0
var inspect_t := 0.0
var inspect_panel: PanelContainer
var inspect_label: Label
var haze_rect: ColorRect = null
var rain_sound: AudioStreamPlayer = null
var wind_sound: AudioStreamPlayer = null
var shake := 0.0
var engine_sound: AudioStreamPlayer = null
var first_person := true            # V switches (Dec 24: you see the planets through your own eyes)
var view_k := 1.0                   # 0 = third person .. 1 = first person (smooth)
var tp_dist := 1.9                  # current third-person camera distance (shrinks near walls)
const TP_DIST := 3.9                 # (2.8 x the explorer's SIZE 1.4)
var nav_targets: Array = []         # navigator: [{name, pos, kind}]
var nav_i := 0                      # selected target (N = next, B = off)
var nav_on := true
var nav_t := 0.0
var banner: Label = null
var water_tint: ColorRect = null
var bubbles: CPUParticles3D = null
var perf_label: Label = null
var fps_label: Label = null          # always on: FPS, frame time, render resolution
var fps_hist: Array = []             # the last 2 s of frame times (for the average and the worst)
var res_t := 0.0
## adaptive: the 3D picture is drawn a little smaller when the computer can't keep up, sharp
## again when it can (F2 switches this off)
var render_scale := 0.9
var crisp: ColorRect = null
var auto_scale := true
var perf_t := 0.0
var perf_frames := 0
var perf_worst := 0.0


var loader: LoadingScreen = null
var riding: Wildlife = null          # the animal you sit on (3)
const FP_FOV := 77.0                 # first person: a wide view (you see your hands and what you carry)
var test_input := false              # the automatic test (AutoTest) gives keys without a captured mouse
var ride_vel := Vector3.ZERO
var _ride_m := 0.0                  # metres ridden, not yet reported to the orders
var _hz_out := 0.0                  # how long you were outside in this disaster
var ride_alt := 0.0
var ride_air := false                 # (Dec 22) a ridden land animal is in the air (Space: jump)
var ride_air_r := 0.0                 # its distance from the planet centre while in the air
var ride_jump_v := 0.0                # its speed away from the ground (m/s)
var ride_space_was := false           # Space was down last frame (a jump per press)
var ready_done := false            # false while the planet is still being built (loading screen)


var load_t0 := 0


func _ready() -> void:
	load_t0 = Time.get_ticks_msec()
	Geo.asked = 0
	Geo.asked_us = 0
	_mark("")
	pl = Game.planet(planet_n)
	pid = pl["id"]
	occupied = planet_n > Game.conquered
	biome = Biomes.get_biome(pid)
	mouse_filter = Control.MOUSE_FILTER_IGNORE    # mouse moves steer / look
	# a steady 60 frames per second at most: even frame times instead of racing ahead and
	# dropping (and less heat on a laptop)
	Engine.max_fps = _cap_full()
	if not tour:
		var was := Gfx.recall(pid)
		render_scale = was[0]
		detail0 = was[1]
		pace_30 = was[2] and Gfx.sharp()        # ("fluid" always begins at sixty)
		aa = was[3]
		known = Gfx.last.has(Gfx.key(pid))
		loader = LoadingScreen.new()
		loader.setup(pl, biome, from_id)
		add_child(loader)
	_mark("flight")
	_load()


func _follow_progress() -> void:
	# (Dec 24) nobody sees the half-finished planet behind the loading screen: it is not drawn, all the
	# time goes into building it
	get_viewport().disable_3d = true
	if is_instance_valid(loader) and is_instance_valid(world):
		loader.set_progress(world.load_k * 0.92, world.load_text)
		_film_early()


## (Dec 25) The film of the landing may start when what is left of the work fits into the time until the
## clouds close in (what it was on this computer the last time, or judged by the progress so far)
var _busy := 0                        # work after the planet itself (µs)
func _film_early() -> void:
	if loader == null or loader.began or loader.film.is_empty() or world.load_k < 0.07:
		return
	var so_far := (Time.get_ticks_msec() - load_t0) / 1000.0
	var all := Gfx.build_time(pid)
	if all <= 0.0:
		all = so_far / maxf(world.load_k * 0.88, 0.05) if world.load_k > 0.25 else 99.0
	if maxf(all - so_far, 0.0) < LoadingScreen.HOLD * 0.55 + 0.3:
		_marks.append("film from %.1f s on" % so_far)
		loader.begin(self)


## The next picture of the loading screen; false = you have left meanwhile
func _pause(part := "") -> bool:
	_busy += Time.get_ticks_usec() - _mark_t
	_mark(part)
	_film_early()
	if loader and Time.get_ticks_usec() - _pic_t > (mini(world.slice_us, 14000) if loader != null and loader.began else 14000):
		await get_tree().process_frame
		_pic_t = Time.get_ticks_usec()
	_mark_t = Time.get_ticks_usec()
	return is_inside_tree()


## Where the time of the landing goes (for the log)
var _mark_t := 0
var _pic_t := 0                       # when the last picture of the loading screen was shown
var _marks: Array = []


func _mark(part: String) -> void:
	var now := Time.get_ticks_usec()
	if part != "" and now - _mark_t > 30000:
		_marks.append("%s %.2f" % [part, (now - _mark_t) / 1e6])
	_mark_t = now


## The planet is built a little every frame while the loading screen shows the progress
func _load() -> void:
	world = SphereWorld.new()
	world.occupied = occupied
	add_child(world)
	if loader:
		get_tree().process_frame.connect(_follow_progress)
	world.notice.connect(func(tx: String) -> void: show_toast(tx, UI.ORANGE))
	world.late_spawn = loader != null and not loader.film.is_empty()
	await world.build(pid)
	if not is_inside_tree():
		return
	_marks.append("planet %.2f and %.2f for pictures" % [(Time.get_ticks_usec() - _mark_t - world.wait_us) / 1e6, world.wait_us / 1e6])
	_mark_t = Time.get_ticks_usec()
	if get_tree().process_frame.is_connected(_follow_progress):
		get_tree().process_frame.disconnect(_follow_progress)
	# (Dec 24) one thing per picture, so that the flight in the loading screen goes on; nothing here
	# lives yet meanwhile
	var pm := process_mode
	if loader:
		loader.process_mode = Node.PROCESS_MODE_ALWAYS
		process_mode = Node.PROCESS_MODE_DISABLED
	capsule = Capsule.new()
	capsule.world = world
	capsule.process_priority = -10        # moves before the camera follows it
	world.add_child(capsule)
	if not await _pause("capsule"):
		return
	explorer = Explorer.new()
	explorer.hurt.connect(_on_hurt)
	explorer.world = world
	explorer.capsule = capsule
	explorer.process_priority = -10
	explorer.visible = false
	explorer.controls = false
	world.add_child(explorer)
	explorer.suit.stepped.connect(_on_step)
	explorer.jumped.connect(_on_jump)
	explorer.touched.connect(_on_land)
	world.player = capsule
	if not await _pause("player"):
		return
	orbs = Orbs.new()
	world.add_child(orbs)
	orbs.setup(self)
	scanner = Scanner.new()
	world.add_child(scanner)
	scanner.setup(self)
	if not await _pause("orbs"):
		return
	visor = HelmetVisor.new()
	add_child(visor)
	visor.setup(self)
	move_child(visor, 0)
	if not await _pause("visor"):
		return
	disasters = Disasters.new()
	world.add_child(disasters)
	disasters.setup(self)
	if not await _pause("disasters"):
		return
	pilot = Pilot.new()
	add_child(pilot)
	pilot.setup(self)
	if not await _pause("cabin"):
		return
	world.warned.connect(_on_warned)
	world.struck.connect(_on_struck)
	if world.isles:
		world.isles.crystal_taken.connect(_on_sky_crystal)
	if not await _pause("wiring"):
		return
	cam = Camera3D.new()
	cam.fov = 70.0
	cam.near = 0.05
	cam.far = 6000.0
	world.add_child(cam)
	cam.make_current()
	# suit flashlight: follows where you look
	lamp = SpotLight3D.new()
	lamp.light_color = Color("#e8f6ff")
	# a wide beam with a soft edge (lights up a big area, falls off naturally with distance)
	lamp.spot_range = 30.0
	lamp.spot_angle = 50.0
	lamp.spot_attenuation = 0.85
	lamp.spot_angle_attenuation = 1.6
	lamp.shadow_enabled = true
	lamp.light_energy = 0.0
	lamp.position = Vector3(0.2, -0.15, 0)
	cam.add_child(lamp)
	# spill light: the flashlight's glow around you (ground at your feet, plants beside you)
	lamp_fill = OmniLight3D.new()
	lamp_fill.light_color = Color("#e8f6ff")
	# (Dec 24: weak, but as far as the lamp reaches. Everything the lamp can touch then stands in the
	# same kind of light, and the graphics driver needs only one version of each material for it)
	lamp_fill.omni_range = 60.0
	lamp_fill.omni_attenuation = 2.2
	lamp_fill.light_energy = 0.0
	lamp_fill.position = Vector3(0, 0.1, -0.6)
	cam.add_child(lamp_fill)
	capsule.impact.connect(_on_impact)
	Game.capsule_repaired.connect(_on_repaired)
	# weather particles: one emitter for every kind this planet's weather can have
	if not await _pause("camera"):
		return
	fx_holder = Node3D.new()
	capsule.add_child(fx_holder)
	var kinds := {}
	for w: Dictionary in Weather.KINDS.get(pid, []):
		for k: String in w["particles"]:
			kinds[k] = true
	if Weather.HAZARD_KINDS.has(pid):
		for k2: String in Weather.HAZARD_KINDS[pid]["particles"]:
			kinds[k2] = true
	if kinds.has("rain"):
		kinds["splash"] = true
	if pid in ["verdis", "mycelia", "aquora"]:
		kinds["fireflies"] = true
	for k: String in kinds:
		var p := Particles.weather(k)
		var g := absf(p.gravity.y)
		p.emitting = false
		fx_holder.add_child(p)
		fx[k] = [p, g]
	var saved_time = Game.dev_state(pid).get("time", null)
	if saved_time != null and not tour:
		world.phase = float(saved_time)
	if loader and not loader.film.is_empty():
		# (Dec 24) you arrive at the time of day of the film
		world.phase = float(loader.film["phase"])
	Snd.prepare(_sound_names())
	_place_capsule()
	world.viewer = cam.global_position
	_update_camera(0.0, true)
	_sounds()
	if not await _pause("weather and place"):
		return
	_build_hud()
	if not await _pause("instruments"):
		return
	_nav_build()
	_mark("map")
	process_mode = pm
	Game.changed.connect(_refresh)
	_refresh()
	ready_done = true
	if not tour and not Game.autotest:
		Gfx.built(pid, 0.5 + (world.busy_us + _busy) * 1.12 / 1e6)
	Orders.event("landed", {})
	if tour:
		fade.color = Color(0, 0, 0, 0)
		capsule.controls = false
		return
	fade.color = Color(0, 0, 0, 0)
	fade_text.modulate.a = 0.0
	# let the ground, plants and animals right around you appear before the curtain lifts
	move_child(loader, -1)
	loader.set_progress(0.93, "Preparing the graphics")
	_update_camera(0.0, true)
	world.viewer = cam.global_position
	var t_built := Time.get_ticks_msec()
	near_budget(9000)                     # (what is near you grows meanwhile)
	await _warm_shaders(false)
	if not is_inside_tree():
		return
	var t_warm := Time.get_ticks_msec()
	await world.warm_up(cam)
	if not is_inside_tree():
		return
	var hold := arriving
	var t0 := Time.get_ticks_msec()
	# (nobody sees these frames. Dec 25: with a film none of it - the plants and animals round the
	# landing place grow while the film is running)
	var in_film := not loader.film.is_empty()
	near_budget(9000)
	while not in_film and Time.get_ticks_msec() - t0 < 7000:
		loader.set_progress(0.92 + 0.08 * clampf((Time.get_ticks_msec() - t0) / 1500.0, 0.0, 1.0), "Landing")
		if not near_busy() and Time.get_ticks_msec() - t0 > 600:
			break
		await get_tree().process_frame
		if not is_inside_tree():
			return
	# every material of the world drawn once while the loading screen still covers it: the
	# graphics driver prepares (compiles) a material the first time it is drawn, and that made
	# stutters of up to a second later - the first tsunami, the first dive, a new animal ...
	loader.set_progress(1.0, "Landing")
	near_budget(0)
	var t_near := Time.get_ticks_msec()
	await _warm_shaders()
	if not is_inside_tree():
		return
	var t_all := Time.get_ticks_msec()
	print("WHERE %s: %s · asked the graphics chip for meshes %d times, %.2f s" % [pid, " · ".join(_marks), Geo.asked, Geo.asked_us / 1e6])
	print("LOADED %s in %.1f s: planet %.1f, %d programs %.1f (longest picture %.0f ms), first look %.1f, plants and animals near by %.1f, the rest %.1f" % [
		pid, (t_all - load_t0) / 1000.0, (t_built - load_t0) / 1000.0, warm_count, (t_warm - t_built) / 1000.0, warm_worst,
		(t0 - t_warm) / 1000.0, (t_near - t0) / 1000.0, (t_all - t_near) / 1000.0])
	# (the GPUCOST check behind the loading screen measured nothing useful - off)
	if not loader.film.is_empty():
		await loader.play_film(self)
		if not is_inside_tree():
			return
	else:
		arriving = hold
		loader.finish()
	loader = null
	_capture(true)
	_arrival_news()


## Are plants, animals and fine ground round the landing place still missing?
func near_busy() -> bool:
	return not world.spawn_queue.is_empty() or world.terrain_lod.busy() or (world.ground_layer != null and not world.ground_layer.jobs.is_empty()) \
		or (world.meadow != null and world.meadow.busy())


## How much work per picture (µs) goes into them; 0 = as usual while you play
func near_budget(us: int) -> void:
	if world.meadow:
		world.meadow.work_us = us if us > 0 else 1500
	world.terrain_lod.work_us = us if us > 0 else 2800
	if world.ground_layer:
		world.ground_layer.work_us = int(us * 0.78) if us > 0 else 2000


## The film is running and the planet sleeps behind it - but its plants go on growing
func near_awake(on: bool) -> void:
	for n: Node in [world.terrain_lod, world.meadow, world.ground_layer]:
		if n != null:
			n.process_mode = Node.PROCESS_MODE_ALWAYS if on else Node.PROCESS_MODE_INHERIT


## F1: a short guide to the planet (hidden until you ask; F1 again hides it)
var help_box: Control = null


func toggle_guide() -> void:
	if help_box != null and is_instance_valid(help_box):
		help_box.queue_free()
		help_box = null
		return
	help_box = UI.guide_box(self, "On the planet  (F1 hides this)",
		"WASD move, Shift run, Ctrl or C sneak, Space jump, V camera.\nL or right mouse button: zoom (wheel: how far; tap L to keep it).\n\n1 or K  HAND: throw an orb at an animal (aim at the dot ahead of it), open the capsule, pick up a crate.\n2  SCANNER: what is it, what does it eat, is it dangerous?\n3  RIDE   4  WHISTLE: your animals come running.\n0  FUSION at the capsule: 3 animals become a fighting creature.\n\nShy animals see and hear you: sneak up from behind. Big ones warn you before they charge - step aside. On a big animal's back nobody attacks you.\n\nWhere you catch counts: storm, rain, night, deep water or a mountain give the creature a trait.",
		UI.GREEN, Vector2(16, 400), 380.0, false)


## (Dec 24) the lights a thing can stand in: [your lamp, with a shadow, a lamp near by]. The graphics
## driver makes its own version of every material for each of them - when your lamp went on by itself
## at dusk, all of them were made at that moment and the game stood still for 4 to 8 seconds
const LIGHT_STATES := [[false, true, false], [true, true, true], [false, true, true]]
const WARM_LAYER := 1 << 19           # only what is on this layer is drawn while the programs are prepared
var force_lights: Array = []
var warm_states := 3
var warm_seen := {}                   # the programs that are ready
var warm_worst := 0.0                 # the longest picture (ms) while the programs were prepared
var warm_count := 0


## (Dec 16) The game froze for 3-11 s now and then while playing: the graphics driver was compiling a
## shader the first time a material was drawn in a new way - in a MultiMesh (instanced plants), into
## the sun's shadow map, or on an animal species that had not been seen yet. All of these are drawn
## once here, behind the loading screen.
## (Dec 24) Many materials share one program (438 materials on Verdis: 57 programs): one of each kind
## stands in all the lights, only a few per picture, so that the loading screen never freezes.
## `all`: also every other material once (its pictures go to the graphics chip now, not while you play).
func _warm_shaders(all := true) -> void:
	_mark_t = Time.get_ticks_usec()
	if _applied_scale < 0.0:
		_set_scale(render_scale)          # (the 3D buffers at their final size first)
	var mats := {}
	var inst_mats := {}
	_collect_mats(world, mats, inst_mats)
	for pr: Dictionary in Wildlife._protos.values():
		if is_instance_valid(pr.get("body", null)):
			_collect_mats(pr["body"], mats, inst_mats)
	# (the plant carpets: also the kinds that only grow further away)
	var carpet: Array = []
	if world.meadow:
		carpet.append_array(world.meadow.near_meshes + world.meadow.mid_meshes + world.meadow.far_meshes)
		for fl: Dictionary in world.meadow.flowers:
			carpet.append_array(fl["meshes"])
			carpet.append(fl["light"])
	if world.ground_layer:
		for gk: Array in world.ground_layer.kinds:
			carpet.append_array(gk[3])
	for me: Variant in carpet:
		if me is Mesh:
			for si in (me as Mesh).get_surface_count():
				var cm := (me as Mesh).surface_get_material(si)
				if cm != null:
					inst_mats[cm.get_instance_id()] = cm
	# (Dec 24) what only appears later: the disasters, smoke, orbs, the creature of this planet
	for m0: Array in disasters.warm_mats(pid):
		(inst_mats if bool(m0[1]) else mats)[(m0[0] as Material).get_instance_id()] = m0[0]
	var kinds_done := 0
	for sp0: Array in Biomes.planet_species(pid):
		var fm0 := Fauna.wild(str(sp0[0]), 0)
		if fm0 != null and (kinds_done < 3 or fm0.meta.has("coat")):
			kinds_done += 1
			for m1: Material in Fauna._materials(fm0):
				if m1 != null:
					mats[m1.get_instance_id()] = m1
	var smoke := Smoke._mat(world, Smoke.dust_color(pid), 0.75)
	inst_mats[smoke.get_instance_id()] = smoke
	for lm: Array in _later_mats():
		(inst_mats if bool(lm[1]) else mats)[(lm[0] as Material).get_instance_id()] = lm[0]
	var guest := CreatureForge.build([pid], 7, false, 0, CreatureSpecies.dna({"species": [pid]}), "ranged") if CreatureSpecies.ALL.has(pid) else null
	if guest != null:
		_collect_mats(guest, mats, inst_mats)
	if loader:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	var holder := Node3D.new()
	cam.add_child(holder)                 # (always in view, wherever the camera goes meanwhile)
	var kinds: Array = []                 # one thing for every program ...
	var others: Array = []                # ... and the rest, which only differ in colours and pictures
	var fresh := {}
	for m: Material in mats.values():
		_warm_sort("one", m, kinds, others, fresh)
	# the instanced version of every material that is drawn instanced
	for m2: Material in inst_mats.values():
		_warm_sort("many", m2, kinds, others, fresh)
	# (lettering has a hidden material of its own)
	for how: String in ["text10", "text11", "text01"]:
		if not Programs.seen.has(how) and not warm_seen.has(how):
			_warm_sort(how, null, kinds, others, fresh)
	var i := 0
	for gi: GeometryInstance3D in kinds + others:
		# (casting a shadow: the shadow pass has its own shader version)
		gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		gi.layers = WARM_LAYER
		gi.visible = false
		holder.add_child(gi)
		# (12 m ahead: out of reach of the small lamps in and on the capsule, whose light would make the
		# driver prepare the wrong version)
		gi.position = Vector3((i % 20 - 10) * 0.42, (i / 20 % 20 - 10) * 0.42, -12.0)
		i += 1
		if i % 40 == 0 and loader:            # (hundreds at once made the picture stand still)
			await get_tree().process_frame
			if not is_inside_tree():
				return
	_mark("collecting materials")
	# the planet itself is not drawn meanwhile (all its programs at once would stop the picture)
	var lights: Array[Light3D] = [world.sun, lamp, lamp_fill]
	for l: Light3D in lights:
		l.layers |= WARM_LAYER
		l.shadow_caster_mask = WARM_LAYER
	cam.cull_mask = WARM_LAYER
	get_viewport().disable_3d = false
	var states := 1 if Game.autotest else warm_states
	for st in states:
		force_lights = LIGHT_STATES[st]
		await _warm_show(kinds, st * kinds.size(), states * kinds.size())
		if not is_inside_tree():
			return
	force_lights = LIGHT_STATES[0]
	if all:
		await _warm_show(others, 0, 0, 24)      # (nothing new for the driver in these)
		if not is_inside_tree():
			return
	force_lights = []
	lamp.light_energy = 0.0
	for l2: Light3D in lights:
		l2.layers &= ~WARM_LAYER
		l2.shadow_caster_mask = 0xFFFFFFFF
	cam.cull_mask = 0xFFFFF
	for m3: Material in mats.values() + inst_mats.values():
		ShaderStore.keep(m3)
	if states == LIGHT_STATES.size():
		Programs.seen.merge(fresh)        # (ready until you quit: the next landing does not have to do them again)
	warm_count += kinds.size() * states
	holder.queue_free()
	if guest != null:
		guest.free()


## (Dec 24) What is only made while you play - the first orb you throw, sparks, fire and shock waves,
## lightning, the scanner's fan, a new creature's flight pod, wreckage: [material, drawn many at once]
func _later_mats() -> Array:
	var o := []
	for q: Array in [[Orbs.GLASS, false], [Effects.FIRE_SHADER, false], [Effects.RING_SHADER, false], [Scanner.SWEEP, false], [Scanner.FAN, false]]:
		var m := ShaderMaterial.new()
		m.shader = ShaderStore.of(str(q[0]))
		m.set_shader_parameter("noise3", Looks.noise3())
		o.append([m, q[1]])
	var glow := Color("#ffb060")
	var plain := WorldProps.std(Color("#8a8a86"), 0.5, 0.2)
	var hot := WorldProps.std(glow, 0.4, 0.0, glow, 2.0)
	var line := StandardMaterial3D.new()          # (a lightning bolt)
	line.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for m2: Material in [plain, hot, WorldProps.std(glow, 0.4, 0.0, glow, 2.0, 0.7), Effects._wreck_mat(plain), line, PodModel.glass_mat(glow)]:
		o.append([m2, false])
	for m3: Material in [Particles.material(Color.WHITE, true), Particles.material(Color.WHITE, false), Particles.spray_material(), Particles.drop_material(),
			WorldProps.std(glow, 0.4, 0.0, glow, 2.0, 0.7)]:
		o.append([m3, true])
	return o


func _warm_sort(how: String, m: Material, kinds: Array, others: Array, fresh: Dictionary) -> void:
	var key := Programs.key_of(how, m)
	Programs.note(key, how, m)
	if not Programs.seen.is_empty() and not Programs.seen.has(key) and not warm_seen.has(key):
		print("PROGRAM not on the list: %s %s" % [how, ((m as ShaderMaterial).shader.code.substr(0, 110).replace("\n", " ") if m is ShaderMaterial else key)])
	(others if warm_seen.has(key) or Programs.seen.has(key) else kinds).append(Programs.thing(how, m))
	warm_seen[key] = true
	fresh[key] = true


## Draws these things once. How many per picture follows the time the last ones took (a new program
## takes the driver 20-50 ms, one that it knows nothing)
func _warm_show(things: Array, from := 0, total := 0, least := 1) -> void:
	var per := maxi(2, least)
	var base := INF                       # what a picture takes without new things
	var at := 0
	while at < things.size() or base == INF:
		var t1 := Time.get_ticks_usec()
		var n := 0 if base == INF else mini(per, things.size() - at)
		for q in range(at, at + n):
			(things[q] as GeometryInstance3D).visible = true
		if loader and total > 0:
			loader.set_progress(0.0, "Lights and shadows  %d / %d" % [from + at, total])
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		if not is_inside_tree():
			return
		for q2 in range(at, at + n):
			(things[q2] as GeometryInstance3D).visible = false
		var ms := (Time.get_ticks_usec() - t1) / 1000.0
		warm_worst = maxf(warm_worst, ms)
		if n > 0:
			if ms - base < maxf(45.0, base * 0.5):
				per = mini(per * 2, 64)
			elif ms - base > maxf(130.0, base):
				per = maxi(per / 2, least)
		base = minf(base, ms)
		at += n


## (Dec 18) What the graphics chip spends its time on at the landing place, measured behind the
## loading screen each time you land: the whole view, then with the water, the terrain, the
## ground plants, the instanced plants/props, the animals hidden in turn (the difference is
## that part's cost). Written to the log as "GPUCOST".
func _gpu_breakdown() -> void:
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var groups := {}
	if world.water:
		groups["water"] = [world.water]
	if world.terrain_lod:
		groups["terrain"] = [world.terrain_lod]
	if world.ground_layer:
		groups["ground plants"] = [world.ground_layer]
	var skip: Array = [world.water, world.terrain_lod, world.ground_layer]
	var inst: Array = []
	for n in world.find_children("*", "MultiMeshInstance3D", true, false):
		var under := false
		for sk in skip:
			if sk != null and (sk as Node).is_ancestor_of(n):
				under = true
		if not under:
			inst.append(n)
	var animals: Array = []
	for n2 in world.get_children():
		if n2 is Wildlife:
			animals.append(n2)
	for n3 in world.find_children("*", "Wildlife", true, false):
		if not animals.has(n3):
			animals.append(n3)
	groups["instanced plants+props"] = inst
	groups["animals"] = animals
	var base := await _gpu_ms(vp)
	var parts: Array = []
	for key: String in groups:
		# (animals and props can be removed while this waits: only the ones still there are
		# hidden and shown again - untyped, a freed one can't be assigned to a typed variable)
		var nodes: Array = []
		var was: Array = []
		for nd in groups[key]:
			if is_instance_valid(nd):
				nodes.append(nd)
				was.append(nd.visible)
				nd.visible = false
		var t := await _gpu_ms(vp)
		for q in nodes.size():
			if is_instance_valid(nodes[q]):
				nodes[q].visible = was[q]
		if not is_inside_tree():
			return
		parts.append("%s %.1f" % [key, base - t])
	print("GPUCOST %s at the landing place: whole view %.1f ms on the graphics chip · %s" % [world.pid, base, " · ".join(parts)])


## The graphics chip's time per frame, averaged over a few frames
func _gpu_ms(vp: RID) -> float:
	for f in 3:
		await get_tree().process_frame
	var sum := 0.0
	for f in 4:
		await get_tree().process_frame
		sum += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	return sum / 4.0


## What is drawn how: `mats` = single things, `inst` = many at once (grass, stones, all particles)
func _collect_mats(n: Node, mats: Dictionary, inst: Dictionary = {}) -> void:
	var gi := n as GeometryInstance3D
	if gi:
		var mesh: Mesh = null
		var to := mats
		if gi is MeshInstance3D:
			mesh = (gi as MeshInstance3D).mesh
		elif gi is MultiMeshInstance3D:
			to = inst
			if (gi as MultiMeshInstance3D).multimesh:
				mesh = (gi as MultiMeshInstance3D).multimesh.mesh
		elif gi is CPUParticles3D:
			to = inst
			mesh = (gi as CPUParticles3D).mesh
		if gi.material_overlay:
			to[gi.material_overlay.get_instance_id()] = gi.material_overlay
		if gi.material_override:
			to[gi.material_override.get_instance_id()] = gi.material_override
		elif mesh:
			for k in mesh.get_surface_count():
				var m2: Material = (gi as MeshInstance3D).get_surface_override_material(k) if gi is MeshInstance3D else null
				if m2 == null:
					m2 = mesh.surface_get_material(k)
				if m2:
					to[m2.get_instance_id()] = m2
	for c in n.get_children():
		_collect_mats(c, mats, inst)


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_viewport().scaling_3d_scale = 1.0
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	if ready_done and not tour and not Game.autotest and fps_hist.size() > 40:
		# (Dec 27: as it was while you walked about. In the jerky moment of a take-off everything goes down at once,
		# and the next landing began with half of the grass)
		var was := usual if usual.size() == 4 else [render_scale, world.detail_k, pace_30, aa]
		Gfx.remember(pid, was[0], was[1], was[2], was[3])
		print("PERF left %s: resolution %.2f of the screen, edges %dx, detail %.2f, %s, graphics chip %.1f ms" % [pid, _applied_scale, [1, 2, 4][aa], world.detail_k, "an even 30" if pace_30 else "60", gpu_ms])
	get_viewport().disable_3d = false
	Engine.max_fps = 0
	if ready_done and is_instance_valid(capsule) and not leaving and not tour:
		_save_state()


## Capsule (and the explorer, if on foot) and the time of day are saved per planet
func _save_state() -> void:
	var on_foot := mode == "foot" or mode == "getting_out"
	Game.dev_state(pid)["time"] = world.phase
	Game.set_explore_pos(pid, capsule.position, capsule.heading, on_foot, explorer.position, explorer.heading)


## Back where the capsule (and you) were last time, or flying down to the landing place
func _place_capsule() -> void:
	# (Dec 24) you always come down in the capsule, and see it from the cockpit; it stands at the
	# landing place (it does not fly around)
	var d := world.landing_dir
	var fwd := SphereTerrain.surface_basis(d, 0.0).z
	capsule.controls = false
	capsule.place(d * (world.floor_radius(d) + Pilot.DESCENT_FROM), fwd)
	if tour:
		capsule.place(d * (world.floor_radius(d) + Capsule.HOVER - 0.2), fwd)
		capsule.landed = true
	elif loader and not loader.film.is_empty():
		# (Dec 24) the landing itself is a film: the capsule already stands there
		capsule.place(d * (world.floor_radius(d) + Capsule.HOVER - 0.2), fwd)
		capsule.landed = true
		pilot.start_landed()
	else:
		arriving = 999.0
		pilot.start_descent()


# ================================================================== capsule <-> on foot
## Only one of the two can be controlled at a time
func _set_mode(m: String) -> void:
	mode = m
	var walking := m == "foot"
	var flying := m == "capsule"
	explorer.visible = m == "foot" or m == "getting_out"
	var cap_ok := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or test_input
	explorer.controls = walking and cap_ok and window == null and quests == null
	capsule.controls = false
	world.player = explorer if (walking or m == "getting_out") else capsule
	if is_instance_valid(fx_holder):
		fx_holder.reparent(explorer if world.player == explorer else capsule, false)


func _get_out() -> void:
	pilot.get_out()


func _get_in() -> void:
	pilot.board()


## Rain, snow and dust fall around you - but not through the cabin while you sit in it
func fx_near(inside: bool) -> void:
	for k: String in fx:
		var p: CPUParticles3D = fx[k][0]
		var m := p.material_override as BaseMaterial3D
		if m == null and p.mesh != null and p.mesh.get_surface_count() > 0:
			m = p.mesh.surface_get_material(0) as BaseMaterial3D
		if m == null:
			continue
		# (always the same kind of material, only the distances change: nothing new to prepare)
		m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		m.distance_fade_min_distance = 1.3 if inside else 0.0
		m.distance_fade_max_distance = 2.4 if inside else 0.05


# ================================================================== sound
func _load_loop(path: String) -> AudioStream:
	return Snd.loop(path.get_file().get_basename())


## The sounds that belong to this planet (loaded in the background while it is built)
func _sound_names() -> Array:
	var out := ["thud", "land", "jump", "splash", "swim", "hoof", "impact", "clank", "click", "chirp", "crash", "thunder", "thunder_far", "call_s", "call_m", "call_l", "grunt", "growl", "roar", "snarl", "step_stone", "step_metal", "step_wet"]
	out.append(str(STEP_ON.get(pid, "step_stone")))
	if pid in ["verdis", "aquora", "mycelia"]:
		out.append("step_grass")
	if pid == "glacia":
		out.append("icecrack")
	return out


func _sounds() -> void:
	world.ears = Ears.new()
	world.add_child(world.ears)
	world.ears.setup(self)
	var eng := Snd.loop("engine")
	if eng:
		engine_sound = AudioStreamPlayer.new()
		engine_sound.stream = eng
		engine_sound.volume_db = -20.0
		add_child(engine_sound)
		engine_sound.play()
	rain_sound = _weather_loop("rain")
	wind_sound = _weather_loop("wind")


func _weather_loop(f: String) -> AudioStreamPlayer:
	var st := Snd.loop(f)
	if st == null:
		return null
	var a := AudioStreamPlayer.new()
	a.stream = st
	a.volume_db = -60.0
	a.bus = "Ambient"
	add_child(a)
	a.play()
	return a


# ================================================================== interface
func _build_hud() -> void:
	markers = Control.new()
	markers.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	markers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	markers.draw.connect(_draw_markers)
	add_child(markers)
	if biome.has("heat_haze"):
		var haze := ColorRect.new()
		haze.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		haze.mouse_filter = Control.MOUSE_FILTER_IGNORE
		haze.material = ExploreShaders.material("haze", {"strength": float(biome["heat_haze"])})
		haze_rect = haze
		add_child(haze)
		move_child(haze, 0)

	# (Dec 23) A clean screen: the world comes first. What is always there: the compass and a quiet
	# tool bar. Everything else shows up when it matters and leaves again - the planet's name when
	# you land, the next step when it changes, money when you get some, health when you are hurt
	# (your suit shows it too: the light on the backpack), the words for a tool when you pick it.
	name_card = VBoxContainer.new()
	name_card.position = Vector2(0, 170)
	name_card.size = Vector2(1280, 120)
	name_card.add_theme_constant_override("separation", -4)
	name_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_card.modulate.a = 0.0
	add_child(name_card)
	var name_l := UI.label(str(pl["name"]).to_upper(), 58, UI.TEXT)
	name_l.add_theme_font_override("font", UI.bold_font())
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_shadow(name_l, 3)
	name_card.add_child(name_l)
	var g := float(biome["gravity"]) / 9.8
	var sub := UI.label("%s   ·   %s   ·   gravity %.1f g" % [pl["kind"], biome["temp"], g], 18, UI.TEXT)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_shadow(sub, 2)
	name_card.add_child(sub)
	found_label = UI.label("", 14, UI.GOLD)
	found_label.visible = false
	add_child(found_label)
	# the next step, top left
	step_box = VBoxContainer.new()
	step_box.position = Vector2(26, 18)
	step_box.add_theme_constant_override("separation", -2)
	step_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(step_box)
	var cap := UI.caption("Next step", UI.GOLD)
	_shadow(cap, 1)
	step_box.add_child(cap)
	step_label = UI.label("", 15, UI.TEXT)
	step_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	step_label.custom_minimum_size = Vector2(270, 0)
	_shadow(step_label, 1)
	step_box.add_child(step_label)
	# (Dec 21) the compass strip, top centre: where everything is, at a glance
	compass = Control.new()
	compass.position = Vector2(640 - 270, 10)
	compass.size = Vector2(540, 46)
	compass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	compass.draw.connect(_draw_compass)
	add_child(compass)
	hp_bar = Control.new()
	hp_bar.position = Vector2(640 - 130, 606)
	hp_bar.size = Vector2(260, 6)
	hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_bar.modulate.a = 0.0
	hp_bar.draw.connect(func():
		var c0 := UI.RED.lerp(UI.GREEN, clampf(hp / 70.0, 0.0, 1.0))
		hp_bar.draw_style_box(UI.style(Color(0, 0, 0, 0.55), Color.TRANSPARENT, 3, 0), Rect2(Vector2(-2, -2), hp_bar.size + Vector2(4, 4)))
		hp_bar.draw_style_box(UI.style(c0, Color.TRANSPARENT, 3, 0), Rect2(Vector2.ZERO, Vector2(maxf(hp_bar.size.x * hp / 100.0, 6.0), hp_bar.size.y))))
	add_child(hp_bar)
	hurt_flash = ColorRect.new()
	hurt_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hurt_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hurt_flash.color = Color(0.8, 0.0, 0.0, 0.0)
	add_child(hurt_flash)

	var row: Array = UI.currency_row(20.0, 17)
	money_box = row[0]
	add_child(money_box)
	UI.pin_top_right(money_box, 26.0, 18.0)
	coin_label = row[1]
	gem_label = row[2]
	shard_label = row[3]

	# one quiet line, bottom right: what you are doing, time of day, weather
	flight_label = UI.label("", 13, Color(UI.TEXT, 0.72))
	flight_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	flight_label.position = Vector2(780, 690)
	flight_label.size = Vector2(400, 20)
	_shadow(flight_label)
	add_child(flight_label)
	var keys := UI.label("", 13, Color(UI.TEXT, 0.72))
	keys.name = "Keys"
	keys.position = Vector2(26, 690)
	_shadow(keys)
	add_child(keys)

	toolbar = Control.new()
	toolbar.position = Vector2(640 - TOOLS.size() * TOOL_W * 0.5, 640)
	toolbar.size = Vector2(TOOLS.size() * TOOL_W, TOOL_W)
	toolbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toolbar.draw.connect(_draw_toolbar)
	add_child(toolbar)
	tool_label = UI.label("", 15, UI.TEXT)
	tool_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tool_label.position = Vector2(240, 578)
	tool_label.size = Vector2(800, 24)
	_shadow(tool_label)
	add_child(tool_label)
	_select_tool(tool_i)
	tool_t = 0.0

	# what you can do right now: key caps with words, drawn (see _draw_prompt)
	prompt_label = UI.label("", 18, UI.TEXT)
	prompt_label.visible = false
	add_child(prompt_label)
	prompt_view = Control.new()
	prompt_view.position = Vector2(640, 520)
	prompt_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_view.draw.connect(_draw_prompt)
	add_child(prompt_view)

	toast = UI.label("", 19, UI.GOLD)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.position = Vector2(340, 120)
	toast.size = Vector2(600, 30)
	toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast.modulate.a = 0.0
	_shadow(toast)
	add_child(toast)

	inspect_panel = UI.panel(Color(pl["accent"]).lerp(UI.CYAN, 0.4))
	inspect_panel.position = Vector2(900, 120)
	inspect_panel.custom_minimum_size = Vector2(360, 0)
	inspect_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inspect_panel.visible = false
	add_child(inspect_panel)
	inspect_label = UI.wrap_label("", 14, UI.TEXT, 330)
	inspect_panel.add_child(inspect_label)

	fade = ColorRect.new()
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade)
	fade_text = UI.label("", 30, UI.TEXT)
	fade_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fade_text.position = Vector2(240, 340)
	fade_text.size = Vector2(800, 40)
	add_child(fade_text)


func _shadow(l: Label, off := 1) -> void:
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("shadow_offset_x", off)
	l.add_theme_constant_override("shadow_offset_y", off)


func _refresh() -> void:
	gem_label.text = str(Game.gems)
	shard_label.text = Game.shards_text()
	coin_label.text = str(Game.coins)
	var keys: Array = []
	for id: String in world.species_ids:
		keys.append("animal:" + id)
	for o in world.objects:
		keys.append(o.key)
	var n := 0
	for k in keys:
		if Game.is_found(pid, k):
			n += 1
	found_label.text = "Discovered %d / %d" % [n, keys.size()]


func show_toast(text: String, col := UI.GOLD) -> void:
	toast.text = text
	toast.add_theme_color_override("font_color", col)
	toast.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(2.5)
	tw.tween_property(toast, "modulate:a", 0.0, 0.8)


## Points of interest: [position, text, colour]
func _pois() -> Array:
	var out: Array = []
	# (the shard mine has its own locator, see _draw_mine_locator)
	for o: FieldObject in world.objects:
		var found := Game.is_found(pid, o.key)
		out.append([o.position, o.title if found else "Something unusual  ?", UI.CYAN if found else Color("#c48bff")])
	for h: Array in world.habitats:
		out.append([h[0], "%s habitat" % h[1], Color("#7dffb0")])
	return out


func _draw_markers() -> void:
	if leaving or (pilot and pilot.inside and pilot.phase != "ground"):
		return                       # (in flight nothing on the ground is worth an arrow)
	if window != null or quests != null:
		return
	if nav_on and not nav_targets.is_empty():
		_draw_navigator()
	if pilot.inside and pilot.phase == "ground" and pilot.seq == "":
		var hot := pilot.ck.hot >= 0
		markers.draw_circle(Vector2(640, 360), 2.5, UI.GOLD if hot else Color(1, 1, 1, 0.7))
		if hot:
			markers.draw_arc(Vector2(640, 360), 12.0 + sin(t * 5.0) * 1.5, 0, TAU, 32, Color(UI.GOLD, 0.9), 2.0, true)
	_draw_mine_locator()
	if mode == "foot":
		_draw_locator()
		markers.draw_circle(Vector2(640, 360), 2.5, Color(1, 1, 1, 0.8) if target == null else UI.GOLD)
		_draw_catch()
		if zoom_k > 0.15:                       # (the sights of the visor)
			var za := smoothstep(0.15, 1.0, zoom_k)
			for i in 4:
				var zd := Vector2.from_angle(i * PI * 0.5)
				markers.draw_line(Vector2(640, 360) + zd * lerpf(52.0, 30.0, za), Vector2(640, 360) + zd * lerpf(70.0, 46.0, za), Color(1, 1, 1, 0.55 * za), 1.5, true)
			markers.draw_string(UI.font(), Vector2(690, 366), "%.1f x" % explorer.zoom, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.7 * za))
		if target or can_enter:
			markers.draw_arc(Vector2(640, 360), 11.0 + sin(t * 5.0) * 1.5, 0, TAU, 32, Color(UI.GOLD, 0.9), 2.0, true)
	var font := UI.font()
	var cp := cam.global_position
	for poi: Array in _pois():
		var p: Vector3 = poi[0]
		var dist := cp.distance_to(p)
		if dist > 420.0 or dist < 6.0 or cam.is_position_behind(p):
			continue
		if _hidden_by_planet(cp, p):
			continue
		var sp := cam.unproject_position(p + p.normalized() * 3.0)
		# the interface is drawn at 1280 x 720; the 3D view may be bigger
		sp *= Vector2(1280, 720) / get_viewport().get_visible_rect().size
		var col: Color = poi[2]
		var a := clampf(1.3 - dist / 420.0, 0.35, 1.0)
		var pts := PackedVector2Array([sp + Vector2(0, -9), sp + Vector2(7, 0), sp + Vector2(0, 9), sp + Vector2(-7, 0), sp + Vector2(0, -9)])
		markers.draw_polyline(pts, Color(col, a), 2.0, true)
		markers.draw_circle(sp, 2.5, Color(col, a))
		var txt := "%s   %d m" % [poi[1], int(dist)]
		var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		markers.draw_string(font, sp + Vector2(-w / 2 + 1, -15), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0, 0, 0, 0.8 * a))
		markers.draw_string(font, sp + Vector2(-w / 2, -16), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(col.lerp(Color.WHITE, 0.4), a))



## Corner brackets around the animal you aim at, and the dot to throw at: ahead of it when it
## moves. When dot and crosshair meet, the ring closes - throw!
func _draw_catch() -> void:
	var k := Vector2(1280, 720) / get_viewport().get_visible_rect().size
	if orbs != null and orbs.aim != null and is_instance_valid(orbs.aim):
		var w := orbs.aim
		var c := Orbs.mid_of(w)
		if not cam.is_position_behind(c):
			var p := cam.unproject_position(c) * k
			var r := clampf((cam.unproject_position(c + cam.global_basis.x * maxf(w.size * 0.75, 0.2)) * k - p).length(), 9.0, 150.0) + 3.0 + sin(t * 4.0) * 1.5
			var col := Color(orbs.tint, 0.95).lerp(UI.GOLD, orbs.lock)
			for sx: float in [-1.0, 1.0]:
				for sy: float in [-1.0, 1.0]:
					var q := p + Vector2(sx, sy) * r
					var l := clampf(r * 0.35, 5.0, 22.0)
					for d: Vector2 in [Vector2(-sx * l, 0), Vector2(0, -sy * l)]:
						markers.draw_line(q, q + d, Color(0, 0, 0, 0.35), 4.0, true)
						markers.draw_line(q, q + d, col, 2.0, true)
			if orbs.lead != Vector3.ZERO and not cam.is_position_behind(orbs.lead):
				var lp := cam.unproject_position(orbs.lead) * k
				if lp.distance_to(p) > 5.0:
					markers.draw_line(p, lp, Color(col, 0.35), 1.2, true)
				markers.draw_circle(lp, 4.5, Color(0, 0, 0, 0.4))
				markers.draw_circle(lp, 3.2, col)
			# one small ring for every orb it takes; the cracked ones are filled
			var need := Nature.orbs_needed(w.species_id)
			if need > 1:
				var had := w.cracks if t - w.crack_at < Orbs.BREAK_TIME else 0
				for i in need:
					var rp := p + Vector2((i - (need - 1) * 0.5) * 15.0, r + 14.0)
					markers.draw_circle(rp, 5.5, Color(0, 0, 0, 0.4))
					if i < had:
						markers.draw_circle(rp, 4.2, UI.GOLD)
					markers.draw_arc(rp, 4.2, 0, TAU, 18, col, 1.6, true)
				markers.draw_arc(Vector2(640, 360), lerpf(17.0, 9.0, orbs.lock), 0, TAU, 32, col, lerpf(1.4, 2.6, orbs.lock), true)
	# an angry animal: a red sign over it, or at the edge of the view when it is behind you
	if _warn_w != null and is_instance_valid(_warn_w) and _warn_w.mad in ["warn", "go"]:
		var c2 := _warn_w.position + _warn_w.position.normalized() * _warn_w.size * 1.5
		var behind := cam.is_position_behind(c2)
		var p2 := cam.unproject_position(c2) * k
		if behind or not Rect2(60, 80, 1160, 560).has_point(p2):
			var loc := cam.global_transform.affine_inverse() * c2
			var dir := Vector2(loc.x, -loc.y * 0.4 + 0.2)
			if behind:
				dir.y = absf(dir.y) + 0.5
			dir = dir.normalized()
			p2 = Vector2(640, 360) + dir * minf(560.0 / maxf(absf(dir.x), 0.01), 250.0 / maxf(absf(dir.y), 0.01))
		var pu := 0.5 + 0.5 * sin(t * 16.0)
		var red := Color(1.0, 0.25, 0.15, 0.95)
		var tri := PackedVector2Array([p2 + Vector2(0, -20 - pu * 3.0), p2 + Vector2(20, 14), p2 + Vector2(-20, 14)])
		markers.draw_colored_polygon(tri, Color(0.12, 0.01, 0.0, 0.75))
		markers.draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), red, 2.6, true)
		markers.draw_string(UI.bold_font(), p2 + Vector2(-5, 9), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, red)


## Capsule locator (on foot): a marker above the capsule when you can see it, otherwise an arrow
## at the edge of the screen pointing the way along the planet's surface, always with the distance.
func _draw_locator() -> void:
	var col := UI.CYAN.lightened(0.15)
	var font := UI.font()
	var cp := capsule.position + capsule.up() * 1.6
	var e := cam.global_position
	var walk := int(explorer.position.angle_to(capsule.position) * world.radius)
	if walk < 8:
		return               # (you are standing in front of it)
	var label := "Capsule  %d m" % walk
	var on_screen := false
	var sp := Vector2.ZERO
	if not cam.is_position_behind(cp) and not _hidden_by_planet(e, cp):
		sp = cam.unproject_position(cp) * Vector2(1280, 720) / get_viewport().get_visible_rect().size
		on_screen = Rect2(30, 84, 1220, 606).has_point(sp)          # (above that is the compass)
	if on_screen:
		var pulse := 1.0 + sin(t * 4.0) * 0.12
		var pts := PackedVector2Array([sp + Vector2(0, -12) * pulse, sp + Vector2(10, 0) * pulse, sp + Vector2(0, 12) * pulse, sp + Vector2(-10, 0) * pulse, sp + Vector2(0, -12) * pulse])
		markers.draw_polyline(pts, col, 2.5, true)
		markers.draw_circle(sp, 3.0, col)
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		markers.draw_string(font, sp + Vector2(-w / 2 + 1, -19), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0, 0, 0, 0.8))
		markers.draw_string(font, sp + Vector2(-w / 2, -20), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)
		return
	# (Dec 23: out of view it is on the compass - the arrows at the screen edge are gone)


## Shard mine locator (on foot and in the capsule, whenever this planet has your mine): a marker
## above the mine when you can see it, otherwise an arrow at the screen edge pointing the way,
## with the distance along the surface. (Not drawn twice when the navigator already points there.)
func _draw_mine_locator() -> void:
	if world.sites.is_empty() or arriving > 0.0:
		return
	if not is_instance_valid(world.sites[0]):
		return
	var s: BuildSite = world.sites[0]
	if s.building().is_empty():
		return
	if nav_on and not nav_targets.is_empty() and str(nav_targets[nav_i % nav_targets.size()]["name"]) == "Your shard mine":
		return
	var b := s.building()
	var col := UI.SHARD
	var font := UI.font()
	var mp := s.global_position + s.global_position.normalized() * 6.0
	var me := world.player_pos()
	var e := cam.global_position
	var dist := int(me.normalized().angle_to(mp.normalized()) * world.radius)
	var state := ""
	if bool(b.get("damaged", false)):
		state = "  (WRECKED)"
		col = UI.RED
	elif Game.mine_stock(pid) >= Game.mine_cap(planet_n):
		state = "  (FULL)"
	var label := "SHARD MINE  %d m%s" % [dist, state]
	if dist < 8:
		return
	if not cam.is_position_behind(mp) and not _hidden_by_planet(e, mp):
		var sp := cam.unproject_position(mp) * Vector2(1280, 720) / get_viewport().get_visible_rect().size
		if Rect2(30, 84, 1220, 606).has_point(sp):
			var pts := PackedVector2Array([sp + Vector2(0, -11), sp + Vector2(9, 0), sp + Vector2(0, 11), sp + Vector2(-9, 0), sp + Vector2(0, -11)])
			markers.draw_polyline(pts, col, 2.5, true)
			markers.draw_circle(sp, 3.0, col)
			var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
			markers.draw_string(font, sp + Vector2(-w / 2 + 1, -18), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0, 0, 0, 0.8))
			markers.draw_string(font, sp + Vector2(-w / 2, -19), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)
			return
	# off screen: an arrow at the edge, in the direction along the ground (seen from the camera)
	var u := me.normalized()
	var fwd := -cam.global_transform.basis.z
	fwd -= u * fwd.dot(u)
	if fwd.length() < 0.01:
		fwd = cam.global_transform.basis.y
	fwd = fwd.normalized()
	var v := mp - me
	v -= u * v.dot(u)
	if v.length() < 0.01:
		return
	var ang := fwd.signed_angle_to(v.normalized(), u)
	var dir := Vector2(-sin(ang), -cos(ang))
	var c := Vector2(640, 360)
	var edge := c + Vector2(dir.x * 540.0, dir.y * 270.0)
	var tip := edge + dir * 16.0
	var side := Vector2(-dir.y, dir.x)
	markers.draw_colored_polygon(PackedVector2Array([tip, edge - dir * 4.0 + side * 11.0, edge - dir * 4.0 - side * 11.0]), Color(col, 0.9))
	Art.draw_icon(markers, "shard", edge - dir * 26.0, 9.0, Color.WHITE)
	var w2 := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var lp := edge - dir * 54.0 - Vector2(w2 / 2, -5)
	markers.draw_string(font, lp + Vector2(1, 1), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0, 0, 0, 0.8))
	markers.draw_string(font, lp, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)


## A marker over a point when it is on screen, else an arrow at the screen edge, with the distance
func _draw_pointer(mp: Vector3, what: String, col: Color) -> void:
	if arriving > 0.0:
		return
	var font := UI.font()
	var me := world.player_pos()
	var dist := int(me.normalized().angle_to(mp.normalized()) * world.radius)
	if dist < 3:
		return
	var label := "%s  %d m" % [what, dist]
	if not cam.is_position_behind(mp) and not _hidden_by_planet(cam.global_position, mp):
		var sp := cam.unproject_position(mp) * Vector2(1280, 720) / get_viewport().get_visible_rect().size
		if Rect2(30, 30, 1220, 660).has_point(sp):
			markers.draw_polyline(PackedVector2Array([sp + Vector2(0, -11), sp + Vector2(9, 0), sp + Vector2(0, 11), sp + Vector2(-9, 0), sp + Vector2(0, -11)]), col, 2.5, true)
			var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
			markers.draw_string(font, sp + Vector2(-w / 2 + 1, -18), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0, 0, 0, 0.8))
			markers.draw_string(font, sp + Vector2(-w / 2, -19), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)
			return
	var u := me.normalized()
	var fwd := -cam.global_transform.basis.z
	fwd -= u * fwd.dot(u)
	if fwd.length() < 0.01:
		fwd = cam.global_transform.basis.y
	fwd = fwd.normalized()
	var v := mp - me
	v -= u * v.dot(u)
	if v.length() < 0.01:
		return
	var ang := fwd.signed_angle_to(v.normalized(), u)
	var dir := Vector2(-sin(ang), -cos(ang))
	var edge := Vector2(640, 360) + Vector2(dir.x * 540.0, dir.y * 270.0)
	var side := Vector2(-dir.y, dir.x)
	markers.draw_colored_polygon(PackedVector2Array([edge + dir * 16.0, edge - dir * 4.0 + side * 11.0, edge - dir * 4.0 - side * 11.0]), Color(col, 0.9))
	var w2 := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var lp := edge - dir * 40.0 - Vector2(w2 / 2, -5)
	markers.draw_string(font, lp + Vector2(1, 1), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0, 0, 0, 0.8))
	markers.draw_string(font, lp, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)


# ================================================================== objective navigator
## Places worth finding: the Mycelia valley, unusual objects (incl. the Umbra outpost),
## construction sites (quests), the nearest unknown animal species. N = next target, B = on / off.
func _nav_build() -> void:
	nav_targets.clear()
	if world.terrain.has_valley:
		var c := world.terrain.valley_dir(world.terrain.valley_center(0.0), 0.0)
		nav_targets.append({"name": "Mushroom valley", "pos": world.ground_point(c), "kind": "landmark", "col": Color("#e07d95")})
	if world.terrain.rain_r > 0.0:
		# the dense rainforest of Verdis: the navigator points to its middle
		nav_targets.insert(0, {"name": "Rainforest", "pos": world.ground_point(world.terrain.rain_c), "kind": "landmark", "col": Color("#6fbe6f")})
	for o: FieldObject in world.objects:
		var found := Game.is_found(pid, o.key)
		nav_targets.append({"name": o.title if found else "Something unusual", "pos": o.position, "kind": "object", "col": Color("#c48bff")})
	for s2: BuildSite in world.sites:
		nav_targets.insert(0, {"name": "Your shard mine", "pos": s2.position, "kind": "quest", "col": UI.SHARD})
	if crate != null and is_instance_valid(crate) and not crate_held:
		nav_targets.insert(0, {"name": "Mine crate", "pos": crate.global_position, "kind": "quest", "col": UI.GOLD})
	nav_targets.append({"name": "Nearest unknown animal", "pos": Vector3.ZERO, "kind": "animal", "col": Color("#7dffb0")})
	var rp := world.terrain.refuge_point()
	if rp != Vector3.ZERO:
		nav_targets.insert(0, {"name": "Shelter (%s)" % str(Disasters.info(pid, 0)[2]), "pos": rp, "kind": "landmark", "col": Color("#ea9949")})


## The nearest group of a species you have not discovered yet (updated every second)
func _nav_animal() -> Vector3:
	var me := world.player_pos()
	var best := Vector3.ZERO
	var bd := INF
	for g: Dictionary in world.population:
		if Game.is_found(pid, "animal:" + str(g["id"])):
			continue
		var h: Vector3 = g["home"]
		var dd := h.distance_squared_to(me)
		if dd < bd:
			bd = dd
			best = h
	return best


func _nav_cycle(step: int) -> void:
	if nav_targets.is_empty():
		_nav_build()
	if not nav_on:
		nav_on = true
	else:
		nav_i = (nav_i + step + nav_targets.size()) % nav_targets.size()
	var tg: Dictionary = nav_targets[nav_i]
	show_toast("Navigator: %s   (N next · B off)" % tg["name"], tg["col"])


## Arrow at the screen edge (or a marker on the target), with the distance along the surface
## (great circle on the round planet, from wherever you are - walking, swimming or flying)
func _draw_navigator() -> void:
	var tg: Dictionary = nav_targets[nav_i % nav_targets.size()]
	var p: Vector3 = tg["pos"]
	if str(tg["kind"]) == "animal":
		nav_t -= get_process_delta_time()
		if nav_t <= 0.0 or not tg.has("cached"):
			nav_t = 1.0
			tg["cached"] = _nav_animal()
		p = tg["cached"]
		if p == Vector3.ZERO:
			return
	var col: Color = tg["col"]
	var me := world.player_pos()
	var dist := int(me.normalized().angle_to(p.normalized()) * world.radius)
	var label := "%s  %d m" % [str(tg["name"]), dist]
	var font := UI.font()
	var mark := p + p.normalized() * 2.0
	var e := cam.global_position
	if not cam.is_position_behind(mark) and not _hidden_by_planet(e, mark):
		var sp := cam.unproject_position(mark) * Vector2(1280, 720) / get_viewport().get_visible_rect().size
		if Rect2(30, 30, 1220, 660).has_point(sp):
			var pulse := 1.0 + sin(t * 3.0) * 0.15
			markers.draw_colored_polygon(PackedVector2Array([sp + Vector2(-9, -16) * pulse, sp + Vector2(9, -16) * pulse, sp]), Color(col, 0.9))
			markers.draw_arc(sp + Vector2(0, -22), 6.0, 0, TAU, 16, col, 2.0, true)
			var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
			markers.draw_string(font, sp + Vector2(-w / 2 + 1, -33), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0, 0, 0, 0.8))
			markers.draw_string(font, sp + Vector2(-w / 2, -34), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)
			return
	# (Dec 23: out of view it is on the compass)


## True if the planet is between the camera and p
func _hidden_by_planet(o: Vector3, p: Vector3) -> bool:
	var d := (p - o)
	var seg := d.length()
	d /= seg
	var r := world.radius - 2.0
	var b := o.dot(d)
	var c := o.dot(o) - r * r
	var h := b * b - c
	if h < 0.0:
		return false
	var t0 := -b - sqrt(h)
	return t0 > 0.0 and t0 < seg - 4.0


# ================================================================== input
## Mouse states (one rule for the whole planet view):
##   flying / walking / swimming, also while a planet is being prepared or handed over
##                         -> mouse captured, mouse-look and controls on
##   a window, the quest list, the pause / exit menu, leaving for the ship, the photo tour,
##   the game window not focused                -> mouse free (cursor visible)
## Nothing else may change the mouse: loading, rendering and planet hand-overs never do.
## Every frame the screen checks the rule and restores capture if it was lost.
func _capture(on: bool) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE
	capsule.controls = false            # (the capsule does not fly any more: it stays where it landed)
	explorer.controls = on and mode == "foot"


func _wants_mouse_free() -> bool:
	return window != null or quests != null or (guide != null and is_instance_valid(guide)) or (lab != null and is_instance_valid(lab)) or leaving or tour or get_tree().paused \
		or not get_window().has_focus()


## Called every frame: brings back mouse capture (and the controls) if anything lost it
func _keep_input_state() -> void:
	if _wants_mouse_free():
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_capture(true)
	elif mode == "foot" and not explorer.controls:
		explorer.controls = true


## (Dec 26) ZOOM, like the sights in a shooter: hold the right mouse button or L; a short tap on L keeps
## it on until the next tap. The wheel sets how strong it is. From outside the view glides into your
## helmet for as long as you look.
const ZOOM_TAP := 0.22
var zoom_k := 0.0                # 0 = normal view .. 1 = zoomed in
var zoom_x := 3.0                # how many times larger
var zoom_lock := false
var _zoom_t := 0.0
var _zoom_was := false


func zooming() -> bool:
	return mode == "foot" and window == null and quests == null and not leaving and not cine_on and held == null and not crate_held \
		and (zoom_lock or Input.is_physical_key_pressed(KEY_L) or (Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED))


func _zoom(delta: float) -> void:
	var l := Input.is_physical_key_pressed(KEY_L) and window == null and quests == null
	if l and not _zoom_was:
		_zoom_t = 0.0
		if zoom_lock:
			zoom_lock = false
			_zoom_t = 9.0
	elif l:
		_zoom_t += delta
	elif _zoom_was and _zoom_t < ZOOM_TAP and mode == "foot":
		zoom_lock = true
	_zoom_was = l
	if mode != "foot" or window != null or held != null:
		zoom_lock = false
	var on := zooming()
	if on and zoom_k <= 0.0:
		world.play_sfx("click", 0.25)
	zoom_k = move_toward(zoom_k, 1.0 if on else 0.0, delta * 5.5)
	explorer.zoom = lerpf(1.0, zoom_x, smoothstep(0.0, 1.0, zoom_k))


func _notification(what: int) -> void:
	# the pause menu (Esc / Shift+Tab) needs the mouse
	if what == NOTIFICATION_PAUSED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif what == NOTIFICATION_UNPAUSED and window == null and quests == null and not leaving and not tour:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Mouse / touchpad movement is read here, before the interface can swallow it
func _input(event: InputEvent) -> void:
	if tour or not ready_done or loader != null:
		return
	var mm := event as InputEventMouseMotion
	if leaving and not (mm and pilot.inside):
		return
	if mm and held and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		# turn the animal in your hands to look at it from all sides
		hold_yaw += mm.relative.x * 0.01
		hold_pitch = clampf(hold_pitch + mm.relative.y * 0.01, -1.4, 1.4)
		get_viewport().set_input_as_handled()
		return
	var wheel := event as InputEventMouseButton
	if wheel and held and wheel.pressed and (wheel.button_index == MOUSE_BUTTON_WHEEL_UP or wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		hold_yaw += 0.3 if wheel.button_index == MOUSE_BUTTON_WHEEL_UP else -0.3
		get_viewport().set_input_as_handled()
		return
	if mm and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and window == null and quests == null:
		if mode == "foot":
			explorer.look(mm.relative)
		elif mode == "capsule":
			pilot.turn(mm.relative)
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if leaving and event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).physical_keycode in [KEY_SPACE, KEY_ENTER, KEY_1, KEY_K]:
		pilot.skip()
	if leaving or (tour and not test_input) or not ready_done or loader != null:
		return
	if guide != null and is_instance_valid(guide):
		return
	var mb := event as InputEventMouseButton
	if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and window == null and quests == null:
		_capture(true)
		return
	if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and mode == "capsule":
		pilot.press()
		return
	# the tool bar: left click uses the chosen tool, the wheel chooses one
	if mb and mb.pressed and mode == "foot" and window == null and quests == null:
		if mb.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_use_tool()
			return
		if zoom_k > 0.0 and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			zoom_x = clampf(zoom_x * (1.25 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 0.8), 1.5, 8.0)
			return
		if not held and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			_select_tool((tool_i + (1 if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1) + TOOLS.size()) % TOOLS.size())
			return
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	# (Dec 26) K is the same key as 1: your right hand can do everything without leaving the mouse side
	var one := k.physical_keycode == KEY_K
	if mode != "foot" and (one or (k.physical_keycode >= KEY_0 and k.physical_keycode <= KEY_9)):
		if (one or k.physical_keycode == KEY_1) and mode == "capsule":
			pilot.press()
		return
	if one and window == null and quests == null:
		_select_tool(0)
		_use_tool()
		return
	if ((k.physical_keycode >= KEY_1 and k.physical_keycode <= KEY_9) or k.physical_keycode == KEY_0) and window == null and quests == null:
		var ti := 9 if k.physical_keycode == KEY_0 else int(k.physical_keycode - KEY_1)
		if ti < TOOLS.size():
			# (Dec 18) a number key does it right away (and shows which tool it was)
			_select_tool(ti)
			if mode == "foot":
				_use_tool()
		return
	match k.physical_keycode:
		KEY_E:
			if window != null:
				close_window()
			elif quests != null:
				pass
			elif mode == "capsule":
				pilot.press()
			elif mode == "foot":
				if (held or crate_held) and explorer.position.distance_to(capsule.position) < ENTER_REACH + 1.0:
					_board_load()
				elif target is Wildlife and not held:
					scanner.scan()
				elif riding == null:
					_use_hand()
		KEY_Q:
			if mode == "foot" and window == null and quests == null:
				if riding and riding.water_mount() and world.swim_depth(riding.position) > Explorer.WADE_MAX:
					show_toast("Too deep to get off here - ride to the shore first.", UI.ORANGE)
				elif riding:
					_dismount()
				elif target is Wildlife:
					var tw := target as Wildlife
					if tw.rideable():
						_mount(tw)
					else:
						show_toast("The %s is too small to ride - only animals bigger than you." % tw.title, UI.ORANGE)
		KEY_G:
			if mode == "foot" and window == null and quests == null and (riding == null or held != null or crate_held):
				if crate_held:
					_put_crate_down()
				elif held:
					_put_down()
				elif target is MineCrate:
					_pick_crate()
				elif target is Wildlife:
					_pick_up(target as Wildlife)
		KEY_F12:
			_snap("shot")
		KEY_F2:
			auto_scale = not auto_scale
			if not auto_scale:
				_set_scale(1.0)
				pace_30 = false
				probe_t = -1.0
				_set_cap(60)
			show_toast("Automatic render resolution %s" % ("ON (keeps the game smooth)" if auto_scale else "OFF (always full resolution)"), UI.CYAN)
		KEY_F3:
			if perf_label == null:
				perf_label = UI.label("", 15, UI.GREEN)
				perf_label.position = Vector2(12, 150)
				_shadow(perf_label)
				add_child(perf_label)
			else:
				perf_label.visible = not perf_label.visible
		KEY_F1:
			toggle_guide()
		KEY_F4:
			world.set_optimize(not SphereWorld.optimize)
			show_toast("Optimisations %s (test - compare FPS with F3)" % ("ON" if SphereWorld.optimize else "OFF"), UI.CYAN)
		KEY_M:
			if window == null and quests == null and held == null and riding == null:
				open_mine_setup()
		KEY_N:
			_nav_cycle(1)
		KEY_B:
			nav_on = not nav_on
			show_toast("Navigator %s" % ("on" if nav_on else "off"), UI.CYAN)
		KEY_V:
			first_person = not first_person
			show_toast("Camera: %s" % ("first person" if first_person else "third person"), UI.CYAN)
		KEY_F:
			flashlight = {"auto": "on", "on": "off", "off": "auto"}[flashlight]
			show_toast("Flashlight: %s" % {"auto": "automatic (on at night)", "on": "on", "off": "off"}[flashlight], UI.CYAN)
		KEY_R:
			if window == null and quests == null and (mode == "capsule" or (mode == "foot" and explorer.position.distance_to(capsule.position) < 6.0)):
				if mode == "capsule":
					pilot.get_out(open_repair)
				else:
					open_repair()
		KEY_F8:
			world.weather.next_kind()
			show_toast("Weather: %s (test)" % world.weather.current_name(), UI.CYAN)
		KEY_J:
			_toggle_quests()
		KEY_H, KEY_I:
			if window == null and quests == null and held == null and (guide == null or not is_instance_valid(guide)):
				_open_guide()
		KEY_T:
			if window == null and quests == null and mode == "foot":
				if capsule.crashed():
					show_toast("The capsule can't fly - repair it first (R).", UI.ORANGE)
				elif mode == "foot" and explorer.position.distance_to(capsule.position) < ENTER_REACH + 1.5:
					pilot.board()
				else:
					show_toast("Walk back to your capsule first - it waits where you landed (the navigator shows it).", UI.ORANGE)
		KEY_F7:
			# test: let the day pass faster to see sunset, night and sunrise
			world.time_scale = 1.0 if world.time_scale > 1.0 else 40.0
			show_toast("Time runs %s" % ("40x faster" if world.time_scale > 1.0 else "normally"), UI.CYAN)


# ================================================================== every frame
## Screenshots of the game for checking how things look (F12; and on a planet with a sea a few
## automatic ones after arriving): saved to user://screenshots/game/ (newest = *_latest.png)
var _snap_t := 0.0
var _snap_n := 0
func _snap(kind: String) -> void:
	var dir := "user://screenshots/game"
	DirAccess.make_dir_recursive_absolute(dir)
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	if img.get_width() > 1280:
		img.resize(1280, int(1280.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_BILINEAR)
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	img.save_png("%s/%s_%s.png" % [dir, kind, stamp])
	img.save_png("%s/%s_latest.png" % [dir, kind])
	if kind == "shot":
		show_toast("Screenshot saved", UI.CYAN)


func _process(delta: float) -> void:
	Prof.frame()
	if not ready_done:
		return
	# (Dec 27) A sheet over the whole screen that is not to be seen costs the graphics chip as much as one that is
	for sheet: ColorRect in [fade, hurt_flash, water_tint, pilot.veil]:
		if sheet != null:
			sheet.visible = sheet.color.a > 0.002
	var _pt := Time.get_ticks_usec()
	ArtList.pump()
	_screen_frame(delta)
	Prof.add("explore_screen", _pt)


func _screen_frame(delta: float) -> void:
	t += delta
	_hazard_watch(delta)
	_hazard_timer(delta)
	# (no automatic screenshots any more: each one froze the game for half a second - F12 still takes one)
	pilot.update(delta)
	_keep_input_state()
	# (Dec 26: first the animal moves, then the camera - it used to be one picture behind the animal, so
	# that at a gallop or on a wave you looked out of its back)
	_update_ride(delta)
	if pilot.seq == "":
		_update_camera(delta)
	if not leaving:
		world.viewer = cam.global_position
	_keep_dry()
	_update_weather_fx()
	_update_underwater(delta)
	_perf(delta)
	_update_lights(delta)
	_update_held(delta)
	orbs.update(delta)
	_update_crate()
	_clear_view()
	if crate_pending and arriving <= 0.0 and world != null:
		crate_pending = false
		_spawn_crate(false)
		show_toast("The shard mine equipment stands next to your capsule: pick it up (1) and carry it to a good place.", UI.GOLD)
	scanner.update(delta)
	visor.update(delta)
	world.prey_ok = mode == "foot" and riding == null and window == null and not cine_on and not leaving and not sheltering and hp > 0.0 and arriving <= 0.0
	_update_companion(delta)
	_update_step(delta)
	_tsunami_approach(delta)
	# you tried to wade into deep water: say once in a while how to get across
	deep_hint_cd -= delta
	if explorer.too_deep_t > 0.0:
		explorer.too_deep_t -= delta
		if deep_hint_cd <= 0.0 and riding == null:
			deep_hint_cd = 8.0
			show_toast("Too deep to wade. Ride an animal that swims (a capybara or a marsh goose: 3, or whistle: 4) to get across.", UI.ORANGE)
	if shake > 0.0:
		shake = maxf(0.0, shake - delta * 1.8)
		# (Dec 27: it was up to eleven centimetres ten times a second, and that is irritating. Now a slow, small
		# rumble; in the seat of the capsule half of it)
		cam.global_position += Vector3(sin(t * 23.0) * 0.7, sin(t * 19.0), cos(t * 17.0) * 0.7) * minf(shake, 0.6) * (0.03 if mode == "capsule" else 0.06)
	if engine_sound:
		var vol := -26.0 + clampf(capsule.speed() / 30.0, 0.0, 1.0) * 14.0
		if capsule.landed or mode != "capsule":
			vol = -40.0
		engine_sound.volume_db = lerpf(engine_sound.volume_db, vol, delta * 3.0)
		engine_sound.pitch_scale = 0.8 + clampf(capsule.speed() / 40.0, 0.0, 0.8)
	_find_target()
	ExploreShaders.set_capsule(capsule.position if not capsule.crashed() else Vector3(0, -9999, 0))
	var keys := get_node_or_null("Keys") as Label
	var cond := "%s  ·  %s" % [world.time_name(), world.weather.current_name()]
	var hull_txt := ""
	if capsule.crashed():
		hull_txt = "   ·   CRASHED - press R to repair"
	elif capsule.hull() < 100.0:
		hull_txt = "   ·   hull %d%%" % int(capsule.hull())
	if riding:
		flight_label.text = "Riding a %s   ·   %s%s" % [riding.title, cond, hull_txt]
		if keys:
			keys.text = "WASD steer  ·  Shift faster%s  ·  3 get off" % ("  ·  Space up  ·  C down" if riding.flies() else "  ·  Space jump")
	elif mode == "foot":
		var how := "Under water  ·  depth %.1f m" % world.underwater if explorer.underwater() else ("Swimming" if explorer.swimming else ("On the sea floor" if explorer.water_state == "seabed" else "On foot"))
		flight_label.text = "%s   ·   %s%s" % [how, cond, hull_txt]
		if keys:
			if explorer.swimming:
				keys.text = UI.keys("W swim where you look  ·  Space up  ·  Shift down  ·  Ctrl faster")
			elif explorer.water_state == "seabed":
				keys.text = "Space  swim up"
			else:
				keys.text = UI.keys("F1  all keys")
	else:
		flight_label.text = ("Leaving %s" % pl["name"]) if leaving else (("In your capsule   ·   %s%s" % [cond, hull_txt]) if capsule.landed else ("Landing on %s   ·   %d m" % [pl["name"], int(capsule.altitude())]))
		if keys:
			keys.text = ""
	markers.queue_redraw()
	_hud_frame(delta)


## Behind and above the capsule. The distance never depends on speed; it only grows a little
## when flying high inside the air (to see more of the land) and is the same close distance
## in space, so the capsule keeps its size on screen.
func _chase_transform() -> Transform3D:
	var u := capsule.view_up
	var r := capsule.right()
	var look_dir := capsule.heading.rotated(r, capsule.pitch * 0.6)
	var alt := capsule.altitude()
	var k := clampf((alt - 10.0) / 120.0, 0.0, 1.0)
	var dist := lerpf(5.0, 9.5, k)
	var want := capsule.position - look_dir * dist + u * lerpf(1.4, 3.0, k)
	var floor_r := world.floor_radius(want) + 0.8
	if want.length() < floor_r:
		want = want.normalized() * floor_r
	var focus := capsule.position + look_dir * 3.0 + u * 0.6
	return Transform3D(Basis.looking_at(focus - want, u), want)


func _eye_transform() -> Transform3D:
	# (Dec 18: a little behind the eyes, like Minecraft - more of your hand and what you hold
	# is in view, not right in your face)
	# (Dec 24: looking down, the neck bends: the eyes move forward over the chest, so you see your
	# own body - chest unit, belt, legs, boots - and not the inside of your collar)
	# (Dec 27: they are in front of the neck from the start, where real eyes are. 14 cm behind it the chest stood in
	# the lower edge while you looked ahead, and was gone when you looked down at it)
	var low := smoothstep(0.05, 0.7, -explorer.pitch)
	var far_low := smoothstep(0.7, 1.4, -explorer.pitch)
	var e := explorer.eye() + explorer.heading * (lerpf(0.10, 0.13, low) + 0.09 * far_low) + explorer.up() * (0.04 * low + 0.03 * far_low)
	if riding and sea_lean.length() > 0.004:
		# (on a wave you lean with your animal; your head keeps some of it back)
		e = explorer.position + sea_rot * (e - explorer.position)
		return Transform3D(Basis.IDENTITY.slerp(sea_rot, 0.55) * Basis.looking_at(explorer.look_dir(), explorer.up()), e)
	e += _wall_push(e)
	return Transform3D(Basis.looking_at(explorer.look_dir(), explorer.up()), e)


## (Dec 25) With your back or shoulder against a cliff the eyes were inside the rock and you saw
## through the world. They now keep a hand's width away from every wall.
var eye_push := Vector3.ZERO
const WALL_GAP := 0.26

func _wall_push(e: Vector3) -> Vector3:
	var u := e.normalized()
	var want := Vector3.ZERO
	if explorer.swim_k < 0.5:
		var bs := SphereTerrain.surface_basis(u, 0.0)
		var top := e.length() - 0.04
		for round2 in 2:
			var hit := Vector3.ZERO
			for i in 8:
				var a := TAU * i / 8.0
				var dir := bs.x * cos(a) + bs.z * sin(a)
				if world.walk_radius(e + want + dir * WALL_GAP) > top:
					hit -= dir
			if hit == Vector3.ZERO:
				break
			want += hit.normalized() * WALL_GAP * (0.9 if round2 == 0 else 0.6)
	eye_push = eye_push.lerp(want, 0.35)
	if eye_push.length_squared() < 0.000001:
		eye_push = Vector3.ZERO
	return eye_push


## Behind and a little above the explorer, looking where they look. The camera moves closer
## when the ground, a rock or a tree is in the way (no looking through walls).
func _third_transform(delta: float) -> Transform3D:
	var u := explorer.up()
	var ld := explorer.look_dir()
	var pivot := explorer.position + u * lerpf(Explorer.HEIGHT * 0.9, 0.06, explorer.swim_k) + explorer.right() * 0.06
	# low behind the explorer: the land rises above you and the horizon is far away
	var back := (-ld + u * 0.2).normalized()
	var want_d := TP_DIST
	if riding:
		# further back on a big animal, so you see it and yourself
		want_d = TP_DIST + riding.size * 2.4
		back = (-ld + u * 0.35).normalized()
	var allowed := want_d
	for i in range(1, 11):
		var k := float(i) / 10.0
		var q := pivot + back * want_d * k
		var floor_r := world.walk_radius(q) + 0.08
		var blocked := q.length() < floor_r or (world.isles != null and world.isles.solid(q))
		if not blocked:
			for o: Array in world.obstacles_near(q):
				if o.size() > 2 and int(o[2]) >= 2:
					continue
				var c: Vector3 = o[0]
				var dq := q - c
				if dq.length_squared() < 900.0:
					var flat := dq - u * dq.dot(u)
					if flat.length() < float(o[1]) * 0.9 and dq.dot(u) < float(o[1]) * 4.0:
						blocked = true
						break
		if blocked:
			allowed = maxf(0.14, want_d * (k - 0.1))
			break
	# move in quickly when blocked, back out slowly
	tp_dist = lerpf(tp_dist, allowed, minf(1.0, delta * (14.0 if allowed < tp_dist else 3.0)))
	var pos := pivot + back * tp_dist
	var r := pos.length()
	var min_r := world.walk_radius(pos) + 0.05
	if r < min_r:
		pos = pos.normalized() * min_r
	var focus := pivot + ld * 0.9
	return Transform3D(Basis.looking_at(focus - pos, u), pos)


## On foot: third person, first person, or in between while switching (V)
func _foot_transform(delta: float) -> Transform3D:
	_zoom(delta)
	view_k = move_toward(view_k, 1.0 if first_person or zooming() else 0.0, delta * (5.5 if zoom_k > 0.0 else 3.0))
	var k := smoothstep(0.0, 1.0, view_k)
	explorer.set_first_person(k > 0.85)
	if k >= 0.999:
		return _eye_transform()
	var a := _third_transform(delta)
	if k <= 0.001:
		return a
	var b := _eye_transform()
	return Transform3D(a.basis.orthonormalized().slerp(b.basis.orthonormalized(), k), a.origin.lerp(b.origin, k))


## Camera: behind the capsule, at the explorer's eyes, or moving smoothly between the two
var cam_lock := false               # the automatic test places the camera itself
var cam_fixed := Transform3D()
var _base_fov := 70.0


func _update_camera(delta: float, snap := false) -> void:
	if cam_lock:
		cam.global_transform = cam_fixed
		return
	match mode if not (mode == "capsule" and pilot.inside) else "cockpit":
		"cockpit":
			pilot.camera(delta)
		"capsule":
			# the view widens with the boost (feels faster)
			# the view widens only a little with the boost (the capsule keeps its size)
			var bk := clampf((capsule.boost_k - 1.0) / (Capsule.BOOST - 1.0), 0.0, 1.0)
			cam.fov = lerpf(66.0, 72.0, bk)
			var want := _chase_transform()
			var off_want := want.origin - capsule.position
			if snap:
				chase_off = off_want
			else:
				# the camera follows in the capsule's own frame: only the OFFSET to the capsule is
				# smoothed, never its position in the world - so at any speed (1100 m/s boost too)
				# the capsule stays at the same distance and place on the screen
				chase_off = chase_off.lerp(off_want, 1.0 - exp(-delta * 6.0))
				var want_l := off_want.length()
				var l := chase_off.length()
				if l > want_l * 1.15 or l < want_l * 0.7:
					chase_off = chase_off.normalized() * clampf(l, want_l * 0.7, want_l * 1.15)
			var p := capsule.position + chase_off
			var floor_r := (world.terrain.surface_radius(p) if capsule.diving else world.floor_radius(p)) + 0.4
			if p.length() < floor_r:
				p = p.normalized() * floor_r
			var focus := want.origin + (-want.basis.z) * 10.0
			cam.global_transform = Transform3D(Basis.looking_at(focus - p, capsule.view_up), p)
		"foot":
			if cine_on:
				# (Dec 24: slow and calm; and you see your whole self from outside)
				explorer.set_first_person(false)
				cine_ang += delta * cine_speed
				var cu := capsule.up()
				var cp := capsule.position + (capsule.right() * cos(cine_ang) + capsule.heading * sin(cine_ang)) * 5.2 + cu * 2.6
				cam.global_transform = Transform3D(Basis.looking_at(capsule.position + cu * 0.6 - cp, cu), cp)
				return
			cam.global_transform = _foot_transform(delta)
			_base_fov = lerpf(_base_fov, FP_FOV if first_person or zoom_k > 0.0 else 62.0, minf(1.0, delta * 4.0))
			cam.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(_base_fov) * 0.5) / explorer.zoom))
			explorer.suit.fp_update(cam.global_transform, explorer, delta)


## (Dec 26) How far along your view the capsule is (INF: you are looking past it). It hides what is behind
## it: then 1 opens the door and does not throw an orb at an animal on the other side
var cap_aim := INF


## What can be used right now
func _find_target() -> void:
	var best: Interactable = null
	near_unlanded = null
	can_enter = false
	cap_aim = INF
	if mode == "foot" and explorer.position.distance_to(capsule.position) < ENTER_REACH + 1.0:
		cap_aim = capsule.ray_hit(cam.global_position, -cam.global_basis.z)
	# (Dec 18: while you carry something only the animals you can ride are targets - you can get
	# on with an animal in your hand)
	var carrying_k := held != null or crate_held
	if window == null and quests == null and not leaving and (not carrying_k or riding == null):
		var cands: Array = world.animals + world.objects + world.sites
		if carrying_k:
			cands = []
			for a0 in world.animals:
				if is_instance_valid(a0) and a0 != held and (a0 as Wildlife).rideable():
					cands.append(a0)
		# (not the crate you are carrying: it was always right in front of you - the target)
		if crate != null and is_instance_valid(crate) and not crate_held:
			cands.append(crate)
		if mode == "foot":
			# on foot: the closest thing in front of you
			var e := explorer.eye()
			var ld := explorer.look_dir()
			var best_score := 1e9
			for it: Interactable in cands:
				if it is Wildlife and ((it as Wildlife).held or it == riding):
					continue                       # (inside one of your orbs, or you sit on it)
				var to := it.global_position + it.global_position.normalized() * 0.6 - e
				var d := to.length()
				var reach := REACH + (0.6 if it is Wildlife else 0.0) + (1.5 if it is BuildSite else 0.0) - (0.6 if it is MineCrate else 0.0)
				if d > reach or (cap_aim < INF and cap_aim < e.distance_to(it.global_position) + 0.1):
					continue                       # (too far, or behind the capsule you are looking at)
				var facing := ld.dot(to / maxf(d, 0.01))
				if facing < 0.55:
					continue
				var score := d * (2.0 - facing)
				if score < best_score:
					best_score = score
					best = it
			can_enter = best == null and explorer.position.distance_to(capsule.position) < ENTER_REACH and (cap_aim < INF or ld.dot((capsule.position - e).normalized()) > 0.45)
		elif mode == "capsule" and not capsule.landed:
			var best_d := 14.0
			for it: Interactable in cands:
				var d2 := capsule.position.distance_to(it.global_position)
				if d2 < best_d:
					best_d = d2
					near_unlanded = it
	target = best
	var at_capsule := mode == "foot" and explorer.position.distance_to(capsule.position) < ENTER_REACH + 1.0
	if crate_held:
		prompt_label.text = "[1]  Put the mine crate down (the mine is set up there)" + ("      [0]  Board it" if at_capsule else "")
	elif held:
		prompt_label.text = ("[3]  Ride the %s      " % (target as Wildlife).title if target is Wildlife and riding == null else "") + "[1]  Put the %s down" % held.title + ((" (%s)" % CatchTraits.name_of(held_trait)) if held_trait != "" else "") + ("      [0]  Board it (%d / %d)" % [Game.cargo.size(), Game.CARGO_MAX] if at_capsule else "")
	elif target is Wildlife:
		var tw0 := target as Wildlife
		var new0 := not Game.is_found(pid, tw0.key)
		prompt_label.text = ("[1]  Catch      " if orbs and orbs.aim == tw0 else "") + "[2]  Scan%s" % (" - a new species!" if new0 else "") + ("      [3]  Ride" if tw0.rideable() else "")
	elif target:
		prompt_label.text = "[1]  " + target.prompt()
	elif orbs and orbs.aim != null and is_instance_valid(orbs.aim):
		prompt_label.text = "[1]  Catch the %s" % orbs.aim.title + ("      [2]  Scan it - a new species!" if not Game.is_found(pid, orbs.aim.key) else "")
	elif can_enter:
		prompt_label.text = "[1]  Open the capsule door"
	elif scanner and scanner.aim != null and is_instance_valid(scanner.aim) and not Game.is_found(pid, scanner.aim.key):
		prompt_label.text = "[2]  Scan"
	elif mode == "capsule" and capsule.landed:
		prompt_label.text = pilot.prompt()
	elif near_unlanded:
		prompt_label.text = "Land nearby (hold C close to the ground) to visit: %s" % near_unlanded.title
	else:
		prompt_label.text = ""
	if cine_on:
		prompt_label.text = ""


# ================================================================== weather, lights, holding animals
func _update_weather_fx() -> void:
	var w := world.weather
	var u := world.player_pos().normalized()
	var wind := w.wind_dir - u * w.wind_dir.dot(u)
	wind = wind.normalized() * w.wind * 4.0 if wind.length() > 0.01 else Vector3.ZERO
	var in_air := world.in_storm(cam.global_position)      # (down in the hollow the snow, ash and sand fly over you)
	for k: String in fx:
		var e: Array = fx[k]
		var p: CPUParticles3D = e[0]
		var amount := float(w.amounts.get(k, 0.0))
		if in_air < 1.0 and k not in ["rain", "splash", "fireflies"]:
			amount *= lerpf(0.12, 1.0, in_air)
		if k == "splash":
			amount = float(w.amounts.get("rain", 0.0)) * (1.0 if mode == "foot" or capsule.landed else 0.0)
		elif k == "fireflies":
			amount = clampf((0.75 - world.daylight) * 2.0, 0.0, 1.0) * (1.0 - float(w.amounts.get("rain", 0.0)) * 0.8)
		p.color = Color(1, 1, 1, clampf(amount * 1.2, 0.0, 1.0))   # thinner weather = fainter particles
		p.emitting = amount > 0.01
		p.gravity = -u * float(e[1]) + wind * (0.25 if k == "rain" else (0.0 if k == "splash" else (0.15 if k == "fireflies" else 1.0)))
	if haze_rect:
		haze_rect.visible = w.haze > 0.03
		(haze_rect.material as ShaderMaterial).set_shader_parameter("strength", float(biome["heat_haze"]) * w.haze * (0.12 if pilot and pilot.inside else 1.0))       # (the air outside shimmers, not the cockpit)
	if rain_sound:
		var r := float(w.amounts.get("rain", 0.0))
		rain_sound.volume_db = lerpf(rain_sound.volume_db, linear_to_db(maxf(r * 0.9, 0.001)), 0.05)
	if wind_sound:
		wind_sound.volume_db = lerpf(wind_sound.volume_db, linear_to_db(maxf(clampf(w.wind / 2.0, 0.0, 1.0) * 0.8, 0.001)), 0.05)


## F3: frames per second, frame time, draw calls; every 10 s also a line in the log
## (godot.log) so before / after can be compared
func _perf(delta: float) -> void:
	_fps_meter(delta)
	perf_t += delta
	perf_frames += 1
	perf_worst = maxf(perf_worst, delta)
	var fps := Engine.get_frames_per_second()
	var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var objs := int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	var prims := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var live := world.animals.size()
	if perf_label and perf_label.visible:
		perf_label.text = "FPS %d   ·   frame %.1f ms   ·   worst %.1f ms\ndraw calls %d   ·   objects %d   ·   triangles %dk\nanimals near %d   ·   nodes %d   ·   optimisations %s (F4)" % [
			fps, 1000.0 / maxf(fps, 1.0), perf_worst * 1000.0, draws, objs, prims / 1000, live, get_tree().get_node_count(), "ON" if SphereWorld.optimize else "OFF"]
	if perf_t >= 10.0:
		print("PERF %s %s opt=%s fps=%d avg_ms=%.1f worst_ms=%.1f draws=%d objects=%d tris=%dk animals=%d scale=%.2f rain=%.2f" % [pid, mode, str(SphereWorld.optimize), fps,
			perf_t / perf_frames * 1000.0, perf_worst * 1000.0, draws, objs, prims / 1000, live, render_scale, world.terrain.rain_k(world.viewer)])
		# where the time goes: the game's scripts, the engine's own work on the main thread (culling,
		# sending the draws), and the graphics chip
		var vp := get_viewport().get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(vp, true)
		Prof.late_vp = vp
		print("PERF time %s · render cpu %.1f ms gpu %.1f ms · process %.1f ms%s" % [Prof.averages(),
			RenderingServer.viewport_get_measured_render_time_cpu(vp), RenderingServer.viewport_get_measured_render_time_gpu(vp),
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Prof.lateness()])
		perf_t = 0.0
		perf_frames = 0
		perf_worst = 0.0


## The FPS counter (bottom right, always on) and the adaptive render resolution: when the
## average drops under 45 FPS the 3D picture is drawn at a slightly lower resolution (down to
## 70 %, the interface stays sharp); above 57 FPS it goes back up to full resolution
func _fps_meter(delta: float) -> void:
	if fps_label == null:
		fps_label = UI.label("", 13, UI.GREEN)
		fps_label.position = Vector2(1196, 690)
		_shadow(fps_label)
		add_child(fps_label)
	fps_hist.append(delta)
	var total := 0.0
	for d: float in fps_hist:
		total += d
	while total > 2.0 and fps_hist.size() > 1:
		total -= float(fps_hist[0])
		fps_hist.pop_front()
	var avg := total / maxf(fps_hist.size(), 1.0)
	var worst := 0.0
	for d2: float in fps_hist:
		worst = maxf(worst, d2)
	var fps := 1.0 / maxf(avg, 0.0001)
	var brief := perf_label == null or not perf_label.visible
	fps_label.position.x = 1196.0 if brief else 700.0
	fps_label.text = ("%d fps" % int(round(fps))) if brief else "%d FPS  ·  %.1f ms  (worst %.0f)  ·  3D %d%%%s" % [int(round(fps)), avg * 1000.0, worst * 1000.0, int(round(render_scale * 100.0)),
		(("  ·  detail %d%%" % int(round(world.detail_k * 100.0))) if world.detail_k < 0.99 else "") + ("  ·  steady 30" if pace_30 and probe_t < 0.0 else "")]
	fps_label.add_theme_color_override("font_color", UI.GREEN if fps >= 50.0 or (pace_30 and fps >= 28.0) else (UI.GOLD if fps >= 25.0 else UI.RED))
	if not auto_scale:
		return
	_pace(delta, fps)


## Smooth frame pacing. (Dec 25: the picture first, see Gfx) It begins with what this computer managed on
## this planet the last time. While sixty pictures per second are not held, the 3D picture gets a little
## coarser and the grass a little thinner, a step each in turn, down to Gfx.low() - no further: rather an
## even thirty then, with the time that leaves used for the full resolution, smooth edges and all the grass.
## Every change of the resolution rebuilds the picture buffers: rarely, and in clear steps.
const DETAIL_MIN := 0.45
var detail0 := 1.0
var pace_30 := false
var pace_t := 0.0
var probe_t := -1.0              # >= 0: trying 60 FPS for a moment
var try_wait := 15.0             # so long at an even thirty before the next try
var before_try: Array = []       # [resolution, edges] to go back to when it did not work
var slow_t := 0.0                # how long the frame rate has been too low
var fast_t := 0.0                # how long it has been comfortably high
var _scale_cd := 0.0


## 60 frames per second: on a 60 Hz screen the screen itself sets the pace - a second limiter on
## top of it made frames just miss their turn now and then (Dec 23)
func _cap_full() -> int:
	var hz := DisplayServer.screen_get_refresh_rate(DisplayServer.window_get_current_screen())
	return 0 if hz > 50.0 and hz < 76.0 and DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED else 60


## Time the graphics chip needs per frame (ms), smoothed; 0 = not known
var gpu_ms := 0.0
var fake_gpu := 0.0              # (test)
func _measure_gpu(delta: float) -> void:
	if fake_gpu > 0.0:
		gpu_ms = lerpf(gpu_ms, fake_gpu, clampf(delta * 1.5, 0.0, 1.0)) if gpu_ms > 0.0 else fake_gpu
		return
	var vp := get_viewport().get_viewport_rid()
	if gpu_ms <= 0.0:
		RenderingServer.viewport_set_measure_render_time(vp, true)
	var ms := RenderingServer.viewport_get_measured_render_time_gpu(vp)
	if ms > 0.1:
		gpu_ms = lerpf(gpu_ms, ms, clampf(delta * 1.5, 0.0, 1.0)) if gpu_ms > 0.0 else ms


func _set_cap(fps_cap: int) -> void:
	if fps_cap == 60:
		fps_cap = _cap_full()
	if Engine.max_fps != fps_cap:
		Engine.max_fps = fps_cap
		fps_hist.clear()
		Prof.note("fps cap %d" % fps_cap)


## The 3D resolution the screen's pixel budget allows (1 on a small screen)
func _base_scale() -> float:
	var sz := get_viewport().get_visible_rect().size
	var win := DisplayServer.window_get_size()
	var px := float(maxi(win.x, int(sz.x))) * float(maxi(win.y, int(sz.y)))
	return clampf(sqrt(Gfx.budget() / maxf(px, 1.0)), 0.4, 1.0)


func _set_scale(want: float) -> void:
	if absf(want - render_scale) > 0.001 or _applied_scale < 0.0:
		render_scale = want
		_applied_scale = render_scale * _base_scale()
		get_viewport().scaling_3d_scale = _applied_scale
		_edges()
		_scale_cd = 6.0                   # (rarely: each change rebuilds the 3D buffers)
		Prof.note("render scale %.2f (3D %.2f of the screen)" % [render_scale, _applied_scale])
var _applied_scale := -1.0


## Another choice in the menu (Gfx)
func picture_changed() -> void:
	if not ready_done or tour:
		return
	var was := Gfx.recall(pid)
	pace_30 = false
	known = false
	probe_t = -1.0
	aa = was[3]
	_set_cap(60)
	_applied_scale = -1.0
	_set_scale(was[0])
	RenderingServer.directional_shadow_atlas_set_size(2048 if Gfx.sharp() else 1024, true)


var aa := 1                      # smooth edges: every pixel of an edge is looked at 1, 2 or 4 times
var known := false               # this computer has been on this planet before: it begins with what worked
func _edges() -> void:
	if Gfx.plain or Game.autotest:
		return
	if crisp == null:
		crisp = Gfx.crisp(self)
	(crisp.material as ShaderMaterial).set_shader_parameter("k", clampf(0.35 + (1.0 - _applied_scale) * 2.0, 0.0, 1.0))
	(crisp.material as ShaderMaterial).set_shader_parameter("fx", 1.0 if aa == 0 else 0.0)
	(crisp.material as ShaderMaterial).set_shader_parameter("px", clampf(1.0 / maxf(_applied_scale, 0.4), 1.0, 2.0))
	var want: Viewport.MSAA = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][aa]
	if get_viewport().msaa_3d != want:
		get_viewport().msaa_3d = want
		Prof.note("edges %dx" % [1, 2, 4][aa])


func _set_edges(k: int) -> void:
	aa = k
	_edges()
	_scale_cd = 4.0


func _set_detail(k: float) -> void:
	world.set_detail(k)
	_scale_cd = maxf(_scale_cd, 1.5)


## One step less, in the order in which it is missed least. false: nothing left
func _coarser(chip: bool) -> bool:
	var low := Gfx.low()
	var mid := maxf(low, 0.8)
	if chip and aa == 2:
		_set_edges(1)
	elif chip and render_scale > mid + 0.001:
		_set_scale(maxf(mid, render_scale - 0.1))
	elif world.detail_k > 0.71:
		_set_detail(maxf(0.7, world.detail_k - 0.15))
	elif chip and render_scale > low + 0.001:
		_set_scale(maxf(low, render_scale - 0.08))
	elif world.detail_k > DETAIL_MIN + 0.01 and (pace_30 or not Gfx.sharp()):
		_set_detail(maxf(DETAIL_MIN, world.detail_k - 0.15))
	elif chip and aa == 1 and pace_30:
		_set_edges(0)
	else:
		return false
	return true


## ... and one more, the other way round
func _finer(most_aa: int) -> void:
	if aa == 0 and Gfx.sharp():
		_set_edges(1)
	elif render_scale < 0.8:
		_set_scale(0.8)
	elif world.detail_k < 0.69:
		_set_detail(0.7)
	elif render_scale < 0.999:
		_set_scale(minf(1.0, render_scale + 0.1))
	elif world.detail_k < 0.99:
		_set_detail(minf(1.0, world.detail_k + 0.15))
	elif aa < most_aa:
		_set_edges(aa + 1)


var usual: Array = []            # the picture while you walk about and it is smooth: remembered for the next landing

func _pace(delta: float, fps: float) -> void:
	_scale_cd -= delta
	if mode == "foot" and fps > 48.0:
		usual = [render_scale, world.detail_k, pace_30, aa]
	_measure_gpu(delta)
	if _applied_scale < 0.0:
		_set_scale(render_scale)
	if detail0 > 0.0:
		world.set_detail(detail0)
		detail0 = 0.0
		if pace_30:
			_set_cap(30)
		print("PERF screen %s, picture \"%s\", begins with resolution %.2f of the screen, edges %dx, detail %.2f, %s" % [str(DisplayServer.window_get_size()), Gfx.mode, _applied_scale, [1, 2, 4][aa], world.detail_k, "an even 30" if pace_30 else "60"])
	if fps_hist.size() < 20:
		return
	if probe_t >= 0.0:
		# trying 60 for 3 s: held it (55+) -> stay at 60
		probe_t += delta
		if probe_t >= 3.0:
			probe_t = -1.0
			# (Dec 27: "fluid" also keeps 45 - on his computer it stood at thirty for minutes although 50 were possible)
			if fps >= (55.0 if Gfx.sharp() else 43.0):
				pace_30 = false
				slow_t = 0.0
				try_wait = 20.0
			else:
				_set_cap(30)
				if not before_try.is_empty():
					_set_scale(before_try[0])
					_set_edges(before_try[1])
				try_wait = minf(try_wait * 2.0, 240.0 if Gfx.sharp() else 60.0)
			before_try = []
			pace_t = 0.0
		return
	var target := 30.0 if pace_30 else 60.0
	if fps < target * (0.92 if pace_30 else 0.9):
		slow_t += delta
		fast_t = 0.0
	elif fps > target * 0.96:
		fast_t += delta
		slow_t = 0.0
	else:
		slow_t = maxf(slow_t - delta, 0.0)
		fast_t = 0.0
	if not pace_30:
		if slow_t > 1.2 and _scale_cd <= (4.0 if not known else 0.0):
			slow_t = 0.0
			# (Dec 23) the graphics chip has time to spare: then it is the processor that is late,
			# and a coarser picture would only look worse - fewer things to draw helps
			var chip := gpu_ms <= 0.1 or gpu_ms > 10.5
			if Gfx.sharp() and fps < 43.0 and gpu_ms > 19.0:
				# far from sixty: straight to an even thirty, with the resolution the chip can do in that time
				known = true
				pace_30 = true
				pace_t = 0.0
				_set_cap(30)
				var fits := clampf(snappedf(render_scale * sqrt(25.0 / gpu_ms), 0.02), Gfx.low(), 1.0)
				if absf(fits - render_scale) > 0.03:
					_set_scale(fits)
			elif not _coarser(chip) and fps < (50.0 if chip and Gfx.sharp() else 38.0):
				pace_30 = true
				pace_t = 0.0
				_set_cap(30)
		elif fast_t > (3.0 if gpu_ms > 0.1 and gpu_ms < 8.0 else 6.0) and _scale_cd <= 0.0 and gpu_ms < 13.0:
			fast_t = 0.0
			_finer(2 if Gfx.sharp() and gpu_ms > 0.1 and gpu_ms < 9.0 else 1 if Gfx.sharp() else 0)
		return
	# --- an even thirty: two sixtieths of a second for every picture - they are used
	pace_t += delta
	if slow_t > 1.5 and _scale_cd <= 0.0:
		slow_t = 0.0
		_coarser(gpu_ms <= 0.1 or gpu_ms > 22.0)
	elif fast_t > 2.5 and _scale_cd <= 0.0 and gpu_ms > 0.1 and gpu_ms < 21.0:
		fast_t = 0.0
		_finer((2 if gpu_ms < 17.0 else 1) if Gfx.sharp() else 0)
		_scale_cd = maxf(_scale_cd, 3.0)
	# (tries 60 again only when it looks as if it could work: switching back and forth was felt as lag)
	# (Dec 26) At thirty the graphics chip saves power: it runs slower and its time looks a quarter longer than it
	# is. And the full resolution with 4x edges is only drawn because there is time for it. So "fluid" works out
	# what the picture would need at sixty, and tries it with exactly that resolution - now and then, further
	# apart every time it did not work.
	if not Gfx.sharp():
		if pace_t > try_wait and gpu_ms > 0.1 and _scale_cd <= 0.0:
			var full: float = gpu_ms * 0.8 / ([1.0, 1.15, 1.35][aa] * (0.3 + 0.7 * render_scale * render_scale))
			var s60 := clampf(snappedf(sqrt(maxf((13.0 / full - 0.3) / 0.7, 0.0)), 0.02), Gfx.low(), 0.9)
			if full * (0.3 + 0.7 * s60 * s60) < 19.0:
				before_try = [render_scale, aa]
				if absf(s60 - render_scale) > 0.03:
					_set_scale(s60)
				if aa > 0:
					_set_edges(0)
				pace_t = 0.0
				probe_t = 0.0
				_set_cap(60)
	elif pace_t > 40.0 and gpu_ms > 0.1 and gpu_ms < 12.0:
		pace_t = 0.0
		probe_t = 0.0
		_set_cap(60)


## Under water: the picture turns blue-green and darker with depth, bubbles rise from the suit
## (Dec 26) The cabin stays dry: whatever sea, flood or wave stands around the capsule is not drawn inside it
var _dry := false
func _keep_dry() -> void:
	world.dry_at = capsule.position if pilot.inside else Vector3.ZERO
	var on := pilot.inside or pilot.seq != ""
	if on != _dry:
		_dry = on
		for s: WaterSurface in [world.water, world.tide]:
			if s != null:
				s.set_param("cabin", 1.0 if on else 0.0)


func _update_underwater(delta: float) -> void:
	if water_tint == null:
		water_tint = ColorRect.new()
		water_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		water_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
		water_tint.color = Color(0.05, 0.35, 0.45, 0.0)
		add_child(water_tint)
		move_child(water_tint, 0)
		bubbles = CPUParticles3D.new()
		bubbles.amount = 18
		bubbles.lifetime = 2.0
		bubbles.local_coords = false
		bubbles.direction = Vector3.UP
		bubbles.spread = 15.0
		bubbles.initial_velocity_min = 0.3
		bubbles.initial_velocity_max = 0.6
		bubbles.gravity = Vector3.ZERO
		bubbles.mesh = Particles.soft_quad(0.014)
		bubbles.material_override = Particles.material(Color(0.85, 0.97, 1.0, 0.7), true)
		bubbles.emitting = false
		explorer.add_child(bubbles)
		bubbles.position = Vector3(0, 0.5, 0)
		# tiny particles floating in the sea water around you (marine snow, plankton)
		plankton = CPUParticles3D.new()
		plankton.amount = 220
		plankton.lifetime = 6.0
		plankton.local_coords = false
		plankton.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		plankton.emission_sphere_radius = 3.0
		plankton.spread = 180.0
		plankton.initial_velocity_min = 0.02
		plankton.initial_velocity_max = 0.08
		plankton.gravity = Vector3.ZERO
		plankton.mesh = Particles.soft_quad(0.012)
		plankton.material_override = Particles.material(Color(0.85, 0.95, 1.0, 0.38), true)
		plankton.emitting = false
		add_child(plankton)
	var under := world.underwater > 0.0
	var depth_k := clampf(world.underwater / 25.0, 0.0, 1.0)
	var want := 0.0
	if under:
		want = 0.16 + depth_k * 0.3
	var look := world.water_look()
	var tint_c: Color = look[2]
	var deep_c: Color = look[1]
	water_tint.color = Color(tint_c.darkened(0.2).lerp(deep_c.darkened(0.6), depth_k), lerpf(water_tint.color.a, want, minf(1.0, delta * 6.0)))
	bubbles.emitting = mode == "foot" and explorer.underwater()
	plankton.emitting = under
	if under:
		plankton.global_position = cam.global_position
	bubbles.gravity = explorer.up() * 0.6


## Capsule headlights while you are in it, your flashlight while you walk - stronger in the dark
func _update_lights(delta: float) -> void:
	var dark := clampf(1.0 - world.daylight * (1.0 - world.weather.dark * 0.6), 0.0, 1.0)
	dark = maxf(dark, clampf(world.underwater / 10.0, 0.0, 0.85))     # (the headlights come on in the deep)
	capsule.set_lights(mode == "capsule" and dark > 0.25, dark)
	var want := 0.0
	if mode == "foot":
		match flashlight:
			"on": want = 5.0
			"auto": want = 3.6 * smoothstep(0.62, 0.92, dark)
	# under water the light is bluer and does not reach as far (the water swallows it)
	var under := mode == "foot" and explorer.underwater()
	want *= 0.45 if not under else 0.5
	lamp.spot_range = lerpf(lamp.spot_range, 14.0 if under else 30.0, minf(1.0, delta * 4.0))
	lamp.light_color = Color("#bff4ff") if under else Color("#eef6ff")
	lamp.light_energy = lerpf(lamp.light_energy, want, minf(1.0, delta * 6.0))
	lamp.visible = lamp.light_energy > 0.05
	lamp_fill.light_energy = lamp.light_energy * 0.16
	lamp_fill.light_color = lamp.light_color
	lamp_fill.visible = lamp.visible
	if not force_lights.is_empty():
		lamp.visible = force_lights[0]
		lamp.shadow_enabled = force_lights[1]
		lamp.light_energy = 1.0
		lamp_fill.visible = force_lights[2]
		lamp_fill.light_energy = 0.5
		capsule.set_lights(false, 0.0)
	else:
		lamp.shadow_enabled = true


# ================================================================== riding
func _mount(w: Wildlife) -> void:
	if not is_instance_valid(w) or not w.rideable() or mode != "foot":
		return
	close_window()
	if w == held:
		return
	riding = w
	ride_air = false
	ride_space_was = true
	w.set_ridden(true)
	ride_vel = Vector3.ZERO
	ride_alt = maxf(0.0, w.position.length() - world.walk_radius(w.position))
	explorer.process_mode = Node.PROCESS_MODE_DISABLED
	explorer.heading = (w.heading - explorer.up() * w.heading.dot(explorer.up())).normalized()
	world.play_sfx("jump", 0.5)
	world.ears.call_of(w, 0.7)
	show_toast("You climb onto the %s. 3 gets you off again." % w.title, UI.GOLD)


# ================================================================== tool bar (Dec 18)
## Like a hotbar: 1-9 use a tool at once; the mouse wheel chooses one, a left click uses it. Every action of the
## planet is here (the keys still work too).
const TOOLS := [
	["hand", "Hand", "Everything you take or open: throw an orb to catch an animal · the capsule's door · crates"],
	["scan", "Scanner", "Learn what you look at: temper, food, size - its page in the field guide fills in"],
	["saddle", "Ride", "Ride the animal in front of you · use again: get off (it waits there)"],
	["whistle", "Whistle", "Your animals come running - or the nearest one that can carry you"],
	["lamp", "Lamp", "Flashlight: automatic / on / off"],
	["compass", "Navigator", "Show the next place on the navigator (Shift: navigator on / off)"],
	["mine", "Shard mine", "Set up a shard mine here"],
	["book", "Field guide", "Open the field guide"],
	["capsule", "Capsule", "At the capsule: leave the planet · elsewhere: where is it? (Shift: beam back to it)"],
	["board", "Fusion lab", "At the capsule: fuse 3 caught animals into a fighting creature"],
]
const TOOL_W := 54.0
var toolbar: Control
var tool_label: Label
var tool_i := 0


var orbs: Orbs                     # the bio-orbs with your caught animals
var scanner: Scanner
var visor: HelmetVisor
var pilot: Pilot                  # the capsule from the inside: door, cockpit, launch, landing


## A curious animal can stand exactly where the camera is (you would only see its legs around
## you): it is not drawn while the camera is inside it
func _clear_view() -> void:
	var c := cam.global_position
	for a in world.animals:
		if not is_instance_valid(a):
			continue
		var w := a as Wildlife
		if w == null or w.body == null or w == riding:
			continue
		var see := w.held or c.distance_to(w.position + w.position.normalized() * w.size * 0.5) > 0.25 + w.size * 0.75
		if w.body.visible != see:
			w.body.visible = see



## The sound of your feet: grass and soft ground, or bare rock
func _on_step(_left: bool, run: bool) -> void:
	if mode != "foot" or explorer == null or explorer.water_state != "land" or not explorer.on_ground:
		return
	var p := explorer.position
	if world.swim_depth(p) > 0.06:
		world.play_sfx("step_wet", 0.55 if run else 0.4)
		return
	var green: bool = world.meadow != null and float(world.meadow.conf.get("cover", 0.0)) > 0.4 and world.terrain.slope(p.normalized()) < 0.45
	var on := "step_grass" if green else str(STEP_ON.get(pid, "step_stone"))
	if world.top_under(p, p.length(), 0.3) > 0.0:
		on = "step_stone"                    # (on a rock)
	elif float(world.weather.amounts.get("rain", 0.0)) > 0.5 and randf() < 0.6:
		on = "step_wet"
	world.play_sfx(on, 0.36 if run else 0.24)


const STEP_ON := {"glacia": "step_snow", "mycelia": "step_soft", "solara": "step_sand", "pebble": "step_sand", "aquora": "step_sand"}


## You jump off the ground, you come down again (Explorer)
func _on_jump() -> void:
	world.play_sfx("jump", 0.45)


func _on_land(v: float) -> void:
	if world.swim_depth(explorer.position) > 0.1:
		return
	var k := clampf((v - 3.0) / 9.0, 0.0, 1.0)
	if k > 0.02:
		world.play_sfx("land", 0.12 + 0.55 * k, null, 7.0, lerpf(1.35, 1.0, k))
	if k > 0.1:
		var u := explorer.position.normalized()
		Smoke.burst(world, explorer.position + u * 0.05, 0.10 + 0.16 * k, Smoke.dust_color(pid), 4, 0.8, 0.45)


## (Dec 25) The planet's own piece begins a while after the landing, plays once, and then you hear
## only the planet for some minutes; a disaster has its own music
var _mus_t := 26.0
func _music() -> void:
	var now := Snd.playing()
	if leaving:
		return
	if hz_state in ["warn", "active"] and not sheltering:
		Snd.music("danger", 1.8)
	elif now == "danger":
		Snd.music("", 4.0)
		_mus_t = 45.0
	elif now == "flight" or now == "orbit" or now == "lab":
		Snd.music("", 6.0)
	elif now == "":
		_mus_t -= 0.5
		if _mus_t <= 0.0:
			_mus_t = randf_range(80.0, 170.0)
			Snd.music(pid, 4.0, 0.8)


## A sky crystal from a floating island: shards and coins (more on planets closer to the Sun)
func _on_sky_crystal(at: Vector3, id: String) -> void:
	if not Game.mark_found(pid, id):
		return
	var n := Game.planet_index(pid)
	var sh := int(Game.FREE_REWARD * pow(1.6, float(n)) * 0.5)
	var co := 150 * (n + 1)
	Game.shards += sh
	Game.coins += co
	Game.gems += 1
	Game.changed.emit()
	Game.save_game()
	shake = maxf(shake, 0.2)
	Effects.impact(world, at, at.normalized(), 0.5, Color(pl["accent"]))
	show_toast("Sky crystal!   +%d shards   +%d coins   +1 gem" % [sh, co], UI.GOLD)


func _select_tool(i: int) -> void:
	tool_i = i
	if tool_label:
		tool_label.text = "%s   ·   %s" % [TOOLS[i][1], TOOLS[i][2]]
	tool_t = 3.0
	bar_t = 5.0
	if toolbar:
		toolbar.queue_redraw()


## Key 1 (and E): everything you take or open with your hand
func _use_hand() -> void:
	if (crate_held or held) and explorer.position.distance_to(capsule.position) < ENTER_REACH and explorer.look_dir().dot((capsule.position - explorer.eye()).normalized()) > 0.6:
		_board_load()
	elif crate_held:
		_put_crate_down()
	elif held:
		_put_down()
	elif target is MineCrate:
		_pick_crate()
	elif target != null and not (target is Wildlife):
		target.interact(self)
	elif orbs.aim == null and can_enter:
		pilot.board()
	elif riding == null or orbs.aim != null:
		orbs.throw_orb()


## Your animals on this planet (called, following or waiting)
func _my_animals() -> Array:
	var out: Array = []
	for w in world.animals:
		if is_instance_valid(w) and (w as Wildlife).tame != "":
			out.append(w)
	return out


func _use_tool_named(n: String) -> void:
	for i in TOOLS.size():
		if str(TOOLS[i][0]) == n:
			_select_tool(i)
			_use_tool()


func _use_tool() -> void:
	var tool: String = TOOLS[tool_i][0]
	var shift := Input.is_physical_key_pressed(KEY_SHIFT)
	var tw: Wildlife = target as Wildlife if target is Wildlife else null
	match tool:
		"board":
			var near_cap := explorer.position.distance_to(capsule.position) < ENTER_REACH + 1.5
			if not (held or crate_held) and near_cap:
				_open_lab()
			elif not (held or crate_held):
				show_toast("The fusion lab is in your capsule (%d m away). Catch 3 animals with orbs (1), then press 0 there." % int(explorer.position.distance_to(capsule.position)), UI.SOFT)
			elif explorer.position.distance_to(capsule.position) < ENTER_REACH + 1.0:
				_board_load()
			else:
				show_toast("Walk to your capsule first (%d m away) - then 0 puts it aboard." % int(explorer.position.distance_to(capsule.position)), UI.ORANGE)
		"hand":
			_use_hand()
		"scan":
			scanner.scan()
		"saddle":
			if riding:
				if riding.water_mount() and world.swim_depth(riding.position) > Explorer.WADE_MAX:
					show_toast("Too deep to get off here - ride to the shore first.", UI.ORANGE)
				else:
					_dismount()
					show_toast("You get off. It waits here for you (the whistle calls it).", UI.GOLD)
			elif tw and tw.rideable():
				_mount(tw)
			elif tw:
				show_toast("The %s is too small to ride - only animals bigger than you." % tw.title, UI.ORANGE)
			else:
				show_toast("Look at a big animal to ride it.", UI.SOFT)
		"whistle":
			_whistle()
		"lamp":
			flashlight = {"auto": "on", "on": "off", "off": "auto"}[flashlight]
			show_toast("Flashlight: %s" % {"auto": "automatic (on at night)", "on": "on", "off": "off"}[flashlight], UI.CYAN)
		"compass":
			if shift:
				nav_on = not nav_on
				show_toast("Navigator %s" % ("on" if nav_on else "off"), UI.CYAN)
			else:
				_nav_cycle(1)
		"mine":
			if held == null and riding == null:
				open_mine_setup()
		"book":
			if held == null:
				_open_guide()
		"capsule":
			var at_cap := explorer.position.distance_to(capsule.position) < ENTER_REACH + 1.5
			if at_cap and hz_state != "calm":
				pilot.board()
			elif at_cap and Game.capsule_needs_fix():
				open_repair()
			elif capsule.crashed():
				show_toast("The capsule can't fly - repair it first (R).", UI.ORANGE)
			elif at_cap:
				pilot.board()
			elif shift and riding == null:
				_beam_home()
			else:
				show_toast("Your capsule waits where you landed, %d m away (the navigator shows it).  Shift + click: beam back to it." % int(explorer.position.distance_to(capsule.position)), UI.ORANGE)


## Key 4: a whistle that carries far. Your animals drop everything and come - and if you have none,
## the nearest one that can carry you. An animal that is far away starts running where you can't
## see it (behind you, over the next hill) and gallops up in a cloud of dust.
func _whistle() -> void:
	explorer.suit.play_l("whistle", 1.0)
	world.play_sfx("whistle", 0.9)
	world.make_noise(explorer.position, 1.2)
	var mine := _my_animals()
	if mine.is_empty():
		var best: Wildlife = null
		var best_d := 140.0
		for w0 in world.animals:
			if not is_instance_valid(w0):
				continue
			var c := w0 as Wildlife
			if not c.rideable() or c.held or Nature.temper(c.species_id, c.sp) == "danger":
				continue
			var dd := c.position.distance_to(explorer.position) * (0.6 if c.water_mount() else 1.0)
			if dd < best_d:
				best_d = dd
				best = c
		if best == null:
			best = world.spawn_mount(explorer.position)
		if best == null:
			show_toast("Your whistle echoes over the land. Nobody answers.", UI.SOFT)
			return
		mine = [best]
	var far := false
	for w in mine:
		var a := w as Wildlife
		if a.ridden or a.held:
			continue
		far = far or a.position.distance_to(explorer.position) > 24.0
		_come(a, mine.find(w))
	show_toast("You whistle ..." if far else "You whistle - it comes to you.", UI.GOLD)


func _come(a: Wildlife, i: int) -> void:
	if a.position.distance_to(explorer.position) > 24.0:
		# it hears you after a moment, and is on its way
		await get_tree().create_timer(0.9 + 0.5 * i).timeout
		if not is_instance_valid(a) or not is_inside_tree():
			return
		var pp := explorer.position
		var u := pp.normalized()
		var fwd := cam.global_basis.z          # (behind the view)
		fwd = (fwd - u * fwd.dot(u)).normalized()
		for k in 24:
			# behind you first, then to the sides
			var ang := randf_range(-0.5, 0.5) * (1.0 + k * 0.12)
			var p := world.ground_point(pp + fwd.rotated(u, ang) * randf_range(17.0, 24.0))
			if a._walkable(p) and not world.walk_blocked(p):
				a.position = p
				break
		world.play_sfx("gallop", 0.5)
	if is_instance_valid(a):
		a.set_tame("call")


var _bar_pl: Retro.Plate
var _pr_pl: Retro.Plate

func _draw_toolbar() -> void:
	var n := TOOLS.size()
	# (Dec 24) a strip of the instrument panel, the chosen tool on a red enamel plate
	if _bar_pl == null:
		_bar_pl = Retro.Plate.new(toolbar)
	_bar_pl.clear()
	_bar_pl.paint(Rect2(Vector2(-12, -4), Vector2(n * TOOL_W + 24, TOOL_W + 5)), Retro.PANEL, 0, Color(0, 0, 0, 0.90))
	for i in n:
		var r := Rect2(Vector2(i * TOOL_W + 2, 2), Vector2(TOOL_W - 4, TOOL_W - 6))
		var sel := i == tool_i
		if sel:
			_bar_pl.paint(r, Retro.ENAMELLED, 0, Color("#a83e27"))
		elif i > 0 and i - 1 != tool_i:
			toolbar.draw_line(Vector2(i * TOOL_W, 8), Vector2(i * TOOL_W, TOOL_W - 10), Color(0.93, 0.89, 0.80, 0.12), 1.0)
		var c := r.get_center() + Vector2(1.5, 2.5)
		var kk := 1.0 + (0.12 * pow(maxf(0.0, 1.0 - (6.0 - bar_t) * 3.0), 2.0) if sel else 0.0)
		Icons.draw(toolbar, str(TOOLS[i][0]), c + Vector2(0, -1.5 if sel else 0.0), 20.5 * kk, Color.WHITE if sel else Color(0.90, 0.88, 0.84, 0.94))
		var num := str((i + 1) % 10)
		toolbar.draw_string_outline(UI.bold_font(), r.position + Vector2(4, 14), num, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 5, Color(0.031, 0.029, 0.026, 0.85))
		toolbar.draw_string(UI.bold_font(), r.position + Vector2(4, 14), num, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#fbf1dc") if sel else Color(0.93, 0.89, 0.80, 0.80))
	# your catch: one light per animal, three make a creature
	var have := Game.sample_count(pid) + Game.cargo_of(pid)
	var need := Game.SAMPLES_PER_CREATURE
	var at := Vector2(n * TOOL_W + 30.0, TOOL_W * 0.5 - 6.0)
	for i in need:
		var c := at + Vector2(i * 20.0, 0)
		var on := i < have
		toolbar.draw_circle(c, 7.5, Color(0, 0, 0, 0.45))
		if on:
			toolbar.draw_circle(c, 6.0, orbs.tint if orbs else UI.CYAN)
			toolbar.draw_circle(c + Vector2(-1.8, -1.8), 1.8, Color.WHITE)
		else:
			toolbar.draw_arc(c, 6.0, 0, TAU, 20, Color(1, 1, 1, 0.55), 1.4, true)
	toolbar.draw_string_outline(UI.font(), at + Vector2(-8, 25), "%d animal%s" % [have, "" if have == 1 else "s"], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 3, Color(0, 0, 0, 0.6))
	toolbar.draw_string(UI.font(), at + Vector2(-8, 25), "%d animal%s" % [have, "" if have == 1 else "s"], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(UI.TEXT, 0.9))


var name_card: VBoxContainer
var step_box: VBoxContainer
var money_box: Control
var prompt_view: Control
var tool_t := 0.0                  # how long the tool's words still show
var bar_t := 6.0                   # the tool bar is bright this long after you used it
var step_t := 0.0
var money_t := 0.0
var _money_was := ""
var _step_was := ""
var _prompt_was := ""
var card_t := -1.0


## Fades the parts of the screen in and out
func _hud_frame(delta: float) -> void:
	if name_card == null:
		return
	var on_foot := mode == "foot" and arriving <= 0.0 and not leaving
	if on_foot and card_t < 0.0:
		card_t = 0.0
	if card_t >= 0.0 and card_t < 6.0:
		card_t += delta
		name_card.modulate.a = smoothstep(0.0, 0.8, card_t) * (1.0 - smoothstep(3.6, 5.0, card_t))
		name_card.position.y = 170.0 - 10.0 * smoothstep(0.0, 5.0, card_t)
	tool_t = maxf(0.0, tool_t - delta)
	tool_label.modulate.a = clampf(tool_t * 2.0, 0.0, 1.0)
	bar_t = maxf(0.0, bar_t - delta)
	toolbar.modulate.a = lerpf(toolbar.modulate.a, 1.0 if bar_t > 0.0 else 0.62, minf(1.0, delta * 5.0))
	toolbar.visible = mode == "foot" and not leaving and not cine_on
	if cine_on:
		name_card.modulate.a = 0.0
	if step_label.text != _step_was:
		_step_was = step_label.text
		step_t = 12.0
	step_t = maxf(0.0, step_t - delta)
	var flying := leaving or (pilot != null and pilot.inside and pilot.phase != "ground")
	step_box.modulate.a = lerpf(step_box.modulate.a, 0.0 if flying else (1.0 if step_t > 0.0 else 0.55), minf(1.0, delta * 3.0))
	var m := coin_label.text + "|" + gem_label.text + "|" + shard_label.text
	if m != _money_was:
		if _money_was != "":
			money_t = 6.0
		_money_was = m
	money_t = maxf(0.0, money_t - delta)
	money_box.modulate.a = lerpf(money_box.modulate.a, 1.0 if money_t > 0.0 or window != null else 0.0, minf(1.0, delta * 5.0))
	hp_bar.modulate.a = lerpf(hp_bar.modulate.a, 1.0 if hp < 99.5 else 0.0, minf(1.0, delta * 4.0))
	if hp < 99.5:
		hp_bar.queue_redraw()
	explorer.suit.mat.set_shader_parameter("health", hp / 100.0)
	var pt := prompt_label.text if window == null and quests == null else ""
	if pt != _prompt_was:
		_prompt_was = pt
		prompt_view.position.y = 372.0 if pilot and pilot.inside else 520.0       # (in the cockpit: over the dash, not on its screens)
		prompt_view.modulate.a = 0.0
		prompt_view.queue_redraw()
	prompt_view.modulate.a = move_toward(prompt_view.modulate.a, 1.0, delta * 7.0)
	if int(t * 4.0) != int((t - delta) * 4.0):
		toolbar.queue_redraw()


## "[E]  Observe      [1]  Catch" -> white key caps with words, centred
func _draw_prompt() -> void:
	if _pr_pl == null:
		_pr_pl = Retro.Plate.new(prompt_view)
	_pr_pl.clear()
	if _prompt_was == "":
		return
	var parts: Array = []
	for seg in _prompt_was.split("      ", false):
		var sg := (seg as String).strip_edges()
		if sg.begins_with("[") and sg.contains("]"):
			parts.append([sg.substr(1, sg.find("]") - 1), sg.substr(sg.find("]") + 1).strip_edges()])
		elif sg != "":
			parts.append(["", sg])
	var f := UI.font()
	var kf := UI.bold_font()
	var w := 0.0
	for p: Array in parts:
		if str(p[0]) != "":
			w += maxf(kf.get_string_size(str(p[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 16.0, 28.0) + 9.0
		w += f.get_string_size(str(p[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x + 26.0
	w -= 26.0
	var x := -w * 0.5
	_pr_pl.paint(Rect2(x - 18.0, -9.0, w + 36.0, 46.0), Retro.PANEL, 0, Color(0, 0, 0, 0.86))
	for p: Array in parts:
		if str(p[0]) != "":
			var kw := maxf(kf.get_string_size(str(p[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 16.0, 28.0)
			_pr_pl.paint(Rect2(x, 0.0, kw, 28.0), Retro.ENAMELLED, 0, Retro.KEY)
			prompt_view.draw_string(kf, Vector2(x, 20.0), str(p[0]), HORIZONTAL_ALIGNMENT_CENTER, kw, 17, Color("#151312"))
			x += kw + 9.0
		prompt_view.draw_string(f, Vector2(x, 21.0), str(p[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 19, UI.TEXT)
		x += f.get_string_size(str(p[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x + 26.0


# ================================================================== fusion at the capsule (Dec 21)
## 0 at the capsule with empty hands: the planet's lab opens right here - the animals in the hold
## go in, you choose 3, and the creature that comes out stands next to you
var step_label: Label
var _step_t := 0.0
var companion: Node3D = null
var lab: GenmodLab = null


func _open_lab() -> void:
	if lab != null and is_instance_valid(lab):
		return
	Game.unload_cargo()
	_capture(false)
	lab = GenmodLab.open(self, pid, _on_fused)
	lab.tree_exited.connect(func():
		lab = null
		if is_inside_tree() and window == null and quests == null:
			_capture(true))


func _on_fused(u: Dictionary) -> void:
	if lab != null and is_instance_valid(lab):
		lab.queue_free()
	await _pod_show(u)


## (Dec 21) THE NEW CREATURE: it appears out of a cloud beside the capsule (banner: NEW
## CREATURE!), then you build its flight pod around it - thruster and fins, the glass hull, the
## nose cone, a piece with every hammer blow - and the pod lifts off on a flame and flies up to
## your ship. On the ship you crack it open.
func _pod_show(u: Dictionary) -> void:
	if pilot.inside:
		pilot.quick = true
		pilot.get_out()
		pilot.quick = Game.autotest or tour
	if riding:
		_dismount()
	if held:
		_put_down()
	cine_on = true
	cine_ang = 0.0
	cine_speed = 0.12
	explorer.controls = false
	explorer.process_mode = Node.PROCESS_MODE_DISABLED
	var cu := capsule.up()
	var side := capsule.right()
	var spot := world.ground_point(capsule.position + side * 2.4)
	var pod := Node3D.new()
	world.add_child(pod)
	pod.global_transform = Transform3D(SphereTerrain.surface_basis(spot.normalized(), 0.0), spot)
	# 1. a cloud bursts open - the creature steps out of it
	_cloud(spot + cu * 0.8, 1.0)
	world.play_sfx("burst", 1.0, spot, 14.0)
	var m := CreatureForge.build(u["species"], int(u.get("id", 0)), false, CreatureSprites.tier_of(u), AnimalTraits.dna_of(u), BattleActors.role_of(u))
	pod.add_child(m)
	# (its real size: the pod is then built to fit it - about 1.4 m tall, at most 1.7 m wide)
	var box := CreatureStage.bounds(m)
	var reach := float(m.get_meta("reach", box.size.x * 0.6))
	var ms := minf(1.45 / maxf(box.size.y, 0.05), 0.82 / maxf(reach, 0.05))
	var pod_r := maxf(0.55, reach * ms + 0.10)
	var pod_h := box.size.y * ms + 0.24
	var bc := box.get_center()
	m.position = Vector3(-bc.x * ms, POD_FLOOR - box.position.y * ms, -bc.z * ms)
	m.scale = Vector3.ONE * 0.01
	await get_tree().create_timer(0.35).timeout
	if not is_inside_tree():
		return
	var pop := m.create_tween()
	pop.tween_property(m, "scale", Vector3.ONE * ms, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	m.play("special")
	var lt := OmniLight3D.new()
	lt.light_color = Color(1.0, 0.6, 0.9)
	lt.light_energy = 6.0
	lt.omni_range = 12.0
	world.add_child(lt)
	lt.global_position = spot + cu * 1.6
	lt.create_tween().tween_property(lt, "light_energy", 0.0, 1.5)
	for j in 8:
		var a := j * TAU / 8.0
		Effects.sparks(world, spot + (side * cos(a) + capsule.heading * sin(a)) * 0.9 + cu * 0.9, cu, 0.9)
	world.play_sfx("chirp", 1.6)
	var banner := _creature_banner(u)
	await get_tree().create_timer(1.8).timeout
	if not is_inside_tree():
		return
	# 2. you build its flight pod around it: four pieces, four blows
	var hammer := _make_hammer()
	explorer.suit.hand_r.add_child(hammer)
	hammer.position = Vector3(0.017, -0.066, -0.05)
	explorer.suit.gripping = true
	explorer.suit.show_mode(true)
	var stand := world.ground_point(spot + capsule.heading * 1.6)
	var from := explorer.position
	var hop := create_tween()
	var mover := func(f: float) -> void: explorer.position = from.lerp(stand, f) + cu * sin(f * PI) * 0.7
	explorer.on_ground = false
	hop.tween_method(mover, 0.0, 1.0, 0.42)
	await hop.finished
	explorer.on_ground = true
	if not is_inside_tree():
		return
	var eu := stand.normalized()
	var hd := spot - stand
	hd = (hd - eu * hd.dot(eu)).normalized()
	explorer.heading = hd
	explorer.basis = Basis(eu.cross(hd).normalized(), eu, hd)
	var parts := _pod_parts(pod_r, pod_h)
	for k in parts.size():
		var sw := create_tween()
		explorer.suit.play("hammer", 0.36)
		sw.tween_interval(0.25)
		await sw.finished
		if not is_inside_tree():
			return
		var part: Node3D = parts[k]
		pod.add_child(part)
		var to_s := part.scale
		part.scale = to_s * 0.05
		part.create_tween().tween_property(part, "scale", to_s, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		Effects.sparks(world, spot + cu * (0.3 + 0.5 * k), -hd, 1.0)
		world.play_sfx("clank", 0.75, spot, 12.0)
		await get_tree().create_timer(0.12).timeout
	hammer.queue_free()
	explorer.suit.gripping = false
	explorer.suit.show_mode(false)
	# 3. lift-off: the thruster lights, smoke, the pod climbs away towards the ship
	var flame := _pod_flame()
	pod.add_child(flame)
	var fl := OmniLight3D.new()
	fl.light_color = Color(1.0, 0.6, 0.25)
	fl.light_energy = 5.0
	fl.omni_range = 10.0
	pod.add_child(fl)
	fl.position = Vector3(0, -0.3, 0)
	_cloud(spot + cu * 0.2, 0.8)
	world.play_sfx("burst", 0.9, spot, 14.0)
	shake = maxf(shake, 0.25)
	await get_tree().create_timer(0.6).timeout
	if not is_inside_tree():
		return
	var start := pod.global_position
	var climb := create_tween()
	var lift := func(f: float) -> void: pod.global_position = start + cu * (f * f * 120.0)
	climb.tween_method(lift, 0.0, 1.0, 2.6).set_trans(Tween.TRANS_LINEAR)
	var smoke_t := 0.0
	while climb.is_running():
		await get_tree().process_frame
		if not is_inside_tree():
			return
		smoke_t -= get_process_delta_time()
		if smoke_t <= 0.0 and pod.global_position.distance_to(start) < 40.0:
			smoke_t = 0.12
			_cloud(pod.global_position - cu * 0.4, 0.35)
	pod.queue_free()
	lt.queue_free()
	if is_instance_valid(banner):
		var bt := banner.create_tween()
		bt.tween_property(banner, "modulate:a", 0.0, 0.5)
		bt.tween_callback(banner.queue_free)
	cine_on = false
	explorer.process_mode = Node.PROCESS_MODE_INHERIT
	explorer.controls = true
	show_toast("%s's pod is flying up to your ship - crack it open there (galaxy map)!" % u["name"], UI.PINK)


## A puff of cloud: soft white balls that swell and fade
func _cloud(at: Vector3, k: float) -> void:
	Smoke.burst(world, at, k, Color(0.96, 0.94, 1.0), 18, 1.9)


## The flight pod's pieces (in the order you build them): thruster with fins, the lower hull ring,
## the glass hull (the creature looks out), the nose cone with a beacon - sized to the creature:
## r = the hull's radius, hh = the glass hull's height (the creature stands on POD_FLOOR)
const POD_FLOOR := 0.68


func _pod_parts(r: float, hh: float) -> Array:
	return PodModel.parts(r, hh)


## The thruster flame (under the pod)
func _pod_flame() -> Node3D:
	var f := Jet.make(0.34, 1.7)
	f.position = Vector3(0, 0.02, 0)
	return f


## The big banner over the pod: NEW CREATURE! - its name and kind
func _creature_banner(u: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.position = Vector2(0, 150)
	box.size = Vector2(1280, 120)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(box)
	var t1 := UI.label("NEW CREATURE!", 46, UI.PINK)
	t1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t1.add_theme_color_override("font_outline_color", Color.BLACK)
	t1.add_theme_constant_override("outline_size", 10)
	box.add_child(t1)
	var t2 := UI.label("%s  ·  %s%s" % [u["name"], Game.species_name(u), "  ·  LEGEND" if u.get("legend", false) else ""], 24, UI.GOLD)
	t2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t2.add_theme_color_override("font_outline_color", Color.BLACK)
	t2.add_theme_constant_override("outline_size", 7)
	box.add_child(t2)
	box.pivot_offset = Vector2(640, 60)
	box.scale = Vector2(0.3, 0.3)
	box.create_tween().tween_property(box, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return box


## The new creature appears next to you - and follows you around on this planet
func _spawn_companion(u: Dictionary) -> void:
	if companion != null and is_instance_valid(companion):
		companion.queue_free()
	var m := CreatureForge.build(u["species"], int(u.get("id", 0)), false, CreatureSprites.tier_of(u), AnimalTraits.dna_of(u), BattleActors.role_of(u))
	var holder := Node3D.new()
	holder.add_child(m)
	# about twice as tall as you
	var k := (Explorer.HEIGHT * 1.9) / maxf(m.size, 0.2)
	m.scale = Vector3.ONE * k
	world.add_child(holder)
	var me := explorer.position
	var spot := world.ground_point(me + explorer.right() * 2.6 + explorer.heading * 1.5)
	holder.global_position = spot
	_face_companion(holder, me)
	companion = holder
	companion.set_meta("model", m)
	m.play("special")
	Effects.sparks(world, spot + spot.normalized() * 1.0, spot.normalized(), 1.2)
	world.play_sfx("chirp", 1.4)
	show_toast("%s, your new %s, stands beside you - it follows you on this planet." % [u["name"], Game.species_name(u)], UI.PINK)


func _face_companion(h: Node3D, look_at_p: Vector3) -> void:
	var u := h.global_position.normalized()
	var f := look_at_p - h.global_position
	f -= u * f.dot(u)
	if f.length() < 0.01:
		return
	f = f.normalized()
	h.global_transform.basis = Basis(u.cross(f).normalized(), u, f)


func _update_companion(delta: float) -> void:
	if companion == null or not is_instance_valid(companion):
		return
	var m: CreatureModel = companion.get_meta("model")
	var me := riding.position if riding else explorer.position
	var d := companion.global_position.distance_to(me)
	if d > 40.0:
		companion.global_position = world.ground_point(me - explorer.heading * 4.0)
		return
	if d > 4.5:
		var dir := me - companion.global_position
		var u := companion.global_position.normalized()
		dir -= u * dir.dot(u)
		var sp := 5.5 if d > 10.0 else 3.2
		companion.global_position = world.ground_point(companion.global_position + dir.normalized() * sp * delta)
		_face_companion(companion, me)
		if m.state != ("run" if sp > 4.0 else "walk"):
			m.play("run" if sp > 4.0 else "walk")
	elif m.state == "walk" or m.state == "run":
		m.play("idle")


## The compass strip: a band across the top; everything that matters is a mark on it at its
## direction (the middle = straight ahead, the edges = 90 degrees to the side), with its distance:
## your capsule, the shelter, the mine (or its crate), your creature, your animals, the target
var compass: Control


func _draw_compass() -> void:
	if world == null or not ready_done or mode != "foot":
		return
	var w := compass.size.x
	var h := compass.size.y
	# a thin scale that fades out to both sides
	for k in range(-18, 19):
		var f := absf(k) / 18.0
		var x := w * 0.5 + k * w / 36.0
		var big := k % 6 == 0
		compass.draw_line(Vector2(x, 10.0 if big else 12.0), Vector2(x, 18.0 if big else 16.0), Color(1, 1, 1, (0.65 if big else 0.32) * (1.0 - f * f)), 1.4 if big else 1.0, true)
	compass.draw_colored_polygon(PackedVector2Array([Vector2(w * 0.5 - 5, 0), Vector2(w * 0.5 + 5, 0), Vector2(w * 0.5, 6)]), Color(1, 1, 1, 0.9))
	var me := riding.position if riding else explorer.position
	var u := me.normalized()
	var fwd := explorer.look_dir()
	fwd = (fwd - u * fwd.dot(u)).normalized()
	var rt := fwd.cross(u)
	var marks: Array = []
	marks.append([capsule.position, "Capsule", UI.CYAN])
	var rp := world.terrain.refuge_point()
	if rp != Vector3.ZERO:
		marks.append([rp, "Shelter", Color("#ea9949")])
	if crate != null and is_instance_valid(crate) and not crate_held:
		marks.append([crate.global_position, "Mine crate", UI.GOLD])
	elif not world.sites.is_empty() and is_instance_valid(world.sites[0]) and not (world.sites[0] as BuildSite).building().is_empty():
		marks.append([(world.sites[0] as BuildSite).global_position, "Mine", UI.SHARD])
	if companion != null and is_instance_valid(companion):
		marks.append([companion.global_position, "Creature", UI.PINK])
	for a in _my_animals():
		marks.append([(a as Wildlife).position, (a as Wildlife).title, Color("#c8a070")])
	if nav_on and not nav_targets.is_empty():
		var tg: Dictionary = nav_targets[nav_i % nav_targets.size()]
		var tp: Vector3 = tg.get("cached", tg["pos"]) if str(tg["kind"]) == "animal" else tg["pos"]
		if tp != Vector3.ZERO:
			marks.append([tp, "", Color(tg["col"])])
	var font := UI.font()
	var used: Array = []
	var seen: Array = []
	for m: Array in marks:
		var p: Vector3 = m[0]
		# the navigator often points at something that is already on the strip
		var twice := false
		for q: Vector3 in seen:
			if q.distance_to(p) < 6.0:
				twice = true
		if twice:
			continue
		seen.append(p)
		var to := p - me
		to -= u * to.dot(u)
		var dist := me.normalized().angle_to(p.normalized()) * world.radius
		if dist < 2.0 or to.length() < 0.01:
			continue
		var ang := atan2(to.dot(rt), to.dot(fwd))
		var x := w * 0.5 + clampf(ang / (PI * 0.5), -1.0, 1.0) * w * 0.5
		var col: Color = m[2]
		var behind := absf(ang) > PI * 0.5
		var r := 6.0 if not behind else 4.0
		compass.draw_circle(Vector2(x, 14), r + 1.5, Color(0, 0, 0, 0.8))
		compass.draw_circle(Vector2(x, 14), r, col if not behind else Color(col, 0.5))
		var txt := ("%s %d m" % [m[1], int(dist)]) if str(m[1]) != "" else ("%d m" % int(dist))
		var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var tx := Vector2(clampf(x - tw * 0.5, 0.0, w - tw), h - 9)
		var moved := true
		while moved:
			moved = false
			for r2: Rect2 in used:
				if r2.intersects(Rect2(tx.x - 4.0, tx.y - 11.0, tw + 8.0, 13.0)):
					tx.y += 14.0
					moved = true
		used.append(Rect2(tx.x, tx.y - 11.0, tw, 13.0))
		compass.draw_string_outline(font, tx, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 3, Color(0, 0, 0, 0.55))
		compass.draw_string(font, tx, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(col.lerp(Color.WHITE, 0.35), 0.95 if not behind else 0.6))


## Health (Dec 25): an animal's hit takes more than a third - three in a row and you are out. It
## comes back slowly: after HEAL_WAIT seconds without a scratch, HEAL per second on foot (100 in
## about three minutes), HEAL_IN per second when you sit in your capsule.
const HEAL_WAIT := 12.0
const HEAL := 0.55
const HEAL_IN := 4.0
var hp := 100.0
var hp_bar: Control
var hurt_flash: ColorRect
var _hurt_t := 0.0


## (Dec 24) An animal warns you: rearing up, growling - back off now, or be ready to jump aside
var _warn_w: Wildlife = null
var _warn_t := 0.0
func _on_warned(w: Wildlife) -> void:
	_warn_w = w
	_warn_t = 2.6
	show_toast("The %s %s. Back off - or be ready to jump aside!" % [w.title, str((Nature.DANGER[w.species_id] as Array)[3])], UI.RED)


func _on_struck(damage: float, dir: Vector3, w: Wildlife) -> void:
	var u := explorer.up()
	var fruit := w != null and is_instance_valid(w) and str((Nature.DANGER[w.species_id] as Array)[0]) == "throw"
	var side := clampf(-dir.dot(explorer.right()), -1.0, 1.0)
	if fruit:
		visor.fruit(Color("#c23a22"))
		show_toast("Splat! The %s hit you right in the visor." % w.title, UI.ORANGE)
	else:
		var flat := (dir - u * dir.dot(u)).normalized()
		explorer.vel = flat * minf(4.0 + damage * 0.10, 9.0)
		explorer.fall = 2.2 + damage * 0.045
		explorer.on_ground = false
		visor.hit(damage / 42.0, side)
		world.play_sfx("hurt", 0.6)
	_ko_by = w.title if w != null and is_instance_valid(w) else ""
	_on_hurt(damage)


## An orb has caught an animal: a good throw is worth something
func on_caught(w: Wildlife, dist: float) -> void:
	shake = maxf(shake, 0.12)
	Orders.event("caught", {"id": w.species_id, "pid": pid, "dist": dist, "orbs": Nature.orbs_needed(w.species_id),
		"danger": Nature.DANGER.has(w.species_id), "flying": tame_flyer(w), "fish": w.aquatic(), "nerves": w.mad in ["warn", "go"],
		"run": w.state == "flee" or w.vel_now.length() > 3.0})
	var names: Array = []
	if dist > 18.0:
		names.append("Long shot, %d m" % int(dist))
	if w._alt > 4.0 and tame_flyer(w):
		names.append("Out of the air")
	if w.mad == "go":
		names.append("Nerves of steel")
	elif w.state == "flee" or w.vel_now.length() > 3.0:
		names.append("On the run")
	if names.is_empty():
		return
	var co := 15 * (planet_n + 1) * names.size()
	Game.coins += co
	Game.changed.emit()
	_praise("  ·  ".join(names), "+%d coins" % co)


## A strong animal has broken an orb: it runs - or comes for you
func on_broke_free(w: Wildlife, had: int, need: int) -> void:
	shake = maxf(shake, 0.2)
	_praise("The glass cracks  ·  %d of %d" % [had, need], "one more, quick!" if need - had == 1 else "it takes %d orbs in a row" % need)
	if Nature.DANGER.has(w.species_id):
		w.enrage()
	else:
		w.scare()


static func tame_flyer(w: Wildlife) -> bool:
	return w.plan in ["flyer", "skimmer", "floater", "gasbag"] or w.loc in ["wing", "hover"]


## Two short lines under the crosshair that rise and fade
func _praise(a: String, b2: String) -> void:
	var box := VBoxContainer.new()
	box.position = Vector2(440, 392)
	box.size = Vector2(400, 50)
	box.add_theme_constant_override("separation", -3)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	for q: Array in [[a, 21, UI.GOLD], [b2, 15, UI.TEXT]]:
		var l := UI.label(str(q[0]), int(q[1]), q[2])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_shadow(l, 2)
		box.add_child(l)
	box.modulate.a = 0.0
	var tw := box.create_tween()
	tw.tween_property(box, "modulate:a", 1.0, 0.15)
	tw.parallel().tween_property(box, "position:y", 380.0, 1.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(box, "modulate:a", 0.0, 0.5)
	tw.tween_callback(box.queue_free)


## Is there a storm / the planet's hazard right now (0..1)? For the visor and the sounds
func storm_k() -> float:
	var k := clampf(float(world.weather.dark), 0.0, 1.0) if world.weather else 0.0
	if hz_state == "active":
		k = maxf(k, 0.85)
	return k


## Looking out from inside the capsule
func inside_view() -> bool:
	return pilot != null and pilot.inside


var _ko_by := ""

func _on_hurt(amount: float) -> void:
	if sheltering or cine_on or leaving:
		return
	hp = maxf(0.0, hp - amount)
	_hurt_t = HEAL_WAIT
	shake = maxf(shake, clampf(amount / 40.0, 0.2, 0.8))
	world.play_sfx("impact", clampf(0.5 + amount / 40.0, 0.5, 1.0))
	hurt_flash.color.a = clampf(amount / 80.0, 0.2, 0.6)
	hurt_flash.create_tween().tween_property(hurt_flash, "color:a", 0.0, 0.6)
	if hp <= 0.0:
		_fall_out()
	elif amount > 25.0 and _ko_by == "":
		show_toast("Ouch! That was a long fall - careful on the cliffs.", UI.RED)
		visor.hit(amount / 60.0, 0.0)
	elif hp < 40.0 and not _low_told:
		_low_told = true
		show_toast("One more hit and you are out. You heal slowly - sit in your capsule to rest.", UI.RED)
	_ko_by = _ko_by if hp <= 0.0 else ""
var _low_told := false


## Fell too far: you wake up next to your capsule
func _fall_out() -> void:
	if riding:
		_dismount()
	if held:
		_put_down()
	fade.color = Color(0, 0, 0, 0.0)
	fade_text.text = "You fell too far..." if _ko_by == "" else "The %s knocked you out..." % _ko_by
	_ko_by = ""
	var free_n := orbs.spill()
	if free_n > 0:
		fade_text.text += "\nYour orbs broke: %d animal%s ran free." % [free_n, "" if free_n == 1 else "s"]
	fade_text.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, 0.4)
	tw.tween_interval(1.0)
	tw.tween_callback(func():
		hp = 50.0
		explorer.vel = Vector3.ZERO
		explorer.fall = 0.0
		_wake_up())
	tw.tween_property(fade, "color:a", 0.0, 0.8)
	tw.parallel().tween_property(fade_text, "modulate:a", 0.0, 0.8)


func _update_step(delta: float) -> void:
	_hurt_t -= delta
	if _hurt_t <= 0.0 and hp < 100.0:
		hp = minf(100.0, hp + delta * (HEAL_IN if mode == "capsule" else HEAL))
	if hp_bar:
		hp_bar.visible = mode == "foot"
		hp_bar.queue_redraw()
	if compass:
		compass.queue_redraw()
	_step_t -= delta
	if _step_t > 0.0 or step_label == null:
		return
	_step_t = 0.5
	if ready_done and loader == null and not tour:
		_music()
	if _ride_m >= 25.0:
		Orders.event("ride", {"n": int(_ride_m)})
		_ride_m = 0.0
	step_label.text = Game.next_step(pid)


func _dismount() -> void:
	if riding == null:
		return
	var w := riding
	riding = null
	if ride_air:          # got off in mid-jump: the animal lands where it is
		ride_air = false
		w.position = w.position.normalized() * _ride_floor(w.position, w.position.length())
	explorer.process_mode = Node.PROCESS_MODE_INHERIT
	explorer.stand_up()
	if is_instance_valid(w):
		var u := w.position.normalized()
		var side := u.cross(w.heading).normalized()
		var spot := w.position + side * (w.size * 0.8 + 0.35)
		if world.walk_blocked(spot) or world.swim_depth(spot) > 0.3:
			spot = w.position - side * (w.size * 0.8 + 0.35)
		var on_isle := world.isles.floor_r(spot, w.position.length(), 0.4) if world.isles else -INF
		explorer.set_down(spot, explorer.heading)
		if on_isle > explorer.position.length():
			explorer.position = spot.normalized() * on_isle
		w.set_ridden(false)
		if w.flies():
			# a flyer lands you gently: from up high you would fall
			w.position = w.position.normalized() * (world.walk_radius(w.position) + 0.3)
	_set_mode("foot")


## The ground under a mount: the planet's, or the top of a floating island it stands on
func _ride_floor(p: Vector3, feet: float) -> float:
	var g := world.walk_radius(p)
	return maxf(g, world.isles.floor_r(p, feet, 0.35)) if world.isles else g


## Every frame while riding: the animal goes where you look (W / S / A / D), Shift makes it run;
## flyers also climb (Space) and sink (C). Land animals stay on the ground and stop at water,
## lava and walls they can't climb.
func _update_ride(delta: float) -> void:
	if riding == null:
		return
	if not is_instance_valid(riding) or mode != "foot":
		riding = null
		explorer.process_mode = Node.PROCESS_MODE_INHERIT
		explorer.stand_up()
		return
	var w := riding
	var u := w.position.normalized()
	var free := (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or test_input) and window == null and quests == null
	var fwd := 0.0
	var side := 0.0
	var climb := 0.0
	var fast := false
	if free:
		fwd = float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S)) * 0.5
		side = float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
		fast = Input.is_physical_key_pressed(KEY_SHIFT)
		climb = float(Input.is_physical_key_pressed(KEY_SPACE)) - float(Input.is_physical_key_pressed(KEY_C))
	# (Dec 22) Space makes a walking or swimming mount jump - higher for hoppers, bigger animals jump further
	var space_now := free and Input.is_physical_key_pressed(KEY_SPACE)
	if space_now and not ride_space_was and not w.flies() and not ride_air:
		ride_air = true
		ride_air_r = w.position.length()
		ride_jump_v = (7.2 if w.plan == "hopper" else 5.6) + clampf(w.size, 0.3, 2.0) * 0.8
		world.play_sfx("jump", 0.55, null, 7.0, clampf(1.2 - w.size * 0.15, 0.7, 1.2))
		if randf() < 0.35:
			world.ears.call_of(w, 0.6)
		if w.water_mount() and world.swim_depth(w.position) > 0.2:
			world.splash(w.position, 0.6)
	ride_space_was = space_now
	var h := explorer.heading - u * explorer.heading.dot(u)
	h = h.normalized() if h.length() > 0.01 else w.heading
	var right := u.cross(h).normalized()
	var top_speed := clampf(w.speed * 3.2, 2.2, 5.5) * (1.8 if fast else 1.0)
	if w.flies():
		top_speed *= 1.3
	var wish := (h * fwd - right * side)
	if wish.length() > 1.0:
		wish = wish.normalized()
	ride_vel = ride_vel.move_toward(wish * top_speed, (7.0 if fwd != 0.0 or side != 0.0 else 9.0) * delta)
	ride_vel -= u * ride_vel.dot(u)
	# (Dec 26) a tsunami carries a swimming animal along while it goes under it
	var on_sea := w.water_mount() and world.water != null and world.terrain.is_sea(u)
	var carried: Vector3 = world.water.drag(w.position) if on_sea else Vector3.ZERO
	var nxt := w.position + (ride_vel + carried) * delta
	_ride_m += ride_vel.length() * delta
	var ground := _ride_floor(nxt, w.position.length())
	if world.isles:
		var ko := world.isles.keep_out(w.position, nxt, w.seat_height() + 0.9, w.size * 0.35, 0.3)
		nxt = ko[0]
		if ko[1]:
			ride_jump_v = minf(ride_jump_v, 0.0)
			ride_alt = maxf(ride_alt - 2.0 * delta, 0.4)
	if w.flies():
		ride_air = false
		ride_alt = clampf(ride_alt + climb * 2.5 * delta, 0.4, 28.0)
		ground = world.walk_radius(nxt)
		var over := world.isles.floor_r(nxt, w.position.length(), 0.6) if world.isles else -INF
		if ground + ride_alt < over + 0.4:
			ride_alt = over + 0.4 - ground        # flying low over a floating island
		nxt = nxt.normalized() * (ground + ride_alt)
	elif ride_air:
		# in the air: forward momentum stays, gravity pulls it down; it lands on ledges and rocks
		# it jumped over, but a wall higher than the jump still stops it
		ride_jump_v -= 15.0 * delta
		ride_air_r += ride_jump_v * delta
		var floor_r := maxf(ground, world.water_top(nxt) - w.size * 0.32) if w.water_mount() and world.swim_depth(nxt) > w.size * 0.25 else ground
		if ground > ride_air_r + 0.25 or world.walk_blocked(nxt):
			nxt = w.position
			ride_vel *= 0.3
			floor_r = maxf(_ride_floor(nxt, w.position.length()), floor_r)
		if ride_air_r <= floor_r:
			ride_air = false
			ride_air_r = floor_r
			var land := nxt.normalized() * floor_r
			if world.swim_depth(nxt) > 0.3:
				world.splash(land, 0.8)
			else:
				# (Dec 25: only a little dust under its feet - there used to be a ball of fire)
				var fall := clampf(-ride_jump_v / 9.0, 0.3, 1.2)
				Smoke.burst(world, land + land.normalized() * 0.08, (0.22 + clampf(w.size, 0.3, 3.0) * 0.16) * fall, Smoke.dust_color(pid), 7, 1.1, 0.55)
				world.play_sfx("land", clampf(0.3 + 0.2 * fall + w.size * 0.12, 0.3, 1.0), null, 7.0, clampf(1.3 - w.size * 0.2, 0.75, 1.25))
			shake = maxf(shake, 0.15 + w.size * 0.1)
		nxt = nxt.normalized() * ride_air_r
	elif w.water_mount() and world.swim_depth(nxt) > w.size * 0.25:
		# a swimming mount: it paddles across, its back just above the water
		var surf := world.water_top(nxt)
		if world.walk_blocked(nxt) and world.swim_depth(nxt) <= 0.0:
			nxt = w.position
			ride_vel *= 0.3
		# it rides on the water as it is: up the face of a wave, over the crest, down its back - and if
		# the crest falls away under it, it flies for a moment
		var on := surf - w.size * 0.32
		var now_r := w.position.length()
		if _sea_r <= 0.0 or absf(_sea_r - now_r) > 3.0:
			_sea_v = 0.0
		if now_r > on + 0.05:
			_sea_v = maxf(minf(_sea_v, 3.0) - 13.0 * delta, -11.0)
			now_r = maxf(now_r + _sea_v * delta, on)
			if now_r <= on and _sea_v < -4.0:
				world.splash(nxt.normalized() * surf, 1.0)
				shake = maxf(shake, 0.3)
		else:
			var up_v := clampf((on - now_r) * 11.0, 0.0, 13.0)
			_sea_v = lerpf(_sea_v, up_v, minf(1.0, delta * 10.0))
			now_r = maxf(now_r + _sea_v * delta, on - 0.45)
		_sea_r = now_r
		nxt = nxt.normalized() * maxf(world.walk_radius(nxt), now_r)
		w.swim_k = move_toward(w.swim_k, 1.0, delta * 2.0)
		if fmod(t, 0.6) < delta and ride_vel.length() > 0.5:
			world.splash(nxt.normalized() * surf, 0.35)
	else:
		if w.water_mount():
			w.swim_k = move_toward(w.swim_k, 0.0, delta * 2.0)
		var here := _ride_floor(w.position, w.position.length())
		var step := (nxt - w.position).length()
		var blocked := world.walk_blocked(nxt) or world.swim_depth(nxt) > w.size * 0.9
		if step > 0.0001 and ground - here > step * 1.3:
			blocked = true                       # too steep to climb
		if not blocked:
			for o: Array in world.obstacles_near(nxt):
				if o.size() > 2 and int(o[2]) >= 2:
					continue
				var c: Vector3 = o[0]
				var dq := nxt - c
				var flat := dq - u * dq.dot(u)
				var rr := float(o[1]) + w.size * 0.35
				if flat.length() < rr and dq.dot(u) < float(o[1]) * 3.0:
					nxt += flat.normalized() * (rr - flat.length())
		if blocked:
			nxt = w.position
			ride_vel *= 0.3
		var g2 := _ride_floor(nxt, w.position.length())
		if here - g2 > 0.7:
			# walked over the rim of an island: it falls
			ride_air = true
			ride_air_r = here
			ride_jump_v = 0.0
			g2 = here
		elif w.water_mount() and w.position.length() - g2 > 0.8:
			# a wave has carried it onto the beach and runs out under it: it comes down, it does not snap
			ride_air = true
			ride_air_r = w.position.length()
			ride_jump_v = minf(_sea_v, 1.5)
			g2 = ride_air_r
		nxt = nxt.normalized() * g2
	w.position = nxt
	var nu := nxt.normalized()
	var mv := ride_vel - nu * ride_vel.dot(nu)
	if mv.length() > 0.2:
		w.heading = w.heading.slerp(mv.normalized(), minf(1.0, delta * 6.0)).normalized()
	w.heading = (w.heading - nu * w.heading.dot(nu)).normalized()
	w.moving = clampf(mv.length() / maxf(top_speed * 0.5, 0.1), 0.0, 1.0)
	w.basis = Basis(nu.cross(w.heading).normalized(), nu, w.heading)
	# on the water it lies as the water lies: nose up on the face of the wave, nose down behind it
	var lean := Vector2.ZERO
	if on_sea and w.swim_k > 0.3 and not ride_air:
		var a := 0.8 + w.size * 0.5
		lean = Vector2(world.wave_at(nxt - w.heading * a) - world.wave_at(nxt + w.heading * a), world.wave_at(nxt - w.basis.x * a) - world.wave_at(nxt + w.basis.x * a)) / (2.0 * a)
		lean = Vector2(clampf(atan(lean.x), -0.62, 0.62), clampf(atan(lean.y), -0.45, 0.45)) * w.swim_k
	sea_lean = sea_lean.lerp(lean, minf(1.0, delta * 5.0))
	sea_rot = Basis.IDENTITY
	if sea_lean.length() > 0.004:
		var flat := w.basis
		w.basis = flat * Basis(Vector3.RIGHT, sea_lean.x) * Basis(Vector3.BACK, -sea_lean.y)
		sea_rot = (w.basis * flat.inverse()).orthonormalized()
	if w.plan == "hopper" and mv.length() > 0.3:
		w.hop = fmod(w.hop + delta * 2.2, 1.0)
	# you sit on its back (hips on the back, legs astride - not standing on it)
	explorer.position = nxt + sea_rot * (nu * (w.seat_height() * 0.95 - Explorer.SEAT_DROP))
	explorer.sit_pose(delta, 0.25 + w.size * 0.12)
	# (Dec 26: whoever climbed on out of the water stayed a swimmer - with the eyes in the water)
	explorer.water_state = "land"
	explorer.swim_k = move_toward(explorer.swim_k, 0.0, delta * 3.0)
	explorer.vel = Vector3.ZERO
	explorer.fall = 0.0
	explorer.on_ground = true
	var eh := explorer.heading - nu * explorer.heading.dot(nu)
	explorer.heading = eh.normalized() if eh.length() > 0.01 else w.heading
	explorer.basis = sea_rot * Basis(nu.cross(explorer.heading).normalized(), nu, explorer.heading)
	if mv.length() > 2.5 and fmod(t, 0.5) < delta:
		world.make_noise(nxt, 0.8)


var _sea_r := 0.0                # how high the swimming mount is, how fast it rises or falls
var _sea_v := 0.0
var sea_rot := Basis.IDENTITY
var sea_lean := Vector2.ZERO     # how the water tilts it (forwards, sideways)


func _pick_up(w: Wildlife) -> void:
	var why := w.carry_reason()
	if why != "":
		show_toast(why, UI.ORANGE)
		return
	held = w
	# caught now: the weather, the time of day and the place give it its trait
	var in_water := explorer.underwater() or explorer.water_state in ["swim", "seabed"]
	held_trait = CatchTraits.on_planet(world, w, in_water)
	if held_trait != "":
		show_toast("Caught: %s" % CatchTraits.label(held_trait), CatchTraits.color(held_trait))
	hold_yaw = PI * 0.5                # side view (right mouse / wheel turns it)
	hold_pitch = 0.0
	inspect_t = 0.0
	w.set_held(true)
	world.play_sfx("chirp", 0.5)
	world.ears.call_of(w, 0.6)
	# (Dec 18: no description panel while you hold it - the field guide has it all)
	inspect_panel.visible = false


func _put_down() -> void:
	if held == null:
		return
	var w := held
	var front := explorer.position + explorer.heading * 0.2
	var in_sea := explorer.sea_depth(front) > 0.2
	# land animals can't be let go in deep water
	if in_sea and not w.aquatic():
		show_toast("The %s can't swim - carry it back to land first." % w.title, UI.ORANGE)
		return
	held = null
	explorer.carrying = false
	inspect_panel.visible = false
	w.set_held(false)
	if in_sea:
		w.position = front
		w.swim_goal = clampf(world.water_radius() - front.length(), 0.3, 6.0)
		w.swim_depth = w.swim_goal
		show_toast("You let the %s go - it swims away." % w.title, UI.CYAN)
	else:
		if world.walk_blocked(front) and explorer.sea_depth(front) <= 0.0:
			front = explorer.position
		w.position = world.ground_point(front)
		if w.aquatic():
			show_toast("The %s can't live on land - it flops back towards the water." % w.title, UI.ORANGE)
		else:
			show_toast("You set the %s down." % w.title, UI.CYAN)
	w.heading = -explorer.heading
	var wu := w.position.normalized()
	w.heading = (w.heading - wu * w.heading.dot(wu)).normalized()
	w.basis = Basis(wu.cross(w.heading).normalized(), wu, w.heading).orthonormalized()


## The held animal lies in the explorer's hands (both arms forward), seen from the side - in
## third person and in first person alike (there you see your own arms holding it)
func _update_held(delta: float) -> void:
	if held == null:
		return
	if not is_instance_valid(held) or mode != "foot":
		_put_down()
		return
	explorer.carrying = not explorer.swimming
	var eb := explorer.basis
	var u := explorer.up()
	# (big animals are held a bit smaller than life so they don't hide you or fill the view;
	# in first person a bit smaller still, it is right in front of your eyes)
	# (Dec 18) held in one hand: beside you on the right in third person (so you see it from
	# behind), and in first person low on the right of the view like an item in Minecraft
	var sc := clampf((0.24 if first_person else 0.42) / maxf(held.size, 0.01), 0.2, 1.1)
	var rest: Vector3
	if explorer.swimming:
		rest = explorer.position + explorer.heading * (0.25 + held.size * sc * 0.2)
		held.global_position = rest - u * held.size * sc * 0.12
	elif first_person:
		var ex := _eye_transform()
		rest = ex * Vector3(0.3, -0.27, -0.62)
		held.global_position = rest - u * held.size * sc * 0.3
	else:
		rest = explorer.hand_r_point() + explorer.right() * held.size * sc * 0.15
		# (hangs from the hand: the hand holds it at its back)
		held.global_position = rest - u * held.size * sc * 0.55
	held.basis = (eb * Basis(Vector3.UP, hold_yaw) * Basis(Vector3.RIGHT, hold_pitch)).scaled(Vector3.ONE * sc)
	# inspection: after holding it for a moment you learn everything about it
	inspect_t += delta
	var sp: Dictionary = held.sp
	var known := Game.is_found(pid, "inspected:" + held.species_id)
	if not known and inspect_t > 2.5:
		Game.mark_found(pid, "inspected:" + held.species_id)
		Game.mark_found(pid, held.key)
		show_toast("Species inspected: %s" % held.title, UI.GREEN)
		known = true
	# an animal sample (every species once): 3 samples of a planet's animals become a
	# fighting creature of its element on the ship
	if inspect_t > 2.5 and inspect_t - delta <= 2.5 and held.carry_reason() == "":
		show_toast("Carry the %s to your capsule and press 0 to board it (hold: %d / %d)." % [held.title, Game.cargo.size(), Game.CARGO_MAX], UI.CYAN)
	var txt := ""
	if held_trait != "":
		txt = "CAUGHT: %s\nA creature made from it keeps this.\n\n" % CatchTraits.label(held_trait)
	else:
		txt = "An ordinary catch (no trait). Storms, rain, snow, night, dusk, deep water, mountains or giant animals give one.\n\n"
	if known:
		txt += "%s\nNative to %s\n\n%s\n" % [held.title, pl["name"], sp["desc"]]
		for tr: String in sp.get("traits", []):
			txt += "\n·  " + tr
	else:
		txt += "Unknown species\nNative to %s\n\nInspecting...  %d%%" % [pl["name"], int(clampf(inspect_t / 2.5, 0.0, 1.0) * 100.0)]
	txt += "\n\nRight mouse + move / wheel: turn it   ·   1: put it down   ·   0 at the capsule: take it aboard"
	inspect_label.text = txt


func _on_impact(kind: String, strength: float, message: String) -> void:
	shake = maxf(shake, clampf(strength * 0.15, 0.0, 1.0))
	if kind == "crash":
		shake = 1.6
		_banner("CAPSULE CRASHED!\nControls are dead.  Press R to repair (free and instant).", UI.RED)
	if message != "":
		var col := UI.GREEN if kind == "perfect" else (UI.RED if kind in ["crash", "failed"] else (UI.CYAN if kind == "info" else UI.ORANGE))
		show_toast(message, col)


func _banner(text: String, col: Color) -> void:
	if banner == null:
		banner = UI.label("", 30, col)
		banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		banner.position = Vector2(140, 210)
		banner.size = Vector2(1000, 100)
		banner.add_theme_color_override("font_shadow_color", Color.BLACK)
		banner.add_theme_constant_override("shadow_offset_x", 3)
		banner.add_theme_constant_override("shadow_offset_y", 3)
		add_child(banner)
	banner.text = text
	banner.add_theme_color_override("font_color", col)
	banner.modulate.a = 1.0
	banner.visible = true
	var tw := create_tween()
	tw.tween_interval(4.0)
	tw.tween_property(banner, "modulate:a", 0.0, 1.0)


func _on_repaired() -> void:
	capsule.restore()
	show_toast("The capsule is repaired and ready to fly!", UI.GREEN)
	capsule.landed = not (capsule.surfing or capsule.diving)


func open_repair() -> void:
	var c: Dictionary = Game.capsule
	var hull := float(c["hull"])
	if hull >= 100.0 and not bool(c["crashed"]):
		open_window("Capsule", "Hull 100%", "The capsule is in perfect shape.", [["OK", UI.GREY.lightened(0.4), close_window]], UI.CYAN)
		return
	var cost := int(Game.capsule_repair_price()[0])
	var title := "Capsule crashed" if bool(c["crashed"]) else "Capsule damaged"
	var body := "Hull: %d%%\n\nRepair price: %s.\nThe repair is done immediately." % [int(hull), "free" if cost == 0 else "%d coins (you have %d)" % [cost, Game.coins]]
	if bool(c["crashed"]):
		body = "The capsule can't fly until it is repaired.\n\n" + body
	var pay_cb: Variant = null
	if Game.coins >= cost:
		pay_cb = _start_repair
	else:
		body += "\n\nYou need %d more coins - win battles to earn them." % (cost - Game.coins)
	open_window(title, "Pay to repair", body, [
		["Repair now" + ("" if cost == 0 else " for %d coins" % cost), UI.GREEN, pay_cb],
		["Later", UI.GREY.lightened(0.4), close_window],
	], UI.ORANGE)


func _start_repair() -> void:
	close_window()
	var cost := int(Game.capsule_repair_price()[0])
	if Game.coins < cost:
		show_toast("Not enough coins for the repair.", UI.RED)
		return
	if mode == "foot" and not cine_on:
		await _repair_show()
	var why := Game.start_capsule_repair()
	if why != "":
		show_toast(why, UI.RED)


# ================================================================== the repair (Dec 18)
## A quick repair scene, like the upgrades in Tom's games: you hop round the capsule with a
## hammer - three spots, three blows each, sparks fly, the hull jumps - while the camera circles.
var cine_on := false
var cine_ang := 0.0
var cine_speed := 0.4


func _repair_show() -> void:
	if riding:
		_dismount()
	if held:
		_put_down()
	cine_on = true
	cine_ang = 0.0
	cine_speed = 0.42
	explorer.controls = false
	explorer.process_mode = Node.PROCESS_MODE_DISABLED
	var hammer := _make_hammer()
	explorer.suit.hand_r.add_child(hammer)
	hammer.position = Vector3(0.017, -0.066, -0.05)
	explorer.suit.gripping = true
	explorer.suit.show_mode(true)
	var u := capsule.up()
	var dirs: Array = [capsule.right(), capsule.heading, -capsule.right()]
	for i in 3:
		var dir: Vector3 = dirs[i]
		var spot := world.ground_point(capsule.position + dir * 1.7)
		var from := explorer.position
		var hop := create_tween()
		var mover := func(f: float) -> void: explorer.position = from.lerp(spot, f) + u * sin(f * PI) * 0.7
		explorer.on_ground = false
		hop.tween_method(mover, 0.0, 1.0, 0.42)
		await hop.finished
		explorer.on_ground = true
		if not is_inside_tree():
			return
		var eu := spot.normalized()
		var hd := capsule.position - spot
		hd = (hd - eu * hd.dot(eu)).normalized()
		explorer.heading = hd
		explorer.basis = Basis(eu.cross(hd).normalized(), eu, hd)
		for k in 3:
			var sw := create_tween()
			explorer.suit.play("hammer", 0.36)
			sw.tween_interval(0.25)
			await sw.finished
			if not is_inside_tree():
				return
			var hit := capsule.position + dir * 0.85 + u * (0.45 + 0.2 * k)
			Effects.sparks(world, hit, dir, 1.0)
			world.play_sfx("clank", 0.8)
			var pulse := capsule.create_tween()
			pulse.tween_property(capsule, "scale", Vector3.ONE * 1.05, 0.05)
			pulse.tween_property(capsule, "scale", Vector3.ONE, 0.1)
	# done: a burst of sparkle all round the shining capsule
	for j in 6:
		var a := j * TAU / 6.0
		Effects.sparks(world, capsule.position + (capsule.right() * cos(a) + capsule.heading * sin(a)) * 0.9 + u * 1.0, u, 0.8)
	world.play_sfx("chirp", 1.0)
	await get_tree().create_timer(0.6).timeout
	hammer.queue_free()
	explorer.suit.gripping = false
	explorer.suit.show_mode(false)
	cine_on = false
	explorer.process_mode = Node.PROCESS_MODE_INHERIT
	explorer.controls = true


func _make_hammer() -> Node3D:
	return Suit.hammer()


# ================================================================== windows
## Opens the interaction window. buttons: [[text, colour, callable or null (= disabled)], ...]
func open_window(title: String, subtitle: String, body: String, buttons: Array, accent := UI.CYAN) -> void:
	close_window()
	_close_quests()
	var p := UI.panel(accent)
	p.position = Vector2(790, 150)
	p.custom_minimum_size = Vector2(440, 0)
	add_child(p)
	window = p
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	p.add_child(vb)
	vb.add_child(UI.label(title, 24, accent.lerp(UI.TEXT, 0.25)))
	if subtitle != "":
		vb.add_child(UI.wrap_label(subtitle, 14, UI.GOLD, 410))
	vb.add_child(UI.wrap_label(body, 15, UI.TEXT, 410))
	# (Dec 21) many buttons (leaving with several freed planets): two columns, smaller - the
	# panel used to run off the bottom of the screen
	var many := buttons.size() > 5
	var holder: Container = vb
	if many:
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 6)
		vb.add_child(grid)
		holder = grid
	for b: Array in buttons:
		var btn := UI.button(str(b[0]), b[1], Vector2(201, 36) if many else Vector2(410, 40), 14 if many else 16)
		if b[2] == null:
			btn.disabled = true
		else:
			var cb: Callable = b[2]
			btn.pressed.connect(cb)
		holder.add_child(btn)
	vb.add_child(UI.label("E  close", 13, UI.SOFT))
	_capture(false)
	# keep the whole panel on the screen
	_fit_window.call_deferred(p)


func _fit_window(p: Control) -> void:
	if not is_instance_valid(p):
		return
	var hgt := p.get_combined_minimum_size().y
	p.position.y = clampf(minf(150.0, 700.0 - hgt), 12.0, 150.0)


func close_window() -> void:
	if is_instance_valid(window):
		window.queue_free()
	window = null
	if quests == null and not leaving and not get_tree().paused and not tour:
		_capture(true)


func open_animal(w: Wildlife) -> void:
	var is_new := Game.mark_found(pid, w.key)
	if is_new:
		show_toast("New species discovered: %s!" % w.title)
	open_window(w.title, _animal_sub(is_new), str(w.sp["desc"]), [
		["Observe", UI.CYAN, _observe_animal.bind(w)],
		["Ride  (3)" if w.rideable() else "Too small to ride", UI.GOLD, _mount.bind(w) if w.rideable() else null],
		["Feed  (coming soon)", UI.GREEN, null],
		["Help  (coming soon)", UI.PINK, null],
		["Leave", UI.GREY.lightened(0.4), close_window],
	], pl["accent"])


func _animal_sub(is_new: bool) -> String:
	return "Native wildlife of %s%s" % [pl["name"], "  ·  NEW!" if is_new else ""]


func _observe_animal(w: Wildlife) -> void:
	var sp: Dictionary = w.sp
	var mood := "It watches you curiously." if bool(sp.get("curious", false)) else "It keeps its distance - move slowly (no running) to get close."
	var ways := {"walker": "Walks the ground", "hopper": "Hops across the ground", "floater": "Floats through the air",
		"flyer": "Flies low over the land", "swimmer": "Swims in the open sea"}
	var habitat := str(ways.get(str(sp["plan"]), ""))
	if habitat == "" and sp.has("traits"):
		var tr: Array = sp["traits"]
		habitat = str(tr[0]) if not tr.is_empty() else ""
	open_window(w.title, _animal_sub(false), "%s\n\n%s.  %s" % [sp["desc"], habitat, mood], [
		["Feed  (coming soon)", UI.GREEN, null],
		["Leave", UI.GREY.lightened(0.4), close_window],
	], pl["accent"])


func open_object(o: FieldObject) -> void:
	var is_new := Game.mark_found(pid, o.key)
	if is_new:
		show_toast("Discovered: %s!" % o.title)
	open_window(o.title, "Something unusual on %s%s" % [pl["name"], "  ·  NEW!" if is_new else ""], str(o.def["desc"]), [
		["Examine closely", UI.CYAN, _examine_object.bind(o)],
		["Collect a sample  (coming soon)", UI.GREEN, null],
		["Leave", UI.GREY.lightened(0.4), close_window],
	], pl["accent"])


func _examine_object(o: FieldObject) -> void:
	open_window(o.title, "Your scanner hums...", str(o.def["desc"]) + "\n\nThere is more to find out here. (Research comes in a later update.)", [
		["Leave", UI.GREY.lightened(0.4), close_window],
	], pl["accent"])


func open_site(s: BuildSite) -> void:
	if not s.building().is_empty():
		_open_mine(s)


## M on foot: set up the shard mine right here (with the mine equipment from the ship). Where
## you set it up decides how well it survives the planet's danger - nobody tells you how.
func open_mine_setup() -> void:
	if occupied:
		show_toast("Nothing can be built while the Umbra hold %s." % pl["name"], UI.ORANGE)
		return
	if not Game.mine_of(pid).is_empty():
		show_toast("%s already has its shard mine - take it apart there to move it." % pl["name"], UI.ORANGE)
		return
	var kits := int(Game.mine_kits.get(pid, 0))
	var price := Game.mine_kit_price(planet_n)
	if kits <= 0:
		var why := Game.can_buy_kit(planet_n)
		open_window("Shard Mine", "You have %s shards" % Game.shards_text(),
			"You need the mine equipment for %s. Your ship can send it down in a supply pod for %d shards.\n\nThe mine makes %s and holds up to %d; when it is full it stops until you collect." % [pl["name"], price, Game.mine_rate_text(planet_n), Game.mine_cap(planet_n)],
			[["Order the equipment   -   %d shards" % price, UI.CYAN, _order_kit if why == "" else null], ["Leave", UI.GREY.lightened(0.4), close_window]], UI.GOLD)
		return
	if crate == null or not is_instance_valid(crate):
		_spawn_crate(false)
	if crate_held:
		show_toast("Carry the mine crate to a good place and put it down (1) - the mine is set up there.", UI.GOLD)
	else:
		show_toast("Your mine crate stands %d m away (navigator: N). Pick it up (1) and carry it to where the mine should stand." % int(crate.global_position.distance_to(world.player_pos())), UI.GOLD)


func _order_kit() -> void:
	if Game.buy_kit(planet_n):
		close_window()
		_spawn_crate(false)
		show_toast("The mine crate stands next to you: pick it up (1) and carry it to a good place.", UI.GREEN)


## The mine crate: next to the capsule when you land with the equipment on board, or dropped
## from the sky in a supply pod right in front of you when you order it
## The surface you actually stand on above a point: the drawn ground, or the ice / water
## surface (the plain terrain height lies UNDER the snow, ice and lakes of Glacia & co.)
func _surface(p: Vector3) -> Vector3:
	var d := p.normalized()
	return d * world.floor_radius(d * world.radius)


func _spawn_crate(drop: bool) -> void:
	if crate != null and is_instance_valid(crate):
		crate.queue_free()
	crate_held = false
	crate = MineCrate.new()
	world.add_child(crate)
	crate.setup(pl["accent"])
	var base: Vector3
	if mode == "foot":
		base = explorer.global_position + explorer.heading * (4.0 if drop else 3.0)
	else:
		var cp := capsule.global_position
		var side := SphereTerrain.surface_basis(cp.normalized(), 0.0).x
		base = cp + side * 3.5
	var gp := _surface(base)
	var u := gp.normalized()
	crate.basis = SphereTerrain.surface_basis(u, randf() * TAU)
	if drop:
		crate.global_position = gp + u * 70.0
		var trail := MeshInstance3D.new()
		trail.mesh = WorldProps.cyl(0.25, 0.05, 6.0, 8)
		trail.material_override = WorldProps.std(Color("#ffd080"), 0.4, 0.0, Color("#ff9a40"), 3.0, 0.7)
		trail.position = Vector3(0, 3.6, 0)
		crate.add_child(trail)
		var tw := crate.create_tween()
		tw.tween_property(crate, "global_position", gp, 2.2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tw.tween_callback(func():
			if is_instance_valid(trail):
				trail.queue_free()
			shake = maxf(shake, 0.4)
			world.play_sfx("touchdown", 0.8, gp, 14.0)
			Effects.impact(world, gp, u, 0.6, Color("#d8d4cc")))
	else:
		crate.global_position = gp
	_nav_build()


## E next to the capsule while carrying: the animal goes into the hold (a sample for the
## genmod lab on the ship), the mine crate is loaded so you can fly it somewhere else
func _board_load() -> void:
	if crate_held:
		if crate != null and is_instance_valid(crate):
			crate.queue_free()
		crate = null
		crate_held = false
		crate_in_capsule = true
		explorer.carrying = false
		_nav_build()
		show_toast("Mine crate loaded. Fly to a good place - getting out sets it down.", UI.GREEN)
		return
	if held == null:
		return
	var w := held
	var why := Game.board_animal(pid, w.species_id, held_trait)
	if why != "":
		show_toast(why, UI.ORANGE)
		return
	held = null
	explorer.carrying = false
	inspect_panel.visible = false
	world.animals.erase(w)
	w.queue_free()
	world.play_sfx("chirp", 0.6)
	var have := Game.sample_count(pid) + Game.cargo_of(pid)
	if have >= Game.SAMPLES_PER_CREATURE:
		show_toast("%s aboard - you have %d %s animals: press 0 again (empty hands) to fuse them into a creature!" % [w.title, have, pl["name"]], UI.PINK)
	else:
		show_toast("%s%s aboard  -  %d / %d animals for a creature." % [w.title,
			(" (%s)" % CatchTraits.name_of(held_trait)) if held_trait != "" else "", have, Game.SAMPLES_PER_CREATURE], UI.GREEN)
	held_trait = ""


func open_crate(_c: MineCrate) -> void:
	show_toast("Pick the crate up (1), carry it to where the shard mine should stand and put it down (1).", UI.GOLD)


func _pick_crate() -> void:
	if crate == null or not is_instance_valid(crate):
		return
	crate_held = true
	world.play_sfx("chirp", 0.5)
	show_toast("Carry it to a good place - think of the %ss of %s." % [str(PlanetDev.HAZARDS.get(pid, ["danger"])[0]).to_lower(), pl["name"]], UI.GOLD)


func _update_crate() -> void:
	if not crate_held:
		return
	if crate == null or not is_instance_valid(crate) or mode != "foot":
		crate_held = false
		explorer.carrying = false
		return
	explorer.carrying = not explorer.swimming
	var u := explorer.up()
	crate.global_position = explorer.hands_point() + explorer.heading * 0.45 - u * 0.3
	crate.basis = explorer.basis.scaled(Vector3.ONE * (0.75 if first_person else 1.0))


## Putting the crate down: set the mine up right there - or just leave the crate there
func _put_crate_down() -> void:
	var front := explorer.global_position + explorer.heading * 1.2
	if explorer.swimming or explorer.sea_depth(front) > 0.0:
		show_toast("Not in the water - carry the crate to dry land.", UI.ORANGE)
		return
	var gp := _surface(front)
	var u := gp.normalized()
	crate_held = false
	explorer.carrying = false
	crate.basis = Basis.looking_at(explorer.heading, u)
	crate.global_position = gp
	if occupied or not Game.mine_of(pid).is_empty():
		return
	open_window("Set up the shard mine here?", pl["name"],
		"The crate unfolds into the shard mine right here. It makes %s (also while you are away) and holds up to %d.\n\nChoose the place well - you can take the mine apart later and carry it somewhere else." % [Game.mine_rate_text(planet_n), Game.mine_cap(planet_n)],
		[["Set it up here", UI.GREEN, _place_mine], ["Just put the crate down", UI.GREY.lightened(0.4), close_window]], UI.GOLD)


func _place_mine() -> void:
	var p := _surface(crate.global_position if crate != null and is_instance_valid(crate) else explorer.global_position + explorer.heading * 3.0)
	var safety := world.mine_safety(p)
	if Game.autotest:
		print("AUTOTEST mine safety on %s: %s" % [pid, world.last_safety_info])
	var why := Game.build_mine_at(pid, p, safety)
	close_window()
	if why != "":
		show_toast(why, UI.ORANGE)
		return
	world.place_mine_site(p)
	if crate != null and is_instance_valid(crate):
		crate.queue_free()
	crate = null
	_nav_build()
	if hz_state == "calm":
		_hz_next = maxf(_hz_next, randf_range(150.0, 260.0))
	show_toast("Shard mine set up! It holds up to %d shards - come back to collect them." % Game.mine_cap(planet_n), UI.GREEN)


## The shard mine: what it made (until it is full), wrecked or not, take it apart to move it
func _open_mine(s: BuildSite) -> void:
	var m := Game.mine_of(pid)
	if m.is_empty():
		return
	var b: Dictionary = m[1]
	var hz: Array = PlanetDev.HAZARDS.get(pid, ["Danger", "", ""])
	var stock := Game.mine_stock(pid)
	var cap := Game.mine_cap(planet_n)
	var body := ""
	var buttons: Array = []
	if bool(b.get("damaged", false)):
		body = "WRECKED by a %s. %s\n\nIt makes nothing until it is repaired - or take it apart and set it up somewhere better." % [str(hz[0]).to_lower(), hz[1]]
		buttons.append(["Repair   -   %d shards" % Game.repair_price(pid), UI.ORANGE, _mine_repair.bind(s)])
	else:
		body = "Makes %s, also while you are away.\nStored: %d / %d shards%s" % [Game.mine_rate_text(planet_n), stock, cap,
			"  -  FULL: it has stopped until you collect." if stock >= cap else "."]
		buttons.append(["Collect %d shards" % stock, UI.GREEN, _mine_collect.bind(s) if stock > 0 else null])
	var held_n := int(b.get("held", 0))
	if held_n > 0:
		body += "\n\nIt has come through %d %s%s here." % [held_n, str(hz[0]).to_lower(), "" if held_n == 1 else "s"]
	buttons.append(["Take it apart (to move it)", UI.CYAN, _mine_dismantle.bind(s)])
	buttons.append(["Leave", UI.GREY.lightened(0.4), close_window])
	open_window("Shard Mine", "%s  ·  you have %s shards" % [pl["name"], Game.shards_text()], body, buttons, UI.GREEN)


func _mine_collect(s: BuildSite) -> void:
	var got := Game.collect_mine(pid)
	show_toast("+%d shards" % got, UI.GREEN)
	_open_mine(s)


func _mine_dismantle(s: BuildSite) -> void:
	var at := s.global_position
	var got := Game.dismantle_mine(pid)
	world.remove_mine_site()
	close_window()
	# the mine folds back into its crate, standing where the mine stood
	_spawn_crate(false)
	crate.global_position = _surface(at)
	crate.basis = SphereTerrain.surface_basis(at.normalized(), 0.0)
	_nav_build()
	show_toast("The mine folded back into its crate%s. Carry it (1) to a better place." % (" (+%d shards)" % got if got > 0 else ""), UI.CYAN)


func _mine_repair(s: BuildSite) -> void:
	var why := Game.repair_mine(pid)
	show_toast(why if why != "" else "The mine works again.", UI.ORANGE if why != "" else UI.GREEN)
	s.refresh()
	_open_mine(s)


## On arrival: what the planet's danger did to the mine while you were away
func _arrival_news() -> void:
	if occupied:
		return
	if Game.mine_of(pid).is_empty():
		if int(Game.mine_kits.get(pid, 0)) > 0:
			# (set down next to the capsule once it has landed - not where it starts its descent)
			crate_pending = true
		return
	var was_damaged := bool(Game.mine_of(pid)[1].get("damaged", false))
	var r := Game.hazard_catch_up(pid)
	var hz: Array = PlanetDev.HAZARDS.get(pid, ["Danger", "", ""])
	if bool(r[1]) and not was_damaged:
		_refresh_sites()
		open_window("Your shard mine was wrecked", "While you were away: %d %s%s" % [int(r[0]), str(hz[0]).to_lower(), "" if int(r[0]) == 1 else "s"], str(hz[1]),
			[["OK", UI.GREY.lightened(0.4), close_window]], UI.ORANGE)
	elif int(r[0]) > 0 and not was_damaged:
		show_toast("While you were away: %d %s%s - your shard mine held." % [int(r[0]), str(hz[0]).to_lower(), "" if int(r[0]) == 1 else "s"], UI.GREEN)


func _refresh_sites() -> void:
	for st: BuildSite in world.sites:
		st.refresh()


## A tsunami on its way: a deep roar that grows and the ground shaking as the wall of water
## comes closer; caught by the flood (deep water around you for a few seconds) you are swept
## away - you wake up next to your capsule, the animal in your hands is gone
var roar: AudioStreamPlayer = null
var swept_t := 0.0


func _tsunami_approach(delta: float) -> void:
	if world == null or world.water == null or leaving:
		return
	var me := world.player_pos()
	var f: Array = world.water.tsunami_front(me) if world.water.tsunami_count() > 0 else [INF, 0.0]
	var d := float(f[0])
	var k := clampf(1.0 - d / 320.0, 0.0, 1.0) if d < INF else 0.0
	if k > 0.0 and roar == null:
		var st := Snd.loop("avalanche")
		if st:
			roar = AudioStreamPlayer.new()
			roar.stream = st
			roar.pitch_scale = 0.7
			roar.volume_db = -40.0
			add_child(roar)
			roar.play()
	if roar:
		roar.volume_db = lerpf(roar.volume_db, linear_to_db(maxf(k * k * 1.6, 0.0005)), minf(1.0, delta * 1.5))
		if k <= 0.0 and roar.volume_db < -38.0:
			roar.queue_free()
			roar = null
	if k > 0.3:
		shake = maxf(shake, (k - 0.3) * 0.45)
	# caught by the flood
	var deep := false
	if world.flood and world.flood.busy() and riding == null and mode == "foot":
		deep = world.flood.depth_at(explorer.position) > 1.3
	swept_t = swept_t + delta if deep else maxf(0.0, swept_t - delta)
	if swept_t > 2.5:
		swept_t = 0.0
		_swept_away()


## The capsule's recall beam (capsule tool + Shift): back next to the capsule from anywhere -
## if you are stuck (an island, a pit); an animal you hold comes with you
func _beam_home() -> void:
	fade.color = Color(0.6, 0.85, 1.0, 0.0)
	fade_text.text = "Recall beam..."
	fade_text.modulate.a = 1.0
	world.play_sfx("chirp", 2.0)
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, 0.5)
	tw.tween_callback(func():
		var d := capsule.position.normalized()
		var spot := capsule.position + capsule.right() * 2.5
		explorer.place(spot.normalized() * world.floor_radius(spot), SphereTerrain.surface_basis(d, 0.0).z)
		explorer.vel = Vector3.ZERO
		explorer.fall = 0.0
		for w in _my_animals():
			var a := w as Wildlife
			if a.tame == "follow":
				a.position = world.ground_point(spot + capsule.right() * (1.5 + a.size)))
	tw.tween_interval(0.6)
	tw.tween_property(fade, "color:a", 0.0, 0.8)
	tw.parallel().tween_property(fade_text, "modulate:a", 0.0, 0.8)


func _swept_away() -> void:
	if held:
		var w := held
		_put_down()
		if is_instance_valid(w):
			w.position = w.position.normalized() * world.walk_radius(w.position)
	fade.color = Color(0, 0, 0, 0.0)
	fade_text.text = "The wave swept you away..."
	fade_text.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, 0.6)
	tw.tween_callback(func():
		var d := capsule.position.normalized()
		var spot := capsule.position + capsule.right() * 2.5
		explorer.place(spot.normalized() * world.floor_radius(spot), SphereTerrain.surface_basis(d, 0.0).z)
		explorer.vel = Vector3.ZERO
		explorer.fall = 0.0)
	tw.tween_interval(1.2)
	tw.tween_property(fade, "color:a", 0.0, 1.2)
	tw.parallel().tween_property(fade_text, "modulate:a", 0.0, 1.0)
	tw.tween_callback(func(): show_toast("You came to next to your capsule. Next time run to high ground before the wave arrives.", UI.ORANGE))


## Watches for the planet's danger: a tsunami flooding the land (Aquora), or a severe storm
## raging for 25 s (blizzard, ember storm, lightning storm ...). One hit per event.
func _hazard_watch(delta: float) -> void:
	# (Dec 18: the planet's hazard is one event now - see _hazard_timer)
	if world == null or occupied or true:
		return
	var severe := false
	if world.flood and world.flood.land_water > 300.0:
		severe = true
	elif world.weather and float(world.weather.dark) > 0.55 and float(world.weather.wind) > 1.1:
		severe = true
	if severe:
		_hz_t += delta
		if _hz_t > (3.0 if world.flood and world.flood.land_water > 300.0 else 25.0) and not _hz_done:
			_hz_done = true
			hazard_struck()
	else:
		_hz_t = maxf(0.0, _hz_t - delta * 0.5)
		if _hz_t <= 0.0:
			_hz_done = false


## The planet's danger struck (a tsunami flooded the land, a severe storm raged, a meteor
## shower came down ...): the mine holds or is wrecked - depending only on where it stands
func hazard_struck() -> void:
	_hz_next = randf_range(240.0, 420.0)
	if occupied or Game.mine_of(pid).is_empty() or bool(Game.mine_of(pid)[1].get("damaged", false)):
		return
	var hz: Array = PlanetDev.HAZARDS.get(pid, ["Danger", "", ""])
	if Game.hazard_hits_mine(pid):
		_refresh_sites()
		open_window("%s!" % hz[0], "Your shard mine was wrecked", str(hz[1]), [["OK", UI.GREY.lightened(0.4), close_window]], UI.ORANGE)
	else:
		show_toast("%s: %s" % [hz[0], hz[2]], UI.GREEN)


## (Dec 18) THE PLANET'S DEADLY HAZARD - one event every few minutes, with or without a mine:
## a warning (30 s: get to the shelter - the navigator points to it), then the hazard rages for
## about 45 s. Out in the open you are EXPOSED (the bar fills; full: you are knocked out and wake
## in your capsule). In the shelter (the planet's refuge, or any place safe by its rule) or inside
## the capsule you are safe. Nothing happens to your capsule: you don't choose where it lands, so it
## would not be your fault (Dec 26). The mine holds or is wrecked depending on where it stands.
## (Dec 24: two different ones per planet, taking turns - all about them is in disasters.gd)
const HZ_WARN := 30.0
var disasters: Disasters
var hz_i := 1                    # which of the planet's two came last
var _hz_next := 170.0
var _hz_warned := false
var hz_state := "calm"           # calm, warn, active
var hz_left := 0.0
var exposure := 0.0              # 0 .. 1: full = knocked out
var sheltering := false          # inside the capsule
var direct := false              # this one hurts you by hitting you, not by being out in it


func hz() -> Array:
	return Disasters.info(pid, hz_i)


## The warning: a card you can read while you already run, the navigator, the first signs outside
func start_hazard(i: int) -> void:
	hz_i = i
	# (a flare needs the Sun in the sky)
	if str(hz()[0]) == "flare" and world.sun_dir.dot(world.player_pos().normalized()) < 0.22:
		hz_i = 0
	hz_state = "warn"
	hz_left = HZ_WARN
	_hz_ui(true)
	world.play_sfx("thunder" if hz_i == 0 else "thunder_far", 0.8)
	disasters.begin(str(hz()[0]))
	_hz_card()
	pilot.say("Warning! %s in 30 seconds." % str(hz()[1]), true, 12.0)
	_nav_build()
	if hz_i == 0:
		nav_on = true
		nav_i = 0
	if str(hz()[0]) == "tsunami":
		world.weather.start_hazard()
		world.storm_tsunami(HZ_WARN)


func _hz_card() -> void:
	var p := PanelContainer.new()
	var sb := UI.style(Color(0.10, 0.03, 0.02, 0.90), Color(UI.ORANGE, 0.9), 12, 2)
	sb.set_content_margin_all(16)
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.custom_minimum_size = Vector2(560, 0)
	p.position = Vector2(360, 104)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	v.add_child(UI.caption("Danger  ·  in 30 seconds", UI.ORANGE))
	var t1 := UI.label(str(hz()[1]), 30, UI.TEXT)
	t1.add_theme_font_override("font", UI.bold_font())
	v.add_child(t1)
	var t2 := UI.label(str(hz()[3]), 16, Color(UI.TEXT, 0.92))
	t2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t2.custom_minimum_size = Vector2(528, 0)
	v.add_child(t2)
	var t3 := UI.label("Safe:  %s   ·   or your capsule" % str(hz()[2]), 16, UI.GOLD)
	v.add_child(t3)
	add_child(p)
	p.modulate.a = 0.0
	var tw := p.create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.3)
	tw.tween_interval(10.0)
	tw.tween_property(p, "modulate:a", 0.0, 0.8)
	tw.tween_callback(p.queue_free)


## Hit by something that is no animal: thrown off your feet
func struck_by(damage: float, dir: Vector3, what: String, up_v: float) -> void:
	var u := explorer.up()
	var flat := (dir - u * dir.dot(u))
	flat = flat.normalized() if flat.length() > 0.05 else explorer.heading
	explorer.vel = flat * (4.0 + damage * 0.12)
	explorer.fall = up_v
	explorer.on_ground = false
	visor.hit(damage / 30.0, clampf(-flat.dot(explorer.right()), -1.0, 1.0))
	world.play_sfx("hurt", 0.6)
	_ko_by = what
	_on_hurt(damage)
var test_hazard := false          # (the test lets a disaster run although nothing else happens)
var _bolt_t := 0.0
var _met_t := 0.0
var hz_banner: Label = null
var hz_bar: Control = null
var hz_tint: ColorRect = null


func _hazard_timer(delta: float) -> void:
	sheltering = pilot != null and pilot.inside
	if occupied or world == null or leaving or ((tour or Game.autotest) and not test_hazard):
		return
	if not Disasters.INFO.has(pid) or disasters == null:
		return
	disasters.update(delta)
	match hz_state:
		"calm":
			if window != null or arriving > 0.0:
				return
			_hz_next -= delta
			if _hz_next <= HZ_WARN:
				start_hazard(1 - hz_i)
		"warn":
			hz_left -= delta
			if hz_left <= 0.0:
				hz_state = "active"
				hz_left = float(hz()[5])
				if hz_i == 0:
					world.weather.start_hazard()
				disasters.rage()
				_met_t = 0.0
		"active":
			hz_left -= delta
			_hazard_effects(delta)
			var over := hz_left <= 0.0
			if hz_i == 0 and pid == "aquora" and world.water != null:
				over = (hz_left <= 0.0 and world.water.tsunami_count() == 0 and (world.flood == null or world.flood.land_water < 300.0)) or hz_left < -90.0
			if over:
				_hazard_end()
	if hz_state != "calm":
		_update_exposure(delta)


## What the hazard does while it rages: meteors, lightning bolts, ...
func _hazard_effects(delta: float) -> void:
	if hz_i != 0:
		return
	match pid:
		"pebble":
			_met_t -= delta
			if _met_t <= 0.0:
				_met_t = 9.0
				_meteor_shower()
		"voltara", "verdis":
			_bolt_t -= delta
			if _bolt_t <= 0.0:
				_bolt_t = randf_range(0.5, 1.4) if pid == "voltara" else randf_range(2.5, 5.0)
				var me := world.player_pos()
				var bs := SphereTerrain.surface_basis(me.normalized(), randf() * TAU)
				var spot := world.ground_point(me + bs.x * randf_range(6.0, 30.0))
				# exposed for long: the bolt finds you
				if exposure > 0.8 and not sheltering:
					spot = me
				_bolt(spot)


## A lightning bolt from the clouds down to `p`: a jagged glowing line, a flash, thunder
func _bolt(p: Vector3) -> void:
	var u := p.normalized()
	var top := p + u * 60.0
	var mi := MeshInstance3D.new()
	var im := ImmediateMesh.new()
	mi.mesh = im
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.85, 0.9, 1.0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bs := SphereTerrain.surface_basis(u, randf() * TAU)
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	var prev := top
	for i in range(1, 15):
		var f := float(i) / 14.0
		var q := top.lerp(p, f) + (bs.x * randf_range(-1.0, 1.0) + bs.z * randf_range(-1.0, 1.0)) * 2.2 * (1.0 - f)
		if i == 14:
			q = p
		im.surface_add_vertex(prev)
		im.surface_add_vertex(q)
		prev = q
	im.surface_end()
	world.add_child(mi)
	var lt := OmniLight3D.new()
	lt.light_color = Color(0.8, 0.85, 1.0)
	lt.light_energy = 8.0
	lt.omni_range = 40.0
	world.add_child(lt)
	lt.global_position = p + u * 4.0
	world.play_sfx("thunder", clampf(1.2 - p.distance_to(world.player_pos()) / 40.0, 0.25, 1.0), p, 0.0)
	var tw := mi.create_tween()
	tw.tween_interval(0.12)
	tw.tween_callback(func(): mi.visible = false)
	tw.tween_interval(0.06)
	tw.tween_callback(func(): mi.visible = true)
	tw.tween_interval(0.1)
	tw.tween_callback(mi.queue_free)
	var tw2 := lt.create_tween()
	tw2.tween_property(lt, "light_energy", 0.0, 0.35)
	tw2.tween_callback(lt.queue_free)


## Exposure: fills out in the open, drains in shelter; full = knocked out (you wake in the capsule)
func _update_exposure(delta: float) -> void:
	var s := 1.0
	if not sheltering and hz_state == "active" and str(hz()[0]) != "tsunami":
		s = disasters.safety(riding.position if riding else explorer.position)
	direct = s < 0.0
	if direct:
		s = 1.0
	if hz_state == "active" and not sheltering and mode == "foot":
		_hz_out += delta
	var was := exposure
	exposure = clampf(exposure + ((1.0 - s) / 16.0 - s / 6.0) * delta, 0.0, 1.0)
	if exposure >= 1.0 and was < 1.0:
		_knocked_out()
	_hz_ui_update(s)


func _hazard_end() -> void:
	hz_state = "calm"
	if _hz_out > 10.0:
		Orders.event("survived", {})
	_hz_out = 0.0
	var nm := str(hz()[1]).to_lower()
	if hz_i == 0:
		world.weather.end_hazard()
	disasters.stop()
	_hz_next = randf_range(300.0, 480.0)
	exposure = 0.0
	_hz_out = 0.0
	_hz_ui(false)
	# the mine: holds or is wrecked (by where it stands)
	if hz_i == 0 and not Game.mine_of(pid).is_empty() and not bool(Game.mine_of(pid)[1].get("damaged", false)):
		hazard_struck()
	_hz_next = randf_range(300.0, 480.0)
	var co := 40 * (planet_n + 1)
	Game.coins += co
	Game.changed.emit()
	show_toast("The %s is over - and you are still here.  +%d coins" % [nm, co], UI.GREEN)
	pilot.say("The %s is over. Well done down there!" % nm, false, 10.0)


func _hz_off() -> void:
	if hz_banner != null:
		_hz_ui(false)
	disasters.stop()


## Into the capsule: you watch the storm through the window until it is over
func _shelter() -> void:
	close_window()
	if held:
		_put_down()
	pilot.board()


## Knocked out by the hazard: you wake up inside your capsule (and wait there until it is over)
func _knocked_out() -> void:
	if riding:
		_dismount()
	if held:
		_put_down()
	fade.color = Color(0, 0, 0, 0.0)
	fade_text.text = str(hz()[4])
	fade_text.modulate.a = 1.0
	world.play_sfx("crash", 0.8)
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, 0.5)
	tw.tween_interval(1.2)
	tw.tween_callback(func():
		exposure = 0.0
		_hz_out = -999.0
		_wake_up())
	tw.tween_property(fade, "color:a", 0.0, 1.2)
	tw.parallel().tween_property(fade_text, "modulate:a", 0.0, 1.2)


func _hz_ui(on: bool) -> void:
	if hz_banner == null:
		hz_banner = UI.label("", 19, UI.ORANGE)
		hz_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hz_banner.position = Vector2(190, 52)
		hz_banner.size = Vector2(900, 30)
		hz_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_shadow(hz_banner, 2)
		add_child(hz_banner)
		hz_bar = Control.new()
		hz_bar.position = Vector2(490, 96)
		hz_bar.size = Vector2(300, 14)
		hz_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hz_bar.draw.connect(func():
			hz_bar.draw_rect(Rect2(Vector2.ZERO, hz_bar.size), Color(0, 0, 0, 0.6))
			hz_bar.draw_rect(Rect2(Vector2.ZERO, Vector2(hz_bar.size.x * exposure, hz_bar.size.y)), UI.RED.lerp(UI.ORANGE, 1.0 - exposure))
			hz_bar.draw_rect(Rect2(Vector2.ZERO, hz_bar.size), Color(1, 1, 1, 0.5), false, 1.5))
		add_child(hz_bar)
		hz_tint = ColorRect.new()
		hz_tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		hz_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hz_tint.color = Color(0, 0, 0, 0)
		add_child(hz_tint)
		move_child(hz_tint, 1)
	hz_banner.visible = on
	hz_bar.visible = on
	hz_tint.visible = on


func _hz_ui_update(s: float) -> void:
	if hz_banner == null:
		return
	var hz_name := str(hz()[1]).to_upper()
	var where := str(hz()[2])
	var nt := disasters.note if disasters else ""
	var id := str(hz()[0])
	if sheltering:
		hz_banner.text = "%s - you are safe in the capsule" % hz_name
		hz_banner.add_theme_color_override("font_color", UI.CYAN)
	elif hz_state == "warn":
		hz_banner.text = "%s IN %d s  -  %s%s" % [hz_name, ceili(hz_left), "" if id in ["ball", "spout"] else "get to ", where]
		hz_banner.add_theme_color_override("font_color", UI.ORANGE)
	elif id == "tsunami":
		hz_banner.text = "TSUNAMI  -  get high above the sea!"
		hz_banner.add_theme_color_override("font_color", UI.RED)
	elif direct:
		hz_banner.text = "%s  -  %s" % [hz_name, nt if nt != "" else where]
		hz_banner.add_theme_color_override("font_color", UI.ORANGE)
	elif s >= 0.5:
		hz_banner.text = "%s  -  %s" % [hz_name, nt if nt != "" else "you are sheltered here"]
		hz_banner.add_theme_color_override("font_color", UI.GREEN)
	else:
		hz_banner.text = "%s  -  EXPOSED %d%%  -  %s" % [hz_name, int(exposure * 100.0), nt if nt != "" else "get to %s!" % where]
		hz_banner.add_theme_color_override("font_color", UI.RED)
	hz_bar.visible = hz_state == "active" and not direct and id != "tsunami" and not sheltering
	hz_bar.queue_redraw()
	# the screen tints the longer you are exposed (sand, frost, spores, fire ...)
	var tint: Color = {"solara": Color(0.85, 0.6, 0.3), "glacia": Color(0.85, 0.92, 1.0), "mycelia": Color(0.45, 0.8, 0.3), "ferrum": Color(0.9, 0.35, 0.1), "voltara": Color(0.5, 0.55, 1.0), "pebble": Color(0.9, 0.5, 0.2), "verdis": Color(0.3, 0.45, 0.6)}.get(pid, Color.BLACK)
	hz_tint.color = Color(tint, 0.24 * exposure)


## Pebble's meteor shower: glowing rocks streak in low and flat over the plains and burst where
## they hit the ground (they come in at a shallow angle - crater walls catch them)
func _meteor_shower() -> void:
	var me := world.player_pos()
	var up := me.normalized()
	var bs := SphereTerrain.surface_basis(up, randf() * TAU)
	var rock := WorldProps.std(Color("#ffb060"), 0.4, 0.0, Color("#ff7a20"), 4.0)
	for i in 14:
		var target := world.ground_point((me + (bs.x * randf_range(-90.0, 90.0) + bs.z * randf_range(-90.0, 90.0))).normalized())
		var tu := target.normalized()
		var from := target + bs.z * 160.0 + bs.x * randf_range(-30.0, 30.0) + tu * 22.0
		var m := MeshInstance3D.new()
		m.mesh = WorldProps.sphere(0.6, 8, 4)
		m.material_override = rock
		world.add_child(m)
		m.global_position = from
		var trail := MeshInstance3D.new()
		trail.mesh = WorldProps.cyl(0.05, 0.5, 9.0, 6)
		trail.material_override = WorldProps.std(Color("#ffd080"), 0.4, 0.0, Color("#ff9a40"), 2.5, 0.6)
		trail.rotation = Vector3(PI / 2, 0, 0)
		trail.position = Vector3(0, 0, 4.5)
		m.add_child(trail)
		m.look_at(target, tu)
		var tw := m.create_tween()
		tw.tween_interval(i * 1.1 + randf() * 0.8)
		tw.tween_property(m, "global_position", target, randf_range(1.6, 2.4))
		tw.tween_callback(func():
			var flash := OmniLight3D.new()
			flash.light_color = Color(1.0, 0.6, 0.25)
			flash.light_energy = 6.0
			flash.omni_range = 18.0
			world.add_child(flash)
			flash.global_position = target + tu * 1.5
			flash.create_tween().tween_property(flash, "light_energy", 0.0, 0.8)
			get_tree().create_timer(0.9).timeout.connect(flash.queue_free)
			m.queue_free())


## You come round in the seat of your capsule: it fetched you
func _wake_up() -> void:
	explorer.controls = false
	pilot.quick = true
	pilot.board()
	pilot.quick = Game.autotest or tour
	pilot.ck.look = Vector2(0.0, 0.12)
	pilot.looked = true
	pilot.say("You're awake! The capsule pulled you in.", false, 9.0)


## A puff of dust around a point on the ground (landing, launching)
func _cloud_dust(at: Vector3, k: float) -> void:
	var g := world.ground_point(at)
	Smoke.burst(world, g + g.normalized() * 0.25 * k, 1.15 * k, Smoke.dust_color(pid), 12, 2.2, 0.75)


# ================================================================== quests
func _close_quests() -> void:
	if is_instance_valid(quests):
		quests.queue_free()
	quests = null


## The field guide of this planet (8 or H): pages of the animals you observed, the legend recipe
var guide: FieldGuide = null


func _open_guide() -> void:
	_capture(false)
	var g := FieldGuide.open(self, pid)
	guide = g
	g.tree_exited.connect(func():
		guide = null
		if is_inside_tree() and window == null and quests == null:
			_capture(true))


func _toggle_quests() -> void:
	if quests != null:
		_close_quests()
		if window == null:
			_capture(true)
		return
	close_window()
	quests = OrdersBoard.open(self, pid, func() -> void:
		quests = null
		if window == null:
			_capture(true))
	_capture(false)


# ================================================================== test photo tour
## Puts the capsule / explorer and camera somewhere interesting (used by main.gd's F10 photo tour)
func tour_view(kind: String) -> void:
	if not ready_done:
		return
	var d := world.landing_dir
	var fwd := SphereTerrain.surface_basis(d, 0.0).z
	if mode != "capsule":
		explorer.visible = false
		_set_mode("capsule")
	capsule.landed = false
	capsule.surfing = false
	capsule.diving = false
	world.set_sun_height(35.0, true)
	world.weather.set_kind(0)
	flashlight = "auto"
	if kind == "storm":
		world.weather.set_kind(world.weather.n_normal - 1 if pid != "aquora" else 2)
		kind = "flight"
	if kind == "night_foot":
		kind = "foot"
		flashlight = "on"
	match kind:
		"orbit":
			capsule.place(d * (world.floor_radius(d) + 150.0), fwd)
			capsule.pitch = -0.6
		"flight", "sunset", "night", "sunrise":
			var p := d.rotated(SphereTerrain.surface_basis(d, 0.0).x, 18.0 / world.radius)
			capsule.place(p * (world.floor_radius(p) + 9.0), fwd)
			capsule.pitch = -0.15
			if kind == "sunset":
				world.set_sun_height(2.0, false)
			elif kind == "night":
				world.set_sun_height(-35.0, false)
			elif kind == "sunrise":
				world.set_sun_height(3.0, true)
		"animal", "site", "foot":
			var goal: Node3D = null
			if kind == "site":
				goal = world.sites[0] if not world.sites.is_empty() else null
			elif kind == "animal":
				for a: Wildlife in world.animals:
					if a.plan == "walker" or a.plan == "hopper":
						goal = a
						break
				if goal == null and not world.animals.is_empty():
					goal = world.animals[0]
				if goal == null:
					goal = world.sites[0] if not world.sites.is_empty() else null
			if goal == null:
				kind = "foot"
			if kind == "foot":
				# on foot near the landing place, looking at the landscape
				var p3 := d.rotated(SphereTerrain.surface_basis(d, 0.0).x, 8.0 / world.radius)
				capsule.place(d * (world.floor_radius(d) + Capsule.HOVER), fwd)
				capsule.landed = true
				explorer.place(p3 * world.radius, fwd)
				explorer.pitch = 0.05
				explorer.visible = true
				_set_mode("foot")
			else:
				var gp := goal.position
				var u := gp.normalized()
				var side := SphereTerrain.surface_basis(u, 0.0).x
				var p2 := (gp + side * 7.0).normalized()
				capsule.place(p2 * (world.floor_radius(p2) + Capsule.HOVER), gp - p2 * gp.length())
				capsule.landed = world.can_land(p2 * world.radius)
	if flashlight == "on":
		world.set_sun_height(-35.0, false)
	world.viewer = cam.global_position
	_update_camera(0.0, true)
	world.viewer = cam.global_position
	world._update_sun(0.0)
	_update_weather_fx()
	_update_lights(1.0)
	lamp.light_energy = 7.0 if flashlight == "on" else lamp.light_energy
