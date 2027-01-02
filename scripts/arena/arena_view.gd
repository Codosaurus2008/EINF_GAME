class_name ArenaView
extends Control
## The battle you fight yourself, as you see and steer it. You run with W A S D or the arrows and hold Space
## or the left mouse button to attack: your creature aims by itself (ArenaAim). E or the right button sets
## its strength free, or its hypercharge once that is full. Q = steer another one, F = call the others.
## Who prefers to aim with the mouse can choose that in the Esc menu (Prefs.by_hand): then E or the right
## button held = aim the strength, let go = use it. The picture follows your creature.
## The rules are in ArenaSim; this page only tells it which keys are pressed and shows what happens.

signal over                          # the combat is decided and its end has been shown

const AT := Vector3.ZERO             # the middle of the arena
const PITCH := 57.0
const FAR := 19.0
const VEIL := "shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_never, shadows_disabled, unshaded;
uniform vec4 tint : source_color; uniform float torn = 0.0; uniform sampler3D noise3 : filter_linear, repeat_enable;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.6);
	float n = texture(noise3, lp * 0.35 + vec3(0.0, -TIME * 0.05, TIME * 0.03)).r;
	float hole = smoothstep(torn - 0.1, torn + 0.1, n);
	ALBEDO = mix(vec3(0.05, 0.02, 0.10), tint.rgb, 0.45 + f * 0.55);
	ALPHA = clamp(f * 1.15 + smoothstep(0.50, 0.64, n) * 0.45 + 0.08, 0.0, 0.92) * hole * (1.0 - step(0.99, torn));
}
"
const CLOUD := "shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled, unshaded, cull_disabled;
uniform vec4 tint : source_color; uniform float life = 1.0; uniform sampler3D noise3 : filter_linear, repeat_enable;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	float d = length(lp.xz);
	float a = atan(lp.z, lp.x) + TIME * 0.25 + lp.y * 2.0;
	float n = texture(noise3, vec3(cos(a) * d * 0.35, sin(a) * d * 0.35, TIME * 0.08 + lp.y)).r;
	float e = smoothstep(1.0, 0.72, d + (n - 0.5) * 0.5);
	ALBEDO = mix(tint.rgb * 0.35, tint.rgb, smoothstep(0.35, 0.65, n));
	ALPHA = e * (0.30 + 0.45 * n) * life;
}
"
const HYPER_COL := Color("#ffb52e")

var bs: BattleScreen
var sim: ArenaSim
var stage: ArenaStage
var actors: BattleActors
var bfx: BattleFX
var cam: Camera3D
var me := -1                         # the fighter you steer
var cam_at := Vector2.ZERO
var flying := {}                     # shot id -> [Shot, what carries it]
var veils := {}                      # fighter -> MeshInstance3D
var clouds: Array = []               # [zone, Node3D, materials]
var floats: Array = []               # numbers and words over the fighters
var shown_hp := {}
var gone := {}
var marker: MeshInstance3D
var halo := {}                       # fighter -> ring of a hypercharge
var end_t := 0.0
var fly_from := Transform3D.IDENTITY # where the camera was while you chose your team
var fly := 0.0                       # 0 = there, 1 = over your creature
var ready_t := 2.2                   # "Ready ..." - so long you can look around
var told_over := false
var eye := ArenaAim.new()            # whom your creature aims at
var ahead := Vector2.ZERO            # how far the picture looks ahead of it
var mouse_was := Vector2.ZERO
var mouse_t := 0.0                   # s the mouse still counts (it has just been moved)
var tap_t := 0.0                     # an attack was pressed just now and has not happened yet
var tap_mouse := false
var aiming := false                  # the strength is being aimed (by hand)
var fire_held := false
var call_t := 0.0
var q_was := false
var p_was := false
var f_was := false
var shake := 0.0
var t := 0.0
var news := ""
var news_t := 0.0
var news_c := Color.WHITE
var flash_t := 0.0                   # you have been hit
var hint := ""
var practice := false
var robot := false                   # (a test: everybody thinks for himself, also your creature)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	marker = _gold_ring(1.0)
	Prefs.setup()
	mouse_default_cursor_shape = Control.CURSOR_CROSS if Prefs.by_hand else Control.CURSOR_ARROW
	eye.sim = sim
	mouse_was = get_local_mouse_position()
	fly_from = cam.transform


func begin(lead: int) -> void:
	for f in sim.fighters:
		shown_hp[f.idx] = f.hp
		if f.veil != "":
			_veil(f)
	steer(lead)
	cam_at = _inside(sim.fighters[me].pos) if me >= 0 else Vector2.ZERO
	_snap_cam()


## From now on this creature does what you say; the one before thinks for itself again
func steer(idx: int) -> void:
	if me >= 0:
		sim.fighters[me].brain = _mind(sim.fighters[me])
	me = idx
	eye.target = -1
	sim.wanted = null
	if me < 0:
		return
	if not robot:
		sim.fighters[me].brain = null
	for f in sim.fighters:
		if f.team == 0 and f.brain != null:
			f.brain.leader = me
			f.brain.wish = -1


func _mind(f: ArenaSim.Fighter) -> ArenaBrain:
	var b := ArenaBrain.new()
	b.sim = sim
	b.f = f
	b.leader = me
	return b


func _next_one() -> int:
	for k in range(1, sim.fighters.size() + 1):
		var i := (maxi(me, 0) + k) % sim.fighters.size()
		if sim.fighters[i].alive and sim.fighters[i].team == 0:
			return i
	return -1


# ------------------------------------------------------------------ where things are
func w3(p: Vector2, h := 0.0) -> Vector3:
	return AT + Vector3(p.x, h, p.y)


func on_screen(w: Vector3) -> Vector2:
	return bs._proj(w)


## What the mouse points at, on the ground of the arena
func mouse_at() -> Vector2:
	var q := get_local_mouse_position() * Vector2(bs.vp.size) / Vector2(1280, 720)
	var o := cam.project_ray_origin(q)
	var d := cam.project_ray_normal(q)
	var y := AT.y + 0.45
	if d.y > -0.0001:
		return Vector2.ZERO
	var w := o + d * ((y - o.y) / d.y)
	return Vector2(w.x - AT.x, w.z - AT.z)


