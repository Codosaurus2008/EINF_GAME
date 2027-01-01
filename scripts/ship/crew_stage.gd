class_name CrewStage
extends Control
## (Dec 25) One creature on its own: you click it in the hall, it steps out of the crowd onto a
## turntable in front of a printed poster of its element. Drag to turn it, the arrows (or A / D)
## take you to the next one, the row at the bottom shows the whole crew. Its file lies on the right.
## The hall behind sleeps meanwhile. (Dec 26) What you see is the creature itself, the same one that stood
## on its pad: when you let go of the table it runs out and comes back to the front.

const BACK := "shader_type canvas_item;
uniform sampler2D wear_t : repeat_enable, filter_linear;
uniform vec4 col_a : source_color = vec4(0.5, 0.3, 0.2, 1.0);
uniform vec4 col_b : source_color = vec4(0.9, 0.7, 0.4, 1.0);
uniform vec2 mid = vec2(410.0, 318.0);
uniform vec2 from = vec2(640.0, 360.0);
uniform float k = 1.0;             // the poster opens like an iris from where the creature stood
void fragment() {
	vec2 p = UV * vec2(1280.0, 720.0);
	vec2 d = p - mid; float r = length(d);
	vec3 ink = vec3(0.052, 0.046, 0.040);
	vec3 deep = mix(ink, col_a.rgb, 0.52);
	// broad rays, slowly turning; every second one is wider
	float a = atan(d.y, d.x) / 6.28318 * 22.0 + TIME * 0.035;
	float w = r * 6.28318 / 22.0;
	float aa = fwidth(p.x) * 0.9;
	float e1 = (0.5 - abs(fract(a) - 0.5) - 0.16) * w;
	float ray = smoothstep(-aa, aa, e1);
	vec3 c = mix(deep * 0.62, deep * 1.08, ray);
	c *= mix(1.12, 0.40, smoothstep(180.0, 900.0, r));
	// the disc: a printed sun in the element's colour, with coarse dots getting smaller upwards
	float R = 262.0;
	vec3 sun = mix(col_a.rgb, col_b.rgb, 0.40 + 0.35 * smoothstep(260.0, -260.0, d.y));
	mat2 rt = mat2(vec2(0.82, 0.57), vec2(-0.57, 0.82));
	vec2 g = fract(rt * p / 9.0) - 0.5; float dots = smoothstep(0.05, -0.05, length(g) - 0.10 - 0.42 * smoothstep(-200.0, 260.0, d.y));
	sun = mix(sun, col_a.rgb * 0.62, dots * 0.75);
	c = mix(c, sun, smoothstep(aa, -aa, r - R));
	c = mix(c, ink, smoothstep(2.0 + aa, 2.0, abs(r - R - 13.0) - 5.0));
	c = mix(c, vec3(0.77, 0.27, 0.12), smoothstep(aa, -aa, abs(r - R - 32.0) - 9.0) * step(0.0, sin(a * 3.14159 * 2.0) + 0.86));
	// two slanting bars, like on the old book covers
	float s1 = dot(p - vec2(0.0, 640.0), normalize(vec2(0.30, 1.0)));
	c = mix(c, vec3(0.62, 0.17, 0.10), smoothstep(aa, -aa, abs(s1) - 26.0) * 0.92);
	c = mix(c, vec3(0.80, 0.73, 0.58), smoothstep(aa, -aa, abs(s1 - 40.0) - 3.5) * 0.9);
	// print and wear
	vec3 t = texture(wear_t, p / 460.0).rgb; vec3 t2 = texture(wear_t, p.yx / 180.0 + 0.3).rgb;
	c = mix(c, c * 1.5 + 0.03, smoothstep(0.82, 0.95, t.g * 0.55 + t2.g * 0.45) * 0.55);
	c *= 0.88 + 0.16 * t.r; c *= 0.97 + 0.05 * smoothstep(0.30, 0.42, length(fract(p / 3.4) - 0.5));
	// the right side is darker: the file lies there
	c *= mix(1.0, 0.34, smoothstep(690.0, 900.0, p.x));
	float open = smoothstep(0.0, 26.0, k * 1500.0 - length(p - from));
	float rim = smoothstep(60.0, 0.0, abs(k * 1500.0 - length(p - from))) * step(k, 0.99);
	COLOR = vec4(c + vec3(1.0, 0.75, 0.45) * rim * 0.5, open);
}
"
const YAW := -0.42                   # how the turntable stands
## what the poster says behind each creature
const CALLS := {"pebble": ["КАМНЕРОГ", "MAKES DO WITH ANYTHING"], "glacia": ["ЛЕДОБИВЕНЬ", "ARMOUR GROWS IN THE COLD"], "mycelia": ["ГРИБНИК", "WHO EATS ME, LEARNS"],
	"aquora": ["ПРИЛИВ", "EVERY WOUND CLOSES"], "verdis": ["ХОДУЛЬНИК", "YOU DID NOT SEE IT"], "ferrum": ["УГЛЕКЛЫК", "THROUGH ANY WALL"],
	"voltara": ["ГРОЗОВИК", "DO NOT TOUCH"], "solara": ["СОЛНЦЕЛЕВ", "KEEPS THE NOON"], "sun": ["СОЛНЦЕ", "BURNS"]}

