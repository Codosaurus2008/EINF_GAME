class_name ArmyScreen
extends Control
## (Dec 24) The deck of your ship where the creatures live - a real 3D place now (Hangar): every
## creature stands on its own pad, breathes, looks around; behind the panorama window hang the Sun
## and the planet you free next. Move the mouse to look around a little, click a creature: it steps
## out of the crowd onto its own stage (CrewStage).
## (Dec 26) They are the real creatures again, no films: the CrewBank has built them before you come in.

const CREATURE_SIZE := 0.5          # radius of a creature on its pad (m)

var vp: SubViewport
var pic: TextureRect
var hangar: Hangar
var cam: Camera3D
var sky: ColorRect
var build_q: Array = []             # pads whose creature still has to be built
var actors := {}                    # unit id -> {pad, model, key}
var holder: Node3D
var cam_y := 4.35                   # how high the camera hangs
var mouse_k := Vector2.ZERO
var focus: Variant = null
var main
var stars: Array
var t := 0.0
var art_nodes: Array = []
var sub: Label
var spots: Array = []          # {u, x, z, phase}
var size_k := 1.0
var hover_id := -1
var popup_open := false
var win_sun: Control
var over: Control
var win_planet: Control
# when shown inside the galaxy map (the camera flew into the ship)
var embedded := false          # no own top bar; a Back button flies out again
var on_back: Callable
var interactive := true        # false while the camera is flying


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	# space behind the window: painted sky, the Sun, the planet that comes next
	sky = Cosmos.sky(Vector2(0.72, 0.22), 1.2)
	add_child(sky)
	win_sun = Cosmos.globe("sun", 46.0)
	add_child(win_sun)
	var nxt := clampi(Game.conquered + 1, 1, Game.SUN - 1)
	win_planet = Cosmos.globe(str(Game.PLANETS[nxt]["id"]), 100.0, Vector3(0.8, -0.25, 0.4))
	Cosmos.set_param(win_planet, "umbra", 0.6 if nxt > Game.conquered else 0.0)
	add_child(win_planet)
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	VpTuner.attach(vp)
	vp.size = _px()
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	_air(vp)
	hangar = Hangar.new()
	vp.add_child(hangar)
	holder = Node3D.new()
	vp.add_child(holder)
	cam = Camera3D.new()
	cam.fov = 47.0
	cam.far = 60.0
	vp.add_child(cam)
	cam.make_current()
	_place_cam(1.0)
	pic = TextureRect.new()
	pic.texture = vp.get_texture()
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_SCALE
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(pic)
	over = Control.new()
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	over.draw.connect(_draw_names)
	add_child(over)
	# (Dec 22: the embedded hall has no own back button any more - the top bar's "Galaxy map"
	# and Backspace lead back; the extra button lay over the header)
	if not embedded:
		main.make_top_bar(self, "army")
	sub = UI.label("", 15, UI.SOFT)
	sub.add_theme_color_override("font_outline_color", Color.BLACK)
	sub.add_theme_constant_override("outline_size", 6)
	sub.position = Vector2(36, 56)
	add_child(sub)
	_refresh_header()
	_layout()
	# (a method, not a lambda: Godot disconnects it by itself when the hall is freed - the
	# lambda stayed connected to the Game autoload and called into a freed screen)
	Game.hatched.connect(_on_hatched_unit)


## The air of the hall
static func _air(to: SubViewport) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#a3a597")
	env.ambient_light_energy = 1.30
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = false
	var we := WorldEnvironment.new()
	we.environment = env
	to.add_child(we)


func _exit_tree() -> void:
	for a: Dictionary in actors.values():
		if a["model"] != null and is_instance_valid(a["model"]):
			CrewBank.give(a["model"])
	actors.clear()


## The hall waits unseen behind the map (built ahead, or after you have left it): it costs nothing then
func sleep(on: bool) -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED if on else SubViewport.UPDATE_ALWAYS
	if not on:
		_refresh_header()
		_layout()


func _on_hatched_unit(_c: Variant) -> void:
	_layout()


func _px() -> Vector2i:
	var w := get_window()
	return Vector2i(w.size) if w != null else Vector2i(1280, 720)


func _refresh_header() -> void:
	sub.text = "%d creatures  ·  hybreeding energy %d" % [Game.units.size(), Game.breed_charges]


