class_name LoadingScreen
extends Control
## (Dec 24) While a planet is being built you fly there: you sit in your capsule and look around
## with the mouse. The planet you leave falls away, the stars drift by, the destination turns and
## grows until it fills the window; the instruments show how far everything is (the real loading
## progress as distance, flight plan and course). Then the air begins to glow - and you are there:
## the real landing follows from the same seat (Pilot).
## Behind: the painted sky and globe of Cosmos. In front: the real cockpit in its own small world.

var pl: Dictionary
var biome: Dictionary
var from_id := ""              # the planet you come from ("" = from the ship)
var k := 0.0                   # shown progress (follows `goal` smoothly)
var goal := 0.0
var step := ""
var t := 0.0
var tip_i := 0
var done := false
var sky: ColorRect
var globe: Control
var old_globe: Control
var streaks: Control
var vp: SubViewport
var cam: Camera3D
var ck: Cockpit
var sun: DirectionalLight3D
var env: Environment
var pic: TextureRect
var flash: ColorRect
var title: Label
var kind_l: Label
var tip: Label
var stars: Array = []
var snd: AudioStreamPlayer
var snd2: AudioStreamPlayer
# (Dec 24) with a film (Films): the view through the window was rendered in advance. You are flying
# from the first moment: while the planet is being built it comes closer (its first picture, OUTSIDE),
# when everything is ready the film goes on from there. You can look around all the time
var film := {}
var outside: ColorRect
var om: ShaderMaterial
var vid: VideoStreamPlayer
var ft := 0.0                    # s into the film
var flying := false              # the film runs
var far := 1.0                   # 1 far away .. 0 where the film begins
var calm := 0.0                  # 0 the ship drifts .. 1 it follows the film
var way := 0.0
var info_box: Control
var bar: Control
var step_l: Label
var skip_l: Label
var skip_tw: Tween = null
var skipped := false
var thud: AudioStreamPlayer
var film_col := Color("#ffb14a")
var away := false                # (Dec 25) the other way round: up through the clouds into space

const STEPS := ["Undocked from the ship", "Course to the planet", "Shape of the land", "Water and air", "Plants and stones", "Animals wake up", "Weather and light", "Landing place"]
const TIPS := [
	"1 is your hand: it catches animals, opens doors and crates and presses every button in the cockpit.",
	"Point the scanner at an animal (2). A new species fills a page of your field guide - and earns coins.",
	"Whistle with 4: your animals come galloping, even from behind the next hill.",
	"Big animals warn you before they charge. Step back slowly - or jump aside at the last moment.",
	"Sneak with Ctrl. Shy animals only run when they notice you.",
	"Aim ahead of a moving animal: the small ring shows where your orb will meet it.",
	"Throwing an orb from far away, at a runner or at a bird in the air earns extra coins.",
	"Every planet has its own two disasters - and its own way to survive them. Watch the sky and the ground.",
	"In the cockpit: the dial chooses where you fly, the red button takes you there.",
	"The wiper cleans the window. The horn scares every animal for a hundred metres. Use it wisely.",
	"3 gets you onto the back of any animal bigger than you. Space makes it jump.",
	"When Pip floats, you are weightless.",
	"Falling from high up hurts. Fruit and rest make you healthy again.",
	"Some animals only come out at night. Your lamp is on 5.",
	"If something on board stops working, hit it. If it still does not work, hit it on the other side.",
	"Kevin is a cactus. He gets water once a month. The note has been hanging there since last year.",
]


func setup(planet: Dictionary, b: Dictionary, coming_from := "") -> void:
	pl = planet
	biome = b
	from_id = coming_from
	tip_i = randi() % TIPS.size()
	film = Films.info(str(pl.get("id", "")))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(pl.get("id", "")))
	for i in 130:
		stars.append([Vector2.from_angle(rng.randf() * TAU), rng.randf(), rng.randf_range(0.5, 1.4)])


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	if not film.is_empty():
		_ready_film()
		return
	sky = Cosmos.sky(Vector2(0.80, 0.10), 1.1)
	add_child(sky)
	streaks = Control.new()
	streaks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	streaks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	streaks.draw.connect(_draw_streaks)
	add_child(streaks)
	if from_id != "":
		old_globe = Cosmos.globe(from_id, 300.0, Vector3(0.7, -0.45, 0.45))
		add_child(old_globe)
	globe = Cosmos.globe(str(pl["id"]), 300.0, Vector3(0.70, -0.42, 0.50))
	add_child(globe)
	for g: Control in [globe, old_globe]:
		if g != null:
			Cosmos.set_param(g, "film", 1.0)
	flash = ColorRect.new()
	flash.color = Color(1.0, 0.62, 0.3, 0.0)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(flash)
	_cockpit()
	title = UI.label(str(pl.get("name", "?")), 54, UI.TEXT)
	title.add_theme_font_override("font", UI.bold_font())
	title.position = Vector2(0, 26)
	title.size = Vector2(1280, 70)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(title)
	kind_l = UI.label("%s   ·   %s   ·   gravity %.1f" % [str(pl.get("kind", "")), str(biome.get("temp", "")), float(biome.get("gravity", 9.8))], 17, UI.SOFT)
	kind_l.position = Vector2(0, 92)
	kind_l.size = Vector2(1280, 28)
	kind_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(kind_l)
	for l: Label in [title, kind_l]:
		_outline(l)
	tip = UI.label(str(TIPS[tip_i]), 17, UI.TEXT)
	tip.position = Vector2(190, 676)
	tip.size = Vector2(900, 30)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(tip)
	_outline(tip)
	snd = _loop("cabin", -14.0)
	snd2 = _loop("space", -12.0)


