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
var cannon: Cannon
var aim := Vector3.ZERO           # where the capsule's cannon would hit (crosshair), ZERO = nothing in range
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
var ambient: AudioStreamPlayer
var engine_sound: AudioStreamPlayer = null
var first_person := false           # V switches; third person (see yourself) is the default
var view_k := 0.0                   # 0 = third person .. 1 = first person (smooth)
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
var render_scale := 0.85
var auto_scale := true
var perf_t := 0.0
var perf_frames := 0
var perf_worst := 0.0


var loader: LoadingScreen = null
var riding: Wildlife = null          # the animal you sit on (Q)
const FP_FOV := 86.0                 # first person: a wide view (you see your hands and what you carry)
var test_input := false              # the automatic test (AutoTest) gives keys without a captured mouse
var ride_vel := Vector3.ZERO
var ride_alt := 0.0
var ready_done := false            # false while the planet is still being built (loading screen)


func _ready() -> void:
	pl = Game.planet(planet_n)
	pid = pl["id"]
	occupied = planet_n > Game.conquered
	biome = Biomes.get_biome(pid)
	mouse_filter = Control.MOUSE_FILTER_IGNORE    # mouse moves steer / look
	# a steady 60 frames per second at most: even frame times instead of racing ahead and
	# dropping (and less heat on a laptop)
	Engine.max_fps = 60
	if not tour:
		loader = LoadingScreen.new()
		loader.setup(pl, biome)
		add_child(loader)
	_load()


func _follow_progress() -> void:
	if is_instance_valid(loader) and is_instance_valid(world):
		loader.set_progress(world.load_k * 0.92, world.load_text)


## The planet is built a little every frame while the loading screen shows the progress
func _load() -> void:
	world = SphereWorld.new()
	world.occupied = occupied
	add_child(world)
	if loader:
		get_tree().process_frame.connect(_follow_progress)
	world.notice.connect(func(tx: String) -> void: show_toast(tx, UI.ORANGE))
	await world.build(pid)
	if not is_inside_tree():
		return
	if get_tree().process_frame.is_connected(_follow_progress):
		get_tree().process_frame.disconnect(_follow_progress)
	capsule = Capsule.new()
	capsule.world = world
	capsule.process_priority = -10        # moves before the camera follows it
	world.add_child(capsule)
	explorer = Explorer.new()
	explorer.world = world
	explorer.capsule = capsule
	explorer.process_priority = -10
	explorer.visible = false
	explorer.controls = false
	world.add_child(explorer)
	world.player = capsule
	cannon = Cannon.new()
	cannon.name = "Cannon"
	world.add_child(cannon)
	cannon.setup(world)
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
	lamp_fill.omni_range = 5.0
	lamp_fill.omni_attenuation = 1.6
	lamp_fill.light_energy = 0.0
	lamp_fill.position = Vector3(0, 0.1, -0.6)
	cam.add_child(lamp_fill)
	capsule.impact.connect(_on_impact)
	Game.capsule_repaired.connect(_on_repaired)
	# weather particles: one emitter for every kind this planet's weather can have
	fx_holder = Node3D.new()
	capsule.add_child(fx_holder)
	var kinds := {}
	for w: Dictionary in Weather.KINDS.get(pid, []):
		for k: String in w["particles"]:
			kinds[k] = true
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
	_place_capsule()
	world.viewer = cam.global_position
	_update_camera(0.0, true)
	_sounds()
	_build_hud()
	_nav_build()
	Game.changed.connect(_refresh)
	_refresh()
	ready_done = true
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
	await world.warm_up(cam)
	if not is_inside_tree():
		return
	var hold := arriving
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 4000:
		loader.set_progress(0.92 + 0.08 * clampf((Time.get_ticks_msec() - t0) / 1500.0, 0.0, 1.0), "Landing")
		var busy := not world.spawn_queue.is_empty() or not world.terrain_lod.jobs.is_empty()
		if world.ground_layer and not world.ground_layer.jobs.is_empty():
			busy = true
		if not busy and Time.get_ticks_msec() - t0 > 600:
			break
		await get_tree().process_frame
		if not is_inside_tree():
			return
	# every material of the world drawn once while the loading screen still covers it: the
	# graphics driver prepares (compiles) a material the first time it is drawn, and that made
	# stutters of up to a second later - the first tsunami, the first dive, a new animal ...
	loader.set_progress(1.0, "Landing")
	await _warm_shaders()
	if not is_inside_tree():
		return
	arriving = hold
	loader.finish()
	loader = null
	_capture(true)
	_arrival_news()


## F1: a short guide to the planet (hidden until you ask; F1 again hides it)
var help_box: Control = null


func toggle_guide() -> void:
	if help_box != null and is_instance_valid(help_box):
		help_box.queue_free()
		help_box = null
		return
	help_box = UI.guide_box(self, "On the planet  (F1 hides this)",
		"WASD move, mouse looks, E use, Space jump. Your capsule stays where you landed: E next to it leaves the planet.\n\n·  E on an animal: observe it - it fills the field guide (L).\n·  G picks an animal up. Carry it to the capsule and press E: it flies up to your ship.\n·  Where you catch it counts: storm, rain, night, deep water or a mountain give the creature a trait.",
		UI.GREEN, Vector2(16, 400), 380.0, false)


func _warm_shaders() -> void:
	# (Dec 16) the game froze for 3-11 s now and then while playing: the graphics driver was
	# compiling a shader the first time a material was drawn in a new way - in a MultiMesh
	# (instanced plants), into the sun's shadow map, or on an animal species that had not been
	# seen yet. All of these are drawn once here, behind the loading screen.
	_set_scale(render_scale)              # (the 3D buffers at their final size first)
	var mats := {}
	var inst_mats := {}
	_collect_mats(world, mats, inst_mats)
	for pr: Dictionary in Wildlife._protos.values():
		var bd: Node = pr.get("body", null)
		if is_instance_valid(bd):
			_collect_mats(bd, mats, inst_mats)
	var tt := Time.get_ticks_usec()
	var holder := Node3D.new()
	world.add_child(holder)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.05, 0.05)
	var i := 0
	var xf := cam.global_transform
	for m: Material in mats.values():
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.material_override = m
		# (casting a shadow: the shadow pass has its own shader version)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		holder.add_child(mi)
		mi.global_transform = Transform3D(xf.basis, xf * Vector3((i % 20 - 10) * 0.06, (i / 20 % 20 - 10) * 0.06, -1.5))
		i += 1
	# the instanced version of every material that is drawn instanced
	for m2: Material in inst_mats.values():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = quad
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D.IDENTITY)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = m2
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		holder.add_child(mmi)
		mmi.global_transform = Transform3D(xf.basis, xf * Vector3((i % 20 - 10) * 0.06, (i / 20 % 20 - 10) * 0.06, -1.5))
		i += 1
	for f in 3:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	holder.queue_free()
	print("WARMUP %d materials (+%d instanced) drawn once in %.0f ms" % [mats.size(), inst_mats.size(), (Time.get_ticks_usec() - tt) / 1000.0])