var hall: ArmyScreen
var u: Dictionary
var t := 0.0
var open_t := 0.0
var closing := false
var back: ColorRect
var words: Control
var vp: SubViewport
var pic: TextureRect
var cam: Camera3D
var rim: DirectionalLight3D
var turn: Node3D                     # the turntable with the creature on it
var model: Node3D = null
var rig: Node3D
var set3: Dictionary = {}            # turntable, lights, camera
var time := 0.0
var own := false                     # it was built here, it is not the hall's
var pop := 0.0
var home := Transform3D.IDENTITY     # where it stood on its pad
var yaw := -0.42
var spin := 0.0
var drag := false
var drop := 0.0                      # it lands on the table
var file: Control = null
var row: Control
var hover := -1
var fit := 1.0
static var _table: ArrayMesh


static func open(h: ArmyScreen, unit: Dictionary, from: Vector2) -> CrewStage:
	var s := CrewStage.new()
	s.hall = h
	s.u = unit
	s.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.add_child(s)
	(s.back.material as ShaderMaterial).set_shader_parameter("from", from)
	return s


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	back = ColorRect.new()
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = ShaderStore.of(BACK)
	m.set_shader_parameter("wear_t", load("res://art/ui/wear.png"))
	m.set_shader_parameter("k", 0.0)
	back.material = m
	add_child(back)
	words = Control.new()
	words.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.draw.connect(_draw_words)
	add_child(words)
	pic = TextureRect.new()
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_SCALE
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.position = Vector2(0, 40)
	pic.size = Vector2(820, 680)
	add_child(pic)
	row = Control.new()
	row.position = Vector2(0, 646)
	row.size = Vector2(800, 74)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.draw.connect(_draw_row)
	row.gui_input.connect(_row_input)
	row.mouse_exited.connect(func() -> void: hover = -1)
	add_child(row)
	for d2: int in [-1, 1]:
		var b := UI.button("‹" if d2 < 0 else "›", UI.GOLD, Vector2(48, 76), 30)
		b.position = Vector2(22 if d2 < 0 else 744, 300)
		b.pressed.connect(step.bind(d2))
		add_child(b)
	Snd.ui("hall_lamp", 0.8)
	_take()