func _snap_cam() -> void:
	if cam == null:
		return
	var a := deg_to_rad(PITCH)
	var look := w3(cam_at, 0.4) + Vector3(0, 0, -1.7)      # (you see more of what is above you: they come from there)
	cam.position = look + Vector3(0, sin(a), cos(a)) * FAR
	cam.look_at(look, Vector3.UP)
	if fly < 1.0:
		cam.transform = fly_from.interpolate_with(cam.transform, smoothstep(0.0, 1.0, fly))
	# (rain and snow fall where you look)
	if bs != null and bs.weather_fx != null and is_instance_valid(bs.weather_fx):
		bs.weather_fx.global_position = Vector3(look.x, bs.weather_fx.global_position.y, look.z)


## (the picture does not show much beyond the edge)
func _inside(p: Vector2) -> Vector2:
	var hx := ArenaMap.W * ArenaMap.TILE * 0.5
	var hz := ArenaMap.H * ArenaMap.TILE * 0.5
	return Vector2(clampf(p.x, -hx + 9.5, hx - 9.5), clampf(p.y, -hz + 7.2, hz - 3.6))


func _follow(delta: float) -> void:
	if me >= 0:
		# (Jan 2: not towards the mouse any more. That moved the ground under the pointer, and the pointer
		# the ground again. It looks a little to where you run and to whom you fight)
		var f := sim.fighters[me]
		var far := f.vel.limit_length(4.0) * 0.30
		var o := eye.who()
		if o != null and not robot:
			far += (o.pos - f.pos).limit_length(9.0) * 0.20
		ahead = ahead.lerp(far, 1.0 - exp(-delta * 2.2))
		cam_at = cam_at.lerp(_inside(f.pos + ahead), 1.0 - exp(-delta * 8.0))
	fly = minf(1.0, fly + delta / 1.5)
	stage.set_prep(1.0 - fly)
	_snap_cam()
	if shake > 0.0:
		shake = maxf(0.0, shake - delta * 2.2)
		cam.h_offset = randf_range(-1, 1) * shake * 0.22
		cam.v_offset = randf_range(-1, 1) * shake * 0.22
	else:
		cam.h_offset = 0.0
		cam.v_offset = 0.0


# ------------------------------------------------------------------ every picture
func _process(delta: float) -> void:
	t += delta
	news_t = maxf(0.0, news_t - delta)
	flash_t = maxf(0.0, flash_t - delta)
	call_t = maxf(0.0, call_t - delta)
	if ready_t > 0.0:
		var was := ceili(ready_t)
		ready_t -= delta
		if ceili(ready_t) != was and ready_t > 0.0:
			Snd.ui("tab", 0.6)
		if ready_t <= 0.0:
			Snd.ui("round_go", 0.8)
	elif sim.winner == -1:
		_keys(delta)
		if me >= 0 and not robot:
			_teach(sim.fighters[me], delta)
		var left := minf(delta, 0.1)
		while left > 0.0001 and sim.winner == -1:
			var dt := minf(left, 0.0251)
			sim.step(dt)
			left -= dt
		_events()
	else:
		end_t += delta
		_events()
		if end_t > 1.5 and not told_over:
			told_over = true
			over.emit()
	_follow(delta)
	_bodies(delta)
	_shots(delta)
	_clouds_show(delta)
	stage.set_light(sim.light())
	for f: Dictionary in floats:
		f["life"] -= delta
	floats = floats.filter(func(f: Dictionary) -> bool: return float(f["life"]) > 0.0)
	queue_redraw()


func _keys(delta: float) -> void:
	if me < 0 or not sim.fighters[me].alive:
		var n := _next_one()
		if n >= 0 and n != me:
			if me >= 0:
				_say("You go on with %s" % sim.fighters[n].u["name"], UI.CYAN)
			steer(n)
		if me < 0 or not sim.fighters[me].alive:
			return
	var q := Input.is_physical_key_pressed(KEY_Q)
	if q and not q_was:
		var n2 := _next_one()
		if n2 >= 0 and n2 != me:
			Snd.ui("pick", 0.7)
			steer(n2)
	q_was = q
	var call_now := Input.is_physical_key_pressed(KEY_F)
	if call_now and not f_was and call_t <= 0.0:
		call_t = 5.0
		Snd.ui("trumpet", 0.5, 1.3)
		_say("To me!", UI.GOLD)
	f_was = call_now
	for o in sim.fighters:
		if o.team == 0 and o.brain != null:
			o.brain.near = call_t > 0.0
	if robot:
		return
	var f := sim.fighters[me]
	f.go = Vector2(Prefs.axis("left", "right"), Prefs.axis("forward", "back")).limit_length(1.0)
	if f.go == Vector2.ZERO:
		f.go = Vector2(float(Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_LEFT)),
			float(Input.is_physical_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_UP))).limit_length(1.0)
	var mouse := get_local_mouse_position()
	mouse_t = maxf(0.0, mouse_t - delta)
	if mouse.distance_to(mouse_was) > 3.0:
		mouse_was = mouse
		mouse_t = 1.2
	var shape := Control.CURSOR_CROSS if Prefs.by_hand else Control.CURSOR_ARROW
	if mouse_default_cursor_shape != shape:
		mouse_default_cursor_shape = shape
	var left := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var special := Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Prefs.held("power")
	if left and not fire_held and mouse.distance_to(_power_at()) < 62.0:
		special = true                   # (clicked on the round thing below itself)
		left = false
	var press := left or Prefs.held("attack")
	if Prefs.by_hand:
		_by_hand(f, press, special)
	else:
		_by_itself(f, press, left, special, delta)
	fire_held = press
	p_was = special


## It aims for you: whom it can hit best. Held: it attacks whenever that hits somebody. Pressed with nobody
## near: once to where it looks (or where you clicked)
func _by_itself(f: ArenaSim.Fighter, press: bool, left: bool, special: bool, delta: float) -> void:
	eye.look(f, mouse_at() if mouse_t > 0.0 else Vector2.INF)
	var o := eye.who()
	sim.wanted = o if eye.ok else null
	f.aim = eye.attack(f) if o != null else Vector2.ZERO
	tap_t = maxf(0.0, tap_t - delta)
	if press and not fire_held:
		tap_t = 0.35
		tap_mouse = left
		if f.ammo < 1.0:
			Snd.ui("click", 0.4, 0.7)
	f.fire = (press or tap_t > 0.0) and o != null and (eye.ok or eye.crate)
	if o == null and tap_t > 0.0:
		f.aim = mouse_at() - f.pos if tap_mouse else f.face * f.far
		f.fire = true
	elif o != null and not f.fire and press and not fire_held:
		_say("Closer" if f.pos.distance_to(o.pos) > ArenaAim.reach(f, o) else "Something is in the way", UI.SOFT)
	if f.fire and f.ammo >= 1.0 and f.wait <= 0.0:
		tap_t = 0.0
	# the strengths of a hypercharge look for somebody too
	if not f.queue.is_empty():
		var q := eye.strength(f, str(f.queue[0][0]))
		if q != Vector2.ZERO and float(f.queue[0][1]) < 0.06:
			f.aim = q
	if special and not p_was:
		_special(f, true)