func _collect_mats(n: Node, mats: Dictionary, inst: Dictionary = {}) -> void:
	var gi := n as GeometryInstance3D
	if gi:
		for m: Material in [gi.material_override, gi.material_overlay]:
			if m:
				mats[m.get_instance_id()] = m
		var mi := n as MeshInstance3D
		if mi and mi.mesh:
			for k in mi.mesh.get_surface_count():
				var m2 := mi.get_surface_override_material(k)
				if m2 == null:
					m2 = mi.mesh.surface_get_material(k)
				if m2:
					mats[m2.get_instance_id()] = m2
		var mm := n as MultiMeshInstance3D
		if mm and mm.multimesh and mm.multimesh.mesh:
			for k2 in mm.multimesh.mesh.get_surface_count():
				var m3 := mm.multimesh.mesh.surface_get_material(k2)
				if m3:
					mats[m3.get_instance_id()] = m3
					inst[m3.get_instance_id()] = m3
			if mm.material_override:
				inst[mm.material_override.get_instance_id()] = mm.material_override
		var cp := n as CPUParticles3D
		if cp and cp.mesh:
			for k3 in cp.mesh.get_surface_count():
				var m4 := cp.mesh.surface_get_material(k3)
				if m4:
					mats[m4.get_instance_id()] = m4
	for c in n.get_children():
		_collect_mats(c, mats, inst)


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_viewport().scaling_3d_scale = 1.0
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
	# The capsule always stands at the landing place (it does not fly around any more); you are
	# where you were last time, or you land now and climb out next to it
	var saved: Array = [] if tour else Game.explore_pos(pid)
	var d := world.landing_dir
	var fwd := SphereTerrain.surface_basis(d, 0.0).z
	capsule.controls = false
	if saved.size() == 12:
		capsule.place(d * (world.floor_radius(d) + Capsule.HOVER - 0.2), fwd)
		capsule.landed = true
		var ep := Vector3(float(saved[6]), float(saved[7]), float(saved[8]))
		if ep.length() < world.radius * 0.5 or world.walk_blocked(ep):
			ep = d * world.floor_radius(d) + SphereTerrain.surface_basis(d, 0.0).x * 2.5
		explorer.place(ep, Vector3(float(saved[9]), float(saved[10]), float(saved[11])))
		_set_mode("foot")
		return
	capsule.place(d * (world.floor_radius(d) + 40.0), fwd)
	capsule.pitch = -0.2
	if tour:
		capsule.place(d * (world.floor_radius(d) + Capsule.HOVER - 0.2), fwd)
		capsule.landed = true
	else:
		arriving = 9.0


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
	if not capsule.landed or mode != "capsule":
		return
	# step out next to the door (right side), or wherever there is room
	var u := capsule.up()
	var spot := Vector3.ZERO
	for side: Vector3 in [capsule.right(), -capsule.right(), -capsule.heading, capsule.heading]:
		var p := capsule.position + side * 2.0
		if not world.walk_blocked(p) and world.terrain.slope(p) < 0.5:
			spot = p
			break
	if spot == Vector3.ZERO:
		spot = capsule.position + capsule.right() * 2.5
	switch_from = cam.global_transform
	explorer.place(spot - u * 0.7, capsule.heading)
	switch_t = 0.0
	_set_mode("getting_out")
	show_toast("You climb out of the capsule.", UI.CYAN)
	if crate_in_capsule:
		crate_in_capsule = false
		_spawn_crate(false)
		show_toast("You climb out and set the mine crate down next to the capsule.", UI.CYAN)


func _get_in() -> void:
	if mode != "foot":
		return
	switch_from = cam.global_transform
	switch_t = 0.0
	_set_mode("getting_in")


# ================================================================== sound
func _load_loop(path: String) -> AudioStream:
	if not ResourceLoader.exists(path):
		return null
	var s := load(path) as AudioStreamWAV
	if s:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * s.mix_rate)
	return s


func _sounds() -> void:
	ambient = AudioStreamPlayer.new()
	ambient.stream = _load_loop("res://audio/ambient/%s.wav" % str(biome["sound"]))
	ambient.volume_db = -5.0
	add_child(ambient)
	if ambient.stream:
		ambient.play()
	var eng := _load_loop("res://audio/ambient/engine.wav")
	if eng:
		engine_sound = AudioStreamPlayer.new()
		engine_sound.stream = eng
		engine_sound.volume_db = -20.0
		add_child(engine_sound)
		engine_sound.play()
	var rs := _load_loop("res://audio/ambient/rain.wav")
	if rs:
		rain_sound = AudioStreamPlayer.new()
		rain_sound.stream = rs
		rain_sound.volume_db = -60.0
		add_child(rain_sound)
		rain_sound.play()
	var ws := _load_loop("res://audio/ambient/wind.wav")
	if ws:
		wind_sound = AudioStreamPlayer.new()
		wind_sound.stream = ws
		wind_sound.volume_db = -60.0
		add_child(wind_sound)
		wind_sound.play()
	if ResourceLoader.exists("res://audio/ambient/thunder.wav"):
		var th := AudioStreamPlayer.new()
		th.stream = load("res://audio/ambient/thunder.wav")
		add_child(th)
		world.thunder = th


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

	var info := VBoxContainer.new()
	info.position = Vector2(18, 14)
	info.add_theme_constant_override("separation", 0)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(info)
	var name_l := UI.label(pl["name"], 26, Color(pl["accent"]).lerp(UI.TEXT, 0.3))
	_shadow(name_l, 2)
	info.add_child(name_l)
	var g := float(biome["gravity"]) / 9.8
	var sub := UI.label("%s  ·  %s  ·  gravity %.1f g" % [pl["kind"], biome["temp"], g], 14, UI.TEXT)
	_shadow(sub)
	info.add_child(sub)
	found_label = UI.label("", 14, UI.GOLD)
	_shadow(found_label)
	info.add_child(found_label)

	var money := UI.panel(UI.GOLD)
	(money.get_theme_stylebox("panel") as StyleBoxFlat).set_content_margin_all(8)
	money.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(money)
	UI.pin_top_right(money, 16.0, 12.0)
	var row: Array = UI.currency_row(22.0, 17)
	money.add_child(row[0])
	coin_label = row[1]
	gem_label = row[2]
	shard_label = row[3]

	flight_label = UI.label("", 16, UI.CYAN)
	flight_label.position = Vector2(18, 640)
	_shadow(flight_label)
	add_child(flight_label)
	var keys := UI.label("", 14, UI.TEXT)
	keys.name = "Keys"
	keys.position = Vector2(18, 668)
	_shadow(keys)
	add_child(keys)
	var keys2 := UI.label("E use / get in & out  ·  G pick up  ·  M shard mine  ·  F flashlight  ·  R repair  ·  J quests  ·  L field guide  ·  T ship  ·  F1 guide  ·  F7 time  ·  F8 weather (test)", 14, UI.GOLD)
	keys2.position = Vector2(18, 692)
	_shadow(keys2)
	add_child(keys2)

	prompt_label = UI.label("", 18, UI.TEXT)
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.position = Vector2(340, 560)
	prompt_label.size = Vector2(600, 30)
	_shadow(prompt_label)
	add_child(prompt_label)

	toast = UI.label("", 19, UI.GOLD)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.position = Vector2(240, 120)
	toast.size = Vector2(800, 30)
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


