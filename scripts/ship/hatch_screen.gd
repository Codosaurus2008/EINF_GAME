class_name HatchScreen
extends Control
## (Dec 24) A new creature comes out of its pod - the big moment. The crane of the hangar sets the
## pod down; behind the frosted glass something moves. Every click cracks the glass a little more
## (five in all), light comes out of the cracks, the creature inside answers. Then it bursts: the
## lid flies off, the glass goes everywhere, and your creature stands there and roars. Slowly the
## camera walks around it while its card tells who its parents were and what came from whom.

const TAPS := 5
var u: Dictionary = {}
var taps := 0
var t := 0.0
var phase := "arrive"            # arrive, wait, burst, show
var pt := 0.0
var vp: SubViewport
var cam: Camera3D
var pod: Node3D
var parts: Array = []
var glass: ShaderMaterial
var m: CreatureModel
var hold: Node3D
var scale_in := 0.5
var full := 1.0
var pod_h := 1.5
var stand := Vector3.ZERO           # so that its feet are on the floor and its middle in the middle
var pod_r := 0.7
var lamp: OmniLight3D
var shards: Array = []           # [node, velocity, spin]
var shake := 0.0
var jolt := 0.0
var white: ColorRect
var hint: Label
var name_l: Label
var card: Control
var col := Color("#e8b078")
var sky: ColorRect
var cam_a := 0.0
var photos: AnimalPhoto
var rope: MeshInstance3D
var steam: CPUParticles3D


func _enter_tree() -> void:
	CrewBank.rest = true          # (Dec 27: nobody else is built while you crack the pod)


func _exit_tree() -> void:
	CrewBank.rest = false


func _ready() -> void:
	var t0 := Time.get_ticks_usec()
	_set_up()
	Prof.took("hatching room", t0)