## Animal samples from the planets: 3 of one planet + shards become a one-element creature
## World point (x right, y up, z into the hall) -> screen position (1280 x 720) and distance
func _project(x: float, y: float, z: float) -> Vector3:
	var p := Vector3(x, y, -z)
	var q := cam.unproject_position(p) / Vector2(vp.size) * Vector2(1280, 720)
	return Vector3(q.x, q.y, maxf(0.1, -(cam.global_transform.affine_inverse() * p).z))


## Fixed places on the floor in rows between the barrels/crates and the helm
func _layout() -> void:
	spots.clear()
	var list: Array = Game.units.duplicate()
	list.sort_custom(func(a, b): return a["id"] < b["id"])
	var n := list.size()
	if n == 0:
		return
	var rows := clampi(int(ceil(n / 5.0)), 1, 5)
	var zs: Array[float] = []
	for i in rows:
		zs.append(6.6 if rows == 1 else lerpf(7.4 + rows * 1.75, 5.9, i / float(rows - 1)))
	var counts: Array[int] = []
	var given := 0
	for i in rows:
		counts.append(n / rows)
		given += n / rows
	var r_i := rows - 1
	while given < n:            # leftovers go to the front rows
		counts[r_i] += 1
		given += 1
		r_i = rows - 1 if r_i == 0 else r_i - 1
	var most := 0
	for c in counts:
		most = maxi(most, c)
	size_k = clampf(9.4 / (most * CREATURE_SIZE * 3.7), 0.55, 1.0)
	var idx := 0
	for i in rows:
		var z: float = zs[i]
		var half := minf(4.9, counts[i] * 1.12) if counts[i] > 1 else 0.0
		for j in counts[i]:
			var k: float = (j + 0.5) / float(counts[i])
			var x := lerpf(-half, half, k) + (0.35 if i % 2 == 1 else 0.0)
			spots.append({"u": list[idx], "x": x, "z": z, "phase": randf() * TAU})
			idx += 1
	_sync_actors()


## A pad and a model for every creature; the models are built one per frame
func _sync_actors() -> void:
	var seen := {}
	hangar.avoid.clear()
	for sp: Dictionary in spots:
		var u: Dictionary = sp["u"]
		var id := int(u["id"])
		seen[id] = true
		var pos := Vector3(sp["x"], 0, -float(sp["z"]))
		hangar.avoid.append(pos)
		var key := CrewBank.key_of(u)
		if not actors.has(id) or str(actors[id]["key"]) != key:
			if actors.has(id):
				_drop(id)
			var root := Node3D.new()
			holder.add_child(root)
			root.add_child(Hangar.pad(Color(Chimera.GROW.get(str(u["species"][0]), Chimera.GROW["solara"])[2]).darkened(0.25), 0.74))
			root.add_child(_blob())
			actors[id] = {"root": root, "model": null, "key": key}
			build_q.append(sp)
		var r0: Node3D = actors[id]["root"]
		r0.position = pos
		r0.scale = Vector3.ONE * size_k
	for id: int in actors.keys():
		if not seen.has(id):
			_drop(id)


func _drop(id: int) -> void:
	if actors[id]["model"] != null and is_instance_valid(actors[id]["model"]):
		CrewBank.give(actors[id]["model"])
	(actors[id]["root"] as Node3D).queue_free()
	actors.erase(id)


## A soft dark spot under the feet
static var _blob_mat: StandardMaterial3D


static func _blob() -> MeshInstance3D:
	if _blob_mat == null:
		var g := Gradient.new()
		g.set_color(0, Color(0.03, 0.025, 0.02, 0.72))
		g.set_color(1, Color(0.03, 0.025, 0.02, 0.0))
		g.add_point(0.45, Color(0.03, 0.025, 0.02, 0.40))
		var tx := GradientTexture2D.new()
		tx.gradient = g
		tx.fill = GradientTexture2D.FILL_RADIAL
		tx.fill_from = Vector2(0.5, 0.5)
		tx.fill_to = Vector2(1.0, 0.5)
		_blob_mat = StandardMaterial3D.new()
		_blob_mat.albedo_texture = tx
		_blob_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_blob_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var n := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(1.30, 1.10)
	n.mesh = q
	n.material_override = _blob_mat
	n.position.y = 0.082
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n