# ================================================================== the capsule's cannon
## Where the crosshair points: the ground / sea along the camera's view, within range
func _update_aim() -> void:
	aim = Vector3.ZERO
	if mode != "capsule" or capsule.crashed():
		return
	var from := cam.global_position
	var dir := -cam.global_transform.basis.z
	aim = Cannon.ray_ground(world, from, dir, Cannon.RANGE + from.distance_to(capsule.position))
	# hold the button for steady fire
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
			and window == null and quests == null and cannon.ready_to_fire():
		_fire()


func _fire(heavy := false) -> void:
	if mode != "capsule" or window != null or quests != null or arriving > 0.0 or leaving:
		return
	if capsule.crashed():
		show_toast("The cannon is damaged - repair the capsule first (R).", UI.ORANGE)
		return
	var muzzle := capsule.position + capsule.nose() * 0.75 - capsule.up() * 0.08
	var target := aim
	if target == Vector3.ZERO:
		target = cam.global_position - cam.global_transform.basis.z * Cannon.RANGE
	# never into the capsule itself: aim points behind the nose are fired straight ahead
	if (target - muzzle).dot(capsule.nose()) < -0.5:
		target = muzzle + capsule.nose() * 50.0
	if heavy and cannon.heavy_cool > 0.0:
		show_toast("The heavy shell is still loading (%d s)." % int(ceil(cannon.heavy_cool)), UI.ORANGE)
		return
	if cannon.fire(muzzle, target, capsule.vel, heavy):
		shake = maxf(shake, 0.3 if heavy else 0.12)


func _draw_crosshair() -> void:
	var c := Vector2(640, 360)
	var can_shoot := cannon.ready_to_fire()
	var col := Color(1.0, 0.45, 0.3, 0.95) if aim != Vector3.ZERO else Color(1, 1, 1, 0.55)
	var g := 7.0
	for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		markers.draw_line(c + d * g, c + d * (g + 9.0), Color(0, 0, 0, 0.5), 3.0, true)
		markers.draw_line(c + d * g, c + d * (g + 9.0), col, 1.6, true)
	markers.draw_circle(c, 1.8, col)
	# reload ring
	var k := 1.0 - cannon.cooldown / Cannon.INTERVAL
	markers.draw_arc(c, 19.0, -PI / 2, -PI / 2 + TAU * k, 40, Color(col, 0.8 if can_shoot else 0.4), 2.0, true)
	if aim != Vector3.ZERO:
		var dist := capsule.position.distance_to(aim)
		var font := UI.font()
		var txt := "%d m" % int(dist)
		markers.draw_string(font, c + Vector2(25, 5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0, 0, 0, 0.7))
		markers.draw_string(font, c + Vector2(24, 4), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)


func _draw_markers() -> void:
	if window != null or quests != null:
		return
	if nav_on and not nav_targets.is_empty():
		_draw_navigator()
	if mode == "capsule" and not capsule.crashed() and arriving <= 0.0:
		_draw_crosshair()
	_draw_mine_locator()
	if mode == "foot":
		_draw_locator()
		markers.draw_circle(Vector2(640, 360), 2.5, Color(1, 1, 1, 0.8) if target == null else UI.GOLD)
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



## Capsule locator (on foot): a marker above the capsule when you can see it, otherwise an arrow
## at the edge of the screen pointing the way along the planet's surface, always with the distance.
func _draw_locator() -> void:
	var col := Color("#7ff5ff")
	var font := UI.font()
	var cp := capsule.position + capsule.up() * 1.6
	var e := cam.global_position
	var u := explorer.up()
	var walk := int(explorer.position.angle_to(capsule.position) * world.radius)
	var label := "CAPSULE  %d m" % walk
	var on_screen := false
	var sp := Vector2.ZERO
	if not cam.is_position_behind(cp) and not _hidden_by_planet(e, cp):
		sp = cam.unproject_position(cp) * Vector2(1280, 720) / get_viewport().get_visible_rect().size
		on_screen = Rect2(30, 30, 1220, 660).has_point(sp)
	if on_screen:
		var pulse := 1.0 + sin(t * 4.0) * 0.12
		var pts := PackedVector2Array([sp + Vector2(0, -12) * pulse, sp + Vector2(10, 0) * pulse, sp + Vector2(0, 12) * pulse, sp + Vector2(-10, 0) * pulse, sp + Vector2(0, -12) * pulse])
		markers.draw_polyline(pts, col, 2.5, true)
		markers.draw_circle(sp, 3.0, col)
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		markers.draw_string(font, sp + Vector2(-w / 2 + 1, -19), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0, 0, 0, 0.8))
		markers.draw_string(font, sp + Vector2(-w / 2, -20), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)
		return
	# direction along the ground (works from any side of the planet)
	var v := capsule.position - explorer.position
	v -= u * v.dot(u)
	if v.length() < 0.01:
		v = explorer.heading
	var ang := explorer.heading.signed_angle_to(v.normalized(), u)
	var dir := Vector2(-sin(ang), -cos(ang))
	var c := Vector2(640, 360)
	var edge := c + Vector2(dir.x * 560.0, dir.y * 290.0)
	var tip := edge + dir * 16.0
	var side := Vector2(-dir.y, dir.x)
	markers.draw_colored_polygon(PackedVector2Array([tip, edge - dir * 4.0 + side * 11.0, edge - dir * 4.0 - side * 11.0]), Color(col, 0.9))
	markers.draw_circle(edge - dir * 24.0, 9.0, Color(0.03, 0.06, 0.15, 0.75))
	markers.draw_arc(edge - dir * 24.0, 9.0, 0, TAU, 20, col, 2.0, true)
	var w2 := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var lp := edge - dir * 50.0 - Vector2(w2 / 2, -5)
	markers.draw_string(font, lp + Vector2(1, 1), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0, 0, 0, 0.8))
	markers.draw_string(font, lp, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)