## The real cockpit in a small world of its own, in front of whatever is behind it
func _cockpit() -> void:
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_2X
	vp.size = _px()
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var o := set_up(vp)
	env = o["env"]
	sun = o["sun"]
	ck = o["ck"]
	cam = o["cam"]
	ck.hud.show_planet(str(pl["id"]))
	pic = TextureRect.new()
	pic.texture = vp.get_texture()
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_SCALE
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(pic)


## The cabin with its light and the camera in the seat
static func set_up(to: SubViewport) -> Dictionary:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#9a9c9c")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	Retro.grade(env)
	var we := WorldEnvironment.new()
	we.environment = env
	to.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("#ffe6c0")
	sun.light_energy = 1.9
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 6.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.basis = Basis.looking_at(-Vector3(0.62, 0.62, -0.75).normalized(), Vector3.UP)
	to.add_child(sun)
	var ck := Cockpit.take()
	to.add_child(ck)
	ck.g_vec = Vector3.ZERO
	ck.pip_p = Vector3(0.02, -0.03, 0.05)
	ck.power = 0.9
	ck.look = Vector2(0.0, -0.05)
	var cam := Camera3D.new()
	cam.fov = ExploreScreen.FP_FOV
	cam.near = 0.04
	cam.far = 60.0
	to.add_child(cam)
	cam.make_current()
	return {"env": env, "sun": sun, "ck": ck, "cam": cam}


func _outline(l: Label) -> void:
	l.add_theme_color_override("font_outline_color", Color(0.021, 0.019, 0.017, 0.85))
	l.add_theme_constant_override("outline_size", 8)


func _loop(f: String, db: float) -> AudioStreamPlayer:
	var a := AudioStreamPlayer.new()
	var s := Snd.loop(f)
	a.stream = s
	a.volume_db = db
	add_child(a)
	a.play()
	return a


## The size of this picture in real pixels (16 : 9 like everything else, also on a 16 : 10 screen)
func _px() -> Vector2i:
	var w := get_window()
	if w == null:
		return Vector2i(1280, 720)
	var f := minf(w.size.x / 1280.0, w.size.y / 720.0)
	return Vector2i(int(1280.0 * f), int(720.0 * f))


func set_progress(value: float, text: String) -> void:
	goal = maxf(goal, clampf(value, 0.0, 1.0))
	if not text.is_empty():
		step = text


# ================================================================== the film
## Lays the film (160 x 74 degrees round the seat) out behind the window, whichever way you look
## and puts the live cockpit in front of it (one layer, so that everything can fade out together)
const OUTSIDE := "shader_type canvas_item;
uniform sampler2D film : filter_linear, repeat_disable;
uniform sampler2D cabin : filter_linear, repeat_disable;
uniform mat3 rot = mat3(1.0);
uniform vec2 span = vec2(1.27, 0.795);
uniform vec3 lim = vec3(1.396, -0.244, 1.047);
uniform float zoom = 1.0;          // below 1: the planet is still further away
uniform vec3 sway = vec3(0.0);     // the ship drifts a little: sideways, up, roll
uniform float dust = 0.0;          // specks that pass the window
uniform float way = 0.0;           // how far you have flown
uniform float dim = 1.0;           // (deep in the clouds it is darker)
float h1(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	vec3 d = normalize(rot * vec3(q.x * span.x, -q.y * span.y, -1.0));
	// (the planet lies at the lower edge of the film, straight ahead: everything grows from there)
	vec2 a = vec2(atan(d.x, -d.z), asin(clamp(d.y, -1.0, 1.0)) - lim.y);
	float cr = cos(sway.z); float sr = sin(sway.z);
	a = vec2(a.x * cr - a.y * sr, a.x * sr + a.y * cr) / zoom + sway.xy;
	float x = a.x / lim.x;
	x = abs(x) > 1.0 ? sign(x) * (2.0 - abs(x)) : x;          // (beyond the film: mirrored)
	float y = (lim.z - lim.y - a.y) / (lim.z - lim.y);
	vec4 c = textureLod(cabin, UV, 0.0);
	vec3 o = textureLod(film, vec2(clamp(x, -1.0, 1.0) * 0.4995 + 0.5, clamp(y, 0.001, 0.999)), 0.0).rgb;
	if (dust > 0.0) {
		float r = length(a);
		for (int i = 0; i < 2; i++) {
			vec2 g = vec2(atan(a.y, a.x) / 6.28318 * (34.0 + float(i) * 23.0), log(max(r, 0.02)) * (4.0 + float(i)) - way * (1.0 + float(i) * 0.45));
			vec2 id = floor(g); vec2 f = fract(g) - 0.5;
			float h = h1(id + float(i) * 57.0);
			if (h > 0.80) {
				vec2 at = (vec2(h1(id + 3.1), h1(id + 7.7)) - 0.5) * 0.6;
				vec2 e = (f - at) * vec2(6.28318 / (34.0 + float(i) * 23.0), 1.0 / (4.0 + float(i))) * r;
				o += vec3(0.85, 0.90, 1.0) * smoothstep(0.0034, 0.0006, length(e * vec2(1.0, 0.30))) * smoothstep(0.12, 0.7, r) * dust * (0.35 + h * 0.5);
			}
		}
	}
	COLOR = vec4(o * dim * (1.0 - c.a) + c.rgb, 1.0);
}"