func _set_up() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	sky = Cosmos.sky(Vector2(0.6, 0.1), 0.8)
	add_child(sky)
	photos = AnimalPhoto.new()
	add_child(photos)
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	VpTuner.attach(vp)
	vp.size = Vector2i(get_window().size)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#8f8e88")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var hg := Hangar.new()
	vp.add_child(hg)
	hg.dusty_p = Vector3(3.2, 0, -5.0)
	hg.avoid = [Vector3(0, 0, -6.5), Vector3(0.6, 0, -6.2), Vector3(-0.6, 0, -6.2)]
	var els: Array = u["species"]
	col = Color(Chimera.GROW.get(str(els[mini(1, els.size() - 1)]), Chimera.GROW["solara"])[2])
	var spot := SpotLight3D.new()
	spot.position = Vector3(1.6, 5.2, -4.0)
	spot.look_at_from_position(spot.position, Vector3(0, 0.6, -6.5), Vector3.UP)
	spot.spot_angle = 30.0
	spot.spot_range = 12.0
	spot.light_energy = 3.2
	spot.light_color = Color("#fff2dc")
	spot.shadow_enabled = Gfx.sharp()      # (Dec 27: in a "fluid" picture the sun's shadow is enough)
	vp.add_child(spot)
	hold = Node3D.new()
	hold.position = Vector3(0, 0, -6.5)
	vp.add_child(hold)
	hold.add_child(Hangar.pad(col.darkened(0.2), 1.35))
	# the creature first - the pod is made to measure
	m = CreatureForge.build(els, int(u.get("id", 0)), false, CreatureSprites.tier_of(u), AnimalTraits.dna_of(u), BattleActors.role_of(u))
	pod = Node3D.new()
	hold.add_child(pod)
	pod.add_child(m)
	var box := CreatureStage.bounds(m)
	full = 1.5 / maxf(m.size, 0.5)
	pod_r = clampf(float(m.get_meta("reach", 0.8)) * 0.95, 0.72, 1.06)
	pod_h = 1.72
	scale_in = minf((pod_h - 0.18) / maxf(box.size.y, 0.3), (pod_r - 0.07) / maxf(float(m.get_meta("reach", 1.0)), 0.2))
	scale_in = minf(scale_in, 1.1)
	m.scale = Vector3.ONE * scale_in
	var mid := box.get_center()
	stand = Vector3(-mid.x, -box.position.y, -mid.z)
	m.position = Vector3(0, PodModel.FLOOR + 0.02, 0) + stand * scale_in
	parts = PodModel.parts(pod_r, pod_h, col)
	for p: Node3D in parts:
		pod.add_child(p)
	glass = (parts[2] as MeshInstance3D).material_override
	lamp = OmniLight3D.new()
	lamp.position = Vector3(0, PodModel.FLOOR + pod_h * 0.5, 0)
	lamp.light_color = col
	lamp.light_energy = 0.8
	lamp.omni_range = 5.0
	lamp.light_cull_mask = 1
	pod.add_child(lamp)
	rope = MeshInstance3D.new()
	rope.mesh = CMesh.cyl(0.012, 0.012, 6.0, 6)
	rope.material_override = WorldProps.std(Color("#666a72"), 0.5, 0.6)
	rope.position = Vector3(0, PodModel.FLOOR + pod_h + 3.45, 0)
	pod.add_child(rope)
	steam = CPUParticles3D.new()
	steam.amount = 50
	steam.lifetime = 1.6
	steam.one_shot = true
	steam.emitting = false
	steam.explosiveness = 0.85
	steam.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	steam.emission_ring_radius = 0.9
	steam.emission_ring_inner_radius = 0.6
	steam.emission_ring_height = 0.05
	steam.emission_ring_axis = Vector3.UP
	steam.direction = Vector3(0, 0.3, 0)
	steam.spread = 180.0
	steam.initial_velocity_min = 0.6
	steam.initial_velocity_max = 2.0
	steam.gravity = Vector3(0, 0.5, 0)
	steam.damping_min = 1.0
	steam.damping_max = 2.0
	steam.scale_amount_min = 0.8
	steam.scale_amount_max = 2.2
	steam.mesh = Particles.soft_quad(0.8)
	steam.material_override = Particles.material(Color(0.9, 0.95, 1.0, 0.35), false)
	hold.add_child(steam)
	pod.position.y = 4.6
	cam = Camera3D.new()
	cam.fov = 40.0
	vp.add_child(cam)
	cam.make_current()
	var pic := TextureRect.new()
	pic.texture = vp.get_texture()
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_SCALE
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(pic)
	# darker at the edges
	var vg := ColorRect.new()
	vg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var gm := ShaderMaterial.new()
	gm.shader = ShaderStore.of("shader_type canvas_item; void fragment() { vec2 p = (UV - 0.5) * vec2(1.15, 1.0); COLOR = vec4(0.0, 0.004, 0.012, smoothstep(0.28, 0.80, length(p)) * 0.85); }")
	vg.material = gm
	add_child(vg)
	white = ColorRect.new()
	white.color = Color(1, 1, 1, 0)
	white.mouse_filter = Control.MOUSE_FILTER_IGNORE
	white.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(white)
	name_l = _text(str(u["name"]), 62, 600.0, UI.TEXT, true)
	name_l.position.x = 64.0
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_l.modulate.a = 0.0
	hint = _text("", 25, 640.0, Color("#ffe2a8"), true)
	_cam(1.0)
	_sfx("chirp", 0.0)


func _text(tx: String, sz: int, y: float, c: Color, bold: bool) -> Label:
	var l := UI.label(tx, sz, c)
	if bold:
		l.add_theme_font_override("font", UI.bold_font())
	l.position = Vector2(0, y)
	l.size = Vector2(1280, sz * 1.6)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color(0.021, 0.019, 0.017, 0.9))
	l.add_theme_constant_override("outline_size", 10)
	add_child(l)
	return l