## Shard mine locator (on foot and in the capsule, whenever this planet has your mine): a marker
## above the mine when you can see it, otherwise an arrow at the screen edge pointing the way,
## with the distance along the surface. (Not drawn twice when the navigator already points there.)
func _draw_mine_locator() -> void:
	if world.sites.is_empty() or arriving > 0.0:
		return
	var s: BuildSite = world.sites[0]
	if not is_instance_valid(s) or s.building().is_empty():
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
		if Rect2(30, 30, 1220, 660).has_point(sp):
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
		nav_targets.append({"name": "Mushroom valley", "pos": world.ground_point(c), "kind": "landmark", "col": Color("#ff6fb7")})
	if world.terrain.rain_r > 0.0:
		# the dense rainforest of Verdis: the navigator points to its middle
		nav_targets.insert(0, {"name": "Rainforest", "pos": world.ground_point(world.terrain.rain_c), "kind": "landmark", "col": Color("#4fd86a")})
	for o: FieldObject in world.objects:
		var found := Game.is_found(pid, o.key)
		nav_targets.append({"name": o.title if found else "Something unusual", "pos": o.position, "kind": "object", "col": Color("#c48bff")})
	for s2: BuildSite in world.sites:
		nav_targets.insert(0, {"name": "Your shard mine", "pos": s2.position, "kind": "quest", "col": UI.SHARD})
	if crate != null and is_instance_valid(crate) and not crate_held:
		nav_targets.insert(0, {"name": "Mine crate", "pos": crate.global_position, "kind": "quest", "col": UI.GOLD})
	nav_targets.append({"name": "Nearest unknown animal", "pos": Vector3.ZERO, "kind": "animal", "col": Color("#7dffb0")})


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
	var label := "%s  %d m" % [str(tg["name"]).to_upper(), dist]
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
	# off screen: which way to turn, measured on the ground around you
	var u := me.normalized()
	var v := p - me
	v -= u * v.dot(u)
	var fwd := -cam.global_transform.basis.z
	fwd -= u * fwd.dot(u)
	if fwd.length() < 0.01:
		fwd = cam.global_transform.basis.y
		fwd -= u * fwd.dot(u)
	if v.length() < 0.01 or fwd.length() < 0.01:
		return
	var ang := fwd.normalized().signed_angle_to(v.normalized(), u)
	var dir := Vector2(-sin(ang), -cos(ang))
	var c := Vector2(640, 360)
	var edge := c + Vector2(dir.x * 540.0, dir.y * 270.0)
	var tip := edge + dir * 20.0
	var side := Vector2(-dir.y, dir.x)
	markers.draw_colored_polygon(PackedVector2Array([tip, edge - dir * 6.0 + side * 14.0, edge - dir * 6.0 - side * 14.0]), Color(col, 0.95))
	markers.draw_polyline(PackedVector2Array([tip, edge - dir * 6.0 + side * 14.0, edge - dir * 6.0 - side * 14.0, tip]), Color(0, 0, 0, 0.6), 1.5, true)
	var w2 := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	var lp := edge - dir * 46.0 - Vector2(w2 / 2, -5)
	markers.draw_string(font, lp + Vector2(1, 1), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0, 0, 0, 0.8))
	markers.draw_string(font, lp, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)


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
	return window != null or quests != null or (guide != null and is_instance_valid(guide)) or leaving or tour or get_tree().paused \
		or not get_window().has_focus()


## Called every frame: brings back mouse capture (and the controls) if anything lost it
func _keep_input_state() -> void:
	if _wants_mouse_free():
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_capture(true)
	elif mode == "foot" and not explorer.controls:
		explorer.controls = true


func _notification(what: int) -> void:
	# the pause menu (Esc / Shift+Tab) needs the mouse
	if what == NOTIFICATION_PAUSED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif what == NOTIFICATION_UNPAUSED and window == null and quests == null and not leaving and not tour:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Mouse / touchpad movement is read here, before the interface can swallow it
func _input(event: InputEvent) -> void:
	if leaving or tour or not ready_done or loader != null:
		return
	var mm := event as InputEventMouseMotion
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
			capsule.steer(mm.relative)
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if leaving or tour or not ready_done or loader != null:
		return
	if guide != null and is_instance_valid(guide):
		return
	var mb := event as InputEventMouseButton
	if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and window == null and quests == null:
		_capture(true)
		return
	if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and mode == "capsule":
		_fire()
		return
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.physical_keycode:
		KEY_E:
			if window != null:
				close_window()
			elif quests != null:
				pass
			elif mode == "capsule":
				if capsule.diving:
					show_toast("You are under water. Z swims up to the surface.", UI.ORANGE)
				elif capsule.surfing:
					show_toast("You can't get out on the water - surf to the beach first.", UI.ORANGE)
				elif capsule.landed:
					_get_out()
				else:
					show_toast("Land first: fly slowly close to flat ground and hold C.", UI.ORANGE)
			elif mode == "foot":
				if (held or crate_held) and explorer.position.distance_to(capsule.position) < ENTER_REACH + 1.0:
					_board_load()
				elif held or riding:
					pass
				elif target:
					target.interact(self)
				elif can_enter:
					open_return()
		KEY_Q:
			if mode == "foot" and window == null and quests == null:
				if riding and riding.water_mount() and world.swim_depth(riding.position) > Explorer.WADE_MAX:
					show_toast("Too deep to get off here - ride to the shore first.", UI.ORANGE)
				elif riding:
					_dismount()
				elif held == null and target is Wildlife:
					var tw := target as Wildlife
					if tw.rideable():
						_mount(tw)
					else:
						show_toast("The %s is too small to ride - only animals bigger than you." % tw.title, UI.ORANGE)
		KEY_G:
			if mode == "foot" and window == null and quests == null and riding == null:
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
				render_scale = 1.0
				get_viewport().scaling_3d_scale = _base_scale()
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
		KEY_H:
			if mode == "capsule":
				_fire(true)
		KEY_X:
			if mode == "capsule":
				_fire()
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
				open_repair()
		KEY_F8:
			world.weather.next_kind()
			show_toast("Weather: %s (test)" % world.weather.current_name(), UI.CYAN)
		KEY_J:
			_toggle_quests()
		KEY_L:
			if window == null and quests == null and held == null and (guide == null or not is_instance_valid(guide)):
				_open_guide()
		KEY_T:
			if window == null and quests == null:
				if capsule.crashed():
					show_toast("The capsule can't fly - repair it first (R).", UI.ORANGE)
				elif mode == "foot" and explorer.position.distance_to(capsule.position) < ENTER_REACH + 1.5:
					open_return()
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
	var _pt := Time.get_ticks_usec()
	_screen_frame(delta)
	Prof.add("explore_screen", _pt)