## One button for both: the hypercharge when it is full (it sets every strength free), else the strength
func _special(f: ArenaSim.Fighter, find: bool) -> void:
	if f.hyper >= 1.0 and f.hybrid():
		if find and eye._for(f, f.far + 3.0) == null:
			_say("Nobody is near", UI.SOFT)
			return
		f.use_hyper = true
		_learn("hyper")
	elif f.power >= 1.0 and f.queue.is_empty():
		if find:
			var q := eye.strength(f, f.power_el())
			if q == Vector2.ZERO:
				_say("Nobody is near", UI.SOFT)
				return
			f.aim = q
		f.use_power = true
		_learn("power")
	else:
		Snd.ui("click", 0.4, 0.7)


## The mouse aims. Pointing at somebody is enough: it aims where that one will be
func _by_hand(f: ArenaSim.Fighter, press: bool, special: bool) -> void:
	var m := mouse_at()
	eye.target = -1
	eye.ok = false
	var best := 1.2
	for o in sim.fighters:
		if o.alive and o.team != f.team and _seen(o) and o.pos.distance_to(m) < best:
			best = o.pos.distance_to(m)
			eye.target = o.idx
	var o2 := eye.who()
	sim.wanted = o2
	eye.ok = o2 != null and f.pos.distance_to(o2.pos) <= ArenaAim.reach(f, o2) and eye._free(f, o2.pos)
	f.aim = m - f.pos if o2 == null or aiming else eye.attack(f)
	f.fire = press and not aiming
	if f.fire and f.ammo < 1.0 and not fire_held:
		Snd.ui("click", 0.4, 0.7)
	if f.hyper >= 1.0 and f.hybrid():
		aiming = false
		if special and not p_was:
			_special(f, false)
	elif special and (aiming or not p_was):
		aiming = aiming or f.power >= 1.0
	elif aiming and not special:
		aiming = false
		_special(f, false)


func _learn(what: String) -> void:
	if not bool(Prefs.learned.get(what, false)):
		Prefs.learned[what] = true
		Prefs.save()


## The first fights: one thing at a time is said, until you have done it
var ran := 0.0
var shots_n := 0

func _teach(f: ArenaSim.Fighter, delta: float) -> void:
	hint = ""
	var done := Prefs.learned
	ran += f.vel.length() * delta
	if ran > 5.0:
		_learn("run")
	if shots_n >= 3:
		_learn("attack")
	if f.hyper >= 1.0 and f.hybrid() and not done.has("hyper"):
		hint = "%s|Hypercharge! All its strengths at once" % Prefs.name_of("power")
	elif f.power >= 1.0 and not done.has("power"):
		hint = "%s|Its strength is ready: %s%s" % [Prefs.name_of("power"), ArenaSim.POWER[f.power_el()]["name"], ". Hold to aim, let go to use it" if Prefs.by_hand else ""]
	elif not done.has("run"):
		hint = "%s %s %s %s|Run" % [Prefs.name_of("forward"), Prefs.name_of("left"), Prefs.name_of("back"), Prefs.name_of("right")]
	elif not done.has("attack"):
		hint = "%s|%s" % [Prefs.name_of("attack"), "Attack what the mouse points at" if Prefs.by_hand else "Hold it to attack. Your creature aims by itself"]
	elif f.hp < f.max_hp * 0.45 and f.calm < 2.5 and not done.has("rest"):
		hint = "|Hurt? Get behind a rock. Wounds close when nobody hits you for three seconds"
		rest_t += delta
		if rest_t > 6.0:
			_learn("rest")
	elif done.has("attack") and not done.has("grass") and sim.time > 6.0:
		hint = "|Nobody sees you in tall grass, until you attack"
		if sim.map.bushy(f.pos) or sim.time > 16.0:
			_learn("grass")
var rest_t := 0.0


func _say(text: String, c: Color) -> void:
	news = text
	news_c = c
	news_t = 2.2


# ------------------------------------------------------------------ what has happened
func _seen(f: ArenaSim.Fighter) -> bool:
	return sim.sees(0, f)


func _events() -> void:
	for e: Dictionary in sim.events:
		_event(e)
	sim.events.clear()


const SHOT_SOUND := {"pebble": "shot_arrow", "glacia": "shot_ice", "mycelia": "shot_spore", "aquora": "shot_water", "verdis": "shot_arrow",
	"ferrum": "shot_heavy", "voltara": "shot_spark", "solara": "shot_beam", "sun": "shot_beam"}


## Quieter when it happens far away from you
func _vol(p: Vector2) -> float:
	return clampf(1.15 - p.distance_to(cam_at) / 20.0, 0.25, 1.0)


## (kinds of things that have happened in this game already: the first time may be slow)
static var met := {}