func _ready_film() -> void:
	var id := str(pl["id"])
	film_col = Color(pl.get("accent", "#ffb14a"))
	outside = ColorRect.new()
	outside.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	om = ShaderMaterial.new()
	om.shader = ShaderStore.of(OUTSIDE)
	om.set_shader_parameter("film", load("res://art/film/%s.webp" % id))
	om.set_shader_parameter("lim", Vector3(deg_to_rad(Films.YAW), deg_to_rad(Films.DOWN), deg_to_rad(Films.UP)))
	outside.material = om
	add_child(outside)
	vid = VideoStreamPlayer.new()
	vid.stream = load("res://art/film/%s%s.ogv" % [id, "_away" if away else ""])
	vid.size = Vector2(16, 9)
	vid.expand = true
	vid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vid.modulate.a = 0.0
	add_child(vid)
	_cockpit()
	pic.visible = false
	om.set_shader_parameter("cabin", vp.get_texture())
	env.tonemap_exposure = 1.15        # (the light of the planets: SphereWorld)
	env.tonemap_white = 3.2
	ck.power = 1.0
	ck.look = Vector2(0.0, 0.0)
	ck.sit = 0.0
	_film_state(0.0)
	info_box = Control.new()
	info_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(info_box)
	title = UI.label(str(pl.get("name", "?")), 58, UI.TEXT)
	title.add_theme_font_override("font", UI.bold_font())
	title.position = Vector2(0, 92)
	title.size = Vector2(1280, 70)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info_box.add_child(title)
	kind_l = UI.label("%s   ·   %s   ·   gravity %.1f" % [str(pl.get("kind", "")), str(biome.get("temp", "")), float(biome.get("gravity", 9.8))], 18, UI.SOFT.lerp(Color.WHITE, 0.4))
	kind_l.position = Vector2(0, 160)
	kind_l.size = Vector2(1280, 28)
	kind_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info_box.add_child(kind_l)
	bar = Control.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bar.draw.connect(_draw_bar)
	info_box.add_child(bar)
	step_l = UI.label("", 15, UI.TEXT)
	step_l.position = Vector2(0, 626)
	step_l.size = Vector2(1280, 24)
	step_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info_box.add_child(step_l)
	tip = UI.label(str(TIPS[tip_i]), 17, UI.TEXT)
	tip.position = Vector2(140, 676)
	tip.size = Vector2(1000, 30)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info_box.add_child(tip)
	skip_l = UI.label("Space: skip the flight", 14, UI.SOFT)
	skip_l.position = Vector2(900, 670)
	skip_l.size = Vector2(350, 22)
	skip_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	skip_l.modulate.a = 0.8
	add_child(skip_l)
	for l: Label in [title, kind_l, step_l, tip, skip_l]:
		_outline(l)
	snd = _loop("cabin", -14.0)
	snd2 = _loop("rocket", -60.0)
	thud = AudioStreamPlayer.new()
	thud.stream = Snd.takes("touchdown")[0]
	add_child(thud)


## The flight path to the planet: a fine line, a small ship on it, a mark for every part of the work
func _draw_bar() -> void:
	# (a shadow over the desk, so that the words can be read)
	var dark := PackedColorArray([Color(0.02, 0.018, 0.016, 0.0), Color(0.02, 0.018, 0.016, 0.0), Color(0.02, 0.018, 0.016, 0.90), Color(0.02, 0.018, 0.016, 0.90)])
	bar.draw_polygon(PackedVector2Array([Vector2(0, 540), Vector2(1280, 540), Vector2(1280, 640), Vector2(0, 640)]), dark)
	bar.draw_rect(Rect2(0, 640, 1280, 80), dark[2])
	var a := Vector2(400, 660)
	var b := Vector2(880, 660)
	bar.draw_line(a, b, Color(1, 1, 1, 0.22), 2.0, true)
	var p := a.lerp(b, k)
	bar.draw_line(a, p, Color(film_col, 0.95), 3.0, true)
	for i in STEPS.size():
		var q := a.lerp(b, float(i) / (STEPS.size() - 1))
		var on := q.x <= p.x + 1.0
		bar.draw_circle(q, 4.0 if on else 3.0, film_col if on else Color(0.75, 0.8, 0.9, 0.55), true, -1.0, true)
	bar.draw_circle(b, 9.0, Color(0, 0, 0, 0.35), true, -1.0, true)
	bar.draw_arc(b, 9.0, 0, TAU, 32, Color(1, 1, 1, 0.8), 1.6, true)
	bar.draw_colored_polygon(PackedVector2Array([p + Vector2(12, 0), p + Vector2(-7, -7), p + Vector2(-3, 0), p + Vector2(-7, 7)]), Color.WHITE)