func _screen_frame(delta: float) -> void:
	t += delta
	_hazard_watch(delta)
	_hazard_timer(delta)
	# (no automatic screenshots any more: each one froze the game for half a second - F12 still takes one)
	if arriving > 0.0 and loader == null:
		# automatic descent after arriving from the ship
		arriving -= delta
		var u := capsule.up()
		var alt := capsule.altitude()
		# down to the landing place, slower near the ground; then you climb out
		var ground := Capsule.HOVER - 0.2
		if alt > ground:
			capsule.position -= u * minf(alt - ground, delta * (alt * 0.9 + 1.2))
		capsule.pitch = lerpf(capsule.pitch, 0.0, delta * 1.5)
		if capsule.altitude() <= ground + 0.05 or arriving <= 0.0:
			arriving = 0.0
			capsule.position = u * (world.floor_radius(capsule.position) + ground)
			capsule.landed = true
			shake = 0.35
			world.make_noise(capsule.position, 1.5)
			_get_out()
	if leaving:
		capsule.position += capsule.up() * delta * 40.0
	_keep_input_state()
	_update_camera(delta)
	world.viewer = cam.global_position
	_update_weather_fx()
	_update_underwater(delta)
	_perf(delta)
	_update_lights(delta)
	_update_held(delta)
	_update_crate()
	if crate_pending and arriving <= 0.0 and world != null:
		crate_pending = false
		_spawn_crate(false)
		show_toast("The shard mine equipment stands next to your capsule: pick it up (G) and carry it to a good place.", UI.GOLD)
	_update_ride(delta)
	_tsunami_approach(delta)
	# you tried to wade into deep water: say once in a while how to get across
	deep_hint_cd -= delta
	if explorer.too_deep_t > 0.0:
		explorer.too_deep_t -= delta
		if deep_hint_cd <= 0.0 and riding == null:
			deep_hint_cd = 8.0
			show_toast("Too deep to wade. Ride an animal that swims (a capybara or a marsh goose: Q) to get across.", UI.ORANGE)
	if shake > 0.0:
		shake = maxf(0.0, shake - delta * 1.8)
		cam.global_position += Vector3(sin(t * 61.0), sin(t * 53.0), cos(t * 47.0)) * shake * 0.25
	if engine_sound:
		var vol := -26.0 + clampf(capsule.speed() / 30.0, 0.0, 1.0) * 14.0
		if capsule.landed or mode != "capsule":
			vol = -40.0
		engine_sound.volume_db = lerpf(engine_sound.volume_db, vol, delta * 3.0)
		engine_sound.pitch_scale = 0.8 + clampf(capsule.speed() / 40.0, 0.0, 0.8)
	_find_target()
	_update_aim()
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
			keys.text = "Mouse look / steer  ·  W S forward / back  ·  A D sideways  ·  Shift faster%s  ·  Q get off" % ("  ·  Space up  ·  C down" if riding.flies() else "")
	elif mode == "foot":
		var how := "Under water  ·  depth %.1f m" % world.underwater if explorer.underwater() else ("Swimming" if explorer.swimming else ("On the sea floor" if explorer.water_state == "seabed" else "On foot"))
		flight_label.text = "%s   ·   %s%s" % [how, cond, hull_txt]
		if keys:
			if explorer.swimming:
				keys.text = "W swim where you look  ·  Space up  ·  Shift down / sink to the floor  ·  Ctrl faster  ·  G carry  ·  V camera  ·  N navigator"
			elif explorer.water_state == "seabed":
				keys.text = "Walking on the bottom  ·  WASD walk  ·  Space swim up  ·  G carry  ·  V camera  ·  N navigator"
			else:
				keys.text = "WASD walk  ·  Space jump  ·  Shift run  ·  V first / third person  ·  N navigator target  ·  B navigator on / off"
	else:
		flight_label.text = ("Leaving %s" % pl["name"]) if leaving else ("Landing on %s   ·   %d m" % [pl["name"], int(capsule.altitude())])
		if keys:
			keys.text = ""
	markers.queue_redraw()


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
	var e := explorer.eye()
	return Transform3D(Basis.looking_at(explorer.look_dir(), explorer.up()), e)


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
		var blocked := q.length() < floor_r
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
	view_k = move_toward(view_k, 1.0 if first_person else 0.0, delta * 3.0)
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


func _update_camera(delta: float, snap := false) -> void:
	if cam_lock:
		cam.global_transform = cam_fixed
		return
	match mode:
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
			cam.global_transform = _foot_transform(delta)
			cam.fov = lerpf(cam.fov, FP_FOV if first_person else 62.0, minf(1.0, delta * 4.0))
		"getting_out", "getting_in":
			switch_t += delta / SWITCH_TIME
			var k := smoothstep(0.0, 1.0, minf(switch_t, 1.0))
			var to := _foot_transform(0.0) if mode == "getting_out" else _chase_transform()
			cam.global_transform = Transform3D(switch_from.basis.orthonormalized().slerp(to.basis.orthonormalized(), k), switch_from.origin.lerp(to.origin, k))
			if switch_t >= 1.0:
				if mode == "getting_out":
					_set_mode("foot")
				else:
					explorer.visible = false
					_set_mode("capsule")
					chase_off = cam.global_position - capsule.position
					show_toast("Back in the capsule.", UI.CYAN)


## What can be used right now
func _find_target() -> void:
	var best: Interactable = null
	near_unlanded = null
	can_enter = false
	if window == null and quests == null and not leaving and held == null and not crate_held:
		var cands: Array = world.animals + world.objects + world.sites
		if crate != null and is_instance_valid(crate):
			cands.append(crate)
		if mode == "foot":
			# on foot: the closest thing in front of you
			var e := explorer.eye()
			var ld := explorer.look_dir()
			var best_score := 1e9
			for it: Interactable in cands:
				var to := it.global_position + it.global_position.normalized() * 0.6 - e
				var d := to.length()
				var reach := REACH + (0.6 if it is Wildlife else 0.0) + (1.5 if it is BuildSite else 0.0) - (0.6 if it is MineCrate else 0.0)
				if d > reach:
					continue
				var facing := ld.dot(to / maxf(d, 0.01))
				if facing < 0.55:
					continue
				var score := d * (2.0 - facing)
				if score < best_score:
					best_score = score
					best = it
			can_enter = best == null and explorer.position.distance_to(capsule.position) < ENTER_REACH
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
		prompt_label.text = "[G]  Put the mine crate down (the mine is set up there)" + ("      [E]  Load it into the capsule" if at_capsule else "")
	elif held:
		prompt_label.text = "[G]  Put the %s down" % held.title + ((" (%s)" % CatchTraits.name_of(held_trait)) if held_trait != "" else "") + ("      [E]  Take it aboard (%d / %d)" % [Game.cargo.size(), Game.CARGO_MAX] if at_capsule else "")
	elif target:
		prompt_label.text = "[E]  " + target.prompt()
		if target is Wildlife and (target as Wildlife).carry_reason() == "":
			prompt_label.text += "      [G]  Pick up"
	elif can_enter:
		prompt_label.text = "[E]  Capsule: leave this planet"
	elif mode == "capsule" and capsule.landed:
		prompt_label.text = "[E]  Get out and walk"
	elif near_unlanded:
		prompt_label.text = "Land nearby (hold C close to the ground) to visit: %s" % near_unlanded.title
	else:
		prompt_label.text = ""