func _event(e: Dictionary) -> void:
	var kind := str(e["type"]) + str(e.get("el", ""))
	if not met.has(kind):
		met[kind] = true
		Prof.note("first " + kind)
	var f: ArenaSim.Fighter = sim.fighters[int(e["idx"])] if e.has("idx") else null
	match str(e["type"]):
		"attack":
			actors.kick(f.u, 1.0)
			if f.idx == me:
				shots_n += 1
		"shot":
			var s: ArenaSim.Shot = e["shot"]
			var at := w3(s.pos, 0.75)
			var c := bfx.carry(s.el if s.el != "sun" else "ferrum", at, 2.6 if s.siege else 1.35)
			flying[s.id] = [s, c]
			if s.siege:
				Snd.ui("boom", 0.6 * _vol(s.pos))
				shake = maxf(shake, 0.4)
			elif s.age <= 0.0:
				Snd.ui(str(SHOT_SOUND.get(s.el, "shot_arrow")), (0.5 if s.src.idx == me else 0.3) * _vol(s.pos), randf_range(0.92, 1.1))
		"stop", "fizzle":
			bfx.impact(str(e["el"]) if str(e["el"]) != "sun" else "ferrum", w3(e["pos"], 0.7), str(e["type"]) == "stop")
			if str(e["type"]) == "stop":
				Snd.ui("hit", 0.16 * _vol(e["pos"]), 1.3)
		"burst":
			var el := str(e["el"])
			bfx.ring(w3(e["pos"], 0.1), float(e["r"]), BattleFX.col(el))
			bfx.impact(el, w3(e["pos"], 0.5), true)
			if e.get("big", false):
				Snd.ui("boom", 0.7 * _vol(e["pos"]))
				shake = maxf(shake, 0.6)
		"land":
			bfx.ring(w3(e["pos"], 0.1), float(e["r"]), BattleFX.col("verdis"))
			bfx.impact("verdis", w3(e["pos"], 0.3), true)
			Snd.ui("land", 0.7 * _vol(e["pos"]))
			shake = maxf(shake, 0.25)
		"broken":
			var p := ArenaMap.middle(e["cell"])
			stage.broken(e["cell"])
			for i in 3:
				bfx.impact("pebble", w3(p + Vector2(randf_range(-0.5, 0.5), randf_range(-0.5, 0.5)), 0.5), i == 0)
			Snd.ui("crash", 0.35 * _vol(p), 1.2)
		"chipped":
			stage.chipped(e["cell"])
		"wall":
			stage.raised(e["cell"])
			bfx.impact("pebble", w3(ArenaMap.middle(e["cell"]), 0.3), false)
			Snd.ui("clank", 0.6 * _vol(ArenaMap.middle(e["cell"])))
		"power":
			actors.kick(f.u, 1.7, 0.35)
			if f.idx == me:          # (only yours is named: nine names over each other can't be read)
				_float(f, str(ArenaSim.POWER[str(e["el"])]["name"]), BattleFX.col(str(e["el"])).lerp(Color.WHITE, 0.3), 15, 1.1)
			bfx.flash(str(e["el"]), w3(f.pos, 0.8), 1.6)
			var snd: Array = {"pebble": ["clank", 0.6], "glacia": ["icecrack", 0.8], "mycelia": ["hiss", 0.6], "aquora": ["splash", 0.9], "verdis": ["jump", 0.8],
				"ferrum": ["shot_heavy", 0.9], "voltara": ["thunder", 0.6], "solara": ["flare", 0.6], "sun": ["flare", 0.8]}[str(e["el"])]
			Snd.ui(snd[0], float(snd[1]) * _vol(f.pos))
		"ring":
			bfx.ring(w3(e["pos"], 0.12), float(e["r"]), BattleFX.col(str(e["el"])))
			for i in 8:
				bfx.impact(str(e["el"]), w3((e["pos"] as Vector2) + Vector2.from_angle(i * TAU / 8.0) * float(e["r"]) * 0.7, 0.3), i == 0)
		"cloud":
			_cloud(e["zone"])
		"chain":
			var from := w3(f.pos, 0.9)
			for i2: int in (e["ids"] as Array).slice(1):
				var to := w3(sim.fighters[i2].pos, 0.8)
				bfx.arc(from, to)
				from = to
			if (e["ids"] as Array).size() < 2:
				bfx.arc(from, w3(e["at"], 0.2))
		"zap":
			bfx.arc(w3(sim.fighters[int(e["a"])].pos, 0.8), w3(sim.fighters[int(e["b"])].pos, 0.8))
		"ray":
			bfx.ray("solara", w3(e["from"], 0.8), w3(e["to"], 0.8), 0.42)
			shake = maxf(shake, 0.2)
		"hyper":
			_float(f, "HYPERCHARGE", HYPER_COL, 18 if f.idx == me else 14, 1.5)
			bfx.ring(w3(f.pos, 0.12), 3.2, HYPER_COL)
			bfx.flash("ferrum", w3(f.pos, 0.9), 3.0)
			_halo(f)
			Snd.ui("level_up", 0.7 * _vol(f.pos), 0.8)
			Snd.ui("roar", 0.5 * _vol(f.pos))
			shake = maxf(shake, 0.35)
		"torn":
			if f.team == 1:
				_float(f, "Veil torn", BattleFX.col(f.veil).lerp(Color.WHITE, 0.4), 14, 1.0)
			Snd.ui("orb_crack", 0.5 * _vol(f.pos))
		"dmg":
			if not bool(e["soft"]):
				actors.kick(f.u, 0.35, 0.5)
				bfx.impact(sim.fighters[int(e["src"])].kind if int(e["src"]) >= 0 and sim.fighters[int(e["src"])].kind != "sun" else "pebble", w3(f.pos, 0.8), false)
				Snd.ui("hit", 0.40 * _vol(f.pos), randf_range(0.9, 1.12))
				if int(e["src"]) == me and f.team == 1:
					for o in sim.fighters:
						if o.team == 0 and o.brain != null:
							o.brain.wish = f.idx
				if f.idx == me:
					flash_t = 0.25
			_number(f, float(e["amount"]), bool(e["crit"]), bool(e["veiled"]))
		"heal":
			bfx.heal(w3(f.pos, 0.15))
			if f.team == 0 and _seen(f):
				_float(f, "+%d" % int(float(e["amount"])), UI.GREEN, 13, 0.8, true)
			Snd.ui("heal", 0.3 * _vol(f.pos))
		"text":
			if _seen(f) and (f.idx == me or not e.has("own")):
				_float(f, str(e["text"]), Color(str(e["color"])), 14, 0.9)
		"phase":
			_say(str(e["text"]), Retro.ORANGE)
			actors.act(f.u, "special")
			Snd.ui("roar", 0.9)
			shake = 0.7
		"death":
			gone[f.idx] = true
			actors.defeat(f.u)
			Snd.ui("die", 0.6 * _vol(f.pos))
			bfx.death(f.kind if f.kind != "sun" else "ferrum", w3(f.pos, 0.6))
			if veils.has(f.idx):
				(veils[f.idx] as Node).queue_free()
				veils.erase(f.idx)
			if f.idx == me:
				shake = 0.6


func _float(f: ArenaSim.Fighter, text: String, c: Color, size: int, life: float, number := false) -> void:
	# (words stand over each other, a new one pushes the others up; numbers fly off to the side)
	if not number:
		for q: Dictionary in floats:
			if int(q["idx"]) == f.idx and not q.has("sum"):
				q["off"] = (q["off"] as Vector2) - Vector2(0, size + 6.0)
	floats.append({"idx": f.idx, "pos": f.pos, "text": text, "col": c, "size": size, "life": life, "max": life, "off": Vector2(randf_range(40, 54) * (1.0 if randf() < 0.5 else -1.0), 18) if number else Vector2(0, -28 if f.idx == me else -10)})
	if floats.size() > 60:
		floats.pop_front()