func _process_film(delta: float) -> void:
	if int(t / 7.0) != int((t - delta) / 7.0):
		tip_i = (tip_i + 1) % TIPS.size()
		tip.text = str(TIPS[tip_i])
	tip.modulate.a = minf(1.0, minf(fmod(t, 7.0), 7.0 - fmod(t, 7.0)) * 2.5)
	step_l.text = "%s   %d %%" % [step, int(k * 100.0)]
	bar.queue_redraw()
	if vp.size != _px():
		vp.size = _px()
	# (Dec 24, evening) you are on your way while the planet is being built: it comes closer, slower and
	# slower the longer it takes; when everything is ready the film takes over from exactly here
	if away:
		far = 0.0
		calm = 1.0
	elif not flying:
		_film_state(0.0)
		ck.hud.d["msg"] = "On our way to %s." % str(pl["name"]) if t < 5.0 else "Slowing down for %s." % str(pl["name"])
	far = move_toward(far, 0.0, delta * far / 1.0) if flying else exp(-t / 8.0)
	if flying and far < 0.004:
		far = 0.0
	var ease_in := smoothstep(0.0, 1.5, t)
	way += delta * (0.55 + 0.9 * far)
	om.set_shader_parameter("zoom", 1.0 - 0.24 * far + drift * (0.10 + 0.08 * sin(t * 0.8)))
	om.set_shader_parameter("way", way)
	calm = move_toward(calm, 1.0 if flying else 0.0, delta / 1.6)
	var live := (1.0 - smoothstep(0.0, 1.0, calm)) * ease_in
	om.set_shader_parameter("dust", live)
	om.set_shader_parameter("sway", Vector3(sin(t * 0.31) * 0.026, sin(t * 0.23 + 0.6) * 0.010 - 0.006, sin(t * 0.19 + 1.0) * 0.022) * live + Vector3(sin(t * 0.55) * 0.30, sin(t * 0.43 + 1.0) * 0.07, sin(t * 0.37) * 0.05) * drift * (0.08 if str(pl["id"]) == "pebble" else 1.0))
	om.set_shader_parameter("dim", 1.0 - 0.45 * drift)
	cam.global_transform = ck.eye()
	om.set_shader_parameter("rot", cam.global_basis)
	var w := tan(deg_to_rad(cam.fov) * 0.5)
	om.set_shader_parameter("span", Vector2(w * vp.size.x / maxf(vp.size.y, 1.0), w))


## Everything in the cabin follows the film: light, shaking, the glow of the air, the instruments
func _film_state(p: float) -> void:
	var s := Films.state(p, float(film.get("radius", 60.0)))
	var h: float = s["h"]
	if drift > 0.0:
		s["heat"] = float(s["heat"]) * (1.0 - drift)
	# the sun as seen from the leaning cabin
	var l: Vector3 = (Basis(Vector3.RIGHT, float(s["tilt"])) * Basis(Vector3.BACK, float(s["roll"]))).inverse() * (film["sun"] as Vector3)
	sun.basis = Basis.looking_at(-l, Vector3.UP if absf(l.y) < 0.98 else Vector3.RIGHT)
	sun.light_color = film["sun_c"]
	sun.light_energy = film["sun_e"]
	env.ambient_light_color = film["amb_c"]
	env.ambient_light_energy = film["amb_e"]
	ck.outside(l, film["sun_c"], float(film["day"]), 0.0, 0.0, Color(0.5, 0.45, 0.4, 0.05), s["heat"])
	ck.thr = lerpf(ck.thr, s["thr"], 0.08)
	ck.shake = float(s["heat"]) * 1.7 + ck.thr * 0.55 if p < Films.T else move_toward(ck.shake, 0.0, 0.12)
	var fall := smoothstep(0.05, 0.3, float(s["s"]))
	ck.g_vec = (Vector3.DOWN * (1.0 + 0.4 * ck.thr) + Vector3(float(s["roll"]) * 2.0, 0, 0)) * fall + Vector3(sin(p) * 0.05, 0.06 * (1.0 - fall), 0)
	if p >= Films.T:
		ck.g_vec = Vector3.DOWN
	if p >= Films.T:
		return                     # (on the ground they show the state of your capsule: play_film)
	var d := ck.hud.d
	var talk := ""
	for q: Array in [[0.4, "Falling. Everything is normal."], [2.5, "It gets a little warm now."],
			[4.3, "No air, no wings. Only the engine." if str(pl["id"]) == "pebble" else "Clouds. I see nothing. Do you?"],
			[5.7, "There it is! Engine on."], [8.6, "Legs out. Kevin, hold on tight."]]:
		if p >= float(q[0]):
			talk = str(q[1])
	d["msg"] = talk
	d["msg_hot"] = false
	d["phase"] = "descent"
	d["planet"] = str(pl["name"])
	d["clock"] = "%02d:%02d" % [int(p) / 60, int(p) % 60]
	d["alt"] = h
	d["speed"] = s["spd"]
	d["pitch"] = s["tilt"]
	d["roll"] = s["roll"]
	d["thr"] = ck.thr
	d["sky_c"] = Color(pl.get("color", "#2a78b8")).lerp(Color("#6fb8e8"), 0.35)
	d["gnd_c"] = Color(pl.get("color", "#5a4630")).darkened(0.35)
	d["dest_name"] = str(pl["name"])
	d["dest_kind"] = str(pl.get("kind", ""))
	d["dest_note"] = str(pl.get("desc", ""))
	d["dest_nr"] = "%02d" % (Game.planet_index(str(pl["id"])) + 1)