# ================================================================== weather, lights, holding animals
func _update_weather_fx() -> void:
	var w := world.weather
	var u := world.player_pos().normalized()
	var wind := w.wind_dir - u * w.wind_dir.dot(u)
	wind = wind.normalized() * w.wind * 4.0 if wind.length() > 0.01 else Vector3.ZERO
	for k: String in fx:
		var e: Array = fx[k]
		var p: CPUParticles3D = e[0]
		var amount := float(w.amounts.get(k, 0.0))
		if k == "splash":
			amount = float(w.amounts.get("rain", 0.0)) * (1.0 if mode == "foot" or capsule.landed else 0.0)
		elif k == "fireflies":
			amount = clampf((0.75 - world.daylight) * 2.0, 0.0, 1.0) * (1.0 - float(w.amounts.get("rain", 0.0)) * 0.8)
		p.color = Color(1, 1, 1, clampf(amount * 1.2, 0.0, 1.0))   # thinner weather = fainter particles
		p.emitting = amount > 0.01
		p.gravity = -u * float(e[1]) + wind * (0.25 if k == "rain" else (0.0 if k == "splash" else (0.15 if k == "fireflies" else 1.0)))
	if haze_rect:
		(haze_rect.material as ShaderMaterial).set_shader_parameter("strength", float(biome["heat_haze"]) * w.haze)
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
		print("PERF time %s · render cpu %.1f ms gpu %.1f ms · process %.1f ms" % [Prof.averages(),
			RenderingServer.viewport_get_measured_render_time_cpu(vp), RenderingServer.viewport_get_measured_render_time_gpu(vp),
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0])
		perf_t = 0.0
		perf_frames = 0
		perf_worst = 0.0


## The FPS counter (bottom right, always on) and the adaptive render resolution: when the
## average drops under 45 FPS the 3D picture is drawn at a slightly lower resolution (down to
## 70 %, the interface stays sharp); above 57 FPS it goes back up to full resolution
func _fps_meter(delta: float) -> void:
	if fps_label == null:
		fps_label = UI.label("", 14, UI.GREEN)
		fps_label.position = Vector2(1070, 694)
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
	fps_label.text = "%d FPS  ·  %.1f ms  (worst %.0f)  ·  3D %d%%%s" % [int(round(fps)), avg * 1000.0, worst * 1000.0, int(round(render_scale * 100.0)),
		(("  ·  detail %d%%" % int(round(world.detail_k * 100.0))) if world.detail_k < 0.99 else "") + ("  ·  steady 30" if pace_30 and probe_t < 0.0 else "")]
	fps_label.add_theme_color_override("font_color", UI.GREEN if fps >= 50.0 or (pace_30 and fps >= 28.0) else (UI.GOLD if fps >= 25.0 else UI.RED))
	if not auto_scale:
		return
	_pace(delta, fps)


## Smooth frame pacing (Dec 16: 60 FPS first). The game used to drop to a steady 30 as soon as
## 60 wasn't held - smooth in the numbers, but it felt laggy with the mouse. Now it keeps 60:
## first the 3D picture is drawn at a lower resolution (in small steps, at most every 1.5 s:
## each change rebuilds the picture buffers), then with less detail; only when even the lowest
## of both can't hold 50 does it fall back to a steady 30 (and tries 60 again every 20 s).
## A 3D pixel budget (PIXEL_BUDGET) keeps a big screen from drawing 4-5 million pixels a frame
## on a laptop graphics chip - the picture is upscaled smoothly.
const PIXEL_BUDGET := 1.6e6      # ~1700 x 940 drawn in 3D at most
const SCALE_MIN := 0.75
var pace_30 := false
var pace_t := 0.0
var probe_t := -1.0              # >= 0: trying 60 FPS for a moment
var slow_t := 0.0                # how long the frame rate has been too low
var fast_t := 0.0                # how long it has been comfortably high
var _scale_cd := 0.0


func _set_cap(fps_cap: int) -> void:
	if Engine.max_fps != fps_cap:
		Engine.max_fps = fps_cap
		fps_hist.clear()
		Prof.note("fps cap %d" % fps_cap)


## The 3D resolution the screen's pixel budget allows (1 on a small screen)
func _base_scale() -> float:
	var sz := get_viewport().get_visible_rect().size
	var win := DisplayServer.window_get_size()
	var px := float(maxi(win.x, int(sz.x))) * float(maxi(win.y, int(sz.y)))
	return clampf(sqrt(PIXEL_BUDGET / maxf(px, 1.0)), 0.4, 1.0)


func _set_scale(want: float) -> void:
	if absf(want - render_scale) > 0.001 or _applied_scale < 0.0:
		render_scale = want
		_applied_scale = render_scale * _base_scale()
		get_viewport().scaling_3d_scale = _applied_scale
		_scale_cd = 6.0                   # (rarely: each change rebuilds the 3D buffers)
		Prof.note("render scale %.2f (3D %.2f of the screen)" % [render_scale, _applied_scale])
var _applied_scale := -1.0


func _pace(delta: float, fps: float) -> void:
	_scale_cd -= delta
	if _applied_scale < 0.0:
		_set_scale(render_scale)
		print("PERF screen %s, 3D drawn at %.2f (pixel budget %.1f M)" % [str(DisplayServer.window_get_size()), _applied_scale, PIXEL_BUDGET / 1e6])
	if fps_hist.size() < 20:
		return
	if probe_t >= 0.0:
		# trying 60 for 3 s: held it (55+) -> stay at 60
		probe_t += delta
		if probe_t >= 3.0:
			probe_t = -1.0
			if fps >= 55.0:
				pace_30 = false
				slow_t = 0.0
			else:
				_set_cap(30)
		return
	var target := 30.0 if pace_30 else 60.0
	if fps < target * 0.9:
		slow_t += delta
		fast_t = 0.0
	elif fps > target * 0.96:
		fast_t += delta
		slow_t = 0.0
	else:
		slow_t = maxf(slow_t - delta, 0.0)
		fast_t = 0.0
	if not pace_30:
		if slow_t > 1.2 and _scale_cd <= 0.0:
			slow_t = 0.0
			if render_scale > SCALE_MIN + 0.001:
				_set_scale(maxf(SCALE_MIN, render_scale - (0.1 if fps < 45.0 else 0.05)))
			elif world.detail_k > 0.61:
				world.detail_k = maxf(0.6, world.detail_k - 0.1)
				_scale_cd = 1.5
			elif fps < 50.0:
				# the lowest resolution and detail and still well under 60: a steady 30
				pace_30 = true
				pace_t = 0.0
				_set_cap(30)
		elif fast_t > 6.0 and _scale_cd <= 0.0:
			fast_t = 0.0
			if world.detail_k < 0.99:
				world.detail_k = minf(1.0, world.detail_k + 0.1)
				_scale_cd = 1.5
			elif render_scale < 0.999:
				_set_scale(minf(1.0, render_scale + 0.05))
		return
	pace_t += delta
	if pace_t > 20.0:
		pace_t = 0.0
		probe_t = 0.0
		_set_cap(60)


## Under water: the picture turns blue-green and darker with depth, bubbles rise from the suit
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
		plankton.material_override = Particles.material(Color(0.85, 0.95, 1.0, 0.6), true)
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
			"on": want = 7.0
			"auto": want = 7.0 * smoothstep(0.3, 0.6, dark)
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