## Small damage is added up, so that no cloud of little numbers hangs over everybody
func _number(f: ArenaSim.Fighter, amount: float, crit: bool, veiled: bool) -> void:
	if not _seen(f):
		return
	for q: Dictionary in floats:
		if int(q["idx"]) == f.idx and q.has("sum") and float(q["life"]) > float(q["max"]) - 0.28:
			q["sum"] = float(q["sum"]) + amount
			q["text"] = "%d" % maxi(1, int(round(float(q["sum"]))))
			if crit:
				q["size"] = 21
				q["col"] = UI.GOLD
			return
	_float(f, "%d" % maxi(1, int(round(amount))), UI.GOLD if crit else Color("#9a8ab0") if veiled else Color.WHITE if f.team == 1 else Color("#ffb0a0"), 21 if crit else 13 if veiled else 16, 0.75, true)
	floats[floats.size() - 1]["sum"] = amount


# ------------------------------------------------------------------ bodies
func _gold_ring(r: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := TorusMesh.new()
	m.inner_radius = r * 0.86
	m.outer_radius = r
	m.rings = 40
	m.ring_segments = 4
	mi.mesh = m
	var mt := StandardMaterial3D.new()
	mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mt.albedo_color = UI.GOLD
	mi.material_override = mt
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale.y = 0.25
	stage.add_child(mi)
	return mi


func _veil(f: ArenaSim.Fighter) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = CMesh.ball(1.0, 20, 12)
	var m := ShaderMaterial.new()
	m.shader = ShaderStore.of(VEIL)
	m.set_shader_parameter("noise3", Looks.noise3())
	m.set_shader_parameter("tint", BattleFX.col(f.veil))
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(mi)
	veils[f.idx] = mi


func _halo(f: ArenaSim.Fighter) -> void:
	if halo.has(f.idx):
		return
	var r := _gold_ring(1.25)
	(r.material_override as StandardMaterial3D).albedo_color = HYPER_COL
	halo[f.idx] = r


func _bodies(delta: float) -> void:
	for f in sim.fighters:
		if not f.alive and (not gone.has(f.idx) or actors.is_gone(f.u)):
			continue
		if f.alive and not _seen(f):
			if veils.has(f.idx):
				(veils[f.idx] as Node3D).visible = false
			continue
		var at := w3(f.pos)
		if not f.leap.is_empty():
			at.y += sin(PI * clampf(float(f.leap[2]) / float(f.leap[3]), 0.0, 1.0)) * 2.6
		var spd := f.vel.length() if f.alive and sim.winner == -1 and ready_t <= 0.0 else 0.0
		if spd < 0.35:
			spd = 0.0
		var aim := at + Vector3(f.face.x, 0.0, f.face.y) * 6.0 + Vector3(0, 0.6, 0)
		actors.place(f.u, at, at + Vector3(f.face.x, 0, f.face.y) * 3.0, f.team, spd, aim, delta * 1.9)
		if f.fire or f.wait > 0.0:
			actors.turn_to(f.u, f.face, delta)
		if veils.has(f.idx):
			var v: MeshInstance3D = veils[f.idx]
			var h := actors.top(f.u)
			v.visible = true
			v.position = f_at(f) + Vector3(0, h * 0.47, 0)
			v.scale = Vector3(h * 0.66, h * 0.62, h * 0.66)
			var k := 0.0 if f.torn <= 0.0 else clampf(1.15 - maxf(0.0, 0.6 - f.torn) * 1.2, 0.45, 1.15)
			(v.material_override as ShaderMaterial).set_shader_parameter("torn", k)
	for i: int in halo.keys():
		var f2 := sim.fighters[i]
		var r: Node3D = halo[i]
		r.visible = f2.alive and f2.hyper_t > 0.0 and _seen(f2)
		r.position = f_at(f2) + Vector3(0, 0.12 + 0.5 * absf(sin(t * 5.0)), 0)
		r.rotation.y += delta * 3.0
		if f2.hyper_t > 0.0 and randf() < delta * 14.0 and r.visible:
			bfx.flash("ferrum", w3(f2.pos + Vector2(randf_range(-0.6, 0.6), randf_range(-0.6, 0.6)), randf_range(0.2, 1.4)), 0.5)
		if f2.hyper_t <= 0.0:
			r.queue_free()
			halo.erase(i)
	marker.visible = me >= 0 and sim.fighters[me].alive
	if marker.visible:
		marker.position = f_at(sim.fighters[me]) + Vector3(0, 0.07, 0)
		marker.scale = Vector3(1, 0.25, 1) * (1.02 + 0.05 * sin(t * 4.0))


## (in the coordinates of the stage)
func f_at(f: ArenaSim.Fighter) -> Vector3:
	return Vector3(f.pos.x, 0.0, f.pos.y)


func _shots(delta: float) -> void:
	for id: int in flying.keys():
		var s: ArenaSim.Shot = flying[id][0]
		var c: Dictionary = flying[id][1]
		if s.done:
			bfx.carry_end(c)
			flying.erase(id)
			continue
		var h := 0.75
		if s.lob:
			var all := maxf(0.1, s.from.distance_to(s.to))
			var k := clampf(s.pos.distance_to(s.from) / all, 0.0, 1.0)
			h = lerpf(0.9, 0.15, k) + sin(PI * k) * all * 0.28
		bfx.carry_to(c, w3(s.pos, h), Vector3(s.dir.x, 0, s.dir.y), delta)


func _cloud(z: Dictionary) -> void:
	var n := Node3D.new()
	n.position = Vector3((z["pos"] as Vector2).x, 0.1, (z["pos"] as Vector2).y)
	var ms: Array = []
	for i in 3:
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(2.3, 2.3)
		mi.mesh = pm
		var m := ShaderMaterial.new()
		m.shader = ShaderStore.of(CLOUD)
		m.set_shader_parameter("noise3", Looks.noise3())
		m.set_shader_parameter("tint", BattleFX.col("mycelia").lerp(Color("#4f8a3a"), 0.35 + i * 0.1))
		mi.material_override = m
		mi.scale = Vector3.ONE * float(z["r"]) * (1.0 - i * 0.16)
		mi.position.y = 0.05 + i * 0.35
		mi.rotation.y = i * 2.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi)
		ms.append(m)
	stage.add_child(n)
	clouds.append([z, n, ms])


func _clouds_show(_delta: float) -> void:
	for c: Array in clouds:
		var left := float((c[0] as Dictionary)["t"])
		var k := clampf(left / 0.8, 0.0, 1.0) * clampf((5.0 - left) / 0.3, 0.0, 1.0)
		for m: ShaderMaterial in c[2]:
			m.set_shader_parameter("life", k)
		if left <= 0.0:
			(c[1] as Node).queue_free()
	clouds = clouds.filter(func(c: Array) -> bool: return float((c[0] as Dictionary)["t"]) > 0.0)