## The set the creatures are shown on: turntable, camera, lights (`px` = size of the picture)
static func studio(px: Vector2i) -> Dictionary:
	var v := SubViewport.new()
	v.world_3d = World3D.new()
	v.transparent_bg = true
	v.msaa_3d = Viewport.MSAA_4X
	v.size = px
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0, 0, 0, 0)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#9d9488")
	e.ambient_light_energy = 0.85
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = e
	v.add_child(we)
	var o := {"vp": v}
	var g := Node3D.new()
	v.add_child(g)
	o["rig"] = g
	for l: Array in [["key", Vector3(-0.55, -0.62, -0.56), Color("#fff0d8"), 1.45, true], ["fill", Vector3(0.75, -0.15, -0.60), Color("#cfd8d6"), 0.55, false], ["rim", Vector3(0.35, -0.42, 0.84), Color.WHITE, 1.9, false]]:
		var d := DirectionalLight3D.new()
		d.basis = Basis.looking_at((l[1] as Vector3).normalized(), Vector3.UP)
		d.light_color = l[2]
		d.light_energy = l[3]
		d.shadow_enabled = l[4]
		d.layers = 3                     # (for a camera that sees only the table, too)
		d.directional_shadow_max_distance = 14.0
		g.add_child(d)
		o[l[0]] = d
	var c := Camera3D.new()
	c.fov = 26.0
	c.near = 0.1
	c.far = 40.0
	v.add_child(c)
	c.make_current()
	var at := Vector3(0.0, 1.12, 5.55)
	c.transform = Transform3D(Basis.looking_at(Vector3(0, 0.62, 0) - at, Vector3.UP), at)
	o["cam"] = c
	var tn := Node3D.new()
	v.add_child(tn)
	o["turn"] = tn
	var tb := MeshInstance3D.new()
	tb.mesh = _table_mesh()
	tb.layers = 2
	var tm := Suit.make_mat()
	tm.set_shader_parameter("indoor", 0.35)
	tb.material_override = tm
	tn.add_child(tb)
	o["table"] = tb
	return o


## The lights wander a little
static func sway(st: Dictionary, ph: float) -> void:
	(st["key"] as DirectionalLight3D).basis = Basis(Vector3.UP, 0.20 * sin(ph)) * Basis.looking_at(Vector3(-0.55, -0.62 - 0.05 * cos(ph), -0.56).normalized(), Vector3.UP)
	(st["key"] as DirectionalLight3D).light_energy = 1.45 * float(st.get("k", 1.0)) * (1.0 + 0.05 * sin(ph + 0.8))
	(st["rim"] as DirectionalLight3D).light_energy = 1.9 * float(st.get("k", 1.0)) * (1.0 + 0.20 * sin(ph * 2.0))


## Pale creatures stand in softer light, so that their fur keeps its drawing
const SOFT := {"solara": 0.80, "glacia": 0.88}


## The light from behind takes the colour of its element
static func colour(st: Dictionary, els: Array) -> void:
	var k := 0.0
	for e: String in els:
		k += float(SOFT.get(e, 1.0)) / els.size()
	st["k"] = k
	(st["rim"] as DirectionalLight3D).light_color = Color(Game.planet(Game.planet_index(str(els[els.size() - 1])))["accent"]).lerp(Color.WHITE, 0.25)


## Every creature fits onto the table, its feet on the enamel
static func place(m: Node3D) -> float:
	var box := CreatureStage.bounds(m)
	var reach := float(m.get_meta("reach", box.size.x * 0.5))
	var f := minf(1.62 / maxf(box.size.y, 0.2), 1.02 / maxf(reach, 0.2))
	m.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * f), Vector3(-box.get_center().x, -box.position.y, -box.get_center().z) * f)
	return f


## The turntable: an enamelled drum with a hazard ring, bolts and a groove
static func _table_mesh() -> ArrayMesh:
	if _table == null:
		var k := Suit.Kit.new()
		k.add(Suit.turned([Vector2(0.001, 0.0), Vector2(0.90, 0.0), Vector2(0.925, -0.012), Vector2(0.93, -0.03), Vector2(1.10, -0.035), Vector2(1.13, -0.05), Vector2(1.13, -0.20), Vector2(1.16, -0.22), Vector2(1.16, -0.30), Vector2(1.22, -0.33), Vector2(1.22, -0.44), Vector2(0.9, -0.46)], 72), Color("#98938a"), Suit.SHELL)
		k.add(Suit.turned([Vector2(0.72, 0.004), Vector2(0.80, 0.004), Vector2(0.80, 0.0)], 72), Retro.RED, Suit.SHELL)
		k.add(Suit.turned([Vector2(0.001, 0.005), Vector2(0.24, 0.005), Vector2(0.24, 0.0)], 48), Retro.RED, Suit.SHELL)
		for i in 28:
			var a := TAU * i / 28.0
			k.add(Suit.rbox(Vector3(0.062, 0.055, 0.012), 0.008, 1), Retro.ORANGE if i % 2 == 0 else Retro.BAKELITE, Suit.SHELL, Transform3D(Basis(Vector3.UP, -a + PI / 2.0), Vector3(cos(a) * 1.130, -0.125, sin(a) * 1.130)))
		for i in 12:
			var a2 := TAU * (i + 0.5) / 12.0
			k.add(Suit.ball(0.022, 8, 5), Suit.GOLD, Suit.METAL, Suit.at(Vector3(cos(a2) * 1.02, -0.030, sin(a2) * 1.02)))
		_table = k.mesh()
	return _table