# ================================================================== riding
func _mount(w: Wildlife) -> void:
	if not is_instance_valid(w) or not w.rideable() or mode != "foot":
		return
	close_window()
	if held:
		_put_down()
	riding = w
	w.set_ridden(true)
	ride_vel = Vector3.ZERO
	ride_alt = maxf(0.0, w.position.length() - world.walk_radius(w.position))
	explorer.process_mode = Node.PROCESS_MODE_DISABLED
	explorer.heading = (w.heading - explorer.up() * w.heading.dot(explorer.up())).normalized()
	world.play_sfx("chirp", 0.6)
	show_toast("You climb onto the %s.  Q gets you off again." % w.title, UI.GOLD)


func _dismount() -> void:
	if riding == null:
		return
	var w := riding
	riding = null
	explorer.process_mode = Node.PROCESS_MODE_INHERIT
	explorer.stand_up()
	if is_instance_valid(w):
		var u := w.position.normalized()
		var side := u.cross(w.heading).normalized()
		var spot := w.position + side * (w.size * 0.8 + 0.35)
		if world.walk_blocked(spot) or world.swim_depth(spot) > 0.3:
			spot = w.position - side * (w.size * 0.8 + 0.35)
		explorer.place(spot, explorer.heading)
		w.set_ridden(false)
		if w.flies():
			# a flyer lands you gently: from up high you would fall
			w.position = w.position.normalized() * (world.walk_radius(w.position) + 0.3)
	_set_mode("foot")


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
	var nxt := w.position + ride_vel * delta
	var ground := world.walk_radius(nxt)
	if w.flies():
		ride_alt = clampf(ride_alt + climb * 2.5 * delta, 0.4, 28.0)
		nxt = nxt.normalized() * (ground + ride_alt)
	elif w.water_mount() and world.swim_depth(nxt) > w.size * 0.25:
		# a swimming mount: it paddles across, its back just above the water
		var surf := world.swim_surface(nxt)
		if world.walk_blocked(nxt) and world.swim_depth(nxt) <= 0.0:
			nxt = w.position
			ride_vel *= 0.3
		nxt = nxt.normalized() * maxf(world.walk_radius(nxt), surf - w.size * 0.32)
		w.swim_k = move_toward(w.swim_k, 1.0, delta * 2.0)
		if fmod(t, 0.6) < delta and ride_vel.length() > 0.5:
			world.splash(nxt.normalized() * surf, 0.35)
	else:
		if w.water_mount():
			w.swim_k = move_toward(w.swim_k, 0.0, delta * 2.0)
		var here := world.walk_radius(w.position)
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
		nxt = nxt.normalized() * world.walk_radius(nxt)
	w.position = nxt
	var nu := nxt.normalized()
	var mv := ride_vel - nu * ride_vel.dot(nu)
	if mv.length() > 0.2:
		w.heading = w.heading.slerp(mv.normalized(), minf(1.0, delta * 6.0)).normalized()
	w.heading = (w.heading - nu * w.heading.dot(nu)).normalized()
	w.moving = clampf(mv.length() / maxf(top_speed * 0.5, 0.1), 0.0, 1.0)
	w.basis = Basis(nu.cross(w.heading).normalized(), nu, w.heading)
	if w.plan == "hopper" and mv.length() > 0.3:
		w.hop = fmod(w.hop + delta * 2.2, 1.0)
	# you sit on its back (hips on the back, legs astride - not standing on it)
	explorer.position = nxt + nu * (w.seat_height() * 0.95 - Explorer.SEAT_DROP)
	explorer.sit_pose(delta, 0.25 + w.size * 0.12)
	explorer.vel = Vector3.ZERO
	explorer.fall = 0.0
	explorer.on_ground = true
	var eh := explorer.heading - nu * explorer.heading.dot(nu)
	explorer.heading = eh.normalized() if eh.length() > 0.01 else w.heading
	explorer.basis = Basis(nu.cross(explorer.heading).normalized(), nu, explorer.heading)
	if mv.length() > 2.5 and fmod(t, 0.5) < delta:
		world.make_noise(nxt, 0.8)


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
	world.play_sfx("chirp", 0.7)
	if w.sp.has("hold_note"):
		show_toast(str(w.sp["hold_note"]), UI.CYAN)
	inspect_panel.visible = true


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
	var sc := clampf((0.3 if first_person else 0.5) / maxf(held.size, 0.01), 0.25, 1.2)
	var rest: Vector3
	if explorer.swimming:
		rest = explorer.position + explorer.heading * (0.25 + held.size * sc * 0.2)
	else:
		rest = explorer.hands_point() + explorer.heading * held.size * sc * 0.05
	# (the animal's origin is at its feet: its belly rests on the hands)
	held.global_position = rest - u * held.size * sc * 0.12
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
		show_toast("Carry the %s to your capsule and press E to take it aboard (hold: %d / %d)." % [held.title, Game.cargo.size(), Game.CARGO_MAX], UI.CYAN)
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
	txt += "\n\nRight mouse + move / wheel: turn it   ·   G: put it down   ·   E at the capsule: take it aboard"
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
	var why := Game.start_capsule_repair()
	close_window()
	if why != "":
		show_toast(why, UI.RED)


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
	for b: Array in buttons:
		var btn := UI.button(str(b[0]), b[1], Vector2(410, 40), 16)
		if b[2] == null:
			btn.disabled = true
		else:
			var cb: Callable = b[2]
			btn.pressed.connect(cb)
		vb.add_child(btn)
	vb.add_child(UI.label("E  close", 13, UI.SOFT))
	_capture(false)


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
		["Ride  (Q)" if w.rideable() else "Too small to ride", UI.GOLD, _mount.bind(w) if w.rideable() else null],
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
			"You need the mine equipment for %s. Your ship can send it down in a supply pod for %d shards.\n\nThe mine makes %.0f shards a minute and holds up to %d; when it is full it stops until you collect." % [pl["name"], price, Game.mine_rate(planet_n), Game.mine_cap(planet_n)],
			[["Order the equipment   -   %d shards" % price, UI.CYAN, _order_kit if why == "" else null], ["Leave", UI.GREY.lightened(0.4), close_window]], UI.GOLD)
		return
	if crate == null or not is_instance_valid(crate):
		_spawn_crate(false)
	if crate_held:
		show_toast("Carry the mine crate to a good place and put it down (G) - the mine is set up there.", UI.GOLD)
	else:
		show_toast("Your mine crate stands %d m away (navigator: N). Pick it up (G) and carry it to where the mine should stand." % int(crate.global_position.distance_to(world.player_pos())), UI.GOLD)


func _order_kit() -> void:
	if Game.buy_kit(planet_n):
		close_window()
		_spawn_crate(false)
		show_toast("The mine crate stands next to you: pick it up (G) and carry it to a good place.", UI.GREEN)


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
			trail.queue_free()
			shake = maxf(shake, 0.4)
			world.play_sfx("thud", 0.8)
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
	show_toast("%s%s taken aboard  -  animal hold %d / %d. Fly up to the ship - then fuse them in the planet's genmod lab (map)." % [w.title,
		(" (%s)" % CatchTraits.name_of(held_trait)) if held_trait != "" else "", Game.cargo.size(), Game.CARGO_MAX], UI.GREEN)
	held_trait = ""