func _sfx(f: String, vol: float) -> void:
	if vol > 0.0:
		Snd.ui(f, vol)
	else:
		Snd.takes(f)


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	if phase == "arrive":
		pt = maxf(pt, 1.7)
	elif phase == "wait":
		_tap(mb.position)


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k and k.pressed and not k.echo and k.physical_keycode in [KEY_1, KEY_SPACE, KEY_ENTER] and phase == "wait":
		_tap(Vector2(640, 360) + Vector2(randf_range(-80, 80), randf_range(-90, 90)))
		get_viewport().set_input_as_handled()


func _tap(at: Vector2) -> void:
	taps += 1
	jolt = 1.0
	shake = 0.5 + taps * 0.12
	# where the ray meets the glass
	var px := at / Vector2(1280, 720) * Vector2(vp.size)
	var o := pod.global_transform.affine_inverse() * cam.project_ray_origin(px)
	var d := pod.global_transform.basis.inverse() * cam.project_ray_normal(px)
	var a := d.x * d.x + d.z * d.z
	var b := o.x * d.x + o.z * d.z
	var q := b * b - a * (o.x * o.x + o.z * o.z - pod_r * pod_r)
	var p := Vector3(0, PodModel.FLOOR + pod_h * 0.5, pod_r) if q < 0.0 else o + d * ((-b - sqrt(q)) / a)
	p.y = clampf(p.y - PodModel.FLOOR, 0.2, pod_h - 0.2)
	glass.set_shader_parameter("at%d" % (taps - 1), p)
	glass.set_shader_parameter("crack", float(taps))
	_sfx("eggcrack", 0.9)
	_glass_bits(p + Vector3(0, PodModel.FLOOR, 0), 6 + taps * 2, 1.3)
	m.play("attack" if taps % 2 == 0 else "hurt")
	if taps >= TAPS:
		phase = "burst"
		pt = 0.0
		hint.text = ""
		_sfx("charge_up", 1.0)


func _glass_bits(p: Vector3, n: int, sp: float) -> void:
	var mt := WorldProps.std(Color("#dfe4d8"), 0.08, 0.0, col, 0.5, 0.62)
	for i in n:
		var g := MeshInstance3D.new()
		var pm := PrismMesh.new()
		var s := randf_range(0.03, 0.13) * (1.0 if sp < 2.0 else 1.6)
		pm.size = Vector3(s, s * randf_range(0.7, 1.8), 0.012)
		pm.left_to_right = randf()
		g.mesh = pm
		g.material_override = mt
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pod.add_child(g)
		var q := p
		var out := Vector3(p.x, 0, p.z).normalized()
		if sp > 2.0:
			var a := randf() * TAU
			out = Vector3(cos(a), 0, sin(a))
			q = out * pod_r + Vector3(0, PodModel.FLOOR + randf() * pod_h, 0)
		g.position = q
		g.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		shards.append([g, out * randf_range(0.4, 1.0) * sp + Vector3(randf_range(-0.4, 0.4), randf_range(0.2, 1.1) * sp, randf_range(-0.4, 0.4)), Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9)), 0.0])


func _burst() -> void:
	phase = "show"
	pt = 0.0
	Game.crack_pod(int(u["id"]))
	white.color.a = 1.0
	shake = 1.6
	_sfx("reveal", 1.0)
	Snd.sting("reveal", 0.9)
	_sfx("crash", 0.5)
	(parts[2] as Node3D).visible = false
	_glass_bits(Vector3.ZERO, 90, 3.4)
	var lid: Node3D = parts[3]
	shards.append([lid, Vector3(0.9, 6.2, -1.2), Vector3(2.0, 1.0, 3.1), 0.0])
	steam.restart()
	steam.emitting = true
	m.play("special")
	_make_card.call_deferred()