func _size() -> void:
	var w := get_window()
	var kx := (float(w.size.x) / 1280.0) if w != null else 1.0
	var want := Vector2i(int(820.0 * kx), int(680.0 * kx))
	if vp != null and vp.size != want:
		vp.size = want


# ------------------------------------------------------------------ taking a creature out of the hall
func _take() -> void:
	var id := int(u["id"])
	if id == Game.new_unit_id:
		Game.new_unit_id = -1
	yaw = YAW - 0.9
	spin = 0.0
	drop = 0.0
	_model()
	(model as CreatureModel).play("special")
	var els: Array = u["species"]
	var a := Color(Game.planet(Game.planet_index(str(els[0])))["color"])
	var b := Color(Game.planet(Game.planet_index(str(els[els.size() - 1])))["accent"])
	(back.material as ShaderMaterial).set_shader_parameter("col_a", a)
	(back.material as ShaderMaterial).set_shader_parameter("col_b", b)
	_file()
	words.queue_redraw()
	row.queue_redraw()
	# (the next ones to the left and right wait behind the curtain)
	var l := _crew()
	for i in l.size():
		if int(l[i]["id"]) == id and l.size() > 1 and hall.actors.is_empty():
			CrewBank.wish([l[posmod(i + 1, l.size())], l[posmod(i - 1, l.size())]])


## Onto the turntable
func _model() -> void:
	if set3.is_empty():
		set3 = studio(Vector2i(16, 16))
		vp = set3["vp"]
		rig = set3["rig"]
		cam = set3["cam"]
		rim = set3["rim"]
		turn = set3["turn"]
		add_child(vp)
		_size()
		pic.texture = vp.get_texture()
	colour(set3, u["species"])
	model = hall.lend(int(u["id"]))
	own = model == null
	if own:
		model = CrewBank.take(u)
	else:
		home = model.transform
		model.get_parent().remove_child(model)
	turn.add_child(model)
	fit = place(model)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _give_back() -> void:
	if model != null and is_instance_valid(model):
		turn.remove_child(model)
		model.position = Vector3.ZERO
		if own:
			CrewBank.give(model)
		else:
			hall.take_back(int(u["id"]), model, home)
	model = null
	if vp != null:
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED


## The next one to the left or right
func step(d: int) -> void:
	var l := _crew()
	if l.size() < 2:
		return
	var i := 0
	for k in l.size():
		if int(l[k]["id"]) == int(u["id"]):
			i = k
	_go(l[posmod(i + d, l.size())])


func _go(next: Dictionary) -> void:
	if closing or int(next["id"]) == int(u["id"]):
		return
	Snd.ui("tab", 0.8)
	_give_back()
	u = next
	_take()


func _crew() -> Array:
	var l: Array = Game.units.duplicate()
	l.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["id"] < b["id"])
	return l


func close() -> void:
	if closing:
		return
	closing = true
	hall.wake(true)
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: (back.material as ShaderMaterial).set_shader_parameter("k", v), 1.0, 0.0, 0.38).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	for c: Control in [words, row, file, pic]:
		if c != null and is_instance_valid(c):
			tw.parallel().tween_property(c, "modulate:a", 0.0, 0.22)
	tw.tween_callback(queue_free)


func _exit_tree() -> void:
	_give_back()
	if is_instance_valid(hall):
		hall.wake(true)
		hall.stage = null
		hall.popup_open = false