func open_crate(_c: MineCrate) -> void:
	show_toast("Pick the crate up (G), carry it to where the shard mine should stand and put it down (G).", UI.GOLD)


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
		"The crate unfolds into the shard mine right here. It makes %.0f shards a minute (also while you are away) and holds up to %d.\n\nChoose the place well - you can take the mine apart later and carry it somewhere else." % [Game.mine_rate(planet_n), Game.mine_cap(planet_n)],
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
	_hz_next = randf_range(150.0, 260.0)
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
		body = "Makes %.0f shards a minute, also while you are away.\nStored: %d / %d shards%s" % [Game.mine_rate(planet_n), stock, cap,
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
	show_toast("The mine folded back into its crate%s. Carry it (G) to a better place." % (" (+%d shards)" % got if got > 0 else ""), UI.CYAN)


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
		var st := _load_loop("res://audio/ambient/wind.wav")
		if st:
			roar = AudioStreamPlayer.new()
			roar.stream = st
			roar.pitch_scale = 0.42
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
	if world == null or occupied:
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


## Every few minutes on a freed planet with a mine, the planet's danger comes (on Pebble a
## meteor shower you can watch; elsewhere a warning, then the strike)
var _hz_next := 200.0
var _hz_warned := false
func _hazard_timer(delta: float) -> void:
	if occupied or world == null or Game.mine_of(pid).is_empty() or window != null:
		return
	if bool(Game.mine_of(pid)[1].get("damaged", false)):
		return
	_hz_next -= delta
	var hz: Array = PlanetDev.HAZARDS.get(pid, ["Danger", "", ""])
	if pid == "aquora" and world.water != null:
		# a real tsunami: a storm builds up, the wave comes (the flood decides about the mine)
		if _hz_next < 60.0 and not _hz_warned:
			_hz_warned = true
			if world.weather:
				for i in world.weather.kinds.size():
					if float(world.weather.kinds[i].get("lightning", 0.0)) >= 0.5:
						world.weather.set_kind(i)
						break
			if not world.storm_tsunami(25.0):
				_hz_next = 0.0
		if _hz_next <= -120.0 or (_hz_next <= 0.0 and world.water.tsunami_count() == 0 and world.tsunami_warn < 0.0 and _hz_done):
			_hz_warned = false
			_hz_next = randf_range(240.0, 420.0)
		return
	if _hz_next < 20.0 and not _hz_warned:
		_hz_warned = true
		show_toast("Warning: a %s is coming!" % str(hz[0]).to_lower(), UI.ORANGE)
		if pid == "pebble":
			_meteor_shower()
	if _hz_next <= 0.0:
		_hz_warned = false
		hazard_struck()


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


func open_return() -> void:
	var buttons: Array = [["Fly up to the ship", UI.CYAN, return_to_ship]]
	# travel straight on to another planet you have freed (a short flight, then you arrive there)
	for n in Game.SUN:
		if n != planet_n and Game.can_develop(n):
			buttons.append(["Fly to %s" % Game.planet(n)["name"], Color(Game.planet(n)["color"]).lerp(Color.WHITE, 0.25), travel_to.bind(n)])
	buttons.append(["Stay here", UI.GREY.lightened(0.4), close_window])
	open_window("Leave %s" % pl["name"], "Ship and planets", "Fly back up to your ship, or straight on to another planet you have freed. Everything you discovered and built here stays saved, and your capsule waits where you left it.", buttons, UI.CYAN)


## Leaving for another planet: the capsule climbs away, then the flight between the planets is
## shown, then you arrive at the destination as usual (its saved state, your saved landing place)
func travel_to(n: int) -> void:
	if leaving:
		return
	_save_state()
	_board_for_leaving()
	leaving = true
	close_window()
	_capture(false)
	capsule.controls = false
	capsule.landed = false
	fade.color = Color(0, 0, 0, 0.0)
	fade_text.text = "Leaving %s..." % pl["name"]
	fade_text.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_interval(0.6)
	tw.tween_property(fade, "color:a", 1.0, 1.0)
	tw.parallel().tween_property(fade_text, "modulate:a", 1.0, 0.6)
	tw.tween_callback(func(): main.call("travel_to_planet", planet_n, n))


## You climb back in before the capsule takes off (the camera follows it up)
func _board_for_leaving() -> void:
	if mode == "foot":
		chase_off = cam.global_position - capsule.position
		explorer.visible = false
		_set_mode("capsule")


func return_to_ship() -> void:
	if leaving:
		return
	_save_state()
	_board_for_leaving()
	leaving = true
	close_window()
	_capture(false)
	capsule.controls = false
	capsule.landed = false
	fade.color = Color(0, 0, 0, 0.0)
	var unloaded := Game.unload_cargo()
	fade_text.text = "Flying up to the ship..." + ("\n%d animal%s to the genmod lab" % [unloaded, "" if unloaded == 1 else "s"] if unloaded > 0 else "")
	fade_text.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_interval(0.6)
	tw.tween_property(fade, "color:a", 1.0, 1.0)
	tw.parallel().tween_property(fade_text, "modulate:a", 1.0, 0.6)
	tw.tween_callback(func(): main.call("return_to_ship"))


# ================================================================== quests
func _close_quests() -> void:
	if is_instance_valid(quests):
		quests.queue_free()
	quests = null


## The field guide of this planet (L): pages of the animals you observed, the legend recipe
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
	var p := UI.panel(UI.GOLD)
	p.position = Vector2(18, 110)
	p.custom_minimum_size = Vector2(390, 0)
	add_child(p)
	quests = p
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	p.add_child(vb)
	vb.add_child(UI.label("Quests on %s" % pl["name"], 22, UI.GOLD))
	for q: Array in PlanetDev.QUESTS.get(pid, []):
		var card := PanelContainer.new()
		var sb := UI.style(Color(0.12, 0.13, 0.28, 0.92), Color(pl["accent"], 0.5), 8, 1)
		sb.set_content_margin_all(8)
		card.add_theme_stylebox_override("panel", sb)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 2)
		card.add_child(cv)
		cv.add_child(UI.label(str(q[0]), 17, UI.TEXT))
		cv.add_child(UI.wrap_label(str(q[1]), 14, UI.SOFT, 350))
		cv.add_child(UI.label(str(q[2]), 13, UI.GOLD.darkened(0.15)))
		vb.add_child(card)
	vb.add_child(UI.label("Quests can't be started yet - coming soon.", 13, UI.SOFT))
	var close := UI.button("Close  (J)", UI.GREY.lightened(0.4), Vector2(360, 38), 15)
	close.pressed.connect(_toggle_quests)
	vb.add_child(close)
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
		world.weather.set_kind(world.weather.kinds.size() - 1 if pid != "aquora" else 2)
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