## (Dec 25, evening) The film does not wait for the planet any more: it starts as soon as the rest of the
## planet can be built while you are falling (`ExploreScreen._film_early`). Until then the work is done in
## small pieces between its pictures. If something is still missing when the window is full of cloud, you
## stay in the cloud for a moment - and what cannot be done in pieces (the first real picture of the
## planet) always happens there.
const HOLD := 4.7                     # s: nothing but cloud in the window
var began := false                    # the film runs
var here := false                     # the planet is ready
var over := false
var drift := 0.0                      # 0..1: waiting in the cloud
var held := 0.0                       # so long (s)


func begin(es: ExploreScreen) -> void:
	if began:
		return
	began = true
	_fly(es)


## The planet is ready (its first picture has been drawn)
func play_film(es: ExploreScreen) -> void:
	begin(es)
	goal = 1.0
	k = 1.0
	es.pilot._hud()
	es.world.phase = float(film["phase"])
	es.process_mode = Node.PROCESS_MODE_DISABLED
	get_viewport().disable_3d = true
	es.near_awake(true)
	here = true
	# (Dec 27: from now on you could be down already)
	if not skipped and not away:
		if skip_tw != null:
			skip_tw.kill()
		skip_l.text = "Space: land now"
		skip_tw = create_tween()
		skip_tw.tween_property(skip_l, "modulate:a", 0.85, 0.5)
	while not over:
		await get_tree().process_frame
		if not is_inside_tree():
			return