# ------------------------------------------------------------------ drawing over the picture
func _write(font: Font, at: Vector2, txt: String, w: float, size: int, c: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	draw_string_outline(font, at, txt, align, w, UI.fs(size), 5, Color(0.03, 0.03, 0.03, 0.9 * c.a))
	draw_string(font, at, txt, align, w, UI.fs(size), c)


func _draw() -> void:
	var font := UI.bold_font()
	_draw_aim()
	for f in sim.fighters:
		if f.alive and _seen(f):
			_bar(f, font)
	for q: Dictionary in floats:
		var f2 := sim.fighters[int(q["idx"])]
		if f2.alive:
			q["pos"] = f2.pos
		var k := float(q["life"]) / float(q["max"])
		var p := on_screen(w3(q["pos"], 2.0)) + (q["off"] as Vector2) + Vector2(0, -22.0 - (1.0 - k) * 26.0)
		_write(font, p - Vector2(110, 0), str(q["text"]), 220, int(q["size"]), Color(q["col"], minf(1.0, k * 2.5)))
	_edges()
	_top(font)
	if me >= 0:
		_hud(font)
	if flash_t > 0.0:
		for i in 6:
			draw_rect(Rect2(Vector2.ONE * i * 5.0, size - Vector2.ONE * i * 10.0), Color(0.85, 0.12, 0.05, flash_t * 1.6 * (1.0 - i / 6.0)), false, 6.0)
	if ready_t > 0.0:
		_write(UI.head_font(), Vector2(0, 300), "Ready" if ready_t > 0.7 else "Go!", 1280, 46, UI.GOLD)
		if me >= 0:
			_write(font, Vector2(0, 336), "You steer %s" % sim.fighters[me].u["name"], 1280, 18, UI.TEXT)
	elif news_t > 0.0:
		_write(UI.head_font(), Vector2(0, 150), news, 1280, 24, Color(news_c, minf(1.0, news_t * 2.0)))
	if sim.winner != -1:
		_write(UI.head_font(), Vector2(0, 310), "Combat won" if sim.winner == 0 else "Combat lost", 1280, 48, UI.GOLD if sim.winner == 0 else Color("#e07a5a"))


func _bar(f: ArenaSim.Fighter, font: Font) -> void:
	var top := on_screen(w3(f.pos, actors.top(f.u) + (0.35 if f.veil != "" else 0.12)))
	var mine := f.idx == me
	var w := 74.0 if mine else 96.0 if f.u.get("boss", false) else 58.0
	var was := float(shown_hp.get(f.idx, f.hp))
	shown_hp[f.idx] = lerpf(was, f.hp, 0.10) if was > f.hp else f.hp
	var x := top.x - w * 0.5
	var y := top.y - (20.0 if mine else 12.0)
	draw_rect(Rect2(x - 2, y - 2, w + 4, 11), Color(0.05, 0.04, 0.04, 0.85))
	draw_rect(Rect2(x, y, w * clampf(was / f.max_hp, 0.0, 1.0), 7), Color("#f0e6c8"))
	draw_rect(Rect2(x, y, w * clampf(f.hp / f.max_hp, 0.0, 1.0), 7), (Color("#6fc25a") if mine else Color("#4fa3b8")) if f.team == 0 else Color("#cf4a35"))
	if f.shield > 0.0:
		draw_rect(Rect2(x, y - 5, w * clampf(f.shield / f.max_hp, 0.0, 1.0), 3), Color("#dfe8ff"))
	# its elements
	var n := f.els.size()
	for i in n:
		draw_circle(Vector2(top.x + (i - (n - 1) * 0.5) * 9.0, y - 9.0), 4.2, Color(0.05, 0.04, 0.04, 0.9))
		draw_circle(Vector2(top.x + (i - (n - 1) * 0.5) * 9.0, y - 9.0), 3.2, BattleFX.col(str(f.els[i])))
	if mine:
		for i in 3:
			var ax := x + i * (w + 2.0) / 3.0
			var aw := (w - 4.0) / 3.0
			draw_rect(Rect2(ax, y + 11, aw, 4), Color(0.05, 0.04, 0.04, 0.85))
			draw_rect(Rect2(ax, y + 11, aw * clampf(f.ammo - i, 0.0, 1.0), 4), Color("#ffb03a") if f.ammo >= i + 1 else Color("#8a6a3a"))
		_write(font, Vector2(x - 40, y - 17), str(f.u["name"]), w + 80, 13, Color("#f3ead6"))
	# the one your creature aims at
	if f.idx == eye.target and me >= 0 and not robot:
		var c := Vector2(top.x, y - 17.0 - (2.0 * sin(t * 7.0) if eye.ok else 0.0))
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, 4), c + Vector2(-11, -11), c + Vector2(11, -11)]), Color(0.03, 0.03, 0.03, 0.8))
		draw_colored_polygon(PackedVector2Array([c, c + Vector2(-7.5, -9), c + Vector2(7.5, -9)]), UI.GOLD if eye.ok else Color(0.80, 0.80, 0.77))
	# what has been done to it
	var sx := x + w + 8.0
	if f.stun_t > 0.0:
		draw_circle(Vector2(sx, y + 3), 4.0, Color("#bff0ff"))
		sx += 10.0
	elif f.slow_t > 0.0:
		draw_circle(Vector2(sx, y + 3), 3.0, Color("#7fb8dc"))
		sx += 9.0
	if not f.dots.is_empty():
		draw_circle(Vector2(sx, y + 3), 3.5, Color("#9dff6b") if str(f.dots[0][3]) == "poison" else Color("#ff9a2e"))