## Those the bank has ready come at once, the others are built: one per picture
func _build_one() -> void:
	var t0 := Time.get_ticks_usec()
	while not build_q.is_empty() and Time.get_ticks_usec() - t0 < 6000:
		_model(build_q.pop_front())


func _model(sp: Dictionary) -> void:
	var u: Dictionary = sp["u"]
	var id := int(u["id"])
	if not actors.has(id) or actors[id]["model"] != null:
		return
	var m := CrewBank.take(u)
	(actors[id]["root"] as Node3D).add_child(m)
	m.scale = Vector3.ONE * 0.80
	# half of them look to the left, half to the right, some more from the front - towards the middle
	var left := float(sp["x"]) > 0.0 if absf(float(sp["x"])) > 0.8 else id % 2 == 0
	var a := 0.95 if id % 5 < 2 else 0.42
	m.rotation.y = -a if left else a
	var box := CreatureStage.bounds(m)
	m.position = m.basis * Vector3(-box.get_center().x, 0.0, -box.get_center().z)
	m.position.y = 0.10
	m.t = float(id % 17) * 1.3
	actors[id]["model"] = m
	# (Dec 27: in a "fluid" picture only the front row throws a real shadow, behind it the soft spot under the
	# feet does: every creature was drawn a second time for it, and a full hall ran at 35 pictures per second)
	if not Gfx.sharp() and float(sp["z"]) > 7.0:
		var off: Array = []
		for n in m.find_children("*", "GeometryInstance3D", true, false):
			var g := n as GeometryInstance3D
			if g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
				g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				off.append(g)
		m.set_meta("unshaded", off)


func _process(delta: float) -> void:
	t += delta
	_build_one()
	if vp.size != _px():
		vp.size = _px()
	for a in art_nodes:
		if is_instance_valid(a):
			a.queue_redraw()
	if not popup_open and interactive:
		var h: Variant = _spot_at(get_local_mouse_position())
		hover_id = -1 if h == null else int(h["u"]["id"])
		mouse_default_cursor_shape = Control.CURSOR_ARROW if h == null else Control.CURSOR_POINTING_HAND
	if stage != null and vp.render_target_update_mode == SubViewport.UPDATE_DISABLED:
		return
	_place_cam(delta)
	_space()
	over.queue_redraw()


## The camera breathes with the mouse. (Dec 25) It hangs higher, so that the back rows look over
## the heads of the front row
func _place_cam(delta: float) -> void:
	var mp := (get_local_mouse_position() / Vector2(1280, 720) - Vector2(0.5, 0.5)).clamp(Vector2(-0.5, -0.5), Vector2(0.5, 0.5)) if interactive and is_inside_tree() else Vector2.ZERO
	mouse_k = mouse_k.lerp(mp, minf(1.0, delta * 3.0))
	var p := Vector3(mouse_k.x * 1.3 + sin(t * 0.17) * 0.12, cam_y - mouse_k.y * 0.8 + sin(t * 0.23) * 0.05, 1.55)
	var at := Vector3(mouse_k.x * 0.5, 0.62, -8.4)
	cam.transform = Transform3D(Basis.looking_at(at - p, Vector3.UP), p)


## Sun and planet stay out in space while the camera moves
func _space() -> void:
	var ratio := Vector2(1280, 720) / Vector2(vp.size)
	for g: Array in [[win_sun, Vector3(0.30, 0.155, -1.0), 1.0], [win_planet, Vector3(-0.22, 0.10, -1.0), 1.0]]:
		var c: Control = g[0]
		var d := (g[1] as Vector3).normalized()
		var l := cam.global_basis.inverse() * d
		c.visible = l.z < -0.1
		if c.visible:
			c.position = cam.unproject_position(cam.global_position + d * 30.0) * ratio
	var f := -cam.global_basis.z
	(sky.material as ShaderMaterial).set_shader_parameter("shift", Vector2(atan2(f.x, -f.z) * 0.62, -asin(clampf(f.y, -1.0, 1.0)) * 0.95 + t * 0.0004))
	(sky.material as ShaderMaterial).set_shader_parameter("sun", win_sun.position / Vector2(1280, 720))


func _radius(sp: Dictionary) -> float:
	var a := _project(sp["x"], 0.0, sp["z"])
	var b := _project(sp["x"], 1.25 * size_k, sp["z"])
	return maxf(12.0, (a.y - b.y) * 0.5)