# ------------------------------------------------------------------ every frame
func _process(delta: float) -> void:
	t += delta
	_size()
	if not closing:
		open_t = minf(1.0, open_t + delta / 0.55)
		(back.material as ShaderMaterial).set_shader_parameter("k", 1.0 - pow(1.0 - open_t, 2.2))
		if open_t >= 1.0:
			hall.wake(false)
	words.modulate.a = smoothstep(0.45, 1.0, open_t) if not closing else words.modulate.a
	time += delta
	pop = move_toward(pop, 0.0, delta / 0.55)
	if not drag:
		spin = lerpf(spin, 0.0, minf(1.0, delta * 2.5))
		yaw += spin * delta
		if absf(spin) < 0.8:
			# it comes back to the front, the shorter way round
			yaw = lerpf(yaw, YAW + roundf((yaw - YAW) / TAU) * TAU, 1.0 - exp(-delta * 3.5))
	if model != null:
		drop = minf(1.0, drop + delta / 0.42)
		turn.rotation.y = yaw
		# it hops onto the table; the table gives a little
		var fall := (1.0 - drop) * (1.0 - drop)
		turn.position.y = -0.035 * sin(smoothstep(0.62, 1.0, drop) * PI)
		model.position.y = -CreatureStage.bounds(model).position.y * fit + fall * 1.5
		sway(set3, TAU * time / 7.0)
		if pop > 0.0:
			(set3["rim"] as DirectionalLight3D).light_energy *= 1.0 + 1.6 * pop * pop
	if int(t * 20.0) != int((t - delta) * 20.0):
		row.queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		drag = mb.pressed and mb.position.x < 800.0
	elif mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
		close()
	var mm := event as InputEventMouseMotion
	if mm != null and drag:
		yaw += mm.relative.x * 0.011
		spin = clampf(mm.velocity.x * 0.004, -7.0, 7.0)


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or closing:
		return
	match k.physical_keycode:
		KEY_LEFT, KEY_A:
			step(-1)
		KEY_RIGHT, KEY_D:
			step(1)
		KEY_ESCAPE, KEY_BACKSPACE:
			close()
		_:
			return
	get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ the lettering of the poster