func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	t += delta
	pt += delta
	shake = maxf(0.0, shake - delta * 1.7)
	jolt = maxf(0.0, jolt - delta * 3.0)
	white.color.a = maxf(0.0, white.color.a - delta * 0.85)
	(sky.material as ShaderMaterial).set_shader_parameter("shift", Vector2(t * 0.002, 0.0))
	match phase:
		"arrive":
			# down on the crane, swinging a little, then it touches the pad
			var k := clampf(pt / 2.1, 0.0, 1.0)
			pod.position.y = 4.6 * pow(1.0 - k, 2.0)
			pod.rotation.z = sin(t * 2.6) * 0.045 * (1.0 - k)
			if k >= 1.0:
				phase = "wait"
				pt = 0.0
				shake = 0.7
				rope.visible = false
				_sfx("clank", 0.9)
				_sfx("thud", 0.8)
				steam.emitting = true
				hint.text = "Something is moving in there.  Click the glass!"
		"wait":
			pod.rotation.z = sin(t * 38.0) * 0.022 * jolt + sin(t * 1.7) * 0.004
			pod.position.x = sin(t * 31.0) * 0.02 * jolt
			hint.modulate.a = 0.75 + 0.25 * sin(t * 4.0)
			if taps > 0:
				hint.text = ["", "It heard you.", "It is getting impatient.", "The glass won't hold much longer ...", "One more!"][mini(taps, 4)]
			var beat := pow(maxf(0.0, sin(t * (2.4 + taps * 0.9))), 6.0)
			glass.set_shader_parameter("light", 0.10 + taps * 0.14 + beat * (0.25 + taps * 0.12))
			lamp.light_energy = 0.6 + taps * 0.5 + beat * 1.2
			if fmod(t, 4.2) < delta and taps < 3:
				m.play("attack")
				jolt = 0.6
		"burst":
			var k2 := clampf(pt / 1.35, 0.0, 1.0)
			shake = maxf(shake, k2 * 0.9)
			pod.rotation.z = sin(t * 47.0) * 0.03 * k2
			glass.set_shader_parameter("light", 0.9 + k2 * k2 * 5.0)
			lamp.light_energy = 3.0 + k2 * 11.0
			white.color.a = maxf(white.color.a, smoothstep(0.75, 1.0, k2) * 0.9)
			if k2 >= 1.0:
				_burst()
		"show":
			lamp.light_energy = lerpf(lamp.light_energy, 0.9, minf(1.0, delta * 2.0))
			pod.rotation.z = 0.0
			pod.position.x = 0.0
			# it steps up to its real size
			var k3 := smoothstep(0.0, 0.75, pt)
			var sc := lerpf(scale_in, full * 0.92, k3) * (1.0 + 0.10 * sin(k3 * PI))
			m.scale = Vector3.ONE * sc
			m.position = Vector3(0, PodModel.FLOOR + 0.02, 0) + stand * sc
			if pt > 7.0 and fmod(pt, 6.5) < delta:
				m.play(["attack", "special"][int(pt / 6.5) % 2])
			name_l.modulate.a = smoothstep(0.7, 1.3, pt)
	for i in range(shards.size() - 1, -1, -1):
		var s: Array = shards[i]
		var n: Node3D = s[0]
		s[3] = float(s[3]) + delta
		var v: Vector3 = s[1]
		v.y -= 6.5 * delta
		n.position += v * delta
		n.rotation += (s[2] as Vector3) * delta
		if n.position.y < 0.12 and v.y < 0.0:
			n.position.y = 0.12
			v = Vector3(v.x * 0.45, -v.y * 0.28, v.z * 0.45)
			s[2] = (s[2] as Vector3) * 0.35
		s[1] = v
		if float(s[3]) > (7.0 if n != parts[3] else 30.0):
			n.queue_free()
			shards.remove_at(i)
	_cam(delta)