func _foot(sp: Dictionary) -> Vector2:
	var p := _project(sp["x"], 0.0, sp["z"])
	return Vector2(p.x, p.y)


func _body_pos(sp: Dictionary) -> Vector2:
	return _foot(sp) - Vector2(0, _radius(sp))


func _spot_at(p: Vector2) -> Variant:
	var best: Variant = null
	var bd := INF
	for sp in spots:
		var d := _body_pos(sp).distance_to(p)
		if d < _radius(sp) * 1.15 and d < bd:
			bd = d
			best = sp
	return best


func _gui_input(event: InputEvent) -> void:
	if not interactive:
		return
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	var sp: Variant = _spot_at(mb.position)
	if sp != null:
		if int(sp["u"]["id"]) == Game.new_unit_id:
			Game.new_unit_id = -1
		_show_unit(sp["u"])


# ================================================================== names
func _draw_names() -> void:
	if popup_open:
		return
	var font := UI.head_font()
	for sp: Dictionary in spots:
		var id := int(sp["u"]["id"])
		var is_new := id == Game.new_unit_id
		var hov := id == hover_id
		if not (hov or is_new):
			continue
		var top := _foot(sp) - Vector2(0, _radius(sp) * 2.25)
		var nm := ("NEW   " if is_new else "") + str(sp["u"]["name"])
		var sub2 := "Level %d   ·   %s" % [Game.level(sp["u"]), Game.species_name(sp["u"])]
		var wd := maxf(font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x, font.get_string_size(sub2, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x) + 30.0
		var bx := Rect2(top.x - wd * 0.5, top.y - 50.0 - (5.0 * absf(sin(t * 3.0)) if is_new else 0.0), wd, 46.0)
		var sb := UI.style(Color(0.070, 0.065, 0.058, 0.90), Color(UI.PINK if is_new else UI.GOLD, 0.9), 8, 2)
		over.draw_style_box(sb, bx)
		over.draw_line(Vector2(top.x, bx.end.y), Vector2(top.x, bx.end.y + 10.0), Color(UI.PINK if is_new else UI.GOLD, 0.9), 2.0)
		over.draw_string(font, bx.position + Vector2(0, 21), nm, HORIZONTAL_ALIGNMENT_CENTER, wd, 19, UI.PINK if is_new else UI.TEXT)
		over.draw_string(font, bx.position + Vector2(0, 38), sub2, HORIZONTAL_ALIGNMENT_CENTER, wd, 13, UI.SOFT)


func _art(u: Dictionary, box_size: Vector2, r: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = box_size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func(): Art.draw_unit(c, u, c.size / 2.0 + Vector2(0, 4), r, 0, t))
	art_nodes.append(c)
	return c


## Puts the creature back into the crowd (used before the camera flies out)
func close_popups() -> void:
	if stage != null and is_instance_valid(stage):
		stage.queue_free()
	stage = null
	popup_open = false
	hover_id = -1


var stage: CrewStage = null


## (Dec 25) A creature is taken out of the hall and shown on its own (CrewStage)
func _show_unit(u: Dictionary) -> void:
	if stage != null:
		return
	var from := Vector2(640, 360)
	for sp: Dictionary in spots:
		if int(sp["u"]["id"]) == int(u["id"]):
			from = _body_pos(sp)
	popup_open = true
	stage = CrewStage.open(self, u, from)


## The stage borrows the creature ...
func lend(id: int) -> Node3D:
	for i in build_q.size():
		if int(build_q[i]["u"]["id"]) == id:
			_model(build_q.pop_at(i))
			break
	return actors[id]["model"] if actors.has(id) else null


## ... and brings it back to its pad
func take_back(id: int, m: Node3D, at: Transform3D) -> void:
	if actors.has(id) and actors[id]["model"] == m and is_instance_valid(actors[id]["root"]):
		(actors[id]["root"] as Node3D).add_child(m)
		m.transform = at
	else:
		CrewBank.give(m)


## The hall sleeps while a creature is on the stage
func wake(on: bool) -> void:
	var want := SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	if vp.render_target_update_mode != want:
		vp.render_target_update_mode = want
		for c: CanvasItem in [pic, sky, win_sun, win_planet, over]:
			c.visible = on
		hangar.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
		holder.process_mode = hangar.process_mode


func refresh_header() -> void:
	_refresh_header()


func relayout() -> void:
	_layout()