func _draw_words() -> void:
	var els: Array = u["species"]
	var call: Array = CALLS.get(str(els[0]), ["ГИБРИД", ""]) if els.size() == 1 else ["ГИБРИД", "TWO WORLDS, ONE HEART" if els.size() == 2 else "NOBODY HAS SEEN ONE BEFORE"]
	var f := UI.bold_font()
	var big := str(call[0])
	var sz := 150
	while f.get_string_size(big, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > 760.0:
		sz -= 6
	var w := f.get_string_size(big, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	words.draw_string(f, Vector2(410 - w * 0.5 + 4, 176 + sz * 0.36 + 4), big, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, Color(0.05, 0.04, 0.035, 0.55))
	words.draw_string(f, Vector2(410 - w * 0.5, 176 + sz * 0.36), big, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, Color(0.86, 0.79, 0.63, 0.96))
	words.draw_set_transform(Vector2(590, 463), -atan(0.30), Vector2.ONE)
	words.draw_string(UI.narrow_font(), Vector2(0, 7), str(call[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.90, 0.83, 0.67, 0.95))
	words.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ------------------------------------------------------------------ the whole crew in a row
func _row_at(i: int, n: int) -> Rect2:
	var w := minf(62.0, 700.0 / n)
	return Rect2(400.0 - n * w * 0.5 + i * w, 4, w - 4.0, 60)


func _draw_row() -> void:
	var l := _crew()
	for i in l.size():
		var r := _row_at(i, l.size())
		var on := int(l[i]["id"]) == int(u["id"])
		row.draw_rect(r, Color(0.07, 0.062, 0.054, 0.88 if not on else 0.96))
		row.draw_rect(Rect2(r.position + Vector2(0, r.size.y - 4), Vector2(r.size.x, 4)), UI.ORANGE if on else Color(UI.SOFT, 0.35 if i != hover else 0.8))
		Art.draw_unit(row, l[i], r.get_center() + Vector2(0, 6), minf(r.size.x * 0.42, 21.0), 0, t)


func _row_input(event: InputEvent) -> void:
	var l := _crew()
	var mm := event as InputEventMouse
	if mm == null:
		return
	hover = -1
	for i in l.size():
		if _row_at(i, l.size()).has_point(mm.position):
			hover = i
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and hover >= 0:
		row.accept_event()
		_go(l[hover])


# ------------------------------------------------------------------ its file
func _file() -> void:
	var had := file != null and is_instance_valid(file)
	if had:
		file.queue_free()
	var p := PanelContainer.new()
	UI.paper(p, func() -> Array: return [0, UI.INK_RED], 20.0)
	p.position = Vector2(826, 74)
	p.custom_minimum_size = Vector2(424, 618)
	p.size = Vector2(424, 618)
	add_child(p)
	file = p
	if not had:
		p.position.x = 1300.0
		p.create_tween().tween_property(p, "position:x", 826.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	p.add_child(vb)
	var head := HBoxContainer.new()
	vb.add_child(head)
	var cap := UI.caption("ЛИЧНОЕ ДЕЛО  ·  FILE No %04d" % (int(u["id"]) * 37 % 9000 + 211), UI.INK_SOFT)
	cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(cap)
	var x := UI.button("Back to the hall", UI.CYAN, Vector2(130, 32), 13)
	x.pressed.connect(close)
	head.add_child(x)
	var nm := UI.label(str(u["name"]), 32, UI.INK)
	nm.add_theme_font_override("font", UI.bold_font())
	vb.add_child(nm)
	vb.add_child(UI.label("%s   ·   %d element%s   ·   level %d" % [Game.species_name(u), Game.elements(u), "" if Game.elements(u) == 1 else "s", Game.level(u)], 16, UI.INK_RED))
	var els: Array = []
	for e: String in u["species"]:
		els.append(str(Game.planet(Game.planet_index(e))["name"]))
	var bonus := "" if els.size() < 2 else "   (health x%.1f, attack x%.1f)" % [Game.ELEMENT_HP[els.size() - 1], Game.ELEMENT_ATK[els.size() - 1]]
	vb.add_child(UI.wrap_label("From %s%s" % [" and ".join(els), bonus], 14, UI.INK_SOFT, 384))
	# four bars, measured against the best of the crew
	var st := ArenaSim.sheet(u)
	var best := {"hp": 1.0, "atk": 1.0, "far": 9.6, "speed": 3.8}
	for o: Dictionary in Game.units:
		var so := ArenaSim.sheet(o)
		best["hp"] = maxf(best["hp"], so["hp"])
		best["atk"] = maxf(best["atk"], so["atk"])
	var bars := Control.new()
	bars.custom_minimum_size = Vector2(384, 104)
	vb.add_child(bars)
	var lines := [["Health", "%d" % st["hp"], st["hp"] / best["hp"]], ["Attack", "%d every %.1f s" % [st["atk"], st["every"]], st["atk"] / best["atk"]],
		["Reach", "%.0f m" % st["far"], st["far"] / best["far"]], ["Speed", "%.1f m/s" % st["speed"], st["speed"] / best["speed"]]]
	bars.draw.connect(func() -> void:
		for i in 4:
			var y := 6.0 + i * 25.0
			bars.draw_string(UI.font(), Vector2(0, y + 13), str(lines[i][0]), HORIZONTAL_ALIGNMENT_LEFT, -1, UI.fs(14), UI.INK_SOFT)
			var r := Rect2(74, y + 3, 188, 10)
			bars.draw_rect(r, Color(0.35, 0.25, 0.15, 0.18))
			bars.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(float(lines[i][2]), 0.03, 1.0), 10)), [UI.INK_GREEN, UI.INK_RED, UI.INK_GOLD, Color("#4c6a74")][i])
			for q in 9:
				bars.draw_rect(Rect2(74 + (q + 1) * 18.8, y + 3, 1.2, 10), Color(0.90, 0.84, 0.70, 0.8))
			bars.draw_string(UI.font(), Vector2(274, y + 13), str(lines[i][1]), HORIZONTAL_ALIGNMENT_LEFT, -1, UI.fs(14), UI.INK))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(sc)
	var sl := VBoxContainer.new()
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.add_theme_constant_override("separation", 6)
	sc.add_child(sl)
	for s: String in u["strengths"]:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		hb.add_child(UI.strength_icon(s, 38.0))
		var tv := VBoxContainer.new()
		tv.add_theme_constant_override("separation", -2)
		tv.add_child(UI.label(str(Game.STRENGTHS[s]["name"]), 15, UI.INK))
		tv.add_child(UI.wrap_label(str(Game.STRENGTHS[s]["desc"]), 13, UI.INK_SOFT, 318))
		for q: Dictionary in Game.PLANETS:
			if str(q["strength"]) == s:
				tv.add_child(UI.wrap_label("In battle  ·  %s: %s" % [ArenaSim.POWER[str(q["id"])]["name"], ArenaSim.POWER[str(q["id"])]["desc"]], 13, UI.INK_RED, 318))
		hb.add_child(tv)
		sl.add_child(hb)
	if u.get("legend", false):
		sl.add_child(UI.label("Legend: +20 % health and attack", 14, UI.INK_GOLD))
	for tr: Variant in u.get("traits", []):
		sl.add_child(UI.wrap_label("Trait  ·  %s" % CatchTraits.label(str(tr)), 13, UI.INK_GREEN, 370))
	var lore := CreatureSpecies.lore_of(str(u["species"][0])) if (u["species"] as Array).size() == 1 else CreatureSpecies.describe(u).capitalize()
	sl.add_child(UI.wrap_label(lore, 13, UI.INK_SOFT, 370))
	# feeding
	var lv := Game.level(u)
	var fb := UI.feed_button(u, "", Vector2(384, 46), 16)
	var why := Game.can_feed(u)
	fb.text = "Feed  ·  %d shards" % Game.feed_price(u) if lv < 10 else "Highest level"
	fb.disabled = why != ""
	fb.tooltip_text = why if why != "" else "%d feedings make level %d" % [Game.FEEDS_PER_LEVEL, lv + 1]
	fb.pressed.connect(func() -> void:
		var was := Game.level(u)
		var was_tier := CreatureSprites.tier_of(u)
		if not Game.feed(u):
			return
		hall.refresh_header()
		pop = 1.0
		if model != null:
			(model as CreatureModel).play("special")
		if Game.level(u) != was and CreatureSprites.tier_of(u) != was_tier:
			_give_back()                    # (a new tier: better gear - the hall builds it anew)
			hall.relayout()
			_take()
		else:
			_file())
	vb.add_child(fb)
	var worn := Game.gear_of(u)
	var ab := UI.button("Armour  ·  %s" % (ArenaSim.GEAR[worn]["name"] if worn != "" else "none yet" if Game.gear.is_empty() else "none"), UI.CYAN, Vector2(384, 38), 14)
	ab.pressed.connect(func() -> void:
		var ar := Armoury.open(hall, u)
		ar.tree_exited.connect(func() -> void:
			if is_inside_tree() and is_instance_valid(vb):
				_file()))
	vb.add_child(ab)
	var low := HBoxContainer.new()
	vb.add_child(low)
	var br := UI.label("Breeding from level %d" % Game.BREED_MIN_LEVEL if lv < Game.BREED_MIN_LEVEL else "Ready for breeding", 13, UI.INK_SOFT if lv < Game.BREED_MIN_LEVEL else UI.INK_GREEN)
	br.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	low.add_child(br)
	var ws := Game.can_sell(u)
	var sell := UI.button("Let it go: +%d energy" % Game.SELL_ENERGY, UI.GOLD, Vector2(190, 36), 13)
	sell.disabled = ws != ""
	sell.tooltip_text = ws
	sell.pressed.connect(func() -> void:
		if not sell.has_meta("sure"):
			sell.set_meta("sure", true)
			sell.text = "Really? It leaves for good."
			UI.set_button_color(sell, UI.RED)
			return
		var gone := u
		var l := _crew()
		var i := 0
		for k in l.size():
			if int(l[k]["id"]) == int(gone["id"]):
				i = k
		_give_back()
		Game.sell_unit(gone)
		l.remove_at(i)
		hall.refresh_header()
		hall.relayout()
		u = l[mini(i, l.size() - 1)]
		_take())
	low.add_child(sell)