func _cam(delta: float) -> void:
	# slowly around; after the burst a little closer and lower
	var show := phase == "show"
	cam_a += delta * (0.10 if show else 0.05)
	var k := smoothstep(0.2, 2.4, pt) if show else 0.0
	var r := lerpf(5.7, 6.1, k)
	var a := 0.30 + sin(cam_a) * 0.55 if show else 0.30 + sin(cam_a) * 0.2
	var at := Vector3(lerpf(0.0, 1.05, k), lerpf(1.25, 1.42, k), -6.5)
	var p := Vector3(sin(a) * r, lerpf(1.75, 1.45, k), -6.5 + cos(a) * r)
	p += Vector3(sin(t * 53.0), sin(t * 47.0), 0) * shake * 0.035
	# (the creature stands left of the middle: its card is on the right)
	var side := (at - p).normalized().cross(Vector3.UP).normalized()
	cam.transform = Transform3D(Basis.looking_at(Vector3(0, at.y, -6.5) + side * lerpf(0.0, 1.15, k) - p, Vector3.UP), p)


## Who gave what, what it can do
func _make_card() -> void:
	var t0 := Time.get_ticks_usec()
	_card_page()
	Prof.took("its card", t0)


func _card_page() -> void:
	# (Dec 24) its file: a sheet of paper, typed, stamped
	var p := PanelContainer.new()
	UI.paper(p, func() -> Array: return [0, UI.INK_SOFT], 22.0)
	p.position = Vector2(760, 110)
	p.custom_minimum_size = Vector2(456, 0)
	add_child(p)
	card = p
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var hd := HBoxContainer.new()
	v.add_child(hd)
	var cp := UI.caption("New in your crew" + ("  ·  legend" if u.get("legend", false) else ""), UI.INK_RED)
	cp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hd.add_child(cp)
	var fl := UI.label("ЛИЧНОЕ ДЕЛО No %03d" % (absi(int(u.get("id", 0))) % 900 + 7), 12, UI.INK_SOFT)
	fl.add_theme_font_override("font", UI.narrow_font())
	hd.add_child(fl)
	v.add_child(UI.label(Game.species_name(u), 26, UI.INK))
	var els: Array = u["species"]
	if els.size() == 1:
		# one species per planet: a word about it instead of a list of animals
		v.add_child(UI.label("the creature of %s" % CreatureSpecies.planet_name(str(els[0])), 16, UI.INK_GOLD))
		v.add_child(UI.wrap_label(CreatureSpecies.lore_of(str(els[0])), 17, UI.INK, 410))
	else:
		# (Dec 24) a hybrid: which part it has from which parent
		var pts := CreatureSpecies.parts_of(u)
		for k: String in CreatureSpecies.PARTS:
			var part := str(pts.get(k, ""))
			if part == "":
				continue
			var from := CreatureSpecies.planet_of(part)
			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 14)
			v.add_child(hb)
			var ph := TextureRect.new()
			ph.custom_minimum_size = Vector2(76, 58)
			ph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			hb.add_child(ph)
			photos.into(ph, part.get_slice("*", 0))
			var c := VBoxContainer.new()
			c.add_theme_constant_override("separation", 0)
			c.alignment = BoxContainer.ALIGNMENT_CENTER
			hb.add_child(c)
			c.add_child(UI.caption(k.capitalize(), UI.INK_GOLD))
			c.add_child(UI.label("from the %s" % CreatureSpecies.name_of(from) if from != "" else str(Biomes.species(part.get_slice("*", 0)).get("name", "")), 18, UI.INK))
	var st := Game.unit_stats(u)
	v.add_child(UI.label("Health %d   ·   Attack %d   ·   Range %d" % [st["hp"], st["atk"], maxi(1, int(round(st["range"])))], 16, UI.INK_SOFT))
	for tr in u.get("traits", []):
		v.add_child(UI.label("Trait  %s" % CatchTraits.label(str(tr)), 15, UI.INK_GREEN))
	var b := UI.primary("To the crew", UI.GOLD, Vector2(410, 50), 18)
	b.pressed.connect(queue_free)
	v.add_child(b)
	# the stamp comes down when the sheet lies still
	var stamp := Control.new()
	stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stamp.scale = Vector2(1.9, 1.9)
	stamp.modulate.a = 0.0
	stamp.rotation = -0.20
	stamp.position = Vector2(1118, 196)
	stamp.draw.connect(func() -> void:
		var red := Color(0.62, 0.13, 0.09, 0.80)
		stamp.draw_rect(Rect2(-80, -28, 160, 56), red, false, 3.4)
		stamp.draw_rect(Rect2(-74, -22, 148, 44), red, false, 1.3)
		stamp.draw_string(UI.bold_font(), Vector2(-74, 3), "ПРИНЯТ", HORIZONTAL_ALIGNMENT_CENTER, 148, 23, red)
		stamp.draw_string(UI.narrow_font(), Vector2(-74, 17), "TAKEN ABOARD", HORIZONTAL_ALIGNMENT_CENTER, 148, 13, red))
	add_child(stamp)
	var ts := stamp.create_tween()
	ts.tween_interval(2.7)
	ts.tween_property(stamp, "modulate:a", 1.0, 0.07)
	ts.parallel().tween_property(stamp, "scale", Vector2.ONE, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	ts.tween_callback(func() -> void: _sfx("thud", 0.5))
	p.modulate.a = 0.0
	p.position.x += 50.0
	var tw := p.create_tween()
	tw.tween_interval(1.6)
	tw.tween_property(p, "modulate:a", 1.0, 0.5)
	tw.parallel().tween_property(p, "position:x", 760.0, 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## A small pod as a picture (the notice on the galaxy map)
static func draw_pod(ci: CanvasItem, c: Vector2, r: float, t: float, col := Color("#e8b078")) -> void:
	var glow := 0.5 + 0.5 * sin(t * 4.0)
	for i in 5:
		ci.draw_circle(c, r * (1.15 + i * 0.16), Color(col, 0.05 + 0.03 * glow), true, -1, true)
	var g := PackedVector2Array()
	for i in 41:
		var a := TAU * i / 40.0
		var e := 1.0 / pow(pow(absf(cos(a)), 3.0) + pow(absf(sin(a)), 3.0), 1.0 / 3.0)
		g.append(c + Vector2(cos(a) * r * 0.62, sin(a) * r * 0.70 - r * 0.05) * Vector2(e, e))
	ci.draw_colored_polygon(g, Color(0.66, 0.72, 0.62, 0.30))
	ci.draw_circle(c + Vector2(0, r * 0.1), r * (0.30 + 0.03 * glow), Color(col, 0.75), true, -1, true)
	ci.draw_circle(c + Vector2(-r * 0.12, -r * 0.02), r * 0.09, Color(1, 1, 1, 0.9), true, -1, true)
	ci.draw_circle(c + Vector2(r * 0.12, -r * 0.02), r * 0.09, Color(1, 1, 1, 0.9), true, -1, true)
	ci.draw_polyline(g, Color(0.92, 0.92, 0.84, 0.85), maxf(1.5, r * 0.05), true)
	ci.draw_line(c + Vector2(-r * 0.40, -r * 0.45), c + Vector2(-r * 0.44, r * 0.15), Color(1, 1, 1, 0.55), maxf(1.5, r * 0.07), true)
	for q: Array in [[Rect2(-r * 0.72, r * 0.60, r * 1.44, r * 0.26), Suit.HARD], [Rect2(-r * 0.72, r * 0.68, r * 1.44, r * 0.08), Suit.ORANGE], [Rect2(-r * 0.60, -r * 0.98, r * 1.20, r * 0.26), Suit.HARD]]:
		var rc: Rect2 = q[0]
		var sb := StyleBoxFlat.new()
		sb.bg_color = q[1]
		sb.set_corner_radius_all(int(r * 0.10))
		ci.draw_style_box(sb, Rect2(c + rc.position, rc.size))