## Where the attack or the strength goes, drawn on the ground
func _draw_aim() -> void:
	if me < 0 or not sim.fighters[me].alive or robot or sim.winner != -1:
		return
	var f := sim.fighters[me]
	var o := eye.who()
	if o != null and not aiming:
		_target(f, o)
	if not Prefs.by_hand and not eye.ok:
		return
	var m := f.aim
	if m.length() < 0.1:
		return
	var dir := m.normalized()
	if aiming and f.power >= 1.0:
		var el := f.power_el()
		var p: Dictionary = ArenaSim.POWER[el]
		var c := BattleFX.col(el)
		var far := float(p["aim"])
		match el:
			"glacia", "aquora", "sun":
				_ground_circle(f.pos, 3.7 if el == "glacia" else 6.0, c)
			"mycelia", "verdis", "voltara":
				_ground_circle(f.pos + dir * clampf(m.length(), 1.5, far), 2.5 if el == "mycelia" else 1.9 if el == "verdis" else 4.5, c)
				_ground_circle(f.pos, far, Color(c, 0.35), false)
			"pebble":
				var side := dir.orthogonal() * 2.3
				_ground_poly([f.pos + dir * 1.7 - side, f.pos + dir * 1.7 + side, f.pos + dir * 2.9 + side, f.pos + dir * 2.9 - side], c)
			_:
				_ground_beam(f.pos, dir, far, 0.55, c)
		return
	var a: Dictionary = ArenaSim.ATTACK[f.kind]
	var k := 0.42 if Prefs.by_hand else 0.26
	var c2 := Color(BattleFX.col(f.kind), k) if f.ammo >= 1.0 else Color(0.8, 0.3, 0.2, k * 0.6)
	if a.has("lob"):
		_ground_circle(f.pos + dir * clampf(m.length(), 1.2, f.far), float(a["area"]), c2)
	elif a.has("fan"):
		var pts: Array = [f.pos + dir * 0.7]
		for i in 7:
			pts.append(f.pos + dir.rotated((i / 6.0 - 0.5) * (float(a["fan"]) + 0.08)) * f.far)
		_ground_poly(pts, c2)
	else:
		_ground_beam(f.pos, dir, f.far, maxf(0.16, float(a["r"])), c2)


## Around the one it aims at: four bright arcs when it can be hit, grey ones when you have to come closer
## or something is in the way (and then how far your creature reaches)
func _target(f: ArenaSim.Fighter, o: ArenaSim.Fighter) -> void:
	var c := UI.GOLD if eye.ok else Color(0.85, 0.85, 0.82)
	var r := o.r + (0.25 if o.veil != "" and o.torn <= 0.0 else 0.0) + (0.42 + 0.05 * sin(t * 7.0) if eye.ok else 0.55)
	var turn := t * (1.1 if eye.ok else 0.0) + 0.4
	for i in 4:
		var l := PackedVector2Array()
		for q in 9:
			l.append(on_screen(w3(o.pos + Vector2.from_angle(turn + i * TAU / 4.0 + q / 8.0 * 1.0) * r, 0.06)))
		draw_polyline(l, Color(0.03, 0.03, 0.03, 0.65), 6.5, true)
		draw_polyline(l, Color(c, 0.95 if eye.ok else 0.6), 3.5, true)
	if not eye.ok and not Prefs.by_hand and f.pos.distance_to(o.pos) > ArenaAim.reach(f, o):
		var l2 := PackedVector2Array()
		var to := (o.pos - f.pos).angle()
		for q in 17:
			l2.append(on_screen(w3(f.pos + Vector2.from_angle(to + (q / 16.0 - 0.5) * 1.1) * f.far, 0.05)))
		draw_polyline(l2, Color(0.95, 0.92, 0.82, 0.40), 2.5, true)


func _ground_poly(pts: Array, c: Color) -> void:
	var l := PackedVector2Array()
	for p: Vector2 in pts:
		l.append(on_screen(w3(p, 0.05)))
	if Geometry2D.triangulate_polygon(l).is_empty():
		return
	draw_colored_polygon(l, Color(c, c.a * 0.35))
	l.append(l[0])
	draw_polyline(l, Color(c, c.a * 0.9), 1.5, true)


func _ground_beam(from: Vector2, dir: Vector2, far: float, w: float, c: Color) -> void:
	var s := dir.orthogonal() * w
	_ground_poly([from + dir * 0.7 - s, from + dir * 0.7 + s, from + dir * far + s, from + dir * far - s], c)


func _ground_circle(at: Vector2, r: float, c: Color, fill := true) -> void:
	var l := PackedVector2Array()
	for i in 40:
		l.append(on_screen(w3(at + Vector2.from_angle(i * TAU / 40.0) * r, 0.05)))
	if fill:
		draw_colored_polygon(l, Color(c, c.a * 0.30))
	l.append(l[0])
	draw_polyline(l, Color(c, c.a * 0.9), 2.0, true)


## Small arrows at the edge of the picture: there are enemies (or friends) you cannot see on the screen
func _edges() -> void:
	var r := Rect2(Vector2.ZERO, size).grow(-34.0)
	for f in sim.fighters:
		if not f.alive or f.idx == me or not _seen(f):
			continue
		var p := on_screen(w3(f.pos, 0.8))
		if Rect2(Vector2.ZERO, size).grow(-8.0).has_point(p):
			continue
		var c := Rect2(Vector2.ZERO, size).get_center()
		var d := (p - c).normalized()
		var k := minf(r.size.x * 0.5 / maxf(absf(d.x), 0.001), r.size.y * 0.5 / maxf(absf(d.y), 0.001))
		var q := c + d * k
		var s := d.orthogonal() * 7.0
		draw_colored_polygon(PackedVector2Array([q + d * 13.0, q + s, q - s]), Color("#cf4a35") if f.team == 1 else Color("#4fa3b8"))


## Above: how many are left, the time, which element tears their veils
func _top(font: Font) -> void:
	var a := sim.alive(0)
	var b := sim.alive(1)
	var mid := 222.0                      # (in the corner: above the middle the enemies come into the picture)
	draw_rect(Rect2(mid - 210, 8, 420, 42), Color(0.06, 0.055, 0.05, 0.80))
	draw_rect(Rect2(mid - 210, 48, 420, 2), Color(UI.GOLD, 0.7))
	var i0 := 0
	var i1 := 0
	for f in sim.fighters:
		var x := mid - 60.0 - i0 * 24.0 if f.team == 0 else mid + 60.0 + i1 * 24.0
		if f.team == 0:
			i0 += 1
		else:
			i1 += 1
		var c := Color("#4fa3b8") if f.team == 0 else Color("#cf4a35")
		if f.alive:
			draw_circle(Vector2(x, 28), 8.0, c)
			draw_arc(Vector2(x, 28), 10.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(f.hp / f.max_hp, 0.0, 1.0), 20, Color("#f3ead6") if f.idx == me else c.lightened(0.3), 2.0, true)
		else:
			draw_line(Vector2(x - 5, 23), Vector2(x + 5, 33), Color(c, 0.6), 2.5, true)
			draw_line(Vector2(x + 5, 23), Vector2(x - 5, 33), Color(c, 0.6), 2.5, true)
	var left := maxi(0, int(ceil(sim.night_at - sim.time)))
	var late := sim.time >= sim.night_at
	_write(UI.head_font(), Vector2(mid - 40, 36), "dark" if late else "%d" % left, 80, 19, Color("#c79aff") if late else UI.TEXT if left > 10 else UI.ORANGE)
	if late and sim.winner == -1:
		_write(font, Vector2(mid - 210, 72), "The light is going out - stay in the middle", 420, 15, Color("#d8b8ff"))
	elif sim.winner == -1:
		var els: Array = []
		for f in sim.fighters:
			if f.alive and f.team == 1 and f.veil != "" and not els.has(f.veil):
				els.append(f.veil)
		if not els.is_empty() and b > 0 and a > 0:
			var names: Array = els.map(func(e: String) -> String: return str(Game.planet(Game.planet_index(e))["name"]))
			_write(font, Vector2(mid - 210, 70), "Only %s tears their veil" % " or ".join(names), 420, 15, BattleFX.col(str(els[0])).lerp(Color.WHITE, 0.45))