## The live world behind the film rests (its 3D is not drawn, nothing is computed); shortly before the end
## it wakes up and fades in, from the same seat with the same view
func _fly(es: ExploreScreen) -> void:
	var tw := create_tween()
	skip_tw = tw
	tw.tween_property(info_box, "modulate:a", 0.0, 0.5)
	tw.tween_property(skip_l, "modulate:a", 0.8, 0.5)
	tw.tween_interval(3.0)
	tw.tween_property(skip_l, "modulate:a", 0.0, 1.0)
	var root := get_viewport()
	var back: Control = es.main.get("back_b")
	if back != null:
		create_tween().tween_property(back, "modulate:a", 0.0, 0.5)
	process_mode = Node.PROCESS_MODE_ALWAYS
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	ck.process_mode = Node.PROCESS_MODE_INHERIT
	flying = true
	vid.play()
	var blips: Array = []
	var shown := false
	var hit := false
	var last := Time.get_ticks_usec()
	var end := Films.T + Films.TAIL - 0.55
	var slow := 16.7
	var seen := PackedFloat32Array()
	var rushed := PackedFloat32Array()    # (the pictures while there was still work to do)
	ft = 0.0
	# (while there is work: an even thirty pictures per second, as many as the film has - and all the
	# time in between for the planet)
	var piece := 14000.0
	Engine.max_fps = 30
	while (not skipped or not here) and ft < end:
		await get_tree().process_frame
		if not is_inside_tree():
			root.disable_3d = false
			return
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		var busy := not here or es.near_busy()
		if busy:
			rushed.append(ms)
			piece = maxf(5000.0, piece * 0.82) if ms > 36.5 else minf(20000.0, piece * 1.05)
			if not here:
				if is_instance_valid(es.world):
					es.world.slice_us = SphereWorld.LOAD_SLICE if drift > 0.5 else int(piece)
			else:
				var part := minf(piece, 15000.0) * (0.5 if ft < HOLD + 1.0 else 1.0)
				es.near_budget(int(part * 0.36))
				es.world._spawn_work(int(part * 0.3))
		else:
			seen.append(ms)
			if Engine.max_fps == 30:
				Engine.max_fps = es._cap_full()
				es.near_budget(0)
			# (a tired graphics chip: the cabin a little coarser instead of jerky)
			slow = lerpf(slow, minf(ms, 60.0), 0.05)
			if slow > 21.0 and vp.scaling_3d_scale > Gfx.low() and not Game.autotest:
				vp.scaling_3d_scale = maxf(Gfx.low(), vp.scaling_3d_scale - 0.1)
				slow = 16.7
		var dt := minf((now - last) / 1e6, 0.1)
		last = now
		# --- in the cloud until the planet is there
		var wait := not here and (ft >= HOLD or shown and vid.stream_position >= HOLD)
		if wait != vid.paused:
			vid.paused = wait
		if wait:
			held += dt
			ft = move_toward(ft, HOLD, dt)
			drift = move_toward(drift, 1.0, dt * 1.8)
		else:
			# (own clock, gently pulled to the film's: the cockpit moves evenly between two film pictures)
			ft += dt
			drift = move_toward(drift, 0.0, dt * 2.0)
			if vid.is_playing():
				ft = _follow_film(ft)
				if not shown and vid.stream_position > 0.04:
					shown = true
					om.set_shader_parameter("film", vid.get_video_texture())
		_film_state(ft)
		if drift > 0.0:
			sun.light_energy *= 1.0 - 0.5 * drift
			env.ambient_light_energy *= 1.0 - 0.3 * drift
			ck.shake = maxf(ck.shake, 0.30 * drift)
		if wait and held > 0.7:
			ck.hud.d["msg"] = "We wait for a free landing place." if str(pl["id"]) == "pebble" else "Thick clouds today. A moment ..."
		_film_sound(ft, Films.T)
		if here and blips.is_empty():
			blips = es.pilot.ck.hud.d.get("blips", [])
		if ft > 6.0 and ft < Films.T:
			# the scanner finds the animals round the landing place
			ck.hud.d["blips"] = blips.slice(0, int(blips.size() * smoothstep(6.0, 9.0, ft)))
			ck.hud.d["near"] = (ck.hud.d["blips"] as Array).size()
		if ft >= Films.T and not hit:
			hit = true
			thud.play()
			es.pilot.touched_down()
			es.pilot._hud()
			ck.hud.show_planet("")
			ck.hud.d = es.pilot.ck.hud.d.duplicate()
			ck.shake = 2.4
			ck.pip_v += Vector3(0.1, 0.55, -0.35)
	# (for the log: did it run smoothly on this computer?)
	var w0 := Time.get_ticks_msec()
	# (skipped, or a slow computer: the last plants now, with the film still in front of them)
	while es.near_busy() and Time.get_ticks_msec() - w0 < 3500:
		es.near_budget(7000)
		es.world._spawn_work(8000)
		await get_tree().process_frame
		if not is_inside_tree():
			root.disable_3d = false
			return
	rushed.sort()
	seen.sort()
	print("FILM %s %.1f s, %.1f s in the cloud, %.1f s for the last plants · while building %d pictures, middle %.1f ms, slowest twentieth over %.1f, worst %.1f · afterwards %d, middle %.1f ms, slowest twentieth over %.1f, worst %.1f · cabin %d x %d at %.2f" % [str(pl["id"]), ft, held, (Time.get_ticks_msec() - w0) / 1000.0,
		rushed.size(), _at(rushed, 0.5), _at(rushed, 0.95), _at(rushed, 1.0), seen.size(), _at(seen, 0.5), _at(seen, 0.95), _at(seen, 1.0), vp.size.x, vp.size.y, vp.scaling_3d_scale])
	Engine.max_fps = es._cap_full()
	es.near_budget(0)
	es.near_awake(false)
	root.disable_3d = false
	es.process_mode = Node.PROCESS_MODE_INHERIT
	if back != null:
		back.modulate.a = 1.0
	if not hit:
		thud.play()
		es.pilot.touched_down()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	es.pilot.ck.look = ck.look
	es.pilot.ck.sit = ck.sit
	es.pilot.sit_wait = 0.7
	es.pilot.ck.pip_p = ck.pip_p
	es.pilot.looked = true
	# (two live frames behind the film first, so that a slow first one is not seen)
	for i in 3:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	done = true
	over = true
	var tw2 := create_tween()
	tw2.tween_property(self, "modulate:a", 0.0, 0.45)
	for a: AudioStreamPlayer in [snd, snd2]:
		tw2.parallel().tween_property(a, "volume_db", -60.0, 0.4)
	tw2.tween_callback(_gone)


## (after a long picture the film is ahead: the cockpit catches up quickly)
func _follow_film(at: float) -> float:
	var off := vid.stream_position - at
	return at + (clampf(off * 0.10, -0.01, 0.01) if absf(off) < 0.2 else off * 0.4)


static func _at(sorted: PackedFloat32Array, part: float) -> float:
	return sorted[clampi(int(sorted.size() * part), 0, sorted.size() - 1)] if not sorted.is_empty() else 0.0


func _gone() -> void:
	Cockpit.give(ck)
	queue_free()


## Leaving: made ready while you count down (it stays hidden), shown when the clouds have closed in
static func departure(es: ExploreScreen) -> LoadingScreen:
	var s := LoadingScreen.new()
	s.away = true
	s.setup(es.pl, es.biome)
	if s.film.is_empty():
		s.free()
		return null
	es.add_child(s)
	s.info_box.visible = false
	s.skip_l.modulate.a = 0.0
	s.goal = 1.0
	s.k = 1.0
	s.modulate.a = 0.0
	s.vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	s.process_mode = Node.PROCESS_MODE_DISABLED
	return s