## Below right, the only two things you press: the attack and the strength. The gold ring around the
## strength is the hypercharge; when it is full, the same key sets that free
func _power_at() -> Vector2:
	return size + Vector2(-74.0, -74.0)


func _hud(font: Font) -> void:
	var f := sim.fighters[me]
	if not f.alive:
		return
	var at := _power_at()
	var el := f.power_el()
	var hyper := f.hybrid() and (f.hyper >= 1.0 or f.hyper_t > 0.0)
	# the strength
	_plate(at, 46.0, hyper or f.power >= 1.0, HYPER_COL if hyper else BattleFX.col(el))
	draw_arc(at, 36.0, 0, TAU, 48, Color(0.9, 0.85, 0.7, 0.16), 6.0, true)
	draw_arc(at, 36.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(f.power, 0.0, 1.0), 48, BattleFX.col(el), 6.0, true)
	if f.hybrid():
		var k := clampf(f.hyper_t / (ArenaSim.HYPER_TIME + f.els.size()), 0.0, 1.0) if f.hyper_t > 0.0 else clampf(f.hyper, 0.0, 1.0)
		draw_arc(at, 45.0, 0, TAU, 56, Color(0.9, 0.85, 0.7, 0.16), 6.0, true)
		draw_arc(at, 45.0, -PI * 0.5, -PI * 0.5 + TAU * k, 56, HYPER_COL, 6.0, true)
	if hyper:
		for i in f.els.size():
			var a := -PI * 0.5 + i * TAU / f.els.size()
			Art.draw_strength_icon(self, str(Game.planet(Game.planet_index(str(f.els[i])))["strength"]), at + Vector2.from_angle(a) * 14.0, 12.0)
	else:
		Art.draw_strength_icon(self, str(Game.planet(Game.planet_index(el))["strength"]), at, 22.0)
	_key(at + Vector2(0, -52), Prefs.name_of("power"), hyper or f.power >= 1.0)
	_write(font, at + Vector2(-90, 66.0), "%.0f s" % ceilf(f.hyper_t) if f.hyper_t > 0.0 else "Hypercharge" if hyper else str(ArenaSim.POWER[el]["name"]), 180, 14, UI.TEXT if hyper or f.power >= 1.0 else UI.SOFT)
	# the attack: one piece of the ring for every shot
	var at2 := at + Vector2(-124.0, 8.0)
	_plate(at2, 36.0, false, UI.GOLD)
	for i in 3:
		var from := -PI * 0.5 + i * TAU / 3.0 + 0.10
		draw_arc(at2, 32.0, from, from + TAU / 3.0 - 0.20, 20, Color(0.9, 0.85, 0.7, 0.16), 6.0, true)
		if f.ammo > i:
			draw_arc(at2, 32.0, from, from + (TAU / 3.0 - 0.20) * clampf(f.ammo - i, 0.0, 1.0), 20, Color("#ffb03a") if f.ammo >= i + 1 else Color("#8a6a3a"), 6.0, true)
	Art.draw_strength_icon(self, str(Game.planet(Game.planet_index(f.kind))["strength"]) if f.kind != "" else "", at2, 15.0)
	_key(at2 + Vector2(0, -40), Prefs.name_of("attack"), f.ammo >= 1.0)
	_write(font, at2 + Vector2(-90, 58.0), "Attack", 180, 14, UI.TEXT if f.ammo >= 1.0 else UI.SOFT)
	# the other keys, small
	_write(font, Vector2(16, size.y - 16.0), "Q  another creature     F  call the others     Esc  menu", 460, 13, Color(UI.SOFT, 0.75), HORIZONTAL_ALIGNMENT_LEFT)
	if hint != "":
		_hint(font)


## One line about what to press now: the key as a cap, the words beside it
func _hint(font: Font) -> void:
	var key := hint.get_slice("|", 0)
	var txt := hint.get_slice("|", 1)
	var wk := maxf(30.0, font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.fs(18)).x + 22.0) if key != "" else 0.0
	var wt := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.fs(18)).x
	var w := wk + wt + (14.0 if key != "" else 0.0)
	var x := (size.x - w) * 0.5
	var y := size.y - 118.0
	draw_rect(Rect2(x - 16, y - 8, w + 32, 46), Color(0.06, 0.055, 0.05, 0.85))
	draw_rect(Rect2(x - 16, y + 36, w + 32, 2), Color(UI.GOLD, 0.7))
	if key != "":
		draw_rect(Rect2(x, y, wk, 30), Color("#efe4c8"))
		draw_string(font, Vector2(x, y + 21), key, HORIZONTAL_ALIGNMENT_CENTER, wk, UI.fs(18), Color("#2a2420"))
		x += wk + 14.0
	draw_string(font, Vector2(x, y + 21), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.fs(18), UI.TEXT)


func _plate(c: Vector2, r: float, full: bool, col: Color) -> void:
	draw_circle(c, r + 5.0, Color(0.05, 0.045, 0.04, 0.85), true, -1.0, true)
	if full:
		draw_circle(c, r, Color(col, 0.30 + 0.14 * sin(t * 6.0)), true, -1.0, true)


func _key(c: Vector2, key: String, on: bool) -> void:
	var kw := 22.0 + key.length() * 7.0
	draw_rect(Rect2(c - Vector2(kw * 0.5, 10.0), Vector2(kw, 20)), Color("#efe4c8") if on else Color(0.58, 0.54, 0.46))
	draw_string(UI.bold_font(), c + Vector2(-kw * 0.5, 5.0), key, HORIZONTAL_ALIGNMENT_CENTER, kw, UI.fs(13), Color("#2a2420"))


func _exit_tree() -> void:
	for id: int in flying:
		bfx.carry_end(flying[id][1])
	if cam != null and is_instance_valid(cam):
		cam.h_offset = 0.0
		cam.v_offset = 0.0