## Out of the clouds and up into space, from the same seat. Ends high above the planet.
func play_away(es: ExploreScreen) -> void:
	var root := get_viewport()
	process_mode = Node.PROCESS_MODE_ALWAYS
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	ck.process_mode = Node.PROCESS_MODE_INHERIT
	ck.look = es.pilot.ck.look
	es.pilot.ck.sit = 0.0
	ck.pip_p = es.pilot.ck.pip_p
	ck.thr = es.pilot.ck.thr
	ck.hud.d = es.pilot.ck.hud.d.duplicate()
	flying = true
	ft = 0.0
	# (the windows are full of cloud, like the ones of the capsule before, until the film runs)
	var fog: Color = Films.CLOUD.get(es.pid, Color.WHITE)
	var fog_k := 1.0
	ck.in_cloud(fog, 1.0)
	vid.play()
	create_tween().tween_property(self, "modulate:a", 1.0, 0.22)
	var last := Time.get_ticks_usec()
	var shown := false
	var asleep := false
	while not skipped and ft < Films.AWAY_T:
		await get_tree().process_frame
		if not is_inside_tree():
			root.disable_3d = false
			return
		var now := Time.get_ticks_usec()
		ft += minf((now - last) / 1e6, 0.05)
		last = now
		if vid.is_playing():
			ft = _follow_film(ft)
			if not shown and vid.stream_position > 0.03:
				shown = true
				om.set_shader_parameter("film", vid.get_video_texture())
		if fog_k > 0.0 and (shown or ft > 1.5):
			fog_k = maxf(0.0, fog_k - 0.07)
			ck.in_cloud(fog, smoothstep(0.0, 1.0, fog_k))
		if not asleep and ft > 0.3:
			# (the planet is not needed any more: it is not drawn and rests)
			asleep = true
			root.disable_3d = true
			es.world.process_mode = Node.PROCESS_MODE_DISABLED
		var p := maxf(0.0, Films.AWAY_FROM - ft)
		_film_state(p)
		var burn := 1.0 - smoothstep(2.6, 3.0, ft)
		ck.thr = lerpf(ck.thr, burn, 0.12)
		ck.shake = 1.2 * burn
		ck.g_vec = Vector3(0, -1.0, 0.75) * burn + Vector3(sin(t) * 0.05, 0.05, 0) * (1.0 - burn)
		var s := Films.state(p, float(film.get("radius", 60.0)))
		ck.outside((Basis(Vector3.RIGHT, float(s["tilt"])) * Basis(Vector3.BACK, float(s["roll"]))).inverse() * (film["sun"] as Vector3), film["sun_c"], float(film["day"]), 0.0, 0.0, Color(0.5, 0.45, 0.4, 0.05), 0.0)
		ck.hud.d["phase"] = "ascent"
		ck.hud.d["msg"] = "Through the clouds!" if ft < 1.2 else ("Engine off. You are floating - look at Pip!" if burn < 0.5 else "There it goes. Take a last look.")
		if burn < 0.5 and ck.pip_v.length() < 0.05:
			ck.pip_v += Vector3(0.12, 0.32, -0.15)
		snd2.volume_db = linear_to_db(clampf(0.75 * burn, 0.001, 1.0))
		snd2.pitch_scale = lerpf(0.8, 1.0, burn)


func _film_sound(p: float, td: float) -> void:
	# the air roars, then the engine brakes
	var air := smoothstep(td * 0.10, td * 0.26, p) * (1.0 - smoothstep(td * 0.36, td * 0.56, p))
	var burn := smoothstep(td * 0.40, td * 0.62, p) * (1.0 - smoothstep(td, td + 0.35, p))
	snd2.volume_db = linear_to_db(clampf(maxf(air * 0.55, burn * 0.75), 0.001, 1.0))
	snd2.pitch_scale = lerpf(0.72, 1.05, burn)


## The air glows, a last flash - then you see the real planet through the same window
func finish() -> void:
	if done or not film.is_empty():
		return
	goal = 1.0
	var t0 := Time.get_ticks_msec()
	while k < 0.985 and Time.get_ticks_msec() - t0 < 2500:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	done = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.55)
	for a: AudioStreamPlayer in [snd, snd2]:
		tw.parallel().tween_property(a, "volume_db", -60.0, 0.5)
	tw.tween_callback(queue_free)


func _input(event: InputEvent) -> void:
	if not film.is_empty():
		var key := event as InputEventKey
		var mb := event as InputEventMouseButton
		if not done and ((key and key.pressed and not key.echo and key.keycode in ([KEY_SPACE, KEY_ENTER, KEY_ESCAPE, KEY_1] if flying else [KEY_SPACE])) or (flying and mb and mb.pressed)):
			skipped = true
			skip_l.text = "" if here else "You land as soon as the planet is ready."
		var mv := event as InputEventMouseMotion
		if mv and not done:
			ck.turn(mv.relative)
			ck.look = ck.look.clamp(Vector2(-1.7, -1.0), Vector2(1.7, 0.9))
		# (the mouse still reaches the button back to the map while the planet is being built)
		if not done and (flying or key != null):
			get_viewport().set_input_as_handled()
		return
	var mm := event as InputEventMouseMotion
	if mm and not done:
		ck.turn(mm.relative)
		ck.look.x = clampf(ck.look.x, -1.7, 1.7)


func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	t += delta
	k = move_toward(k, goal, delta * 0.75)
	k = lerpf(k, goal, minf(1.0, delta * 2.0))
	if not film.is_empty():
		_process_film(delta)
		return
	if int(t / 7.0) != int((t - delta) / 7.0):
		tip_i = (tip_i + 1) % TIPS.size()
		tip.text = str(TIPS[tip_i])
	tip.modulate.a = minf(1.0, minf(fmod(t, 7.0), 7.0 - fmod(t, 7.0)) * 2.5)
	title.modulate.a = 1.0 - smoothstep(0.80, 0.95, k)
	kind_l.modulate.a = title.modulate.a
	if vp.size != _px():
		vp.size = _px()
	var h := smoothstep(0.86, 1.0, k)
	ck.shake = h * 1.7
	ck.thr = 0.25 + 0.5 * h
	ck.g_vec = Vector3(0, -1.0, 0.2) * h
	ck.outside(-(-sun.basis.z), sun.light_color, 1.0, 0.0, 0.0, Color(0.5, 0.45, 0.4, 0.05), h * 0.9)
	flash.color.a = smoothstep(0.90, 1.0, k) * 0.55
	_hud()
	cam.global_transform = ck.eye()
	_space()
	streaks.queue_redraw()


## Sky and globes stand still in space: they move over the picture when you turn your head
func _space() -> void:
	var sz := size if size.x > 10.0 else Vector2(1280, 720)
	var vs := Vector2(vp.size)
	var ratio := sz / vs
	var ahead := Vector3(0.10, 0.16, -1.0).normalized()
	var e := smoothstep(0.0, 1.0, k)
	var g := pow(e, 2.3)
	# the destination: a disc in the middle that ends up below you, bigger than the window
	var d := ahead.lerp(Vector3(0.0, -0.62, -1.0).normalized(), smoothstep(0.55, 1.0, k)).normalized()
	_put(globe, d, lerpf(26.0, 980.0, g) * sz.y / 720.0, ratio)
	if old_globe != null:
		var ko := clampf(k / 0.5, 0.0, 1.0)
		_put(old_globe, Vector3(-0.85, -0.35 - ko * 0.2, -0.75 + ko * 0.5).normalized(), lerpf(420.0, 40.0, ease(ko, 0.45)) * sz.y / 720.0, ratio)
		old_globe.modulate.a = 1.0 - smoothstep(0.75, 1.0, ko)
	var f := -cam.global_basis.z
	(sky.material as ShaderMaterial).set_shader_parameter("shift", Vector2(atan2(f.x, -f.z) * 0.62, -asin(clampf(f.y, -1.0, 1.0)) * 0.95 + k * 0.05))
	var sd := sun.basis.z
	if (cam.global_basis.inverse() * sd).z < -0.05:
		var p := cam.unproject_position(cam.global_position + sd * 10.0) / vs
		(sky.material as ShaderMaterial).set_shader_parameter("sun", p)
		(sky.material as ShaderMaterial).set_shader_parameter("glow", 1.4)
	else:
		(sky.material as ShaderMaterial).set_shader_parameter("glow", 0.0)


func _put(g: Control, d: Vector3, r: float, ratio: Vector2) -> void:
	var l := cam.global_basis.inverse() * d
	g.visible = l.z < -0.12
	if g.visible:
		g.position = cam.unproject_position(cam.global_position + d * 10.0) * ratio
		g.scale = Vector2.ONE * r / 300.0


func _draw_streaks() -> void:
	var sz := streaks.size
	var c := globe.position if globe.visible else sz * 0.5
	var sp := 0.10 + 0.9 * sin(clampf(k * 1.05, 0.0, 1.0) * PI)
	for s: Array in stars:
		var d := fposmod(float(s[1]) + t * 0.10 * float(s[2]) * (0.4 + sp), 1.0)
		var p := c + (s[0] as Vector2) * (d * d * 900.0 + 6.0) * sz.y / 720.0
		var a := smoothstep(0.02, 0.25, d) * (0.25 + 0.5 * sp)
		streaks.draw_line(p, p + (s[0] as Vector2) * (2.0 + 46.0 * sp * d), Color(0.82, 0.9, 1.0, a), 1.0 + d * 0.9, true)


func _hud() -> void:
	var d := ck.hud.d
	d["phase"] = "space"
	d["planet"] = str(pl["name"])
	d["clock"] = "%02d:%02d" % [int(t) / 60, int(t) % 60]
	d["progress"] = k
	d["steps"] = STEPS
	d["nr"] = "%d %%" % int(k * 100.0)
	d["msg"] = step
	d["sky_c"] = Color(biome.get("sky_horizon", Color("#9fd0ff")))
	d["gnd_c"] = Color(pl.get("color", "#5a7a9a"))
	d["dest_name"] = str(pl["name"])
	d["dest_kind"] = str(pl.get("kind", ""))
	d["dest_note"] = str(biome.get("temp", ""))
